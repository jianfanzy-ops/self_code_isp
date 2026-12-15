`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :
// Engineer              :
// Function              :       test pattern source: x_width x y_height frames, line / frame blank between them,
//                               continuous or one frame per trigger. PIXEL_WIDTH = 24: mono ramp of MONO_WIDTH bits
//                               (low bits) or RGB8 (R in [7:0], PFNC) chosen per frame, other PIXEL_WIDTH: gray ramp. Width, height and format change
//                               only between frames. Output registered, enabled by i_m_axis_tready.
// Creat Date            :
// Module Name           :       axis_test_partten
// Tool Versions         :       modelsim 10.4
// Description           :       axis_test_partten axi_stream interface
// Vresion 1.0           :       File Created

//-------------------- Modification History -----------------------------------
//2026/12/10           v1.1     :     i_x_width / i_y_height 32 bits, layout tidied
//2026/12/12           v1.2     :     mono ramp of MONO_WIDTH bits (was Mono8 only)
//2026/12/15           v1.3     :     RGB8 byte order {B,G,R}: R in [7:0] as in PFNC (was R in [23:16])

module axis_test_partten #(
    parameter PIXEL_WIDTH           = 24 ,//bits per pixel, 24: Mono8 / RGB888 chosen per frame
    parameter PIXEL_TAP_NUM         = 8  ,//pixels per beat
    parameter MONO_WIDTH            = 8  ,//PIXEL_WIDTH = 24: bits of the mono ramp, 1 to 24
    parameter PIXEL_AXIS_USER_WIDTH = 4   //0:SOF 1:SOL 2:EOL 3:EOF
)(
    input  logic                                       i_pixel_clk     ,
    input  logic                                       i_pixel_rst_n   ,//active-low, synchronous
    // control
    input  logic                                       i_trigger_mode  ,//1: trigger mode 0: continuous mode
    input  logic                                       i_trigger_pulse ,//rising edge: one frame, when idle
    input  logic                                       i_pixelformat   ,//0: mono (MONO_WIDTH bits) 1: RGB8, taken between frames
    // size and blank
    input  logic [31:0]                                i_x_width       ,//unit: pixels, a multiple of PIXEL_TAP_NUM
    input  logic [31:0]                                i_y_height      ,//unit: lines
    input  logic [31:0]                                i_line_blank    ,//unit: clocks, paused while the output is stalled
    input  logic [31:0]                                i_frame_blank   ,//unit: clocks, paused while the output is stalled
    // output stream
    output logic                                       o_m_axis_tvalid ,
    input  logic                                       i_m_axis_tready ,
    output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  o_m_axis_tdata  ,//RGB8: {B,G,R}, R in [7:0]
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]           o_m_axis_tuser
);

    `include "./define_isp.sv"

    localparam        PIXEL_VALUE_WIDTH = (PIXEL_WIDTH != 24) ? PIXEL_WIDTH :
                                          (MONO_WIDTH > 9)    ? MONO_WIDTH  : 9;//pattern value, RGB: 9-bit 512-sample triangle
    localparam        BEAT_DATA_WIDTH   = PIXEL_TAP_NUM * PIXEL_WIDTH;
    localparam [31:0] TAP_STEP          = 32'(PIXEL_TAP_NUM);

    // size and format of the current frame, taken between frames
    logic [31:0]                                       reg_i_x_width        ;
    logic [31:0]                                       reg_i_y_height       ;
    logic                                              reg_i_pixelformat    ;

    // position
    logic [31:0]                                       cnt_x                ;//unit: pixels, first pixel of the beat
    logic [31:0]                                       cnt_y                ;//unit: lines
    logic [PIXEL_VALUE_WIDTH-1:0]                      cnt_frame            ;
    logic [32:0]                                       x_end_carry          ;//carries of cnt_x + TAP_STEP - x_width
    logic [32:0]                                       y_end_carry          ;//carries of cnt_y + 1 - y_height
    logic                                              line_last            ;//this beat is the last of the line
    logic                                              frame_last           ;//this line is the last of the frame

    // blank
    logic [31:0]                                       blank_cnt            ;//unit: clocks left
    logic [31:0]                                       blank_cnt_dec        ;//blank_cnt - 1

    // trigger
    logic                                              r_i_trigger_pulse    ;
    logic                                              trigger_pulse_flag   ;//a triggered frame is running

    // stream before the output register
    logic                                              m_axis_tvalid        ;
    logic                                              m_axis_tready        ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                  m_axis_tuser         ;

    // pattern
    wire  [PIXEL_VALUE_WIDTH-1:0]                      pixel_base           ;
    wire  [BEAT_DATA_WIDTH-1:0]                        packed_tdata         ;
    wire  [PIXEL_TAP_NUM-1:0][PIXEL_VALUE_WIDTH-1:0]   phase                ;
    wire  [PIXEL_TAP_NUM-1:0][8:0]                     green_phase          ;
    wire  [PIXEL_TAP_NUM-1:0][8:0]                     blue_phase           ;
    wire  [PIXEL_TAP_NUM-1:0][7:0]                     red                  ;
    wire  [PIXEL_TAP_NUM-1:0][7:0]                     green                ;
    wire  [PIXEL_TAP_NUM-1:0][7:0]                     blue                 ;

    genvar i;

    assign m_axis_tready = i_m_axis_tready;

    //--------------------------------------------------------------------------
    // end of line / frame: cnt_x + TAP_STEP == x_width, cnt_y + 1 == y_height, without an adder
    //--------------------------------------------------------------------------
    assign x_end_carry = {(cnt_x & ~reg_i_x_width) | (TAP_STEP & (cnt_x | ~reg_i_x_width)), 1'b0};
    assign y_end_carry = {cnt_y & ~reg_i_y_height, 1'b1};
    assign line_last   = !x_end_carry[32] && ((cnt_x ^ TAP_STEP ^ x_end_carry[31:0]) == reg_i_x_width);
    assign frame_last  = !y_end_carry[32] && ((cnt_y ^ y_end_carry[31:0]) == reg_i_y_height);

    //--------------------------------------------------------------------------
    // line / frame blank, counts only while the output moves
    //--------------------------------------------------------------------------
    assign blank_cnt_dec[0] = ~blank_cnt[0];
    generate
        for(i = 1; i < 32; i++) begin : gen_blank_cnt_dec
            assign blank_cnt_dec[i] = blank_cnt[i] ^ (blank_cnt[i-1:0] == 0);
        end
    endgenerate

    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n)
            blank_cnt <= 0;
        else if(m_axis_tuser[`EOL])
            blank_cnt <= frame_last ? i_frame_blank : i_line_blank;
        else if(blank_cnt > 0 && m_axis_tready)
            blank_cnt <= blank_cnt_dec;
    end

    //--------------------------------------------------------------------------
    // size and format change only between frames
    //--------------------------------------------------------------------------
    frame_gap_toggle #(
        .TOG_WIDTH             (65                                               ),//1 + 32 + 32
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH                            )
    ) u_frame_gap_toggle (
        .i_pixel_clk           (i_pixel_clk                                      ),
        .i_pixel_rst_n         (i_pixel_rst_n                                    ),
        .i_toggle_signal       ({i_pixelformat, i_x_width, i_y_height}           ),
        .i_axis_valid_bac      (o_m_axis_tvalid                                  ),
        .i_axis_tuser_bac      (o_m_axis_tuser                                   ),
        .i_axis_valid_fro      (m_axis_tvalid                                    ),
        .i_axis_tuser_fro      (m_axis_tuser                                     ),
        .i_axis_ready          (m_axis_tready                                    ),
        .o_toggle_signal       ({reg_i_pixelformat, reg_i_x_width, reg_i_y_height})
    );

    //--------------------------------------------------------------------------
    // tvalid: continuous, or one frame per rising edge of i_trigger_pulse
    //--------------------------------------------------------------------------
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n)
            r_i_trigger_pulse <= 1'b0;
        else
            r_i_trigger_pulse <= i_trigger_pulse;
    end

    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n) begin
            m_axis_tvalid      <= 1'b0;
            trigger_pulse_flag <= 1'b0;
        end
        else if(m_axis_tvalid & m_axis_tready & m_axis_tuser[`EOF]) begin
            m_axis_tvalid      <= 1'b0;
            trigger_pulse_flag <= 1'b0;
        end
        else if(m_axis_tuser[`EOL])
            m_axis_tvalid      <= 1'b0;
        else if(blank_cnt == 0 && (i_trigger_mode == 0 || trigger_pulse_flag))
            m_axis_tvalid      <= 1'b1;
        else if(i_trigger_mode == 1 && r_i_trigger_pulse == 0 && i_trigger_pulse && blank_cnt == 0) begin
            m_axis_tvalid      <= 1'b1;
            trigger_pulse_flag <= 1'b1;
        end
    end

    //--------------------------------------------------------------------------
    // position counters
    //--------------------------------------------------------------------------
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n)
            cnt_x <= 0;
        else if(m_axis_tvalid & m_axis_tready & m_axis_tuser[`EOL])
            cnt_x <= 0;
        else if(m_axis_tready && m_axis_tvalid)
            cnt_x <= cnt_x + TAP_STEP;
    end

    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n)
            cnt_y <= 0;
        else if(m_axis_tvalid & m_axis_tready & m_axis_tuser[`EOF])
            cnt_y <= 0;
        else if(m_axis_tvalid & m_axis_tready & m_axis_tuser[`EOL])
            cnt_y <= cnt_y + 1'b1;
    end

    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n)
            cnt_frame <= 0;
        else if(m_axis_tvalid & m_axis_tready & m_axis_tuser[`EOF])
            cnt_frame <= cnt_frame + 1'b1;
    end

    //--------------------------------------------------------------------------
    // tuser of the beat that moves now
    //--------------------------------------------------------------------------
    always_comb begin
        m_axis_tuser       = '0;
        m_axis_tuser[`SOL] = cnt_x == 0 && m_axis_tvalid && m_axis_tready;
        m_axis_tuser[`EOL] = line_last && m_axis_tvalid && m_axis_tready;
        m_axis_tuser[`SOF] = cnt_y == 0 && m_axis_tuser[`SOL];
        m_axis_tuser[`EOF] = frame_last && m_axis_tuser[`EOL];
    end

    //--------------------------------------------------------------------------
    // output register, enabled by i_m_axis_tready
    //--------------------------------------------------------------------------
    always @ (posedge i_pixel_clk) begin
        if(!i_pixel_rst_n) begin
            o_m_axis_tdata  <= '0;
            o_m_axis_tvalid <= 1'b0;
            o_m_axis_tuser  <= '0;
        end
        else if(i_m_axis_tready) begin
            o_m_axis_tdata  <= packed_tdata;
            o_m_axis_tvalid <= m_axis_tvalid;
            o_m_axis_tuser  <= m_axis_tuser;
        end
    end

    //--------------------------------------------------------------------------
    // pattern: value = frame + x + y + tap
    //--------------------------------------------------------------------------
    assign pixel_base = cnt_frame + PIXEL_VALUE_WIDTH'(cnt_x) + PIXEL_VALUE_WIDTH'(cnt_y);

    generate
        for(i = 0; i < PIXEL_TAP_NUM; i++) begin : gen_tap
            assign phase[i] = pixel_base + PIXEL_VALUE_WIDTH'(i);

            if(PIXEL_WIDTH == 24) begin : gen_rgb888
                //every channel is a 512-sample triangle, the channels have constant phase offsets
                assign green_phase[i] = pixel_base + 9'(171 + i);
                assign blue_phase[i]  = pixel_base + 9'(341 + i);
                assign red[i]         = phase[i][7:0]       ^ {8{phase[i][8]}};
                assign green[i]       = green_phase[i][7:0] ^ {8{green_phase[i][8]}};
                assign blue[i]        = blue_phase[i][7:0]  ^ {8{blue_phase[i][8]}};
                assign packed_tdata[i*PIXEL_WIDTH +: PIXEL_WIDTH] = reg_i_pixelformat ? {blue[i], green[i], red[i]} : 24'(phase[i][MONO_WIDTH-1:0]);
            end
            else begin : gen_gray
                assign packed_tdata[i*PIXEL_WIDTH +: PIXEL_WIDTH] = phase[i];
            end
        end
    endgenerate

endmodule
