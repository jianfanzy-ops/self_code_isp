`timescale 1ns/1ps
`include "define_isp.sv"
module tb_demosaic_bilinear_interpolation #(
    parameter        PIXEL_WIDTH           = 8                 , //
    parameter        DMS_PIXEL_WIDTH       = 8                 , //bits per channel for demosaic interpolation
    parameter        PIXEL_TAP_NUM         = 2                 , //
    parameter        PIXEL_AXIS_USER_WIDTH = 4                 , //
    parameter        EN_MATRIX_INPUT       = 0                 , //0:AXIS stream; 1:MATRIX_3x3 stream
    parameter        SRC_SEL               = 0                 , //0: image pixels, 1: counter
    parameter [1:0]  BAYER_FORMAT          = 2'(`RGGB)         , //0:RGGB, 1:GRBG, 2:BGGR, 3:GBRG
    parameter        FRAME_NUM             = 5                 , //
    parameter        CONT_FRAME            = 1                 , //
    parameter        LINE_GAP              = 16                , //
    parameter        FRAME_GAP             = 64                , //
    parameter string IMG_FILE              = "../pic/scene_640x480_rggb.bmp", //
    parameter string OUT_DIR               = "../pic/out"         //
);
	
    import bmp_pkg::*;

    localparam int IN_CHANNEL_NUM  = 1;                          
    localparam int OUT_CHANNEL_NUM = 3;                          
    localparam int OUT_PIXEL_WIDTH = OUT_CHANNEL_NUM * DMS_PIXEL_WIDTH;

    logic                                             pixel_clk            = 1'b0;
    logic                                             pixel_rst_n          = 1'b0;

    string                                            img_file             = IMG_FILE;
    string                                            out_dir              = OUT_DIR;
    bmp_image                                         img                  = new();
    logic                                             demosaic_en          = 1'b1;
    logic [1:0]                                       bayer_format         = BAYER_FORMAT;
    logic [15:0]                                      img_width            = 16'd0; //unit: pixels
    logic [15:0]                                      img_height           = 16'd0; //unit: lines
    bit                                               test_complete        = 1'b0;

    //axis_img_source -> demosaic_bilinear_interpolation（or matrix_3x3_gen）
    logic                                             src_axis_tvalid;
    logic                                             src_axis_tready;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]        src_axis_tdata;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                 src_axis_tuser;

    //（EN_MATRIX_INPUT != 0 ）
    logic                                             dut_s_axis_tvalid;
    logic                                             dut_s_axis_tready;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]        dut_s_axis_tdata;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                 dut_s_axis_tuser;
    logic                                             ext_matrix_tvalid;
    logic                                             ext_matrix_tready;
    logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]   ext_matrix_3x3;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                 ext_matrix_tuser;

    //demosaic_bilinear_interpolation -> axis_img_save
    logic                                             out_axis_tvalid;
    logic                                             out_axis_tready      = 1'b1;
    logic [PIXEL_TAP_NUM-1:0][OUT_PIXEL_WIDTH-1:0]    out_axis_tdata;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                 out_axis_tuser;
    logic [PIXEL_TAP_NUM-1:0][OUT_PIXEL_WIDTH-1:0]    img_save_tdata;

    bit                                               stall_enable         = 1'b0;
    int                                               ready_cycle          = 0;
    int                                               stalled_valid_cycles = 0;
    int                                               resumed_transfers    = 0;
    int                                               rx_frame_cnt         = 0;
    string                                            current_case         = "RESET";

    bit                                               r_prev_stall         = 1'b0;
    logic                                             r_held_tvalid        = 1'b0;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                 r_held_tuser         = '0;
    logic [PIXEL_TAP_NUM-1:0][OUT_PIXEL_WIDTH-1:0]    r_held_tdata         = '0;

    //100 MHz
    always #5 pixel_clk = ~pixel_clk;

    //--------------------------------------------------------------------------
    // axis_img_source
    //--------------------------------------------------------------------------
    axis_img_source #(
        .PIXEL_WIDTH           (PIXEL_WIDTH          ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
        .CHANNEL_NUM           (IN_CHANNEL_NUM       ),
        .SRC_SEL               (SRC_SEL              ) //0: image pixels, 1: counter
    )
    u_img_source
    (
        .i_pixel_clk           (pixel_clk            ),
        .o_m_axis_tvalid       (src_axis_tvalid      ),
        .i_m_axis_tready       (src_axis_tready      ),
        .o_m_axis_tdata        (src_axis_tdata       ),
        .o_m_axis_tuser        (src_axis_tuser       )
    );

    //--------------------------------------------------------------------------
    // EN_MATRIX_INPUT=0:AXIS，EN_MATRIX_INPUT=1:matrix_3x3_gen
    //--------------------------------------------------------------------------
    generate
        if(EN_MATRIX_INPUT == 0) begin : gen_tb_axis_in
            assign dut_s_axis_tvalid = src_axis_tvalid;
            assign src_axis_tready   = dut_s_axis_tready;
            assign dut_s_axis_tdata  = src_axis_tdata;
            assign dut_s_axis_tuser  = src_axis_tuser;
            assign ext_matrix_tvalid = 1'b0;
            assign ext_matrix_3x3    = '0;
            assign ext_matrix_tuser  = '0;
        end
        else begin : gen_tb_matrix_in
            assign dut_s_axis_tvalid = ext_matrix_tvalid;
            assign ext_matrix_tready = dut_s_axis_tready;
            assign dut_s_axis_tdata  = '0;
            assign dut_s_axis_tuser  = ext_matrix_tuser;

            matrix_3x3_gen #(
                .PIXEL_WIDTH           (PIXEL_WIDTH          ),
                .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
                .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
                .PIXEL_LINE_WIDTH_MAX  (2048                 )
            )
            u_ext_matrix_3x3
            (
                .i_pixel_clk           (pixel_clk            ),
                .i_pixel_rst_n         (pixel_rst_n          ),
                .i_x_width             (img_width            ),
                .i_y_height            (img_height           ),
                .i_s_axis_tvalid       (src_axis_tvalid      ),
                .o_s_axis_tready       (src_axis_tready      ),
                .i_s_axis_tdata        (src_axis_tdata       ),
                .i_s_axis_tuser        (src_axis_tuser       ),
                .o_m_axis_tvalid       (ext_matrix_tvalid    ),
                .i_m_axis_tready       (ext_matrix_tready    ),
                .o_m_axis_tdata        (ext_matrix_3x3       ),
                .o_m_axis_tuser        (ext_matrix_tuser     )
            );
        end
    endgenerate

    //--------------------------------------------------------------------------
    // demosaic_bilinear_interpolation
    //--------------------------------------------------------------------------
    demosaic_bilinear_interpolation #(
        .PIXEL_WIDTH           (PIXEL_WIDTH          ),
        .DMS_PIXEL_WIDTH       (DMS_PIXEL_WIDTH      ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
        .EN_MATRIX_INPUT       (EN_MATRIX_INPUT      )
    )
    u_demosaic_bilinear_interpolation
    (
        .i_pixel_clk           (pixel_clk            ),
        .i_pixel_rst_n         (pixel_rst_n          ),
        .i_demosaic_en         (demosaic_en          ),
        .i_bayer_format        (bayer_format         ),
        .i_x_width             (img_width            ),
        .i_y_height            (img_height           ),
        .i_s_axis_tvalid       (dut_s_axis_tvalid    ),
        .o_s_axis_tready       (dut_s_axis_tready    ),
        .i_s_axis_tdata        (dut_s_axis_tdata     ),
        .i_s_axis_tuser        (dut_s_axis_tuser     ),
        .i_s_axis_3x3_tdata    (ext_matrix_3x3       ),
        .o_m_axis_tvalid       (out_axis_tvalid      ),
        .i_m_axis_tready       (out_axis_tready      ),
        .o_m_axis_tdata        (out_axis_tdata       ),
        .o_m_axis_tuser        (out_axis_tuser       )
    );

    //--------------------------------------------------------------------------
    //--------------------------------------------------------------------------
    generate
        for(genvar t = 0; t < PIXEL_TAP_NUM; t++) begin : gen_save_tap
            assign img_save_tdata[t] = demosaic_en ? out_axis_tdata[t] :
                                       {3{DMS_PIXEL_WIDTH'({out_axis_tdata[t][PIXEL_WIDTH-1:0], {DMS_PIXEL_WIDTH{1'b0}}} >> PIXEL_WIDTH)}};
        end
    endgenerate

    axis_img_save #(
        .PIXEL_WIDTH           (OUT_PIXEL_WIDTH      ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
        .CHANNEL_NUM           (OUT_CHANNEL_NUM      ),
        .R_LOW                 (1                    ),//demosaic output {B,G,R}: R in the low bits
        .FRAME_NUM             (FRAME_NUM            )
    )
    u_img_save
    (
        .i_pixel_clk           (pixel_clk            ),
        .i_pixel_rst_n         (pixel_rst_n          ),
        .i_s_axis_tvalid       (out_axis_tvalid      ),
        .i_s_axis_tready       (out_axis_tready      ),
        .i_s_axis_tdata        (img_save_tdata       ),
        .i_s_axis_tuser        (out_axis_tuser       )
    );

    //--------------------------------------------------------------------------
    //--------------------------------------------------------------------------
    always @ (negedge pixel_clk) begin
        if(!pixel_rst_n) begin
            out_axis_tready <= 1'b1;
            ready_cycle     <= 0;
        end
        else if(stall_enable) begin
            out_axis_tready <= (ready_cycle % 7 >= 3);
            ready_cycle     <= ready_cycle + 1;
        end
        else begin
            out_axis_tready <= 1'b1;
            ready_cycle     <= 0;
        end
    end

    //--------------------------------------------------------------------------
    //--------------------------------------------------------------------------
    always @ (posedge pixel_clk) begin
        if(!pixel_rst_n) begin
            r_prev_stall         <= 1'b0;
            r_held_tvalid        <= 1'b0;
            r_held_tuser         <= '0;
            r_held_tdata         <= '0;
            stalled_valid_cycles <= 0;
            resumed_transfers    <= 0;
        end
        else begin
            if(r_prev_stall) begin
                if(out_axis_tvalid !== r_held_tvalid || out_axis_tuser !== r_held_tuser || out_axis_tdata !== r_held_tdata)
                    $fatal(1, "[%0s] AXIS hold violation while out_axis_tready=0 at %0t", current_case, $time);
                if(out_axis_tvalid && out_axis_tready)
                    resumed_transfers <= resumed_transfers + 1;
            end

            if(out_axis_tvalid && !out_axis_tready) begin
                r_prev_stall         <= 1'b1;
                r_held_tvalid        <= out_axis_tvalid;
                r_held_tuser         <= out_axis_tuser;
                r_held_tdata         <= out_axis_tdata;
                stalled_valid_cycles <= stalled_valid_cycles + 1;
            end
            else begin
                r_prev_stall <= 1'b0;
            end
        end
    end

    //--------------------------------------------------------------------------
    //--------------------------------------------------------------------------
    function automatic string bayer_name(input logic [1:0] fmt);
        case(fmt)
            2'(`RGGB): bayer_name = "RGGB";
            2'(`GRBG): bayer_name = "GRBG";
            2'(`BGGR): bayer_name = "BGGR";
            2'(`GBRG): bayer_name = "GBRG";
            default  : bayer_name = "UNKNOWN";
        endcase
    endfunction

    function automatic logic [PIXEL_WIDTH-1:0] get_src_pixel(input int px, input int py);
        if(SRC_SEL == 1)
            get_src_pixel = PIXEL_WIDTH'(px);
        else
            get_src_pixel = pix_pack#(IN_CHANNEL_NUM, PIXEL_WIDTH)::get(img, px, py);
    endfunction

    function automatic logic [DMS_PIXEL_WIDTH-1:0] get_dms_pixel(input int px, input int py, input int w, input int h);
        int mx;
        int my;
        logic [PIXEL_WIDTH-1:0] raw;
        mx  = (px < 0) ? 1 : ((px >= w) ? (w - 2) : px);
        my  = (py < 0) ? 1 : ((py >= h) ? (h - 2) : py);
        raw = get_src_pixel(mx, my);
        get_dms_pixel = DMS_PIXEL_WIDTH'({raw, {DMS_PIXEL_WIDTH{1'b0}}} >> PIXEL_WIDTH);
    endfunction

    function automatic logic [OUT_PIXEL_WIDTH-1:0] calc_expected_pixel(
        input int         px,
        input int         py,
        input int         w,
        input int         h,
        input logic       en_demosaic,
        input logic [1:0] fmt
    );
        logic [PIXEL_WIDTH-1:0]     raw_c;
        logic [DMS_PIXEL_WIDTH-1:0] tl, tc, tr, ml, mc, mr, bl, bc, br;
        logic [DMS_PIXEL_WIDTH:0]   sh, sv, sdt, sdb;
        logic [DMS_PIXEL_WIDTH-1:0] r_v, g_v, b_v;
        logic [1:0]                 pos;

        if(!en_demosaic) begin
            raw_c = get_src_pixel(px, py);
            return OUT_PIXEL_WIDTH'(raw_c);
        end

        tl = get_dms_pixel(px - 1, py - 1, w, h);
        tc = get_dms_pixel(px    , py - 1, w, h);
        tr = get_dms_pixel(px + 1, py - 1, w, h);
        ml = get_dms_pixel(px - 1, py    , w, h);
        mc = get_dms_pixel(px    , py    , w, h);
        mr = get_dms_pixel(px + 1, py    , w, h);
        bl = get_dms_pixel(px - 1, py + 1, w, h);
        bc = get_dms_pixel(px    , py + 1, w, h);
        br = get_dms_pixel(px + 1, py + 1, w, h);

        sh  = {1'b0, ml} + {1'b0, mr};
        sv  = {1'b0, tc} + {1'b0, bc};
        sdt = {1'b0, tl} + {1'b0, tr};
        sdb = {1'b0, bl} + {1'b0, br};

        case({fmt, py[0], px[0]})
            {2'(`RGGB), 2'b00}: pos = 2'd0; //R
            {2'(`RGGB), 2'b01}: pos = 2'd1; //GR
            {2'(`RGGB), 2'b10}: pos = 2'd2; //GB
            {2'(`RGGB), 2'b11}: pos = 2'd3; //B
            {2'(`GRBG), 2'b00}: pos = 2'd1;
            {2'(`GRBG), 2'b01}: pos = 2'd0;
            {2'(`GRBG), 2'b10}: pos = 2'd3;
            {2'(`GRBG), 2'b11}: pos = 2'd2;
            {2'(`BGGR), 2'b00}: pos = 2'd3;
            {2'(`BGGR), 2'b01}: pos = 2'd2;
            {2'(`BGGR), 2'b10}: pos = 2'd1;
            {2'(`BGGR), 2'b11}: pos = 2'd0;
            {2'(`GBRG), 2'b00}: pos = 2'd2;
            {2'(`GBRG), 2'b01}: pos = 2'd3;
            {2'(`GBRG), 2'b10}: pos = 2'd0;
            {2'(`GBRG), 2'b11}: pos = 2'd1;
            default           : pos = 2'd0;
        endcase

        case(pos)
            2'd0: begin //R
                r_v = mc;
                g_v = DMS_PIXEL_WIDTH'(({1'b0, sh}  + {1'b0, sv})  >> 2);
                b_v = DMS_PIXEL_WIDTH'(({1'b0, sdt} + {1'b0, sdb}) >> 2);
            end
            2'd1: begin //GR
                r_v = sh[DMS_PIXEL_WIDTH:1];
                g_v = mc;
                b_v = sv[DMS_PIXEL_WIDTH:1];
            end
            2'd2: begin //GB
                r_v = sv[DMS_PIXEL_WIDTH:1];
                g_v = mc;
                b_v = sh[DMS_PIXEL_WIDTH:1];
            end
            default: begin //B
                r_v = DMS_PIXEL_WIDTH'(({1'b0, sdt} + {1'b0, sdb}) >> 2);
                g_v = DMS_PIXEL_WIDTH'(({1'b0, sh}  + {1'b0, sv})  >> 2);
                b_v = mc;
            end
        endcase

        return {b_v, g_v, r_v};
    endfunction

    //check SOF/SOL/EOL/EOF and bit-accurate pixel values
    task automatic check_output_frame(input int frame_idx, input logic en_demosaic, input logic [1:0] fmt_bayer);
        logic [PIXEL_AXIS_USER_WIDTH-1:0] expected_tuser;
        logic [OUT_PIXEL_WIDTH-1:0]       tap_data;
        logic [OUT_PIXEL_WIDTH-1:0]       exp_data;
        int w;
        int h;

        w = int'($unsigned(img_width));
        h = int'($unsigned(img_height));

        for(int y = 0; y < h; y++) begin
            for(int x = 0; x < w; x += PIXEL_TAP_NUM) begin
                do begin
                    @ (posedge pixel_clk);
                end while(!(out_axis_tvalid && out_axis_tready));

                expected_tuser       = '0;
                expected_tuser[`SOF] = (x == 0 && y == 0);
                expected_tuser[`SOL] = (x == 0);
                expected_tuser[`EOL] = (x + PIXEL_TAP_NUM == w);
                expected_tuser[`EOF] = (expected_tuser[`EOL] && (y + 1 == h));

                if(out_axis_tuser[3:0] !== expected_tuser[3:0])
                    $fatal(1, "[%0s] frame=%0d TUSER mismatch at (x=%0d,y=%0d): expected=4'b%04b got=4'b%04b", current_case, frame_idx, x, y, expected_tuser[3:0], out_axis_tuser[3:0]);

                if(^out_axis_tdata === 1'bx)
                    $fatal(1, "[%0s] frame=%0d TDATA contains X/Z at (x=%0d,y=%0d): tdata=%h", current_case, frame_idx, x, y, out_axis_tdata);

                for(int tap = 0; tap < PIXEL_TAP_NUM; tap++) begin
                    tap_data = out_axis_tdata[tap];
                    exp_data = calc_expected_pixel(x + tap, y, w, h, en_demosaic, fmt_bayer);
                    if(tap_data !== exp_data)
                        $fatal(1, "[%0s] frame=%0d TDATA mismatch at (x=%0d,y=%0d) en=%0b: expected=%h got=%h", current_case, frame_idx, x + tap, y, en_demosaic, exp_data, tap_data);
                end
            end
        end

        rx_frame_cnt = rx_frame_cnt + 1;
        $display("PASS [%0s] frame=%0d size=%0dx%0d beats=%0d", current_case, frame_idx, w, h, (w * h) / PIXEL_TAP_NUM);
    endtask

 
    task automatic run_frame_case(
        input int         frame_idx,
        input string      case_name,
        input logic       en_demosaic,
        input logic [1:0] fmt_bayer,
        input bit         en_cont,
        input bit         en_stall
    );
        int stalls_before;
        int resumes_before;

        current_case   = case_name;
        stalls_before  = stalled_valid_cycles;
        resumes_before = resumed_transfers;

        @ (negedge pixel_clk);
        demosaic_en  = en_demosaic;
        bayer_format = fmt_bayer;
        stall_enable = en_stall;

        $display("START [%0s] frame=%0d en=%0b fmt=%0s(%0d) cont=%0b stall=%0b", case_name, frame_idx, en_demosaic, bayer_name(fmt_bayer), fmt_bayer, en_cont, en_stall);

        fork
            u_img_source.send_frame(img, en_cont, LINE_GAP, FRAME_GAP);
            check_output_frame(frame_idx, en_demosaic, fmt_bayer);
        join

        @ (negedge pixel_clk);
        stall_enable = 1'b0;

        if(en_stall) begin
            if(stalled_valid_cycles <= stalls_before)
                $fatal(1, "[%0s] frame=%0d backpressure did not stall any valid beat", case_name, frame_idx);
            if(resumed_transfers <= resumes_before)
                $fatal(1, "[%0s] frame=%0d backpressure did not resume any stalled beat", case_name, frame_idx);
            $display("INFO [%0s] frame=%0d backpressure verified: stalled_cycles=%0d resumed_transfers=%0d", case_name, frame_idx, stalled_valid_cycles - stalls_before, resumed_transfers - resumes_before);
        end
    endtask

    //--------------------------------------------------------------------------
    //--------------------------------------------------------------------------
    initial begin
        int user_bayer_fmt;
        int user_demosaic_en;

        if($test$plusargs("DUMP_WAVE")) begin
            $dumpfile("tb_demosaic_bilinear_interpolation.vcd");
            $dumpvars(0, tb_demosaic_bilinear_interpolation);
        end

        if($value$plusargs("IMG=%s", img_file))
            $display("CONFIG: IMG=%0s", img_file);
        if($value$plusargs("OUT_DIR=%s", out_dir))
            $display("CONFIG: OUT_DIR=%0s", out_dir);
        if($value$plusargs("BAYER_FMT=%d", user_bayer_fmt))
            bayer_format = user_bayer_fmt[1:0];
        if($value$plusargs("DEMOSAIC_EN=%d", user_demosaic_en))
            demosaic_en = user_demosaic_en[0];

        if(img.read(img_file) != 0)
            $fatal(1, "cannot read %s", img_file);
        if(img.width % PIXEL_TAP_NUM != 0)
            $fatal(1, "image width %0d is not a multiple of PIXEL_TAP_NUM %0d", img.width, PIXEL_TAP_NUM);

        u_img_save.save_prefix = {out_dir, "/demosaic_out"};

        current_case = "RESET";
        repeat(10) @ (posedge pixel_clk);
        if(out_axis_tvalid !== 1'b0)
            $fatal(1, "[RESET] out_axis_tvalid must be 0 during reset, got %b", out_axis_tvalid);

        img_width   <= img.width;
        img_height  <= img.height;
        pixel_rst_n <= 1'b1;
        repeat(10) @ (posedge pixel_clk);
        if(out_axis_tvalid !== 1'b0)
            $fatal(1, "[RESET] out_axis_tvalid must stay 0 in idle after reset, got %b", out_axis_tvalid);
        $display("PASS [RESET] img=%0s size=%0dx%0d fmt=%0s(%0d)", img_file, img.width, img.height, bayer_name(bayer_format), bayer_format);

        //check case 
        for(int f = 0; f < FRAME_NUM; f++) begin
            if(f == 0)
                run_frame_case(f, "CASE_NORMAL"      , 1'b1, bayer_format, (f >= CONT_FRAME), 1'b0);
            else if(f == 1)
                run_frame_case(f, "CASE_CONTINUOUS"  , 1'b1, bayer_format, (f >= CONT_FRAME), 1'b0);
            else if(f == 2)
                run_frame_case(f, "CASE_BACKPRESSURE", 1'b1, bayer_format, (f >= CONT_FRAME), 1'b1);
            else if(f == 3)
                run_frame_case(f, "CASE_BYPASS"      , 1'b0, bayer_format, (f >= CONT_FRAME), 1'b1);
            else if(f == 4)
                run_frame_case(f, "CASE_REENABLE"    , 1'b1, bayer_format, (f >= CONT_FRAME), 1'b1);
            else
                run_frame_case(f, "CASE_EXTRA"       , 1'b1, bayer_format, (f >= CONT_FRAME), 1'b0);
        end

        wait(save_done == save_num);                             //every axis_img_save has saved its frames
        repeat(100) @ (posedge pixel_clk);
        if(rx_frame_cnt != FRAME_NUM)
            $fatal(1, "Received frame count mismatch: expected=%0d got=%0d", FRAME_NUM, rx_frame_cnt);

        $display("> Simulate Done: %0d frames, %0d saved streams, output in %s", FRAME_NUM, save_num, out_dir);
        test_complete = 1'b1;
        if($test$plusargs("GUI_STOP"))
            $stop;
        else
            $finish;
    end
 
    initial begin
        #500_000_000;
        $fatal(1, "[%0s] Simulation timed out at %0t (out_axis_tvalid=%b out_axis_tready=%b src_axis_tready=%b)", current_case, $time, out_axis_tvalid, out_axis_tready, src_axis_tready);
    end
endmodule
