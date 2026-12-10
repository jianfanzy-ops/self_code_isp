`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Function              :       case DG_SEQ of tb_isp_color_top: digital gain sequence.
//                               Gain group g lasts DG_SEQ_FRAME[g] input frames, the groups repeat in order,
//                               the first frame flag before input frame 0 and before DG_RESYNC_FRAME
//                               restarts the sequence at group 0. Every dig_gain output beat is compared
//                               with min(pixel * gain >> 12, pixel max).
//                               Needs -GEN_BAYER_DG=1, FRAME_NUM >= DG_RESYNC_FRAME+1 to pass the restart.
// Module Name           :       tb_case_dg_seq
// Tool Versions         :       questa 2024.1
//-------------------- Modification History -----------------------------------
//2026/12/10           v1.0     :     File Created, moved out of tb_isp_color_top

module tb_case_dg_seq #(
    parameter PIXEL_WIDTH    = 8 ,
    parameter PIXEL_TAP_NUM  = 2 ,
    parameter DUT_USER_WIDTH = 7 ,
    parameter EN_BAYER_DG    = 0
)();

    `include "isp_color_register.sv"
    `include "define_isp.sv"

    // case settings
    localparam int DG_SEQ_NUM                = 3  ;
    localparam int DG_SEQ_GAIN  [DG_SEQ_NUM] = '{4096, 8192, 2048};//x1, x2, x0.5, 12 decimal bits
    localparam int DG_SEQ_FRAME [DG_SEQ_NUM] = '{2, 1, 3};         //unit: frames, >= 1
    localparam int DG_RESYNC_FRAME           = 7  ;                //input frame that carries the first frame flag again

    //gain group of input frame f, from the case settings only
    function automatic int dg_group_of(input int f);
        int n;
        int round;
        int g;
        n     = (f >= DG_RESYNC_FRAME) ? f - DG_RESYNC_FRAME : f;
        round = 0;
        for(int i=0;i<DG_SEQ_NUM;i++) round += DG_SEQ_FRAME[i];
        n     = n % round;
        g     = 0;
        while(n >= DG_SEQ_FRAME[g]) begin
            n -= DG_SEQ_FRAME[g];
            g++;
        end
        return g;
    endfunction

    //--------------------------------------------------------------------------
    // registers: written when the testbench has written the common ones
    //--------------------------------------------------------------------------
    task automatic cfg();
        tb_isp_color_top.seq_num <= DG_SEQ_NUM;
        for(int g=0;g<DG_SEQ_NUM;g++) begin
            tb_isp_color_top.REGISTER_WR(ISP_REGA_by_dig_coe0           +g*4, DG_SEQ_GAIN [g]);
            tb_isp_color_top.REGISTER_WR(ISP_REGA_by_seq_frame_num_coe0 +g*4, DG_SEQ_FRAME[g]);
        end
        tb_isp_color_top.REGISTER_RD(ISP_REGA_by_seq_frame_num_coe0+4);
        tb_isp_color_top.REGISTER_WR(ISP_REGA_by_dig_en, 1);
    endtask

    initial begin
        @ (tb_isp_color_top.case_cfg_start);
        cfg();
        tb_isp_color_top.case_cfg_done = 1'b1;
    end

    //--------------------------------------------------------------------------
    // first frame flag before input frame 0 and before input frame DG_RESYNC_FRAME
    //--------------------------------------------------------------------------
    initial begin
        automatic int f = 0;                                    //input frames done
        wait(tb_isp_color_top.deploy_done);
        @ (posedge tb_isp_color_top.pixel_clk);
        tb_isp_color_top.first_frame_flag <= 1'b1;
        repeat(2) @ (posedge tb_isp_color_top.pixel_clk);
        tb_isp_color_top.first_frame_flag <= 1'b0;
        while(f < DG_RESYNC_FRAME) begin
            @ (posedge tb_isp_color_top.pixel_clk);
            if(tb_isp_color_top.src_axis_tvalid & tb_isp_color_top.src_axis_tready & tb_isp_color_top.src_axis_tuser[`EOF])
                f++;
        end
        tb_isp_color_top.first_frame_flag <= 1'b1;                //in the frame gap, before the SOF of frame DG_RESYNC_FRAME
        repeat(2) @ (posedge tb_isp_color_top.pixel_clk);
        tb_isp_color_top.first_frame_flag <= 1'b0;
    end

    //--------------------------------------------------------------------------
    // expected value of every dig_gain input beat, compared with the dig_gain output
    //--------------------------------------------------------------------------
    generate if(EN_BAYER_DG) begin : GEN_CHECK
        logic                                        dg_in_hs     ;
        logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   dg_in_tdata  ;
        logic [DUT_USER_WIDTH-1:0]                   dg_in_tuser  ;
        logic                                        dg_out_hs    ;
        logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   dg_out_tdata ;
        logic [DUT_USER_WIDTH-1:0]                   dg_out_tuser ;
        logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   dg_exp_q [$] ;//expected beats, in order
        int                                          dg_in_frame  = -1;//input frame of the last input beat
        int                                          dg_out_frame = -1;//output frame of the last output beat

        assign dg_in_hs     = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.i_s_axis_tvalid & tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.o_s_axis_tready;
        assign dg_in_tdata  = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.i_s_axis_tdata ;
        assign dg_in_tuser  = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.i_s_axis_tuser ;
        assign dg_out_hs    = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.o_m_axis_tvalid & tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.i_m_axis_tready;
        assign dg_out_tdata = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.o_m_axis_tdata ;
        assign dg_out_tuser = tb_isp_color_top.u_isp_color_top.MD_BAYER_DG.u_dig_gain.o_m_axis_tuser ;

        initial tb_isp_color_top.case_checked = 1'b1;

        //expected = min(pixel * gain >> 12, pixel max)
        always @ (posedge tb_isp_color_top.pixel_clk) begin
            if(dg_in_hs) begin
                logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] exp;
                longint                                    pix;
                if(dg_in_tuser[`SOF])
                    dg_in_frame = dg_in_frame + 1;
                for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                    pix    = (longint'(dg_in_tdata[i]) * DG_SEQ_GAIN[dg_group_of(dg_in_frame)]) >> 12;
                    exp[i] = (pix > 2**PIXEL_WIDTH-1) ? {PIXEL_WIDTH{1'b1}} : pix[PIXEL_WIDTH-1:0];
                end
                dg_exp_q.push_back(exp);
            end
        end

        always @ (posedge tb_isp_color_top.pixel_clk) begin
            if(dg_out_hs) begin
                logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] exp;
                if(dg_out_tuser[`SOF]) begin
                    dg_out_frame                  = dg_out_frame + 1;
                    tb_isp_color_top.case_frames  = dg_out_frame + 1;
                    $display("[DG_SEQ] output frame %0d: gain group %0d, gain %0d", dg_out_frame, dg_group_of(dg_out_frame), DG_SEQ_GAIN[dg_group_of(dg_out_frame)]);
                end
                if(dg_exp_q.size() == 0) begin
                    tb_isp_color_top.case_err++;
                    $display("[DG_SEQ] ERROR: output beat without an input beat, frame %0d", dg_out_frame);
                end
                else begin
                    exp = dg_exp_q.pop_front();
                    if(dg_out_tdata !== exp) begin
                        tb_isp_color_top.case_err++;
                        if(tb_isp_color_top.case_err <= 10)
                            $display("[DG_SEQ] ERROR: frame %0d group %0d beat %0d: expected %h, got %h",
                                     dg_out_frame, dg_group_of(dg_out_frame), tb_isp_color_top.case_beats, exp, dg_out_tdata);
                    end
                end
                tb_isp_color_top.case_beats++;
            end
        end
    end
    else begin : GEN_NO_DG
        initial $fatal(1, "case DG_SEQ needs -GEN_BAYER_DG=1");
    end
    endgenerate

endmodule
