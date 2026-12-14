`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Module Name           :       tb_bayer_ccm
// Description           :       bayer_ccm testbench: a reference model gives every output pixel and, with EN_MATRIX_OUTPUT = 1,
//                               every in-image cell of the 3x3 window. Images: the four Bayer files <IMG_PREFIX>_<fmt>.bmp
//                               (IMG_PREFIX = "none": random IMG_W x IMG_H images). Cases run in order, everything on the rising edge.
//                               Run from the scripts folder: TB_TOP tb_bayer_ccm in local_paths.do, tb_run.do
//-------------------- Modification History -----------------------------------
//2026/12/15            v1.0     :     File Created
module tb_bayer_ccm #(
    parameter        PIXEL_WIDTH      = 10                    ,
    parameter        PIXEL_TAP_NUM    = 2                     ,
    parameter        EN_MATRIX_OUTPUT = 1                     ,
    parameter string IMG_PREFIX       = "../pic/scene_640x480",//"" or "none": random images of IMG_W x IMG_H
    parameter string OUT_PREFIX       = "../pic/out/ccm"      ,//case 0 output images <OUT_PREFIX>_<fmt>.bmp, "" or "none": not saved
    parameter        IMG_W            = 16                    ,//random images, multiple of PIXEL_TAP_NUM
    parameter        IMG_H            = 6                     ,
    parameter        LINE_GAP         = 16                    ,//unit: clocks
    parameter        SEED             = 1
);
    import bmp_pkg::*;
    `include "define_isp.sv"

    localparam DECIMAIL_WIDTH        = 12;
    localparam INTEGER_WIDTH         = 4 ;
    localparam PIXEL_AXIS_USER_WIDTH = 7 ;
    localparam PIX_MAX               = 2**PIXEL_WIDTH - 1;
    localparam COEF_MAX              = 2**(DECIMAIL_WIDTH+INTEGER_WIDTH) - 1;//magnitude
    localparam CASE_NUM              = 5 ;
    localparam bit USE_IMG           = (IMG_PREFIX != "") && (IMG_PREFIX != "none");
    localparam ERR_MAX               = 50;
    localparam string FMT_NAME [4]   = '{"rggb", "grbg", "bggr", "gbrg"};
    localparam string CASE_NAME[CASE_NUM] = '{"CONTINUOUS", "SATURATE", "BYPASS", "TOGGLE", "STRESS"};

    typedef logic [8:0][DECIMAIL_WIDTH+INTEGER_WIDTH:0] ratio_t;

    class frame_t;
        int w, h, fmt;
        bit en;
        int coef[9];//fixed point, DECIMAIL_WIDTH fraction bits, signed
        int pix[];
    endclass

    //--------------------------------------------------------------------------
    // DUT
    //--------------------------------------------------------------------------
    logic                                            clk        = 0;
    logic                                            rst_n      = 0;
    logic                                            ccm_en     = 0;
    ratio_t                                          ccm_ratio  = '0;
    logic [1:0]                                      bayer_fmt  = 0;
    logic [15:0]                                     x_width    = 16;
    logic [15:0]                                     y_height   = 6;
    logic                                            s_tvalid   = 0;
    logic                                            s_tready      ;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       s_tdata    = '0;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                s_tuser    = '0;
    logic                                            m_tready   = 1;
    logic                                            m_tvalid      ;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       m_tdata       ;
    logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  m_3x3_tdata   ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                m_tuser       ;

    //running case, for the waveform (show tb_case_name as ASCII)
    int                                              tb_case_id   = -1;
    logic [8*24-1:0]                                 tb_case_name = '0;

    bit                                              rnd_valid    = 0;
    bit                                              rnd_ready    = 0;
    frame_t                                          exp_q[$];          //frames sent, not yet out
    frame_t                                          cur          ;     //frame coming out
    int                                              ox, oy;            //output position of the beat
    int                                              err_cnt      = 0;
    int                                              case_err [CASE_NUM];
    int                                              case_frm [CASE_NUM];
    int                                              case_pix [CASE_NUM];
    int                                              case_cell[CASE_NUM];
    bmp_image                                        src_img [4];       //file images, one per format
    bmp_image                                        out_img      ;     //output of the frame, saved in case 0
    bit                                              save_out     = 0;

    always #5 clk = ~clk;

    bayer_ccm #(
        .DEVICE_VENDOR          ("Xilinx"              ),
        .DEVICE_SERIES          ("UltraScale"          ),
        .PIXEL_WIDTH            (PIXEL_WIDTH           ),
        .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
        .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
        .PIXEL_LINE_WIDTH_MAX   (1024                  ),
        .DECIMAIL_WIDTH         (DECIMAIL_WIDTH        ),
        .INTEGER_WIDTH          (INTEGER_WIDTH         ),
        .EN_MATRIX_OUTPUT       (EN_MATRIX_OUTPUT      )
    ) u_bayer_ccm (
        .i_pixel_clk            (clk                   ),
        .i_pixel_rst_n          (rst_n                 ),
        .i_ccm_en               (ccm_en                ),
        .i_ccm_ratio            (ccm_ratio             ),
        .i_bayer_format         (bayer_fmt             ),
        .i_x_width              (x_width               ),
        .i_y_height             (y_height              ),
        .i_s_axis_tvalid        (s_tvalid              ),
        .o_s_axis_tready        (s_tready              ),
        .i_s_axis_tdata         (s_tdata               ),
        .i_s_axis_tuser         (s_tuser               ),
        .i_m_axis_tready        (m_tready              ),
        .o_m_axis_tuser         (m_tuser               ),
        .o_m_axis_tvalid        (m_tvalid              ),
        .o_m_axis_tdata         (m_tdata               ),
        .o_m_axis_3x3_tdata     (m_3x3_tdata           )
    );

    //--------------------------------------------------------------------------
    // reference model
    //--------------------------------------------------------------------------
    function automatic int px(frame_t f, int y, int x);
        return f.pix[y*f.w + x];
    endfunction

    //0 R, 1 G on the R line, 2 G on the B line, 3 B
    function automatic int bayer_pos(int fmt, int y, int x);
        int ro = y % 2, co = x % 2;
        case(fmt)
            0: return ro*2 + co;
            1: return ro*2 + (1-co);
            2: return (1-ro)*2 + (1-co);
            default: return (1-ro)*2 + co;
        endcase
    endfunction

    //line: 0 the line above the window center (pairs with the next line), 1 the center line (next line, the last
    //line pairs with the one before), 2 the line below the center (pairs with the line before)
    function automatic int ccm_px(frame_t f, int y, int x, int line);
        int hx, vy, c, h, v, d, pos, l, sp, sn, p;
        int rgb[3];
        hx = (x == f.w-1) ? x-1 : x+1;
        vy = (line == 0) ? y+1 : (line == 2) ? y-1 : (y == f.h-1) ? y-1 : y+1;
        c  = px(f, y, x);
        h  = px(f, y, hx);
        v  = px(f, vy, x);
        d  = px(f, vy, hx);
        pos = bayer_pos(f.fmt, y, x);
        case(pos)
            0:       begin rgb = '{c, (h+v)/2, d}; l = 0; end
            1:       begin rgb = '{h, c, v};       l = 1; end
            2:       begin rgb = '{v, c, h};       l = 1; end
            default: begin rgb = '{d, (h+v)/2, c}; l = 2; end
        endcase
        sp = 0;
        sn = 0;
        for(int j=0;j<3;j++) begin
            p = (((f.coef[3*l+j] < 0) ? -f.coef[3*l+j] : f.coef[3*l+j]) * rgb[j]) >>> DECIMAIL_WIDTH;
            if(f.coef[3*l+j] < 0) sn += p;
            else                  sp += p;
        end
        p = (sp >= sn) ? sp - sn : 0;
        return (p > PIX_MAX) ? PIX_MAX : p;
    endfunction

    function automatic int exp_px(frame_t f, int y, int x, int line);
        return f.en ? ccm_px(f, y, x, line) : px(f, y, x);
    endfunction

    //--------------------------------------------------------------------------
    // helpers, all on the rising edge
    //--------------------------------------------------------------------------
    task automatic set_tb_case(input int id, input string s);
        int n;
        n = (s.len() < 24) ? s.len() : 24;
        tb_case_id   = id;
        tb_case_name = '0;
        for(int i=0; i<n; i++)
            tb_case_name[8*(n-1-i) +: 8] = s[i];
    endtask

    function automatic ratio_t to_ratio(int coef[9]);
        ratio_t r;
        for(int k=0;k<9;k++)
            r[k] = {1'(coef[k] < 0), (DECIMAIL_WIDTH+INTEGER_WIDTH)'((coef[k] < 0) ? -coef[k] : coef[k])};
        return r;
    endfunction

    function automatic frame_t new_frame(int fmt, bit en, int coef[9]);
        frame_t f = new();
        f.fmt  = fmt;
        f.en   = en;
        f.coef = coef;
        if(USE_IMG) begin
            f.w   = src_img[fmt].width;
            f.h   = src_img[fmt].height;
            f.pix = new[f.w*f.h];
            for(int y=0;y<f.h;y++)
                for(int x=0;x<f.w;x++)
                    f.pix[y*f.w+x] = pix_pack#(1, PIXEL_WIDTH)::from8(src_img[fmt].gray(x, y));
        end
        else begin
            f.w   = IMG_W;
            f.h   = IMG_H;
            f.pix = new[f.w*f.h];
            foreach(f.pix[k])
                case($urandom_range(3))
                    0:       f.pix[k] = 0;
                    1:       f.pix[k] = PIX_MAX;
                    default: f.pix[k] = $urandom_range(PIX_MAX);
                endcase
        end
        return f;
    endfunction

    function automatic void rnd_coef(output int coef[9], input int mag_max);
        for(int k=0;k<9;k++)
            coef[k] = ($urandom_range(1) ? 1 : -1) * $urandom_range(mag_max);
    endfunction

    //format and coefficients go to the ports while the module is empty (they take effect at once)
    task automatic set_cfg(frame_t f);
        bayer_fmt <= f.fmt;
        ccm_ratio <= to_ratio(f.coef);
        x_width   <= f.w;
        y_height  <= f.h;
        @(posedge clk);
    endtask

    //one frame; the enable is set first, in the frame gap
    task automatic send_frame(frame_t f, int frame_gap);
        ccm_en <= f.en;
        exp_q.push_back(f);
        for(int y=0;y<f.h;y++) begin
            for(int x=0;x<f.w;x+=PIXEL_TAP_NUM) begin
                if(rnd_valid && $urandom_range(1)) begin
                    s_tvalid <= 1'b0;
                    repeat($urandom_range(3, 1)) @(posedge clk);
                end
                s_tvalid <= 1'b1;
                for(int i=0;i<PIXEL_TAP_NUM;i++)
                    s_tdata[i] <= px(f, y, x+i);
                s_tuser       <= '0;
                s_tuser[`SOF] <= (y == 0) && (x == 0);
                s_tuser[`SOL] <= (x == 0);
                s_tuser[`EOL] <= (x + PIXEL_TAP_NUM == f.w);
                s_tuser[`EOF] <= (x + PIXEL_TAP_NUM == f.w) && (y == f.h-1);
                @(posedge clk);
                while(!s_tready) @(posedge clk);
            end
            s_tvalid <= 1'b0;
            repeat(LINE_GAP) @(posedge clk);
        end
        repeat(frame_gap) @(posedge clk);
    endtask

    //frame gap: longer than flushing the last line and the pipeline, also with random tready
    function automatic int gap_of(frame_t f);
        return 4*(f.w/PIXEL_TAP_NUM + LINE_GAP) + 200;
    endfunction

    task automatic wait_drain(int timeout);
        int n = 0;
        while((exp_q.size() != 0 || cur != null) && n < timeout) begin
            @(posedge clk);
            n++;
        end
        if(n >= timeout) begin
            err_cnt++;
            $display("  ERROR: timeout, %0d frames not out", exp_q.size() + (cur != null));
        end
        repeat(20) @(posedge clk);
    endtask

    function automatic int timeout_of(frame_t f, int frames);
        return frames * (f.h * (f.w/PIXEL_TAP_NUM + LINE_GAP) * 8 + gap_of(f)) + 10000;
    endfunction

    //--------------------------------------------------------------------------
    // tready and the output check
    //--------------------------------------------------------------------------
    always @ (posedge clk) begin
        m_tready <= rnd_ready ? 1'($urandom_range(1)) : 1'b1;
    end

    task automatic chk(string what, int y, int x, int got, int exp);
        if(got !== exp) begin
            err_cnt++;
            if(err_cnt <= 20)
                $display("  ERROR %s: frame %0d line %0d pixel %0d: got %0d, expected %0d (%s, en %0d)",
                         what, case_frm[tb_case_id], y, x, got, exp, FMT_NAME[cur.fmt], cur.en);
        end
    endtask

    always @ (posedge clk) begin
        if(m_tvalid & m_tready) begin
            if(m_tuser[`SOF]) begin
                if(cur != null) begin
                    err_cnt++;
                    $display("  ERROR: SOF before the end of the frame");
                end
                if(exp_q.size() == 0) begin
                    err_cnt++;
                    $display("  ERROR: SOF of a frame that was not sent");
                end
                else
                    cur = exp_q.pop_front();
                ox = 0;
                oy = 0;
                if(save_out && cur != null)
                    out_img = new(cur.w, cur.h, 8);
            end
            if(cur == null) begin
                err_cnt++;
                $display("  ERROR: output beat outside a frame");
            end
            else begin
                chk("SOL", oy, ox, m_tuser[`SOL], ox == 0);
                chk("EOL", oy, ox, m_tuser[`EOL], ox + PIXEL_TAP_NUM == cur.w);
                chk("EOF", oy, ox, m_tuser[`EOF], (ox + PIXEL_TAP_NUM == cur.w) && (oy == cur.h-1));
                chk("CCM_FLAG", oy, ox, m_tuser[`CCM_FLAG], cur.en);
                for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                    chk("center", oy, ox+i, m_tdata[i], exp_px(cur, oy, ox+i, 1));
                    case_pix[tb_case_id]++;
                    if(save_out)
                        out_img.set(ox+i, oy, pix_pack#(1, PIXEL_WIDTH)::to8(m_tdata[i]), pix_pack#(1, PIXEL_WIDTH)::to8(m_tdata[i]),
                                    pix_pack#(1, PIXEL_WIDTH)::to8(m_tdata[i]));
                    if(EN_MATRIX_OUTPUT) begin
                        for(int dy=-1;dy<=1;dy++)
                            for(int dx=-1;dx<=1;dx++)
                                if(oy+dy >= 0 && oy+dy < cur.h && ox+i+dx >= 0 && ox+i+dx < cur.w) begin
                                    chk($sformatf("3x3[%0d]", (dy+1)*3 + dx+1), oy+dy, ox+i+dx, m_3x3_tdata[i][(dy+1)*3 + dx+1],
                                        exp_px(cur, oy+dy, ox+i+dx, dy+1));
                                    case_cell[tb_case_id]++;
                                end
                    end
                end
                if(m_tuser[`EOL]) begin
                    ox = 0;
                    oy++;
                end
                else
                    ox += PIXEL_TAP_NUM;
                if(m_tuser[`EOF]) begin
                    if(save_out && OUT_PREFIX != "" && OUT_PREFIX != "none")
                        void'(out_img.write($sformatf("%s_%s.bmp", OUT_PREFIX, FMT_NAME[cur.fmt]), 8));
                    case_frm[tb_case_id]++;
                    cur = null;
                end
            end
        end
    end

    //--------------------------------------------------------------------------
    // cases
    //--------------------------------------------------------------------------
    //coefficients, 4096 = 1.0
    localparam int COEF_NORMAL[9] = '{6554, -1638, -819, -1024, 6144, -1024, -410, -2048, 6554};
    localparam int COEF_SAT   [9] = '{COEF_MAX, -8192, 2048, -COEF_MAX, 16384, -4096, 12288, -COEF_MAX, COEF_MAX};

    //one frame per format, tvalid / tready high
    task automatic case_continuous();
        save_out = USE_IMG;
        for(int fmt=0;fmt<4;fmt++) begin
            frame_t f = new_frame(fmt, 1, COEF_NORMAL);
            set_cfg(f);
            send_frame(f, gap_of(f));
            wait_drain(timeout_of(f, 1));
        end
        save_out = 0;
    endtask

    //largest coefficients of both signs: results clip at the maximum and at 0
    task automatic case_saturate();
        for(int fmt=0;fmt<4;fmt++) begin
            frame_t f = new_frame(fmt, 1, COEF_SAT);
            set_cfg(f);
            send_frame(f, gap_of(f));
            wait_drain(timeout_of(f, 1));
        end
    endtask

    //i_ccm_en = 0: raw pixels and raw window
    task automatic case_bypass();
        for(int fmt=0;fmt<4;fmt++) begin
            frame_t f = new_frame(fmt, 0, COEF_NORMAL);
            set_cfg(f);
            send_frame(f, gap_of(f));
            wait_drain(timeout_of(f, 1));
        end
    endtask

    //i_ccm_en changes between frames sent one after the other
    task automatic case_toggle();
        bit     en_seq[];
        frame_t f;
        if(USE_IMG)
            en_seq = '{1, 0, 1, 1};
        else
            en_seq = '{1, 0, 0, 1, 0, 1};
        f = new_frame(0, 1, COEF_NORMAL);
        set_cfg(f);
        foreach(en_seq[k]) begin
            f = new_frame(0, en_seq[k], COEF_NORMAL);
            send_frame(f, gap_of(f));
        end
        wait_drain(timeout_of(f, en_seq.size()));
    endtask

    //random tvalid / tready, random coefficients, random enable per frame
    task automatic case_stress();
        int     coef[9];
        int     frames = USE_IMG ? 1 : 3;
        frame_t f;
        rnd_valid = 1;
        rnd_ready = 1;
        for(int fmt=0;fmt<4;fmt++) begin
            rnd_coef(coef, 3*4096);
            f = new_frame(fmt, 1, coef);
            set_cfg(f);
            for(int k=0;k<frames;k++) begin
                f = new_frame(fmt, $urandom_range(1), coef);
                send_frame(f, gap_of(f));
            end
            wait_drain(timeout_of(f, frames));
        end
        rnd_valid = 0;
        rnd_ready = 0;
    endtask

    task automatic run_case(int id);
        int err0 = err_cnt;
        set_tb_case(id, CASE_NAME[id]);
        $display("==== case %0d %s ====", id, CASE_NAME[id]);
        case(id)
            0: case_continuous();
            1: case_saturate();
            2: case_bypass();
            3: case_toggle();
            4: case_stress();
            default: ;
        endcase
        case_err[id] = err_cnt - err0;
        $display("==== case %0d %s: %s ====", id, CASE_NAME[id], (case_err[id] == 0) ? "PASS" : $sformatf("FAIL (%0d errors)", case_err[id]));
    endtask

    task automatic report_and_finish();
        $display("");
        $display("tb_bayer_ccm: PIXEL_TAP_NUM %0d, EN_MATRIX_OUTPUT %0d, images %s", PIXEL_TAP_NUM, EN_MATRIX_OUTPUT,
                 USE_IMG ? IMG_PREFIX : $sformatf("random %0dx%0d", IMG_W, IMG_H));
        $display("  id  case          frames     pixels  3x3 cells  errors  result");
        for(int i=0;i<CASE_NUM;i++)
            $display("  %2d  %-12s  %6d  %9d  %9d  %6d  %s", i, CASE_NAME[i], case_frm[i], case_pix[i], case_cell[i], case_err[i],
                     (case_err[i] == 0 && case_frm[i] > 0) ? "PASS" : "FAIL");
        $display("%s", (err_cnt == 0) ? "TEST PASSED" : "TEST FAILED");
        $finish;
    endtask

    initial begin
        void'($urandom(SEED));
        foreach(case_err[i]) begin
            case_err[i]  = 0;
            case_frm[i]  = 0;
            case_pix[i]  = 0;
            case_cell[i] = 0;
        end
        if(USE_IMG)
            for(int fmt=0;fmt<4;fmt++) begin
                src_img[fmt] = new();
                if(src_img[fmt].read($sformatf("%s_%s.bmp", IMG_PREFIX, FMT_NAME[fmt])) != 0)
                    $fatal(1, "cannot read %s_%s.bmp", IMG_PREFIX, FMT_NAME[fmt]);
                if(src_img[fmt].width % PIXEL_TAP_NUM != 0 || src_img[fmt].width > 1024)
                    $fatal(1, "image width %0d: multiple of PIXEL_TAP_NUM and <= 1024", src_img[fmt].width);
            end
        repeat(10) @(posedge clk);
        rst_n <= 1'b1;                                          //main reset only once
        repeat(10) @(posedge clk);
        for(int i=0;i<CASE_NUM;i++) begin
            run_case(i);
            if(err_cnt > ERR_MAX) begin
                $display("too many errors, stop");
                break;
            end
        end
        report_and_finish();
    end

endmodule
