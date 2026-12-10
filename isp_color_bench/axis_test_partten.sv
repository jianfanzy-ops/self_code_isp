module axis_test_partten #(
    parameter                                     PIXEL_WIDTH           = 24, //24 supports runtime Mono8/RGB8 selection per tap
    parameter                                     PIXEL_TAP_NUM         = 8,
    parameter                                     PIXEL_AXIS_USER_WIDTH = 4
)
(
    input  logic                                              i_pixel_clk      ,
    input  logic                                              i_pixel_rst_n    , //Active-low synchronous reset
    input  logic                                              i_trigger_mode   , //1: trigger mode, 0: continuous mode
    input  logic                                              i_trigger_pulse  , //Rising edge triggers one frame when idle
    input  logic                                              i_pixelformat    , //0: Mono8, 1: RGB8, latched between frames
    input  logic [15:0]                                       i_x_width        , //Pixels per line, a multiple of PIXEL_TAP_NUM
    input  logic [15:0]                                       i_y_height       ,
    input  logic [31:0]                                       i_line_blank     , //Line blank cycles, paused while the output beat is stalled
    input  logic [31:0]                                       i_frame_blank    , //Frame blank cycles, paused while the output beat is stalled
    output logic                                              o_m_axis_tvalid  ,
    input  logic                                              i_m_axis_tready  ,
    output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]        o_m_axis_tdata   , //RGB888 byte order: {R,G,B}
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]                  o_m_axis_tuser
);

`define SOF 0                                            //don't change
`define SOL 1                                            //don't change
`define EOL 2                                            //don't change
`define EOF 3                                            //don't change

`define i_sof i_s_axis_tuser[`SOF]                        //don't change
`define i_sol i_s_axis_tuser[`SOL]                        //don't change
`define i_eol i_s_axis_tuser[`EOL]                        //don't change
`define i_eof i_s_axis_tuser[`EOF]                        //don't change
`define i_pixel_valid (i_s_axis_tvalid & o_s_axis_tready)  //don't change

`define o_sof o_m_axis_tuser[`SOF]                        //don't change
`define o_sol o_m_axis_tuser[`SOL]                        //don't change
`define o_eol o_m_axis_tuser[`EOL]                        //don't change
`define o_eof o_m_axis_tuser[`EOF]                        //don't change
`define o_pixel_valid (o_m_axis_tvalid & i_m_axis_tready)  //don't change

    localparam PIXEL_VALUE_WIDTH = (PIXEL_WIDTH == 24) ? 9 : PIXEL_WIDTH;
    localparam BEAT_DATA_WIDTH   = PIXEL_TAP_NUM * PIXEL_WIDTH;
    localparam [15:0] TAP_STEP = 16'(PIXEL_TAP_NUM);

    logic [15:0]                    reg_i_x_width;
    logic [15:0]                    reg_i_y_height;
    logic                           reg_i_pixelformat;
    logic [15:0]                    cnt_x;
    logic [15:0]                    cnt_y;
    logic [PIXEL_VALUE_WIDTH-1:0]   cnt_frame;
    logic [31:0]                    blank_cnt;
    logic [31:0]                    blank_cnt_dec;
    logic [16:0]                    x_end_carry;
    logic [16:0]                    y_end_carry;
    logic                           line_last;
    logic                           frame_last;
    logic                           r_i_trigger_pulse;
    logic                           m_axis_tvalid;
    logic                           m_axis_tready;
    logic [PIXEL_AXIS_USER_WIDTH-1:0] m_axis_tuser;
    logic                           trigger_pulse_flag;
    wire  [PIXEL_VALUE_WIDTH-1:0]   pixel_base;
    wire  [BEAT_DATA_WIDTH-1:0]     packed_tdata;
    wire  [PIXEL_TAP_NUM-1:0] [PIXEL_VALUE_WIDTH-1:0] phase;
    wire  [PIXEL_TAP_NUM-1:0] [8:0] green_phase;
    wire  [PIXEL_TAP_NUM-1:0] [8:0] blue_phase;
    wire  [PIXEL_TAP_NUM-1:0] [7:0] red;
    wire  [PIXEL_TAP_NUM-1:0] [7:0] green;
    wire  [PIXEL_TAP_NUM-1:0] [7:0] blue;
    genvar i;

    assign m_axis_tready = i_m_axis_tready;
    assign pixel_base = cnt_frame + PIXEL_VALUE_WIDTH'(cnt_x) + PIXEL_VALUE_WIDTH'(cnt_y);

    assign x_end_carry = {(cnt_x & ~reg_i_x_width) | (TAP_STEP & (cnt_x | ~reg_i_x_width)), 1'b0};
    assign y_end_carry = {cnt_y & ~reg_i_y_height, 1'b1};
    assign line_last   = !x_end_carry[16] && ((cnt_x ^ TAP_STEP ^ x_end_carry[15:0]) == reg_i_x_width);
    assign frame_last  = !y_end_carry[16] && ((cnt_y ^ y_end_carry[15:0]) == reg_i_y_height);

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

    frame_gap_toggle #(
        .TOG_WIDTH             (33                   ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH )
    )
    u_frame_gap_toggle
    (
        .i_pixel_clk           (i_pixel_clk                 ),
        .i_pixel_rst_n         (i_pixel_rst_n               ),
        .i_toggle_signal       ({i_pixelformat,i_x_width,i_y_height}),
        .i_axis_valid_bac      (o_m_axis_tvalid             ),
        .i_axis_tuser_bac      (o_m_axis_tuser              ),
        .i_axis_valid_fro      (m_axis_tvalid               ),
        .i_axis_tuser_fro      (m_axis_tuser                ),
        .i_axis_ready          (m_axis_tready               ),
        .o_toggle_signal       ({reg_i_pixelformat,reg_i_x_width,reg_i_y_height})
    );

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
            m_axis_tvalid <= 1'b0;
        else if(blank_cnt == 0 && (i_trigger_mode == 0 || trigger_pulse_flag))
            m_axis_tvalid <= 1'b1;
        else if(i_trigger_mode == 1 && r_i_trigger_pulse == 0 && i_trigger_pulse && blank_cnt == 0) begin
            m_axis_tvalid      <= 1'b1;
            trigger_pulse_flag <= 1'b1;
        end
    end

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

    always_comb begin
        m_axis_tuser       = '0;
        m_axis_tuser[`SOL] = cnt_x == 0 && m_axis_tvalid && m_axis_tready;
        m_axis_tuser[`EOL] = line_last && m_axis_tvalid && m_axis_tready;
        m_axis_tuser[`SOF] = cnt_y == 0 && m_axis_tuser[`SOL];
        m_axis_tuser[`EOF] = frame_last && m_axis_tuser[`EOL];
    end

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

    generate
        for(i = 0; i < PIXEL_TAP_NUM; i++) begin : gen_tap
            assign phase[i] = pixel_base + PIXEL_VALUE_WIDTH'(i);

            if(PIXEL_WIDTH == 24) begin : gen_rgb888
                //Each channel uses a 512-sample triangle with constant phase offsets.
                assign green_phase[i] = pixel_base + 9'(171 + i);
                assign blue_phase[i]  = pixel_base + 9'(341 + i);
                assign red[i]   = phase[i][7:0] ^ {8{phase[i][8]}};
                assign green[i] = green_phase[i][7:0] ^ {8{green_phase[i][8]}};
                assign blue[i]  = blue_phase[i][7:0] ^ {8{blue_phase[i][8]}};
                assign packed_tdata[i * PIXEL_WIDTH +: PIXEL_WIDTH] = reg_i_pixelformat ? {red[i],green[i],blue[i]} : {16'd0,phase[i][7:0]};
            end
            else begin : gen_gray
                assign packed_tdata[i * PIXEL_WIDTH +: PIXEL_WIDTH] = phase[i];
            end
        end
    endgenerate

endmodule
