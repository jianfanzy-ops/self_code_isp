module dig_gain #(
    parameter    DEVICE_VENDOR          = "Altera"    , 
    parameter    DEVICE_SERIES          = "artixuplus", 
    parameter    PIXEL_WIDTH            = 12,           
    parameter    PIXEL_TAP_NUM          = 4,            
    parameter    PIXEL_AXIS_USER_WIDTH  = 7,            
    parameter    DECIMALS_WIDTH         = 12,
    parameter	 GAIN_ARRY_NUM			= 8 ,
    parameter	 SEQ_MAX_NUM			= 8  //entries of i_frame_count
)(
    input                                            	i_pixel_clk,
    input                                            	i_pixel_rst_n,
    input                                            	i_enable,        
    input  [GAIN_ARRY_NUM-1:0][15:0]					i_dig_gain_array, 
    input                                               i_seq_rst       ,
    input  [7:0]										i_seq_num		, 
    input  [SEQ_MAX_NUM-1:0][15:0]                      i_frame_count   ,
 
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
 
 
logic [$clog2(GAIN_ARRY_NUM)-1:0]         gain_index   =0;   

logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+GAIN_WIDTH-1:0]         shifted_result;
logic [GAIN_ARRY_NUM-1:0][15:0]			  r_i_dig_gain_array;
 
logic [15:0]                              seq_frame_cnt  ;

assign o_s_axis_tready = i_m_axis_tready;

// ============================================================================
always @(posedge i_pixel_clk) begin
    if ( i_seq_rst ) begin
        gain_index <= 0;
        seq_frame_cnt  <=  'd1  ;
    end
    else if (i_m_axis_tready) begin
        if (i_s_axis_tvalid & i_s_axis_tuser[`SOF] & i_s_axis_tuser[`FIR_FRAME]) begin
            gain_index <= 0;
            seq_frame_cnt  <=  'd1  ;
        end
        else if (i_s_axis_tvalid && i_s_axis_tuser[`SOF]) begin

            if ( seq_frame_cnt < i_frame_count[gain_index] ) begin
                seq_frame_cnt  <=  seq_frame_cnt + 'd1  ;
            end
            else begin

                seq_frame_cnt  <=  'd1  ;

                if (gain_index == i_seq_num - 1) begin
                    gain_index <= 0;
                end
                else begin
                    gain_index <= gain_index + 1;
                end
            end

        end
    end
end

  always @ (posedge i_pixel_clk) begin 
        if (`i_sof & `i_pixel_valid)
		 r_i_dig_gain_array <= i_dig_gain_array;
  end

// ============================================================================

  assign temp_ratio = r_i_dig_gain_array[gain_index];
 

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
