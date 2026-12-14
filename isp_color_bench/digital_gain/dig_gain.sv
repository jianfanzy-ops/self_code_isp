`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Function              :       digital gain of the pixel stream, the gain of a frame is taken at its SOF:
//                               EN_GAIN_LUT = 0: i_dig_gain, EN_GAIN_LUT = 1: gain table (param_seq_lut_isp) at i_seq_idx
// Module Name           :       dig_gain
//-------------------- Modification History -----------------------------------
//2026/12/14           v2.0     :     gain table in param_seq_lut (distributed RAM), sequence index from the top (i_seq_idx);
//                                    i_dig_gain_array / i_seq_rst / i_seq_num / i_frame_count removed
//2026/12/14           v2.1     :     EN_GAIN_LUT selects the table (was GAIN_ARRY_NUM > 1), a table of one gain allowed
//2026/12/14           v2.2     :     param_seq_lut renamed param_seq_lut_isp

module dig_gain #(
    parameter    DEVICE_VENDOR          = "Altera"    , 
    parameter    DEVICE_SERIES          = "artixuplus", 
    parameter    PIXEL_WIDTH            = 12,           
    parameter    PIXEL_TAP_NUM          = 4,            
    parameter    PIXEL_AXIS_USER_WIDTH  = 7,            
    parameter    DECIMALS_WIDTH         = 12,
    parameter	 GAIN_ARRY_NUM			= 8 ,//table size
    parameter    EN_GAIN_LUT            = 1  //1: gain table 0: i_dig_gain
)(
    input                                            	i_pixel_clk,
    input                                            	i_pixel_rst_n,
    input                                            	i_enable,        
    input  [15:0]                                       i_dig_gain      ,//EN_GAIN_LUT = 0: gain of every frame
    input  [((GAIN_ARRY_NUM > 1) ? $clog2(GAIN_ARRY_NUM) : 1)-1:0] i_seq_idx,//EN_GAIN_LUT = 1: table index of the next frame, stable before its SOF
    //gain table (EN_GAIN_LUT = 1): byte address offset, host write / readback
    input  logic                                        i_lut_wr_en     ,
    input  logic [31:0]                                 i_lut_wr_addr   ,
    input  logic [31:0]                                 i_lut_wr_din    ,
    input  logic                                        i_lut_rd_en     ,
    input  logic [31:0]                                 i_lut_rd_addr   ,
    output logic [31:0]                                 o_lut_rd_dout   ,
    output logic                                        o_lut_rd_valid  ,
 
    input  logic                                     	i_s_axis_tvalid,
    output logic                                     	o_s_axis_tready,
    input  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	i_s_axis_tdata,
    input  logic [PIXEL_AXIS_USER_WIDTH-1:0]         	i_s_axis_tuser,
    
    output logic                                     	o_m_axis_tvalid,
    input  logic                                     	i_m_axis_tready,
    output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	o_m_axis_tdata,
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]         	o_m_axis_tuser
);

`include "./../define_isp.sv"

localparam MULT_LATENCY = 4;  
localparam GAIN_WIDTH = 16;   


logic                                     transform_en;
logic [15:0]							  temp_ratio  ;
wire  [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+GAIN_WIDTH-1:0] temp_result;

logic                                     m_axis_tvalid;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m_axis_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]         m_axis_tuser;

logic                                     r0_s_axis_tvalid;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r0_s_axis_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]         r0_s_axis_tuser;

logic                                     r1_s_axis_tvalid;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r1_s_axis_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]         r1_s_axis_tuser;
 
 
logic [15:0]                              seq_gain       ;//gain at i_seq_idx (table) or i_dig_gain
logic [15:0]                              r_gain       =0;//gain of the current frame, taken at SOF

logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+GAIN_WIDTH-1:0]         shifted_result;

assign o_s_axis_tready = i_m_axis_tready;

// ============================================================================
generate
    if(EN_GAIN_LUT) begin : GEN_GAIN_LUT
        param_seq_lut_isp #(
            .SEQ_MAX          (GAIN_ARRY_NUM   ),
            .DATA_WIDTH       (16              ),
            .EN_FRAME_LUT     (0               )
        )
        u_gain_lut (
            .i_sys_clk        (i_pixel_clk     ),
            .i_sys_rst_n      (i_pixel_rst_n   ),
            .i_lut_wr_en      (i_lut_wr_en     ),
            .i_lut_wr_addr    (i_lut_wr_addr   ),
            .i_lut_wr_din     (i_lut_wr_din    ),
            .i_lut_rd_en_a    (i_lut_rd_en     ),
            .i_lut_rd_addr_a  (i_lut_rd_addr   ),
            .o_lut_rd_dout_a  (o_lut_rd_dout   ),
            .o_lut_rd_valid_a (o_lut_rd_valid  ),
            .i_lut_rd_en_b    (1'b1            ),
            .i_lut_rd_addr_b  (32'({i_seq_idx, 2'b00})),//read all the time: the next frame's gain is ready before its SOF
            .o_lut_rd_dout_b  (seq_gain        ),
            .o_lut_rd_valid_b (                )
        );
    end
    else begin : GEN_GAIN_IN
        assign seq_gain       = i_dig_gain;
        assign o_lut_rd_dout  = '0;
        assign o_lut_rd_valid = 1'b0;
    end
endgenerate

  always @ (posedge i_pixel_clk) begin
        if (`i_sof & `i_pixel_valid)
            r_gain <= seq_gain;
  end

// ============================================================================

  assign temp_ratio = r_gain;
 

// ============================================================================
syncroniser_isp #(
    .WIDTH        (1 + PIXEL_AXIS_USER_WIDTH + PIXEL_TAP_NUM * PIXEL_WIDTH),
    .SYNC_LATENCY (1)
)
u0_sync_stream (
    .i_clk        (i_pixel_clk),
    .i_in         ({i_s_axis_tvalid, i_s_axis_tuser, i_s_axis_tdata}),
    .i_condition  (i_m_axis_tready),
    .o_out        ({r0_s_axis_tvalid, r0_s_axis_tuser, r0_s_axis_tdata})
);

// ============================================================================

genvar j;
generate
    for (j = 0; j < PIXEL_TAP_NUM; j = j + 1) begin : GAIN_MULT
        multiplier_top_isp #(
            .DEVICE_VENDOR   (DEVICE_VENDOR),
            .DEVICE_SERIES   (DEVICE_SERIES),
            .WIDTH_IN_A      (PIXEL_WIDTH),
            .WIDTH_IN_B      (GAIN_WIDTH),
            .LATENCY         (MULT_LATENCY)
        )
        u_mult_gain (
            .i_clk           (i_pixel_clk),
            .i_clk_en        (i_m_axis_tready),
            .i_data_a        (r0_s_axis_tdata[j]),
            .i_data_b        (temp_ratio 	),
            .o_data_r        (temp_result[j])
        );
    end
endgenerate

// ============================================================================
syncroniser_isp #(
    .WIDTH        (1 + PIXEL_AXIS_USER_WIDTH + PIXEL_TAP_NUM * PIXEL_WIDTH),
    .SYNC_LATENCY (MULT_LATENCY)
)
u1_sync_stream (
    .i_clk        (i_pixel_clk),
    .i_in         ({r0_s_axis_tvalid, r0_s_axis_tuser, r0_s_axis_tdata}),
    .i_condition  (i_m_axis_tready),
    .o_out        ({r1_s_axis_tvalid, r1_s_axis_tuser, r1_s_axis_tdata})
);
 
               
// ============================================================================

generate
    for (genvar i = 0; i < PIXEL_TAP_NUM; i++) begin
        assign shifted_result[i] = {temp_result[i][PIXEL_WIDTH+GAIN_WIDTH-1:DECIMALS_WIDTH]};
    end
endgenerate

always @(posedge i_pixel_clk) begin
    if (i_m_axis_tready) begin
        for (int i = 0; i < PIXEL_TAP_NUM; i++) begin     
           if (shifted_result[i] >= {{(GAIN_WIDTH-1){1'b0}},1'b1,{PIXEL_WIDTH{1'b0}}})  begin
                m_axis_tdata[i] <= {(PIXEL_WIDTH){1'b1}};  
            end
            else begin
                m_axis_tdata[i] <= shifted_result[i][PIXEL_WIDTH-1:0];
            end
        end
        
        m_axis_tvalid <= r1_s_axis_tvalid;
        m_axis_tuser  <= r1_s_axis_tuser;
        
    end
end



// ============================================================================
frame_gap_toggle #(
    .TOG_WIDTH              (1),
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)
)
u_frame_gap_toggle (
    .i_pixel_clk      (i_pixel_clk		),
    .i_pixel_rst_n    (i_pixel_rst_n	),
    .i_toggle_signal  (i_enable			),
    .i_axis_valid_bac (m_axis_tvalid	),
    .i_axis_tuser_bac (m_axis_tuser		),
    .i_axis_valid_fro (i_s_axis_tvalid	),
    .i_axis_tuser_fro (i_s_axis_tuser	),
    .i_axis_ready     (i_m_axis_tready	),
    .o_toggle_signal  (transform_en		)
);

// ============================================================================
always @(posedge i_pixel_clk) begin
    if (i_m_axis_tready) begin
        if (transform_en) begin
            o_m_axis_tvalid <= m_axis_tvalid;
            o_m_axis_tdata  <= m_axis_tdata;
            o_m_axis_tuser  <= m_axis_tuser;
        end
        else begin
            o_m_axis_tvalid <= i_s_axis_tvalid;
            o_m_axis_tdata  <= i_s_axis_tdata;
            o_m_axis_tuser  <= i_s_axis_tuser;
        end
    end
end

endmodule
