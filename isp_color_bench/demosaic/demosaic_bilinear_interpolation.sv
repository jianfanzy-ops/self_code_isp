`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       yangzhaopeng
// Function              :       bilinear demosaic of a Bayer stream, output {B,G,R} 8 bits each (bypass: Bayer in the low bits). The 3x3 window is made inside
//                               (EN_MATRIX_INPUT = 0) or taken from the input stream (EN_MATRIX_INPUT = 1, window shared).
// Creat Date            :       2025/5/6
// Module Name           :       demosaic_bilinear_interpolation
// Tool Versions         :       modelsim 10.4d
// Description           :       demosaic_bilinear_interpolation
// Vresion 1.0           :       File Created

//-------------------- Modification History -----------------------------------
//2025/5/6             v1.0     :     File Created                     yangzhaopeng
//2026/12/14           v2.0     :     shell of the matrix input interface (EN_MATRIX_INPUT): the window center goes to
//                                    B, G and R, the bilinear interpolation is filled in later
//2026/12/14           v2.1     :     shell without a window (matrix_3x3_gen removed): the input pixel or the input
//                                    window center goes to B, G and R
//2026/12/14           v2.2     :     output 24 bits: i_demosaic_en 1: {B,G,R} 8 bits each (high 8 bits of the pixel),
//                                    0: Bayer bypass in the low PIXEL_WIDTH bits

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
    input  logic                                            i_demosaic_en       ,//1: bilinear interpolation, {B,G,R} 0: bypass, Bayer; changes only while the stream is stopped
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
    output logic [PIXEL_TAP_NUM-1:0][23:0]                  o_m_axis_tdata  = 0 ,//i_demosaic_en 1: {B,G,R} 8 bits each 0: Bayer in the low PIXEL_WIDTH bits
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser  = 0
);

    `include "./../define_isp.sv"

    //center pixel: the input pixel (EN_MATRIX_INPUT = 0) or [4] of the input window (EN_MATRIX_INPUT = 1)
    localparam CHANNEL_WIDTH = 8;//bits per output channel

    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]               center_tdata ;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+CHANNEL_WIDTH-1:0] center_align ;//center followed by zeros: high bits = channel value

    always_comb begin
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            center_tdata[i] = (EN_MATRIX_INPUT == 0) ? i_s_axis_tdata[i] : i_matrix_3x3_tdata[i][4];
        end
    end

    //high 8 bits of the pixel, PIXEL_WIDTH < 8: left aligned with zeros below
    always_comb begin
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            center_align[i] = {center_tdata[i], {CHANNEL_WIDTH{1'b0}}};
        end
    end

    assign o_s_axis_tready = i_m_axis_tready;

    //shell: demosaic on: the high 8 bits of the center pixel on B, G and R (interpolation filled in later); bypass: Bayer
    always @ (posedge i_pixel_clk) begin
        if(~i_pixel_rst_n)
            o_m_axis_tvalid <= 1'b0;
        else if(i_m_axis_tready)
            o_m_axis_tvalid <= i_s_axis_tvalid;
    end

    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            o_m_axis_tuser <= i_s_axis_tuser;
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                o_m_axis_tdata[i] <= i_demosaic_en ? {3{center_align[i][PIXEL_WIDTH+CHANNEL_WIDTH-1 -: CHANNEL_WIDTH]}} :
                                                     24'(center_tdata[i]);
            end
        end
    end

endmodule
