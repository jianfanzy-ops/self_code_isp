`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Function              :       case CCM_DMS of tb_isp_color_top: bayer_ccm + demosaic_bilinear_interpolation inside the ISP.
//                               The Bayer frames entering the CCM are kept; at every demosaic output EOF the whole frame is
//                               compared with a model (CCM, then bilinear demosaic with the mirrored borders of the RTL).
//                               EN_BAYER_CCM_3X3 = 1: the window lines above / below are corrected as in bayer_ccm.
//                               Needs -GEN_BAYER_CCM=1 -GEN_RGB_DMS=1 -GTSP_FMT=1, BAYER_FMT = format of IMG_FILE.
// Module Name           :       tb_case_ccm_dms
// Tool Versions         :       questa 2024.1
//-------------------- Modification History -----------------------------------
//2026/12/15           v1.0     :     File Created

module tb_case_ccm_dms #(
    parameter PIXEL_WIDTH      = 10,
    parameter PIXEL_TAP_NUM    = 2 ,
    parameter DMS_PIXEL_WIDTH  = 8 ,
    parameter BAYER_FMT        = 0 ,//0: RGGB 1: GRBG 2: BGGR 3: GBRG
    parameter EN_BAYER_CCM     = 0 ,
    parameter EN_RGB_DMS       = 0 ,
    parameter EN_BAYER_CCM_3X3 = 0
)();

    `include "isp_color_register.sv"
    `include "define_isp.sv"

    localparam int DECIMAL_WIDTH = 12;                                  //BAYER_CCM_DECIMAIL_WIDTH of isp_color_top
    localparam int SIGN_BIT      = 16;                                  //BAYER_CCM_DECIMAIL_WIDTH + BAYER_CCM_INTEGER_WIDTH
    localparam int PIX_MAX       = 2**PIXEL_WIDTH - 1;
    localparam int DW            = DMS_PIXEL_WIDTH;
    localparam int COEF[9]       = '{6554, -1638, -819, -1024, 6144, -1024, -410, -2048, 6554};//4096 = 1.0
    localparam int ERR_PRINT     = 10;

    class frame_t;
        int w, h;
        int pix[$];
    endclass

    //--------------------------------------------------------------------------
    // reference model
    //--------------------------------------------------------------------------
    //0 R, 1 G on the R line, 2 G on the B line, 3 B
    function automatic int bayer_pos(int y, int x);
        int ro = y % 2, co = x % 2;
        case(BAYER_FMT)
            0:       return ro*2 + co;
            1:       return ro*2 + (1-co);
            2:       return (1-ro)*2 + (1-co);
            default: return (1-ro)*2 + co;
        endcase
    endfunction

    //bayer_ccm; line 0: line above the window center (pairs with the next line), 1: center line (next line,
    //the last line pairs with the one before), 2: line below the center (pairs with the line before)
    function automatic int ccm_px(frame_t f, int y, int x, int line);
        int hx, vy, c, h, v, d, l, sp, sn, p;
        int rgb[3];
        hx = (x == f.w-1) ? x-1 : x+1;
        vy = (line == 0) ? y+1 : (line == 2) ? y-1 : (y == f.h-1) ? y-1 : y+1;
        c  = f.pix[y*f.w + x];
        h  = f.pix[y*f.w + hx];
        v  = f.pix[vy*f.w + x];
        d  = f.pix[vy*f.w + hx];
        case(bayer_pos(y, x))
            0:       begin rgb = '{c, (h+v)/2, d}; l = 0; end
            1:       begin rgb = '{h, c, v};       l = 1; end
            2:       begin rgb = '{v, c, h};       l = 1; end
            default: begin rgb = '{d, (h+v)/2, c}; l = 2; end
        endcase
        sp = 0;
        sn = 0;
        for(int j=0;j<3;j++) begin
            p = (((COEF[3*l+j] < 0) ? -COEF[3*l+j] : COEF[3*l+j]) * rgb[j]) >>> DECIMAL_WIDTH;
            if(COEF[3*l+j] < 0) sn += p;
            else                sp += p;
        end
        p = (sp >= sn) ? sp - sn : 0;
        return (p > PIX_MAX) ? PIX_MAX : p;
    endfunction

    function automatic int to_dms(int v);
        return (PIXEL_WIDTH >= DW) ? (v >> (PIXEL_WIDTH - DW)) : (v << (DW - PIXEL_WIDTH));
    endfunction

    //registers
    task automatic cfg();
        for(int k=0;k<9;k++)
            tb_isp_color_top.REGISTER_WR(ISP_REGA_by_ccm_ratio_cc1 + 4*k, (COEF[k] < 0) ? ((1 << SIGN_BIT) | -COEF[k]) : COEF[k]);
        tb_isp_color_top.REGISTER_WR(ISP_REGA_by_ccm_en      , 1        );
        tb_isp_color_top.REGISTER_WR(ISP_REGA_by_wb_bayer_mode, BAYER_FMT);
        tb_isp_color_top.REGISTER_WR(ISP_REGA_by_dms_en      , 1        );
    endtask

    initial begin
        @ (tb_isp_color_top.case_cfg_start);
        cfg();
        tb_isp_color_top.case_cfg_done = 1'b1;
    end

    //--------------------------------------------------------------------------
    // CCM input frames, demosaic output frames, compared at the output EOF
    //--------------------------------------------------------------------------
    generate if(EN_BAYER_CCM && EN_RGB_DMS) begin : GEN_CHECK
        logic                                              in_hs     ;
        logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]         in_tdata  ;
        logic [3:0]                                        in_tuser  ;
        logic                                              out_hs    ;
        logic [PIXEL_TAP_NUM-1:0][3*DMS_PIXEL_WIDTH-1:0]   out_tdata ;
        logic [3:0]                                        out_tuser ;
        frame_t                                            in_cur    ;
        frame_t                                            in_q[$]   ;
        int                                                out_pix[$];

        assign in_hs     = tb_isp_color_top.u_isp_color_top.MD_BAYER_CCM.u_bayer_ccm.i_s_axis_tvalid &
                           tb_isp_color_top.u_isp_color_top.MD_BAYER_CCM.u_bayer_ccm.o_s_axis_tready;
        assign in_tdata  = tb_isp_color_top.u_isp_color_top.MD_BAYER_CCM.u_bayer_ccm.i_s_axis_tdata;
        assign in_tuser  = tb_isp_color_top.u_isp_color_top.MD_BAYER_CCM.u_bayer_ccm.i_s_axis_tuser[3:0];
        assign out_hs    = tb_isp_color_top.u_isp_color_top.MD_RGB_DMS.u_demosaic_bilinear_interpolation.o_m_axis_tvalid &
                           tb_isp_color_top.u_isp_color_top.MD_RGB_DMS.u_demosaic_bilinear_interpolation.i_m_axis_tready;
        assign out_tdata = tb_isp_color_top.u_isp_color_top.MD_RGB_DMS.u_demosaic_bilinear_interpolation.o_m_axis_tdata;
        assign out_tuser = tb_isp_color_top.u_isp_color_top.MD_RGB_DMS.u_demosaic_bilinear_interpolation.o_m_axis_tuser[3:0];

        initial tb_isp_color_top.case_checked = 1'b1;

        //demosaic output {B,G,R} of pixel (y, x); c0 / c1 / c2: CCM output used for the window lines above / center / below
        function automatic int dms_px(frame_t f, ref int c0[], ref int c1[], ref int c2[], input int y, input int x);
            int tl, tc, tr, ml, mc, mr, bl, bc, br, sh, sv, sdt, sdb, r, g, b;
            bit top, bottom, left, right;
            top    = (y == 0);
            bottom = (y == f.h-1);
            left   = (x == 0);
            right  = (x == f.w-1);
            //cells outside the image are not used: 0
            tl = (!top    && !left ) ? to_dms(c0[(y-1)*f.w + x-1]) : 0;
            tc = (!top             ) ? to_dms(c0[(y-1)*f.w + x  ]) : 0;
            tr = (!top    && !right) ? to_dms(c0[(y-1)*f.w + x+1]) : 0;
            ml = (!left            ) ? to_dms(c1[y*f.w + x-1]) : 0;
            mc =                       to_dms(c1[y*f.w + x  ]);
            mr = (!right           ) ? to_dms(c1[y*f.w + x+1]) : 0;
            bl = (!bottom && !left ) ? to_dms(c2[(y+1)*f.w + x-1]) : 0;
            bc = (!bottom          ) ? to_dms(c2[(y+1)*f.w + x  ]) : 0;
            br = (!bottom && !right) ? to_dms(c2[(y+1)*f.w + x+1]) : 0;
            //mirrored borders, as demosaic_bilinear_interpolation
            sh  = left ? 2*mr : right ? 2*ml : ml + mr;
            sv  = top  ? 2*bc : bottom ? 2*tc : tc + bc;
            sdt = left  ? (top ? 2*br : 2*tr) : right ? (top ? 2*bl : 2*tl) : top    ? bl + br : tl + tr;
            sdb = left  ? (bottom ? 2*tr : 2*br) : right ? (bottom ? 2*tl : 2*bl) : bottom ? tl + tr : bl + br;
            case(bayer_pos(y, x))
                0:       begin r = mc;             g = (sh + sv) >> 2; b = (sdt + sdb) >> 2; end
                1:       begin r = sh >> 1;        g = mc;             b = sv >> 1;          end
                2:       begin r = sv >> 1;        g = mc;             b = sh >> 1;          end
                default: begin r = (sdt + sdb) >> 2; g = (sh + sv) >> 2; b = mc;            end
            endcase
            return (b << (2*DW)) | (g << DW) | r;
        endfunction

        task automatic check_frame();
            frame_t f;
            int     c0[], c1[], c2[];
            int     n = 0;
            if(in_q.size() == 0) begin
                tb_isp_color_top.case_err++;
                $display("[CCM_DMS] ERROR: demosaic output frame without a CCM input frame");
                return;
            end
            f = in_q.pop_front();
            if(out_pix.size() != f.w*f.h) begin
                tb_isp_color_top.case_err++;
                $display("[CCM_DMS] ERROR: output frame %0d has %0d pixels, input %0dx%0d", tb_isp_color_top.case_frames, out_pix.size(), f.w, f.h);
                return;
            end
            c0 = new[f.w*f.h];
            c1 = new[f.w*f.h];
            c2 = new[f.w*f.h];
            for(int y=0;y<f.h;y++)
                for(int x=0;x<f.w;x++) begin
                    c1[y*f.w + x] = ccm_px(f, y, x, 1);
                    if(EN_BAYER_CCM_3X3 && y < f.h-1) c0[y*f.w + x] = ccm_px(f, y, x, 0);
                    if(EN_BAYER_CCM_3X3 && y > 0    ) c2[y*f.w + x] = ccm_px(f, y, x, 2);
                end
            if(!EN_BAYER_CCM_3X3) begin                         //the demosaic builds its window from the CCM output
                c0 = c1;
                c2 = c1;
            end
            for(int y=0;y<f.h;y++)
                for(int x=0;x<f.w;x++) begin
                    int exp = dms_px(f, c0, c1, c2, y, x);
                    if(out_pix[y*f.w + x] != exp) begin
                        n++;
                        if(tb_isp_color_top.case_err + n <= ERR_PRINT)
                            $display("[CCM_DMS] ERROR: frame %0d line %0d pixel %0d: {B,G,R} got %h, expected %h",
                                     tb_isp_color_top.case_frames, y, x, out_pix[y*f.w + x], exp);
                    end
                end
            tb_isp_color_top.case_err    += n;
            tb_isp_color_top.case_beats  += f.w*f.h/PIXEL_TAP_NUM;
            $display("[CCM_DMS] frame %0d: %0dx%0d, EN_BAYER_CCM_3X3 %0d, %0d errors", tb_isp_color_top.case_frames, f.w, f.h,
                     EN_BAYER_CCM_3X3, n);
            tb_isp_color_top.case_frames++;
        endtask

        always @ (posedge tb_isp_color_top.pixel_clk) begin
            if(in_hs) begin
                if(in_tuser[`SOF]) begin
                    in_cur   = new();
                    in_cur.w = 0;
                    in_cur.h = 0;
                end
                if(in_cur != null) begin
                    for(int i=0;i<PIXEL_TAP_NUM;i++)
                        in_cur.pix.push_back(in_tdata[i]);
                    if(in_tuser[`EOL]) begin
                        if(in_cur.h == 0)
                            in_cur.w = in_cur.pix.size();
                        in_cur.h++;
                    end
                    if(in_tuser[`EOF]) begin
                        in_q.push_back(in_cur);
                        in_cur = null;
                    end
                end
            end
        end

        always @ (posedge tb_isp_color_top.pixel_clk) begin
            if(out_hs) begin
                if(out_tuser[`SOF])
                    out_pix.delete();
                for(int i=0;i<PIXEL_TAP_NUM;i++)
                    out_pix.push_back(out_tdata[i]);
                if(out_tuser[`EOF])
                    check_frame();
            end
        end
    end
    else begin : GEN_NO_CHECK
        initial $fatal(1, "case CCM_DMS needs -GEN_BAYER_CCM=1 -GEN_RGB_DMS=1");
    end
    endgenerate

endmodule
