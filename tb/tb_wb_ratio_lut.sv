`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Module Name           :       tb_wb_ratio_lut
// Description           :       bayer_white_balance_top ratio tables: host writes / readback and the ratios given to the
//                               transformation. Stream stopped (reset low): writes take effect at once; running: a group
//                               is staged and committed by i_ratio_update, R / G / B in one clock. Cases run in order,
//                               everything on the rising edge. Run: TB_TOP tb_wb_ratio_lut in local_paths.do, tb_run.do
//-------------------- Modification History -----------------------------------
//2026/12/14            v1.0     :     File Created
module tb_wb_ratio_lut #(
    parameter SEQ_MAX_NUM = 4 //>= 4: the cases use groups 0 to 3
);
    localparam PIXEL_WIDTH           = 10;
    localparam PIXEL_TAP_NUM         = 2 ;
    localparam PIXEL_AXIS_USER_WIDTH = 7 ;
    localparam DECIMALS_WIDTH        = 12;
    localparam SEQ_IDX_WIDTH         = (SEQ_MAX_NUM > 1) ? $clog2(SEQ_MAX_NUM) : 1;
    localparam DFLT                  = 100;//table power-up value

    typedef logic [2:0][15:0] rgb_t;//{B,G,R}

    logic                                       clk        = 0;
    logic                                       rst_n      = 0;
    logic [SEQ_IDX_WIDTH-1:0]                   seq_idx    = 0;
    logic                                       ratio_upd  = 0;
    logic                                       wr_en      = 0;
    logic [31:0]                                wr_addr    = 0;
    logic [31:0]                                wr_din     = 0;
    logic                                       rd_en      = 0;
    logic [31:0]                                rd_addr    = 0;
    logic [31:0]                                rd_dout       ;
    logic                                       rd_valid      ;
    logic                                       m_tvalid      ;
    logic                                       s_tready      ;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  m_tdata       ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]           m_tuser       ;
    logic [9:0][31:0]                           sta [7]       ;
    rgb_t                                       ratio         ;//ratios given to the transformation

    int                                         tb_case_id   = -1;
    logic [8*32-1:0]                            tb_case_name = '0;//ASCII in the waveform
    int                                         err_cnt      = 0;
    int                                         fail_cases   = 0;

    always #5 clk = ~clk;

    bayer_white_balance_top #(
        .DEVICE_VENDOR            ("Xilinx"             ),
        .DEVICE_SERIES            ("UltraScale"         ),
        .PIXEL_WIDTH              (PIXEL_WIDTH          ),
        .BAYER_WB_STA_PIXEL_WIDTH (8                    ),
        .PIXEL_TAP_NUM            (PIXEL_TAP_NUM        ),
        .PIXEL_LINE_WIDTH_MAX     (640                  ),
        .PIXEL_AXIS_USER_WIDTH    (PIXEL_AXIS_USER_WIDTH),
        .DECIMALS_WIDTH           (DECIMALS_WIDTH       ),
        .EN_BAYER_WB_STA          (0                    ),
        .SEQ_MAX_NUM              (SEQ_MAX_NUM          )
    ) u_wb (
        .i_pixel_clk                  (clk       ),
        .i_pixel_rst_n                (rst_n     ),
        .i_wb_update_out              (1'b0      ),
        .i_seq_idx                    (seq_idx   ),
        .i_bayer_mode                 (2'd0      ),
        .i_threshold_value_min        ('0        ),
        .i_threshold_value_max        ('1        ),
        .i_color_deviation_percentage ('0        ),
        .i_roi_x                      (16'd0     ),
        .i_roi_x_width                (16'd0     ),
        .i_roi_y                      (16'd0     ),
        .i_roi_y_height               (16'd0     ),
        .i_x_max                      (16'd0     ),
        .i_y_max                      (16'd0     ),
        .o_sum_r                      (sta[0]    ),
        .o_sum_g                      (sta[1]    ),
        .o_sum_b                      (sta[2]    ),
        .o_num_color_deviation        (sta[3]    ),
        .o_num_too_dark               (sta[4]    ),
        .o_num_too_bright             (sta[5]    ),
        .o_num_valid                  (sta[6]    ),
        .i_transform_en               (1'b1      ),
        .i_ratio_update               (ratio_upd ),
        .i_lut_wr_en                  (wr_en     ),
        .i_lut_wr_addr                (wr_addr   ),
        .i_lut_wr_din                 (wr_din    ),
        .i_lut_rd_en                  (rd_en     ),
        .i_lut_rd_addr                (rd_addr   ),
        .o_lut_rd_dout                (rd_dout   ),
        .o_lut_rd_valid               (rd_valid  ),
        .i_s_axis_tvalid              (1'b0      ),
        .o_s_axis_tready              (s_tready  ),
        .i_s_axis_tdata               ('0        ),
        .i_s_axis_tuser               ('0        ),
        .o_m_axis_tvalid              (m_tvalid  ),
        .i_m_axis_tready              (1'b1      ),
        .o_m_axis_tdata               (m_tdata   ),
        .o_m_axis_tuser               (m_tuser   )
    );

    assign ratio = {u_wb.u_bayer_white_balance_transformation.i_balance_ratio_b,
                    u_wb.u_bayer_white_balance_transformation.i_balance_ratio_g,
                    u_wb.u_bayer_white_balance_transformation.i_balance_ratio_r};

    //--------------------------------------------------------------------------
    // helpers, all on the rising edge
    //--------------------------------------------------------------------------
    task automatic set_tb_case(int id, string name);
        tb_case_id   = id;
        tb_case_name = '0;
        for(int i=0;i<name.len() && i<32;i++) begin
            tb_case_name[8*(name.len()-1-i) +: 8] = name[i];
        end
        $display("[%0t] case %0d %s", $time, id, name);
    endtask

    function automatic logic [31:0] adr(int g, int k);//k 0: R 1: G 2: B 3: unused
        return 32'(g*'h10 + k*4);
    endfunction

    task automatic wr(int g, int k, int d);
        wr_en   <= 1'b1;
        wr_addr <= adr(g, k);
        wr_din  <= 32'(d);
        @(posedge clk);
        wr_en   <= 1'b0;
        @(posedge clk);
    endtask

    task automatic update();
        ratio_upd <= 1'b1;
        @(posedge clk);
        ratio_upd <= 1'b0;
    endtask

    task automatic set_rst(bit v);
        rst_n <= v;
        repeat(3) @(posedge clk);
    endtask

    task automatic chk_rd(int g, int k, int exp, string tag);
        int n = 0;
        rd_en   <= 1'b1;
        rd_addr <= adr(g, k);
        @(posedge clk);
        rd_en   <= 1'b0;
        do begin
            @(posedge clk);
            n++;
        end while(!rd_valid && n < 10);
        if(!rd_valid) begin
            err_cnt++;
            $display("  ERROR %s: group %0d word %0d, no read valid", tag, g, k);
        end
        else if(rd_dout !== 32'(exp)) begin
            err_cnt++;
            $display("  ERROR %s: group %0d word %0d, read %h, expected %h", tag, g, k, rd_dout, 32'(exp));
        end
    endtask

    task automatic chk_grp(int g, int r, int gg, int b, string tag);//readback of R / G / B / unused word
        chk_rd(g, 0, r , tag);
        chk_rd(g, 1, gg, tag);
        chk_rd(g, 2, b , tag);
        chk_rd(g, 3, 0 , tag);
    endtask

    function automatic rgb_t mk(int r, int g, int b);
        return {16'(b), 16'(g), 16'(r)};
    endfunction

    task automatic chk_ratio(rgb_t exp, string tag);//ratios given to the transformation, i_seq_idx set 2 clocks before
        repeat(2) @(posedge clk);
        if(ratio !== exp) begin
            err_cnt++;
            $display("  ERROR %s: ratio {B,G,R} %h, expected %h", tag, ratio, exp);
        end
    endtask

    //update while i_seq_idx points at the group: the ratios go from old to new in one clock, never a mix
    task automatic update_chk(rgb_t old_v, rgb_t new_v, string tag);
        int chg = 0;
        update();
        repeat(6) begin
            @(posedge clk);
            if(ratio !== old_v && ratio !== new_v) begin
                err_cnt++;
                $display("  ERROR %s: ratio {B,G,R} %h, neither old %h nor new %h", tag, ratio, old_v, new_v);
            end
        end
        if(ratio !== new_v) begin
            err_cnt++;
            $display("  ERROR %s: ratio {B,G,R} %h after the update, expected %h", tag, ratio, new_v);
        end
    endtask

    task automatic end_case();
        static int err_last = 0;
        if(err_cnt != err_last) fail_cases++;
        $display("  case %0d %s", tb_case_id, (err_cnt != err_last) ? "FAIL" : "PASS");
        err_last = err_cnt;
    endtask

    //--------------------------------------------------------------------------
    // cases
    //--------------------------------------------------------------------------
    initial begin
        if(SEQ_MAX_NUM < 4) begin
            $fatal(1, "tb_wb_ratio_lut: SEQ_MAX_NUM = %0d, the cases need >= 4", SEQ_MAX_NUM);
        end
        repeat(3) @(posedge clk);

        //stream stopped: every write is in the table at once, no update
        set_tb_case(0, "STOP_DIRECT");
        seq_idx <= 1;
        wr(1, 0, 'h111);
        wr(1, 1, 'h122);
        wr(1, 2, 'h133);
        wr(1, 3, 'hDEAD);                               //unused word, no table
        chk_grp(1, 'h111, 'h122, 'h133, "stop");
        chk_grp(0, DFLT, DFLT, DFLT, "stop other group");
        chk_ratio(mk('h111, 'h122, 'h133), "stop");
        end_case();

        //running: written but not updated, table and ratios keep the old group
        set_tb_case(1, "RUN_NO_UPDATE");
        set_rst(1);
        wr(1, 0, 'h211);
        wr(1, 1, 'h222);
        wr(1, 2, 'h233);
        chk_grp(1, 'h111, 'h122, 'h133, "no update");
        chk_ratio(mk('h111, 'h122, 'h133), "no update");
        end_case();

        //running: update commits R / G / B in one clock
        set_tb_case(2, "RUN_UPDATE");
        update_chk(mk('h111, 'h122, 'h133), mk('h211, 'h222, 'h233), "update");
        chk_grp(1, 'h211, 'h222, 'h233, "update");
        end_case();

        //running: only G written, R / B keep their values
        set_tb_case(3, "RUN_PARTIAL");
        seq_idx <= 2;
        chk_ratio(mk(DFLT, DFLT, DFLT), "partial before");
        wr(2, 1, 'h322);
        update_chk(mk(DFLT, DFLT, DFLT), mk(DFLT, 'h322, DFLT), "partial");
        chk_grp(2, DFLT, 'h322, DFLT, "partial");
        end_case();

        //running: a write to another group drops what was staged for the previous one
        set_tb_case(4, "RUN_SWITCH_GROUP");
        seq_idx <= 0;
        wr(3, 0, 'h411);
        wr(0, 1, 'h022);
        update_chk(mk(DFLT, DFLT, DFLT), mk(DFLT, 'h022, DFLT), "switch");
        chk_grp(0, DFLT, 'h022, DFLT, "switch group 0");
        chk_grp(3, DFLT, DFLT, DFLT, "switch group 3");
        end_case();

        //staged while running, then the stream stops: the staged value is not committed later,
        //the write while stopped is in the table at once
        set_tb_case(5, "STALE_STAGE");
        seq_idx <= 3;
        wr(3, 2, 'h533);                                //staged, no update
        set_rst(0);
        wr(3, 1, 'h522);                                //stopped: direct
        chk_grp(3, DFLT, 'h522, DFLT, "stopped");
        chk_ratio(mk(DFLT, 'h522, DFLT), "stopped");
        set_rst(1);
        update_chk(mk(DFLT, 'h522, DFLT), mk(DFLT, 'h522, DFLT), "after restart");
        chk_grp(3, DFLT, 'h522, DFLT, "after restart");
        end_case();

        $display("tb_wb_ratio_lut: %0d errors, %0d failed cases -> %s", err_cnt, fail_cases, (err_cnt == 0) ? "PASS" : "FAIL");
        $finish;
    end

endmodule
