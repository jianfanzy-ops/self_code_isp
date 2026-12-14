`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       yangzhaopeng 
//                       
// Creat Date            :       2025/5/6 
// Module Name           :       demosaic_bilinear_interpolation
// Tool Versions         :       modelsim 10.4d
// Description           :       demosaic_bilinear_interpolation    
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/5/6            v1.0     :     File Created                     yangzhaopeng  
//2026/12/8           v1.1     :     File Created                     zhangyichuan 
//2026/12/14          v1.2     :     add DMS_PIXEL_WIDTH=8 for resource-saving interpolation; keep full PIXEL_WIDTH bypass when i_demosaic_en=0

module demosaic_bilinear_interpolation #(
    parameter PIXEL_WIDTH           = 8   ,
    parameter DMS_PIXEL_WIDTH       = 8   ,//bits per channel for demosaic interpolation
    parameter PIXEL_TAP_NUM         = 2   ,
    parameter PIXEL_AXIS_USER_WIDTH = 4   ,
    parameter PIXEL_LINE_WIDTH_MAX  = 5120,
    parameter EN_MATRIX_INPUT       = 0    //0:AXI STREAM INPUT (Center point) ; 1:Matrix_3x3 STREAM INPUT
)
(
    input  logic                                            i_pixel_clk          ,
    input  logic                                            i_pixel_rst_n        ,
    input  logic                                            i_demosaic_en        ,//1:demosaic_bilinear_interpolation, 0:Bypass
    input  logic [1:0]                                      i_bayer_format       ,//0:RGGB, 1:GRBG, 2:BGGR, 3:GBRG
    input  logic [15:0]                                     i_x_width            ,//unit:pixel
    input  logic [15:0]                                     i_y_height           ,//unit:row

    //AXIS Input or Matrix_3x3 STREAM
    input  logic                                            i_s_axis_tvalid      ,
    output logic                                            o_s_axis_tready      ,
    input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser       ,
    input  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       i_s_axis_tdata       ,
    input  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  i_s_axis_3x3_tdata   ,

    //AXIS Output
    output logic                                            o_m_axis_tvalid = 0  ,
    input  logic                                            i_m_axis_tready      ,
    output logic [PIXEL_TAP_NUM-1:0][3*DMS_PIXEL_WIDTH-1:0] o_m_axis_tdata  = 0  ,//1:{B,G,R} (DMS_PIXEL_WIDTH each); 0:bypass PIXEL_WIDTH in low bits
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser  = 0
);

    `include "./../define_isp.sv"

    localparam int OUT_PIXEL_WIDTH = 3 * DMS_PIXEL_WIDTH;
    localparam int CENTER_WIDTH    = (PIXEL_WIDTH > DMS_PIXEL_WIDTH) ? PIXEL_WIDTH : DMS_PIXEL_WIDTH;

    localparam logic [1:0] FMT_RGGB = 2'(`RGGB);
    localparam logic [1:0] FMT_GRBG = 2'(`GRBG);
    localparam logic [1:0] FMT_BGGR = 2'(`BGGR);
    localparam logic [1:0] FMT_GBRG = 2'(`GBRG);

    localparam logic [1:0] POS_R  = 2'd0;
    localparam logic [1:0] POS_GR = 2'd1;
    localparam logic [1:0] POS_GB = 2'd2;
    localparam logic [1:0] POS_B  = 2'd3;

    //extract high DMS_PIXEL_WIDTH bits (if PIXEL_WIDTH < DMS_PIXEL_WIDTH, left-aligned with zeros below)
    function logic [DMS_PIXEL_WIDTH-1:0] PIXEL_TO_DMS (input logic [PIXEL_WIDTH-1:0] pix);
        PIXEL_TO_DMS = DMS_PIXEL_WIDTH'({pix, {DMS_PIXEL_WIDTH{1'b0}}} >> PIXEL_WIDTH);
    endfunction

    logic [PIXEL_TAP_NUM-1:0][DMS_PIXEL_WIDTH-1:0]      dms_s_axis_tdata;
    logic [PIXEL_TAP_NUM-1:0][8:0][DMS_PIXEL_WIDTH-1:0] matrix_3x3;
    logic                                               matrix_tvalid;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                   matrix_tuser;

    logic                                               bypass_tvalid;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                   bypass_tuser;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]          bypass_tdata;

    logic [15:0]                                        current_row      = 16'd0;
    logic [15:0]                                        r_penult_row     = 16'd0;
    logic                                               r_col_parity     = 1'b0 ;//0:even columns (0,2,4...); 1:odd columns (1,3,5...)
    logic                                               r_is_top         = 1'b1 ;
    logic                                               r_is_bottom      = 1'b0 ;

    logic                                               r_s1_tvalid      = 1'b0;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                   r_s1_tuser       = '0;
    logic                                               r_s1_demosaic_en = 1'b0;
    logic [PIXEL_TAP_NUM-1:0][1:0]                      r_s1_pos         = '0;
    logic [PIXEL_TAP_NUM-1:0][CENTER_WIDTH-1:0]         r_s1_center      = '0;
    logic [PIXEL_TAP_NUM-1:0][DMS_PIXEL_WIDTH:0]        r_s1_sum_h       = '0;
    logic [PIXEL_TAP_NUM-1:0][DMS_PIXEL_WIDTH:0]        r_s1_sum_v       = '0;
    logic [PIXEL_TAP_NUM-1:0][DMS_PIXEL_WIDTH:0]        r_s1_sum_dt      = '0;
    logic [PIXEL_TAP_NUM-1:0][DMS_PIXEL_WIDTH:0]        r_s1_sum_db      = '0;
//  logic                                               r_s1_bgr_en      = 0;

    generate
        if(OUT_PIXEL_WIDTH < PIXEL_WIDTH) begin : CHK_DMS_PIXEL_WIDTH
            $error("3*DMS_PIXEL_WIDTH = %0d < PIXEL_WIDTH = %0d: o_m_axis_tdata cannot hold bypass pixel",
                   OUT_PIXEL_WIDTH, PIXEL_WIDTH);
        end
    endgenerate

    generate
        if(EN_MATRIX_INPUT == 0) begin : AXI_STREAM_IN
            always_comb begin
                for(int t = 0; t < PIXEL_TAP_NUM; t++) begin
                    dms_s_axis_tdata[t] = PIXEL_TO_DMS(i_s_axis_tdata[t]);
                end
            end

            matrix_3x3_gen #(
                .PIXEL_WIDTH           (DMS_PIXEL_WIDTH      ),
                .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
                .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
                .PIXEL_LINE_WIDTH_MAX  (PIXEL_LINE_WIDTH_MAX )
            )
            u_matrix_3x3
            (
                .i_pixel_clk           (i_pixel_clk                    ),
                .i_pixel_rst_n         (i_pixel_rst_n                  ),
                .i_x_width             (i_x_width                      ),
                .i_y_height            (i_y_height                     ),
                .i_s_axis_tvalid       (i_s_axis_tvalid & i_demosaic_en),
                .o_s_axis_tready       (o_s_axis_tready                ),
                .i_s_axis_tdata        (dms_s_axis_tdata               ),
                .i_s_axis_tuser        (i_s_axis_tuser                 ),
                .o_m_axis_tvalid       (matrix_tvalid                  ),
                .i_m_axis_tready       (i_m_axis_tready                ),
                .o_m_axis_tdata        (matrix_3x3                     ),
                .o_m_axis_tuser        (matrix_tuser                   )
            );

            assign bypass_tvalid = i_s_axis_tvalid;
            assign bypass_tuser  = i_s_axis_tuser;
            assign bypass_tdata  = i_s_axis_tdata;
        end
        else begin : Matrix_3x3_STREAM_INPUT
            assign dms_s_axis_tdata = '0;
            assign matrix_tvalid    = i_s_axis_tvalid;
            assign matrix_tuser     = i_s_axis_tuser;
            assign o_s_axis_tready  = i_m_axis_tready;

            always_comb begin
                for(int t = 0; t < PIXEL_TAP_NUM; t++) begin
                    bypass_tdata[t] = i_s_axis_3x3_tdata[t][`M3X3_MC];
                    for(int k = 0; k < 9; k++) begin
                        matrix_3x3[t][k] = PIXEL_TO_DMS(i_s_axis_3x3_tdata[t][k]);
                    end
                end
            end

            assign bypass_tvalid = i_s_axis_tvalid;
            assign bypass_tuser  = i_s_axis_tuser;
        end
    endgenerate

    //Maintains the row index, upper/lower boundary flags, and 1-bit column parity
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n) begin
            current_row  <= 16'd0;
            r_penult_row <= 16'd0;
            r_col_parity <= 1'b0;
            r_is_top     <= 1'b1;
            r_is_bottom  <= 1'b0;
        end
        else begin
            r_penult_row <= i_y_height - 16'd2;
            if(matrix_tvalid && i_m_axis_tready) begin
                if(matrix_tuser[`EOF]) begin
                    current_row  <= 16'd0;
                    r_col_parity <= 1'b0;
                    r_is_top     <= 1'b1;
                    r_is_bottom  <= 1'b0;
                end
                else if(matrix_tuser[`EOL]) begin
                    current_row  <= current_row + 16'd1;
                    r_col_parity <= 1'b0;
                    r_is_top     <= 1'b0;
                    r_is_bottom  <= (current_row == r_penult_row);
                end
                else begin
                    r_col_parity <= r_col_parity ^ PIXEL_TAP_NUM[0];
                end
            end
        end
    end

    //(pipeline stage 1): Bayer phase decoding and mirrored-boundary neighborhood pre-addition
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n) begin
            r_s1_tvalid      <= 1'b0;
            r_s1_demosaic_en <= 1'b0;
        end
        else if(i_m_axis_tready) begin
            r_s1_tvalid      <= i_demosaic_en ? matrix_tvalid : bypass_tvalid;
            r_s1_demosaic_en <= i_demosaic_en;
        end
    end

    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            r_s1_tuser <= i_demosaic_en ? matrix_tuser : bypass_tuser;
//          r_s1_bgr_en <= (i_bayer_format == `BGGR);
            for(int t = 0; t < PIXEL_TAP_NUM; t++) begin
                case({i_bayer_format, current_row[0], (r_col_parity ^ t[0])})
                    {FMT_RGGB, 2'b00}: r_s1_pos[t] <= POS_R;
                    {FMT_RGGB, 2'b01}: r_s1_pos[t] <= POS_GR;
                    {FMT_RGGB, 2'b10}: r_s1_pos[t] <= POS_GB;
                    {FMT_RGGB, 2'b11}: r_s1_pos[t] <= POS_B;

                    {FMT_GRBG, 2'b00}: r_s1_pos[t] <= POS_GR;
                    {FMT_GRBG, 2'b01}: r_s1_pos[t] <= POS_R;
                    {FMT_GRBG, 2'b10}: r_s1_pos[t] <= POS_B;
                    {FMT_GRBG, 2'b11}: r_s1_pos[t] <= POS_GB;

                    {FMT_BGGR, 2'b00}: r_s1_pos[t] <= POS_B;
                    {FMT_BGGR, 2'b01}: r_s1_pos[t] <= POS_GB;
                    {FMT_BGGR, 2'b10}: r_s1_pos[t] <= POS_GR;
                    {FMT_BGGR, 2'b11}: r_s1_pos[t] <= POS_R;

                    {FMT_GBRG, 2'b00}: r_s1_pos[t] <= POS_GB;
                    {FMT_GBRG, 2'b01}: r_s1_pos[t] <= POS_B;
                    {FMT_GBRG, 2'b10}: r_s1_pos[t] <= POS_R;
                    {FMT_GBRG, 2'b11}: r_s1_pos[t] <= POS_GR;

                    default          : r_s1_pos[t] <= POS_R;
                endcase

                r_s1_center[t] <= i_demosaic_en ? CENTER_WIDTH'(matrix_3x3[t][`M3X3_MC]) : CENTER_WIDTH'(bypass_tdata[t]);

                //horizontal mirror sum
                if((t == 0) && matrix_tuser[`SOL])
                    r_s1_sum_h[t] <= {matrix_3x3[t][`M3X3_MR], 1'b0};
                else if((t == PIXEL_TAP_NUM - 1) && matrix_tuser[`EOL])
                    r_s1_sum_h[t] <= {matrix_3x3[t][`M3X3_ML], 1'b0};
                else
                    r_s1_sum_h[t] <= {1'b0, matrix_3x3[t][`M3X3_ML]} + {1'b0, matrix_3x3[t][`M3X3_MR]};

                //vertical mirror sum
                if(r_is_top)
                    r_s1_sum_v[t] <= {matrix_3x3[t][`M3X3_BC], 1'b0};
                else if(r_is_bottom)
                    r_s1_sum_v[t] <= {matrix_3x3[t][`M3X3_TC], 1'b0};
                else
                    r_s1_sum_v[t] <= {1'b0, matrix_3x3[t][`M3X3_TC]} + {1'b0, matrix_3x3[t][`M3X3_BC]};

                //up mirrored-boundary neighborhood pre-addition
                if((t == 0) && matrix_tuser[`SOL])
                    r_s1_sum_dt[t] <= r_is_top ? {matrix_3x3[t][`M3X3_BR], 1'b0} : {matrix_3x3[t][`M3X3_TR], 1'b0};
                else if((t == PIXEL_TAP_NUM - 1) && matrix_tuser[`EOL])
                    r_s1_sum_dt[t] <= r_is_top ? {matrix_3x3[t][`M3X3_BL], 1'b0} : {matrix_3x3[t][`M3X3_TL], 1'b0};
                else if(r_is_top)
                    r_s1_sum_dt[t] <= {1'b0, matrix_3x3[t][`M3X3_BL]} + {1'b0, matrix_3x3[t][`M3X3_BR]};
                else
                    r_s1_sum_dt[t] <= {1'b0, matrix_3x3[t][`M3X3_TL]} + {1'b0, matrix_3x3[t][`M3X3_TR]};

                //down mirrored-boundary neighborhood pre-addition
                if((t == 0) && matrix_tuser[`SOL])
                    r_s1_sum_db[t] <= r_is_bottom ? {matrix_3x3[t][`M3X3_TR], 1'b0} : {matrix_3x3[t][`M3X3_BR], 1'b0};
                else if((t == PIXEL_TAP_NUM - 1) && matrix_tuser[`EOL])
                    r_s1_sum_db[t] <= r_is_bottom ? {matrix_3x3[t][`M3X3_TL], 1'b0} : {matrix_3x3[t][`M3X3_BL], 1'b0};
                else if(r_is_bottom)
                    r_s1_sum_db[t] <= {1'b0, matrix_3x3[t][`M3X3_TL]} + {1'b0, matrix_3x3[t][`M3X3_TR]};
                else
                    r_s1_sum_db[t] <= {1'b0, matrix_3x3[t][`M3X3_BL]} + {1'b0, matrix_3x3[t][`M3X3_BR]};
            end
        end
    end

    //(pipeline stage 2, output): Shared shift-based averaging, and packs {B,G,R} (bypass: full PIXEL_WIDTH in low bits)
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n) begin
            o_m_axis_tvalid <= 1'b0;
        end
        else if(i_m_axis_tready) begin
            o_m_axis_tvalid <= r_s1_tvalid;
        end
    end

    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            o_m_axis_tuser <= r_s1_tuser;

            for(int t = 0; t < PIXEL_TAP_NUM; t++) begin
                if(!r_s1_demosaic_en) begin
                    o_m_axis_tdata[t] <= OUT_PIXEL_WIDTH'(r_s1_center[t][PIXEL_WIDTH-1:0]);
                end
                else begin
                    case(r_s1_pos[t])//{B,G,R}
                        POS_R:   o_m_axis_tdata[t] <= {DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_dt[t]} + {1'b0, r_s1_sum_db[t]}) >> 2), DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_h[t]} + {1'b0, r_s1_sum_v[t]}) >> 2), r_s1_center[t][DMS_PIXEL_WIDTH-1:0]};
                        POS_GR:  o_m_axis_tdata[t] <= {r_s1_sum_v[t][DMS_PIXEL_WIDTH:1], r_s1_center[t][DMS_PIXEL_WIDTH-1:0], r_s1_sum_h[t][DMS_PIXEL_WIDTH:1]};
                        POS_GB:  o_m_axis_tdata[t] <= {r_s1_sum_h[t][DMS_PIXEL_WIDTH:1], r_s1_center[t][DMS_PIXEL_WIDTH-1:0], r_s1_sum_v[t][DMS_PIXEL_WIDTH:1]};
                        POS_B:   o_m_axis_tdata[t] <= {r_s1_center[t][DMS_PIXEL_WIDTH-1:0], DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_h[t]} + {1'b0, r_s1_sum_v[t]}) >> 2), DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_dt[t]} + {1'b0, r_s1_sum_db[t]}) >> 2)};
                        default: o_m_axis_tdata[t] <= {3{r_s1_center[t][DMS_PIXEL_WIDTH-1:0]}};
                    endcase
                end
//              else begin
//                  case(r_s1_pos[t])//{R,G,B}
//                      POS_R:   o_m_axis_tdata[t] <= {r_s1_center[t][DMS_PIXEL_WIDTH-1:0], DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_h[t]} + {1'b0, r_s1_sum_v[t]}) >> 2), DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_dt[t]} + {1'b0, r_s1_sum_db[t]}) >> 2)};
//                      POS_GR:  o_m_axis_tdata[t] <= {r_s1_sum_h[t][DMS_PIXEL_WIDTH:1], r_s1_center[t][DMS_PIXEL_WIDTH-1:0], r_s1_sum_v[t][DMS_PIXEL_WIDTH:1]};
//                      POS_GB:  o_m_axis_tdata[t] <= {r_s1_sum_v[t][DMS_PIXEL_WIDTH:1], r_s1_center[t][DMS_PIXEL_WIDTH-1:0], r_s1_sum_h[t][DMS_PIXEL_WIDTH:1]};
//                      POS_B:   o_m_axis_tdata[t] <= {DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_dt[t]} + {1'b0, r_s1_sum_db[t]}) >> 2), DMS_PIXEL_WIDTH'(({1'b0, r_s1_sum_h[t]} + {1'b0, r_s1_sum_v[t]}) >> 2), r_s1_center[t][DMS_PIXEL_WIDTH-1:0]};
//                      default: o_m_axis_tdata[t] <= {3{r_s1_center[t][DMS_PIXEL_WIDTH-1:0]}};
//                  endcase
//              end
            end
        end
    end

endmodule
