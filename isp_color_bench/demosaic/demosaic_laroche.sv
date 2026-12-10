`timescale 1ns/1ps

module demosaic_laroche #(
    parameter PIXEL_WIDTH            = 8,
    parameter PIXEL_TAP_NUM          = 8,
    parameter PIXEL_AXIS_USER_WIDTH  = 4,
    parameter PIXEL_LINE_WIDTH_MAX   = 9344
)
(
    input                                      i_pixel_clk    ,
    input                                      i_pixel_rst_n  ,
    input                                      i_demosaic_en  ,
    input [1:0]                                i_bayer_format , // 0: rggb 1: grbg 2: bggr 3: gbrg
    input [15:0]                               i_x_width      ,
    input [15:0]                               i_y_height     ,
    
    // AXIS Input
    input                                      i_s_axis_tvalid,
    output                                     o_s_axis_tready,
    input [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] i_s_axis_tdata ,
    input [PIXEL_AXIS_USER_WIDTH-1:0]          i_s_axis_tuser ,
    
    // AXIS Output
    input                                      i_m_axis_tready,
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]   o_m_axis_tuser,
    output logic                               o_m_axis_tvalid,
    output logic [PIXEL_TAP_NUM-1:0][3*PIXEL_WIDTH-1:0] o_m_axis_tdata
);

`include "./../define_isp.sv"

// Internal signals
logic matrix_3x3_tvalid;
logic matrix_3x3_tready;
logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] matrix_3x3_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]               matrix_3x3_tuser;

logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]      matrix_3x3_new_tdata;
logic                                           matrix_3x3_rb_tvalid;
logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] matrix_3x3_rb_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]               matrix_3x3_rb_tuser;

logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] r_matrix_3x3_rb_tdata;

logic [PIXEL_AXIS_USER_WIDTH-1:0]               rb_matrix_3x3_tuser;
logic                                           rb_matrix_3x3_tvalid;

logic                                           matrix_3x3_new_tready ;	
logic                                           matrix_3x3_rb_tready  ;

logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]      r0_matrix_3x3_new_tdata;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]      r1_matrix_3x3_new_tdata;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]      r2_matrix_3x3_new_tdata;


logic g_matrix_3x3_tvalid;
logic [PIXEL_AXIS_USER_WIDTH-1:0]               g_matrix_3x3_tuser;

logic [15:0]                                    matrix_3x3_cnt_x =0;
logic [15:0]                                    matrix_3x3_cnt_y =0;

logic [15:0]                                    r_matrix_3x3_cnt_x =0;
logic [15:0]                                    r_matrix_3x3_cnt_y =0;

logic [15:0]                                    r_matrix_3x3_rb_cnt_x =0;
logic [15:0]                                    r_matrix_3x3_rb_cnt_y =0;
logic [15:0]                                    matrix_3x3_rb_cnt_x =0;
logic [15:0]                                    matrix_3x3_rb_cnt_y =0;


logic g_value_3x3_tvalid;
logic g_value_3x3_tready;
logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] g_value_3x3_tdata;
logic [PIXEL_AXIS_USER_WIDTH-1:0]               g_value_3x3_tuser;	
logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] r_g_value_3x3_tdata;

// Buffered pixel data
logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH+2-1:0] line0_data, line1_data, line2_data;
logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH+2-1:0] r_line0_data, r_line1_data, r_line2_data;

// Intermediate G values
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH + 1-1:0] g_values = 0;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r0_g_values;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r1_g_values;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r2_g_values;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r3_g_values;
// Final RGB values
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_values, g_values_out, b_values;

// Edge detection signals
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] alpha, beta;
logic [PIXEL_TAP_NUM-1:0] alpha_lt_beta, alpha_eq_beta;

logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] r_values_00 ;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] b_values_10 ;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] r_values_10 ;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] b_values_01 ;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] r_values_01 ;
logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+2-1:0] b_values_11 ;

/////////////////////////////////////////////////g 3x3 matrix //////////////////////////////////////// 
assign o_s_axis_tready = i_m_axis_tready;
matrix_3x3_gen #(
    .PIXEL_WIDTH(PIXEL_WIDTH),
    .PIXEL_TAP_NUM(PIXEL_TAP_NUM),
    .PIXEL_AXIS_USER_WIDTH(PIXEL_AXIS_USER_WIDTH),
    .PIXEL_LINE_WIDTH_MAX(PIXEL_LINE_WIDTH_MAX)
)
u_matrix_3x3_gen (
    .i_pixel_clk      (i_pixel_clk       ),
    .i_pixel_rst_n    (i_pixel_rst_n     ),
    .i_x_width        (i_x_width         ),
    .i_y_height       (i_y_height        ),
    .i_s_axis_tvalid  (i_s_axis_tvalid   ),
    .o_s_axis_tready  (matrix_3x3_tready ),
    .i_s_axis_tdata   (i_s_axis_tdata    ),
    .i_s_axis_tuser   (i_s_axis_tuser    ),
    .o_m_axis_tvalid  (matrix_3x3_tvalid ),
    .i_m_axis_tready  (matrix_3x3_tready ),
    .o_m_axis_tdata   (matrix_3x3_tdata  ),
    .o_m_axis_tuser   (matrix_3x3_tuser  )
);

  assign matrix_3x3_tready = i_m_axis_tready;
  
//1 clk
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
         if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid)	
             r_matrix_3x3_cnt_y <= 16'd0;	 
	else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)
		     r_matrix_3x3_cnt_y <= r_matrix_3x3_cnt_y + 1'b1;
    end	
  end
 
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
         if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)	
             r_matrix_3x3_cnt_x <= 16'd0;	 
	else if(matrix_3x3_tvalid)
		     r_matrix_3x3_cnt_x <= r_matrix_3x3_cnt_x + PIXEL_TAP_NUM;
    end	
  end
  
  syncroniser_isp #(
     .WIDTH        (32      ),
  	 .SYNC_LATENCY (6       )
  )
  u_delay_cnt
  (	 .i_clk        (i_pixel_clk                              ),
  	 .i_in         ({r_matrix_3x3_cnt_x,r_matrix_3x3_cnt_y}  ),
  	 .i_condition  (i_m_axis_tready                          ),
  	 .o_out        ({matrix_3x3_cnt_x,matrix_3x3_cnt_y}      )
  );
  
  
// Buffer the data lines
//1 clk
always @(posedge i_pixel_clk) begin
    if (i_m_axis_tready && matrix_3x3_tvalid)begin
        for (int i = 0; i < PIXEL_TAP_NUM; i++) begin
            // Current line (bottom row in 3x3 matrix)
            line0_data[i][0] <= matrix_3x3_tdata[i][0]; // left
            line0_data[i][1] <= matrix_3x3_tdata[i][1]; // center
            line0_data[i][2] <= matrix_3x3_tdata[i][2]; // right
            
            // Previous line (middle row in 3x3 matrix)
            line1_data[i][0] <= matrix_3x3_tdata[i][3]; // left
            line1_data[i][1] <= matrix_3x3_tdata[i][4]; // center
            line1_data[i][2] <= matrix_3x3_tdata[i][5]; // right
            
            // Line before previous (top row in 3x3 matrix)
            line2_data[i][0] <= matrix_3x3_tdata[i][6]; // left
            line2_data[i][1] <= matrix_3x3_tdata[i][7]; // center
            line2_data[i][2] <= matrix_3x3_tdata[i][8]; // right
        end
    end
end


// Calculate gradients and edge direction
//2 clk
always @(posedge i_pixel_clk) begin
    if (i_m_axis_tready) begin
        for (int i = 0; i < PIXEL_TAP_NUM; i++) begin
            // Calculate horizontal and vertical gradients
			//y a
            alpha[i] <= (line0_data[i][1] > line2_data[i][1]) ? 
                       line0_data[i][1] - line2_data[i][1] : 
                       line2_data[i][1] - line0_data[i][1];

            //x b 
            beta[i] <= (line1_data[i][0] > line1_data[i][2]) ? 
                        line1_data[i][0] - line1_data[i][2] : 
                        line1_data[i][2] - line1_data[i][0];
            
            alpha_lt_beta[i] <= (alpha[i] < beta[i]);  //a<b
            alpha_eq_beta[i] <= (alpha[i] == beta[i]); //a=b
        end
    end
end
// 2 clk
always @(posedge i_pixel_clk) begin
	if (i_m_axis_tready ) begin
		for (int i = 0; i < PIXEL_TAP_NUM; i++) begin
			r_line0_data[i] <= line0_data[i];
			r_line1_data[i] <= line1_data[i];
			r_line2_data[i] <= line2_data[i];
		end
	end
end


syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH      ),
  	 .SYNC_LATENCY (3                            )
  )
  u_delay_g_vld
  (	 .i_clk        (i_pixel_clk                              ),
  	 .i_in         ({matrix_3x3_tvalid,matrix_3x3_tuser}     ),
  	 .i_condition  (i_m_axis_tready                          ),
  	 .o_out        ({g_matrix_3x3_tvalid,g_matrix_3x3_tuser} )
  );

//3 clk

        always @(posedge i_pixel_clk) begin
			for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
				if (i_m_axis_tready && matrix_3x3_tvalid) begin
					if (!i_demosaic_en) begin
						g_values[i] <= r_line1_data[i][1]; 
					end else begin
						case (i_bayer_format)
							2'b00: begin // RGGB
								if (matrix_3x3_cnt_y[0] == 0) begin 
									if (matrix_3x3_cnt_x[0] == 0) begin 
										if (alpha_lt_beta[i])
											g_values[i] <= (r_line0_data[i][1] + r_line2_data[i][1]) >> 1;
										else if (!alpha_lt_beta[i])
											g_values[i] <= (r_line1_data[i][0] + r_line1_data[i][2]) >> 1;
										else if (alpha_eq_beta[i])
											g_values[i] <= (r_line0_data[i][1] + r_line2_data[i][1] + 
														r_line1_data[i][0] + r_line1_data[i][2]) >> 2;
										else 
											g_values[i] <= g_values[i];
									end else begin 
										g_values[i] <= r_line1_data[i][1]; 
									end
								end else begin 
									if (matrix_3x3_cnt_x[0] == 0) begin 
										g_values[i] <= r_line1_data[i][1]; 
									end else begin 
										if (alpha_lt_beta[i])
											g_values[i] <= (r_line0_data[i][1] + r_line2_data[i][1]) >> 1;
										else if ((!alpha_lt_beta[i]) && (!alpha_eq_beta[i]))
											g_values[i] <= (r_line1_data[i][0] + r_line1_data[i][2]) >> 1;
										else if (alpha_eq_beta[i])
											g_values[i] <= (r_line0_data[i][1] + r_line2_data[i][1] + 
														r_line1_data[i][0] + r_line1_data[i][2]) >> 2;
										else 
											g_values[i] <= r_line1_data[i][1];
									end
								end
							end 
							default:;
						endcase
					end
				end
			end
        end
		
		always @(posedge i_pixel_clk) begin
			for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
				r0_g_values[i] <= g_values[i];
				r1_g_values[i] <= r0_g_values[i];
				r2_g_values[i] <= r1_g_values[i];
				r3_g_values[i] <= r2_g_values[i];
			end
		end
		
 
 assign g_values_tready     = i_m_axis_tready;	
 assign g_value_3x3_tready  = i_m_axis_tready;
 
   matrix_3x3_gen #(
    .PIXEL_WIDTH(PIXEL_WIDTH),
    .PIXEL_TAP_NUM(PIXEL_TAP_NUM),
    .PIXEL_AXIS_USER_WIDTH(PIXEL_AXIS_USER_WIDTH),
    .PIXEL_LINE_WIDTH_MAX(PIXEL_LINE_WIDTH_MAX)
)
g_value_gen (
    .i_pixel_clk      (i_pixel_clk        ),
    .i_pixel_rst_n    (i_pixel_rst_n      ),
    .i_x_width        (i_x_width          ),
    .i_y_height       (i_y_height         ),
    .i_s_axis_tvalid  (g_matrix_3x3_tvalid),
    .o_s_axis_tready  (g_values_tready    ),
    .i_s_axis_tdata   (g_values           ),
    .i_s_axis_tuser   (g_matrix_3x3_tuser ),
    .o_m_axis_tvalid  (g_value_3x3_tvalid ),
    .i_m_axis_tready  (g_value_3x3_tready ),
    .o_m_axis_tdata   (r_g_value_3x3_tdata  ),
    .o_m_axis_tuser   (g_value_3x3_tuser  )
);

	
	always @(*) begin
		for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
			if(i_m_axis_tready && (matrix_3x3_cnt_y == 1) && (matrix_3x3_cnt_x >= 4'd5))begin
				g_value_3x3_tdata[i][2:0] = r_g_value_3x3_tdata[i][8:6];
				g_value_3x3_tdata[i][8:3] = r_g_value_3x3_tdata[i][8:3];
			end
			else if(i_m_axis_tready && (matrix_3x3_cnt_x == 4'd1))begin
				g_value_3x3_tdata[i][0] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][1] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][2] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][3] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][4] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][5] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][6] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][7] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][8] = r_g_value_3x3_tdata[i][7];
			end
			else if(i_m_axis_tready && (matrix_3x3_cnt_x == 4'd2))begin
				g_value_3x3_tdata[i][0] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][1] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][3] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][4] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][7] = r_g_value_3x3_tdata[i][8];				
			end
			else if(i_m_axis_tready && (matrix_3x3_cnt_x == 4'd3))begin
				g_value_3x3_tdata[i][0] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][2] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][3] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][5] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][6] = r_g_value_3x3_tdata[i][7];
				g_value_3x3_tdata[i][8] = r_g_value_3x3_tdata[i][7];
			end
			else if(i_m_axis_tready && (matrix_3x3_cnt_x == 4'd4))begin
				g_value_3x3_tdata[i][1] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][4] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][7] = r_g_value_3x3_tdata[i][8];
			end
			else if(i_m_axis_tready && (matrix_3x3_cnt_x == 4'd5))begin
				g_value_3x3_tdata[i][0] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][3] = r_g_value_3x3_tdata[i][8];
				g_value_3x3_tdata[i][6] = r_g_value_3x3_tdata[i][8];
			end
			else begin 
				g_value_3x3_tdata[i] = r_g_value_3x3_tdata[i];
			end
		end
	end

/////////////////////////////////////////////////r b 3x3 matrix //////////////////////////////////////// 
  always @(posedge i_pixel_clk) begin
	for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
		matrix_3x3_new_tdata[i] = matrix_3x3_tdata[i][4];
	end
  end
  
  
  always @(posedge i_pixel_clk) begin
	for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
		r0_matrix_3x3_new_tdata[i] <= matrix_3x3_new_tdata;
		r1_matrix_3x3_new_tdata[i] <= r0_matrix_3x3_new_tdata;
		r2_matrix_3x3_new_tdata[i] <= r1_matrix_3x3_new_tdata;
	end
  end
  
  assign matrix_3x3_new_tready    = i_m_axis_tready;	
  assign matrix_3x3_rb_tready     = i_m_axis_tready;
  
  syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH      ),
  	 .SYNC_LATENCY (3                            )
  )
  u_delay_rb_vld
  (	 .i_clk        (i_pixel_clk                              ),
  	 .i_in         ({matrix_3x3_tvalid,matrix_3x3_tuser}     ),
  	 .i_condition  (i_m_axis_tready                          ),
  	 .o_out        ({rb_matrix_3x3_tvalid,rb_matrix_3x3_tuser} )
  );
  
matrix_3x3_gen #(
    .PIXEL_WIDTH(PIXEL_WIDTH),
    .PIXEL_TAP_NUM(PIXEL_TAP_NUM),
    .PIXEL_AXIS_USER_WIDTH(PIXEL_AXIS_USER_WIDTH),
    .PIXEL_LINE_WIDTH_MAX(PIXEL_LINE_WIDTH_MAX)
)
u_matrix_3x3_rb (
    .i_pixel_clk      (i_pixel_clk       ),
    .i_pixel_rst_n    (i_pixel_rst_n     ),
    .i_x_width        (i_x_width         ),
    .i_y_height       (i_y_height        ),
    .i_s_axis_tvalid  (rb_matrix_3x3_tvalid    ),
    .o_s_axis_tready  (matrix_3x3_rb_tready    ),
    .i_s_axis_tdata   (r2_matrix_3x3_new_tdata ),
    .i_s_axis_tuser   (rb_matrix_3x3_tuser  ),
    .o_m_axis_tvalid  (matrix_3x3_rb_tvalid ),
    .i_m_axis_tready  (matrix_3x3_new_tready),
    .o_m_axis_tdata   (r_matrix_3x3_rb_tdata  ),
    .o_m_axis_tuser   (matrix_3x3_rb_tuser  )
);  
	always @(*) begin
		for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
			if(i_m_axis_tready && (matrix_3x3_cnt_y == 1) && (matrix_3x3_cnt_x >= 4'd2))begin
				matrix_3x3_rb_tdata[i][2:0] = r_matrix_3x3_rb_tdata[i][8:6];
				matrix_3x3_rb_tdata[i][8:3] = r_matrix_3x3_rb_tdata[i][8:3];
			end
			else if(i_m_axis_tready && (matrix_3x3_rb_cnt_y == 16'd479))begin
				matrix_3x3_rb_tdata[i][8:6] = r_matrix_3x3_rb_tdata[i][2:0];
				matrix_3x3_rb_tdata[i][5:0] = r_matrix_3x3_rb_tdata[i][5:0];
			end
			else if(i_m_axis_tready && ((matrix_3x3_cnt_x == 16'd1)))begin
				matrix_3x3_rb_tdata[i][0] = r_matrix_3x3_rb_tdata[i][8];
				matrix_3x3_rb_tdata[i][1] = r_matrix_3x3_rb_tdata[i][7];
				matrix_3x3_rb_tdata[i][2] = r_matrix_3x3_rb_tdata[i][8];
				matrix_3x3_rb_tdata[i][3] = r_matrix_3x3_rb_tdata[i][7];
				matrix_3x3_rb_tdata[i][4] = r_matrix_3x3_rb_tdata[i][4];
				matrix_3x3_rb_tdata[i][5] = r_matrix_3x3_rb_tdata[i][5];
				matrix_3x3_rb_tdata[i][6] = r_matrix_3x3_rb_tdata[i][8];
				matrix_3x3_rb_tdata[i][7] = r_matrix_3x3_rb_tdata[i][7];
				matrix_3x3_rb_tdata[i][8] = r_matrix_3x3_rb_tdata[i][8];
			end
			else begin 
				matrix_3x3_rb_tdata[i] = r_matrix_3x3_rb_tdata[i];
			end
		end
	end
	
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
         if(matrix_3x3_rb_tuser[`EOF] & matrix_3x3_rb_tvalid)	
             r_matrix_3x3_rb_cnt_y <= 16'd0;	 
	else if(matrix_3x3_rb_tuser[`EOL] & matrix_3x3_rb_tvalid)
		     r_matrix_3x3_rb_cnt_y <= r_matrix_3x3_rb_cnt_y + 1'b1;
    end	
  end
 
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
         if(matrix_3x3_rb_tuser[`EOL] & matrix_3x3_rb_tvalid)	
             r_matrix_3x3_rb_cnt_x <= 16'd0;	 
	else if(matrix_3x3_rb_tvalid)
		     r_matrix_3x3_rb_cnt_x <= r_matrix_3x3_rb_cnt_x + 1'b1;
    end	
  end
  
  syncroniser_isp #(
     .WIDTH        (32      ),
  	 .SYNC_LATENCY (1       )
  )
  u_delay_rb_cnt
  (	 .i_clk        (i_pixel_clk                                    ),
  	 .i_in         ({r_matrix_3x3_rb_cnt_x,r_matrix_3x3_rb_cnt_y}  ),
  	 .i_condition  (i_m_axis_tready                                ),
  	 .o_out        ({matrix_3x3_rb_cnt_x,matrix_3x3_rb_cnt_y}      )
  );
 

 always @(*) begin
		for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
			r_values_00[i] = (((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2) > 
							  ((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2)) ? 
							  ((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2) -
							  ((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2) + g_value_3x3_tdata[i][4] : 
							  g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2) -
							  ((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2));
							  
			b_values_10[i] = (((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1) >
							 ((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1)) ? 
							 ((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1) -
							 ((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1) + g_value_3x3_tdata[i][4] : 
							 g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1) -
							 ((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1));
							 
			r_values_10[i] = (((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1) >
							 ((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1)) ? 
							 ((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1) -
							 ((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1) + g_value_3x3_tdata[i][4] : 
							 g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1) - 
							 ((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1));
							 
			b_values_01[i] = (((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1) >
							 ((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1)) ? 
							 ((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1) -
							 ((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1) + g_value_3x3_tdata[i][4] : 
							 g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][1] + g_value_3x3_tdata[i][7]) >> 1) - 
							 ((matrix_3x3_rb_tdata[i][1] + matrix_3x3_rb_tdata[i][7]) >> 1));
							 
			r_values_01[i] = (((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1) >
							 ((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1)) ? 
							 ((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1) -
							 ((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1) + g_value_3x3_tdata[i][4] : 
							 g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][3] + g_value_3x3_tdata[i][5]) >> 1) -
							 ((matrix_3x3_rb_tdata[i][3] + matrix_3x3_rb_tdata[i][5]) >> 1));
							 
			b_values_11[i] = (((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2) > 
							  ((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2)) ? 
							  ((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2) -
							  ((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2) + g_value_3x3_tdata[i][4] : 
							  g_value_3x3_tdata[i][4] - (((g_value_3x3_tdata[i][0] + g_value_3x3_tdata[i][2] + 
							  g_value_3x3_tdata[i][6] + g_value_3x3_tdata[i][8]) >> 2) -
							  ((matrix_3x3_rb_tdata[i][0] + matrix_3x3_rb_tdata[i][2] + 
							  matrix_3x3_rb_tdata[i][6] + matrix_3x3_rb_tdata[i][8]) >> 2));
		end
 end

		
		always @(posedge i_pixel_clk) begin
			for (int i = 0; i < PIXEL_TAP_NUM; i=i+2)begin
				if (i_m_axis_tready) begin
					if (!i_demosaic_en) begin
						r_values[i]     <= matrix_3x3_rb_tdata[i][4];
						g_values_out[i] <= matrix_3x3_rb_tdata[i][4];
						b_values[i]     <= matrix_3x3_rb_tdata[i][4];
					end else if(matrix_3x3_rb_cnt_y == 16'd479)begin
						g_values_out[i] <= r3_g_values[i]; // Pass through G value
						b_values[i] <= 16'd255;								
						r_values[i] <= 16'd124;
					end else begin
						g_values_out[i] <= r3_g_values[i]; // Pass through G value
						
						case (i_bayer_format)
							2'b00: begin // RGGB
								if (matrix_3x3_cnt_y[0] == 0) begin 
									if (matrix_3x3_cnt_x[0] == 0) begin 
										b_values[i] <= (b_values_11[i] > 8'd255) ? 8'd255 :
										b_values_11[i];
										
										r_values[i] <= matrix_3x3_rb_tdata[i][4];		
										
									end else begin 
										b_values[i] <= (b_values_10[i] > 8'd255) ? 8'd255 :
										b_values_10[i];
										
										r_values[i] <= (r_values_10[i] > 8'd255) ? 8'd255 :
										r_values_10[i];
										
										b_values[i] <= (b_values_01[i] > 8'd255) ? 8'd255 :
										b_values_01[i];
										
										r_values[i] <= (r_values_01[i] > 8'd255) ? 8'd255 :
										r_values_01[i];
									end
								end else begin 
									if (matrix_3x3_cnt_x[0] == 0) begin 							
										b_values[i] <= (b_values_10[i] > 8'd255) ? 8'd255 :
										b_values_10[i];
										
										r_values[i] <= (r_values_10[i] > 8'd255) ? 8'd255 :
										r_values_10[i];
									end else begin 
										b_values[i] <= matrix_3x3_rb_tdata[i][4]; 
										r_values[i] <= (r_values_00[i] > 8'd255) ? 8'd255 : 
										r_values_00[i];									
									end
								end
							end
							default:;
						endcase
					end
				end
			end
        end 
		



syncroniser_isp #(
     .WIDTH        (PIXEL_AXIS_USER_WIDTH+1),
  	 .SYNC_LATENCY (1                      )
  )
  u_delay_one_stream
  (	 .i_clk        (i_pixel_clk                         ),
  	 .i_in         ({g_value_3x3_tuser,g_value_3x3_tvalid}),
  	 .i_condition  (i_m_axis_tready                     ),
  	 .o_out        ({m_axis_tuser,m_axis_tvalid}        )
  );

// Output the RGB values
always @ (posedge i_pixel_clk) begin 
    for (int i=0; i<PIXEL_TAP_NUM; i++) begin
		if(i_m_axis_tready) begin
				if(i_demosaic_en) begin 
					o_m_axis_tvalid    <= m_axis_tvalid;
					//o_m_axis_tdata[i]  <= {b_values[i], g_values_out[i], r_values[i]};
					o_m_axis_tdata[i]  <= {r_values[i], g_values_out[i], b_values[i]};
					o_m_axis_tuser     <= m_axis_tuser ;
				end 
			else 
				begin
					o_m_axis_tvalid    <= matrix_3x3_tvalid;
					o_m_axis_tdata[i]  <= {r_line1_data[i][1], 
										r_line1_data[i][1], 
										r_line1_data[i][1]};
					o_m_axis_tuser     <= matrix_3x3_tuser      ;	
				end 
		end			
    end  
end


endmodule


