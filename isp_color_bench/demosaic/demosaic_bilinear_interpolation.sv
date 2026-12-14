`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       yangzhaopeng
// Function              :       bilinear demosaic of a Bayer stream, output {B,G,R}. The 3x3 window is made inside
//                               (EN_MATRIX_INPUT = 0) or taken from the input stream (EN_MATRIX_INPUT = 1, window shared).
// Creat Date            :       2025/5/6
// Module Name           :       demosaic_bilinear_interpolation
// Tool Versions         :       modelsim 10.4d
// Description           :       demosaic_bilinear_interpolation
// Vresion 1.0           :       File Created

//-------------------- Modification History -----------------------------------
//2025/5/6             v1.0     :     File Created                     yangzhaopeng
//2026/12/14           v2.0     :     shell of the matrix input interface (EN_MATRIX_INPUT): the window center passes
//                                    in the low bits, the bilinear interpolation is filled in later

module demosaic_bilinear_interpolation #(
    parameter PIXEL_WIDTH           = 8    ,//bits per pixel
    parameter PIXEL_TAP_NUM         = 2    ,//pixels per beat
    parameter PIXEL_AXIS_USER_WIDTH = 4    ,//0:SOF 1:SOL 2:EOL 3:EOF, higher bits: module flags
    parameter PIXEL_LINE_WIDTH_MAX  = 5120 ,//unit: pixels, line buffer depth when EN_MATRIX_INPUT = 0
    parameter EN_MATRIX_INPUT       = 0     //0: center pixel stream, window made inside 1: 3x3 window stream
)
(
    input  logic                                            i_pixel_clk         ,
    input  logic                                            i_pixel_rst_n       ,
    // configuration
    input  logic                                            i_demosaic_en       ,//1: bilinear interpolation 0: bypass
    input  logic [1:0]                                      i_bayer_format      ,//0: RGGB 1: GRBG 2: BGGR 3: GBRG
    input  logic [15:0]                                     i_x_width           ,//unit: pixels
    input  logic [15:0]                                     i_y_height          ,//unit: lines
    // input stream: tvalid / tuser of the pixel (the window center [4] when EN_MATRIX_INPUT = 1)
    input  logic                                            i_s_axis_tvalid     ,
    output logic                                            o_s_axis_tready     ,
    input  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       i_s_axis_tdata      ,//EN_MATRIX_INPUT = 0
    input  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  i_matrix_3x3_tdata  ,//EN_MATRIX_INPUT = 1: 0 1 2 / 3 4 5 / 6 7 8, 4 = center
    input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser      ,
    // output stream
    output logic                                            o_m_axis_tvalid = 0 ,
    input  logic                                            i_m_axis_tready     ,
    output logic [PIXEL_TAP_NUM-1:0][3*PIXEL_WIDTH-1:0]     o_m_axis_tdata  = 0 ,//{B,G,R}
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser  = 0
);

    `include "./../define_isp.sv"

    //3x3 window of every pixel, tvalid / tuser of the center [4]
    logic                                            matrix_3x3_tvalid ;
    logic                                            matrix_3x3_tready ;
    logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  matrix_3x3_tdata  ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                matrix_3x3_tuser  ;

    assign matrix_3x3_tready = i_m_axis_tready;

generate
if(EN_MATRIX_INPUT == 0) begin : GEN_MATRIX
    matrix_3x3_gen #(
        .PIXEL_WIDTH            (PIXEL_WIDTH           ),
        .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
        .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
        .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX  )
    )
    u_matrix_3x3_gen
    (
        .i_pixel_clk            (i_pixel_clk           ),
        .i_pixel_rst_n          (i_pixel_rst_n         ),
        .i_x_width              (i_x_width             ),
        .i_y_height             (i_y_height            ),
        .i_s_axis_tvalid        (i_s_axis_tvalid       ),
        .o_s_axis_tready        (o_s_axis_tready       ),
        .i_s_axis_tdata         (i_s_axis_tdata        ),
        .i_s_axis_tuser         (i_s_axis_tuser        ),
        .o_m_axis_tvalid        (matrix_3x3_tvalid     ),
        .i_m_axis_tready        (matrix_3x3_tready     ),
        .o_m_axis_tdata         (matrix_3x3_tdata      ),
        .o_m_axis_tuser         (matrix_3x3_tuser      )
    );
end else begin : GEN_MATRIX_IN
    assign matrix_3x3_tvalid = i_s_axis_tvalid    ;
    assign matrix_3x3_tdata  = i_matrix_3x3_tdata ;
    assign matrix_3x3_tuser  = i_s_axis_tuser     ;
    assign o_s_axis_tready   = matrix_3x3_tready  ;
end
endgenerate

    //shell: the window center passes in the low bits (Bayer), the bilinear interpolation is filled in later
    always @ (posedge i_pixel_clk) begin
        if(~i_pixel_rst_n)
            o_m_axis_tvalid <= 1'b0;
        else if(i_m_axis_tready)
            o_m_axis_tvalid <= matrix_3x3_tvalid;
    end

    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            o_m_axis_tuser <= matrix_3x3_tuser;
            for(int i=0;i<PIXEL_TAP_NUM;i++)
                o_m_axis_tdata[i] <= {{(2*PIXEL_WIDTH){1'b0}}, matrix_3x3_tdata[i][4]};
        end
    end

endmodule
