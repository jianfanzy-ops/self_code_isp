////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2023/8/29 
// Module Name           :       bayer_white_balance
// Tool Versions         :       quartus2 18.1 pro & modelsim 10.6d
// Description           :       bayer_white_balance     
// Vresion 1.0           :       File Created     
// Vresion 1.0           :       new function   
//-------------------- Modification History -----------------------------------
//2023/8/29            v1.0     :     File Created                   	zhouyang 
//2023/9/6             v2.0     :     Add roi mode                   	zhouyang 
//2023/9/6             v2.0     :     Optimized statistical strategy 	zhouyang 
//2023/12/23           v2.1     :     Optimized any_absolute_value   	zhouyang
//2025/3/6             v3.0	    :     change to axi_stream interface 	zhouyang
//2026/7/06            v1.0     :     add One tap                    	zhouyang  
`timescale 1ns/1ps
module bayer_white_balance_sum
#(
     parameter    DEVICE_VENDOR          = "Xilinx"     ,//Anlu,Altera,Xilinx
     parameter    DEVICE_SERIES          = "artixuplus" ,//artixuplus
     parameter    PIXEL_WIDTH            = 10         ,
     parameter    PIXEL_TAP_NUM          = 4          ,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 5120       ,
	 parameter    PIXEL_AXIS_USER_WIDTH  = 4          ,
     parameter    DECIMALS_WIDTH         = 8
)
(  
     input                                        i_pixel_clk	              ,//    
     input                                        i_pixel_rst_n               ,//
     input                                        i_s_axis_tvalid             ,//
     output                                       o_s_axis_tready             ,//
     input  [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  i_s_axis_tdata              ,//
     input  [PIXEL_AXIS_USER_WIDTH-1:0]           i_s_axis_tuser              ,//
     input                                        i_m_axis_tready             ,//	
     input                     	                  i_wb_update_out             ,	 
	 input  [1:0]              	                  i_bayer_mode                ,//0: rggb 1: grbg 2: bggr 3: gbrg
	 input  [PIXEL_WIDTH - 1 : 0]                 i_threshold_value_min       ,// 
	 input  [PIXEL_WIDTH - 1 : 0]                 i_threshold_value_max       ,//  
	 input  [DECIMALS_WIDTH  : 0]                 i_color_deviation_percentage,//DECIMALS_WIDTH = 10
     input  [15:0]                                i_roi_x                     ,//region of interest Start x_coordinate 
     input  [15:0]                                i_roi_x_width               ,//  
     input  [15:0]                                i_roi_y                     ,   
     input  [15:0]                                i_roi_y_height              ,   
	 input  [15:0]                                i_x_max                     ,
     input  [15:0]                                i_y_max                     ,                        					   
	 output logic [9:0][31:0]                     o_sum_r                   =0,//0:8 : from left to right,top to bottom  [9]:roi
     output logic [9:0][31:0]                     o_sum_g                   =0,
     output logic [9:0][31:0]                     o_sum_b                   =0,	                                      
     output logic [9:0][31:0]                     o_num_color_deviation     =0,
     output logic [9:0][31:0]                     o_num_too_dark            =0,
     output logic [9:0][31:0]                     o_num_too_bright          =0,
	 output logic [9:0][31:0]                     o_num_valid               =0 	  
);

  `include "./../define_isp.sv"

  localparam DIVIDER_LATENCY = PIXEL_WIDTH + DECIMALS_WIDTH;//don't change

//fuction-----------------------
  function logic [PIXEL_WIDTH - 1 : 0] absolute_value (input [PIXEL_WIDTH - 1 : 0] a , b);
	     if(a >= b)
	         return a - b;
	else     return b - a;
  endfunction 

  function logic [PIXEL_WIDTH - 1 : 0] big_one (input [PIXEL_WIDTH - 1 : 0] a , b);
         if((a == 0) && (b == 0))
		    return {PIXEL_WIDTH{1'b1}};
	else if(a >= b)
	         return a;
	else     return b;
  endfunction 

////////////////////////////////////////////////////////////////////////////////
  logic [2:0]  frame_rst_shift=0;
  logic        frame_rst_n;
  
  logic [15:0] roi_x       ;
  logic [15:0] roi_x_width ;
  logic [15:0] roi_y       ;
  logic [15:0] roi_y_height;
  
  logic [15:0] cnt_x       ;
  logic [15:0] cnt_y       ;
  logic [15:0] r0_cnt_x    ;
  logic [15:0] r0_cnt_y    ;
  
  logic [15:0] x_quotient  ;
  logic [15:0] y_quotient  ;
  
  
  logic [ 8:0] block_en    ;
  logic [ 8:0] r0_block_en ;
  logic        roi_en      ;
  logic        r0_roi_en   ;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  r_s_axis_tdata  ;
  logic                                       r_s_axis_tvalid ;
  logic          [PIXEL_AXIS_USER_WIDTH-1:0]  r_s_axis_tuser  ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  r0_s_axis_tdata ;
  logic                                       r0_s_axis_tvalid;
  logic          [PIXEL_AXIS_USER_WIDTH-1:0]  r0_s_axis_tuser ;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]                         ago_line_video_data;      
  logic [PIXEL_TAP_NUM/2-1:0][3:0][PIXEL_WIDTH-1:0]                  bayer_matrix       ;
  logic [PIXEL_TAP_NUM/2-1:0][3:0][PIXEL_WIDTH-1:0]                  r0_bayer_matrix    ;
  logic [PIXEL_TAP_NUM/2-1:0][3:0][PIXEL_WIDTH-1:0]                  r1_bayer_matrix    ;
  logic [PIXEL_TAP_NUM/2-1:0][3:0][PIXEL_WIDTH-1:0]                  r2_bayer_matrix    ;
  
  logic [PIXEL_TAP_NUM/2-1:0][PIXEL_WIDTH:0]                         bayer_matrix_avg_g        =0;
  logic [PIXEL_TAP_NUM/2-1:0][2:0][PIXEL_WIDTH-1:0]                  any_absolute_value        =0;
  logic [PIXEL_TAP_NUM/2-1:0][2:0][PIXEL_WIDTH-1:0]                  any_big_one_value         =0;
  logic [PIXEL_TAP_NUM/2-1:0][2:0][PIXEL_WIDTH + DECIMALS_WIDTH-1:0] any_distance_percent_value  ;
  logic [PIXEL_TAP_NUM/2-1:0][2:0]                                   any_distance_percent_flag =0;
  logic [PIXEL_TAP_NUM/2-1:0]                                        color_deviation_flag      =0;
  logic [PIXEL_TAP_NUM/2-1:0]                                        too_dark_flag             =0; 
  logic [PIXEL_TAP_NUM/2-1:0]                                        too_bright_flag           =0; 
  logic [PIXEL_TAP_NUM/2-1:0]                                        to_cnt_valid              =0; 
  
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             sum_r                     =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             sum_g                     =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             sum_b                     =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             num_color_deviation       =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             num_too_dark              =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             num_too_bright            =0;
  logic [9:0][PIXEL_TAP_NUM/2-1:0][31:0]                             num_valid                 =0;
  





//main code------------------------------------------------------   
  always @ (posedge i_pixel_clk)begin 
         if(`i_sof & `i_pixel_valid) begin 
             roi_x        <= i_roi_x       ;
             roi_x_width  <= i_roi_x_width ;
             roi_y        <= i_roi_y       ;
             roi_y_height <= i_roi_y_height;
		 end  
  end  

  assign o_s_axis_tready = i_m_axis_tready;

//counter
  always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tuser[`SOL] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_x <= 0; 
	else if(r_s_axis_tvalid & i_m_axis_tready)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM;
  end	
	
  always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_y <= 0; 
	else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid & i_m_axis_tready)
		     cnt_y <= cnt_y + 1'b1;
  end


  divider_top_isp #(
     .DEVICE_VENDOR   (DEVICE_VENDOR ),
     .DEVICE_SERIES   (DEVICE_VENDOR ),
     .WIDTH_NUMER     (16            ),
     .WIDTH_DENOM     (2             ),
     .LATENCY         (16            ) 
  )                                
  u_x_div_3                   
  (                                
     .i_clk           (i_pixel_clk   ),
     .i_rst_n         (i_pixel_rst_n ),
     .i_clk_en        (1'b1          ),
     .i_data_n        (i_x_max       ),
     .i_data_d        (3             ),
     .o_div_out       (x_quotient    ),
     .o_remainder     (              )                    
  ); 

  divider_top_isp #(
     .DEVICE_VENDOR   (DEVICE_VENDOR ),
     .DEVICE_SERIES   (DEVICE_VENDOR ),
     .WIDTH_NUMER     (16            ),
     .WIDTH_DENOM     (2             ),
     .LATENCY         (16            ) 
  )                                
  u_y_div_3             
  (                                
     .i_clk           (i_pixel_clk   ),
     .i_rst_n         (i_pixel_rst_n ),
     .i_clk_en        (1'b1          ),
     .i_data_n        (i_y_max       ),
     .i_data_d        (3             ),
     .o_div_out       (y_quotient    ),
     .o_remainder     (              )                    
  ); 

  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= 0 && cnt_x < x_quotient && cnt_y >= 0 && cnt_y < y_quotient)
            block_en[0] <= 1'b1;
      else  block_en[0] <= 1'b0;
    end	
  end
  
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= x_quotient && cnt_x < {x_quotient[14:0],1'b0} && cnt_y < y_quotient)
            block_en[1] <= 1'b1;
    else    block_en[1] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= {x_quotient[14:0],1'b0} && cnt_y < y_quotient)
            block_en[2] <= 1'b1;
    else    block_en[2] <= 1'b0;
    end		
  end	

  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x < x_quotient && cnt_y >= y_quotient && cnt_y < {y_quotient[14:0],1'b0})
            block_en[3] <= 1'b1;
    else    block_en[3] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= x_quotient && cnt_x < {x_quotient[14:0],1'b0} && cnt_y >= y_quotient && cnt_y < {y_quotient[14:0],1'b0})
            block_en[4] <= 1'b1;
    else    block_en[4] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= {x_quotient[14:0],1'b0} && cnt_y >= y_quotient && cnt_y < {y_quotient[14:0],1'b0})
            block_en[5] <= 1'b1;
    else    block_en[5] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x < x_quotient && cnt_y >= {y_quotient[14:0],1'b0})
            block_en[6] <= 1'b1;
    else    block_en[6] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= x_quotient && cnt_x < {x_quotient[14:0],1'b0} && cnt_y >= {y_quotient[14:0],1'b0})
            block_en[7] <= 1'b1;
    else    block_en[7] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= {x_quotient[14:0],1'b0} && cnt_y >= {y_quotient[14:0],1'b0})
            block_en[8] <= 1'b1;
    else    block_en[8] <= 1'b0;
    end		
  end
  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin   
         if(r_s_axis_tvalid && cnt_y[0] && cnt_x >= roi_x && cnt_x < roi_x + roi_x_width && cnt_y >= roi_y && cnt_y < roi_y + roi_y_height)
            roi_en <= 1'b1;
    else    roi_en <= 1'b0;
    end	
  end
  
//frame reset fifo 
  always @ (posedge i_pixel_clk) begin
		 frame_rst_shift <= {frame_rst_shift[1:0],(`i_sof & `i_pixel_valid)};
  end	 
  
  assign frame_rst_n = ~(|frame_rst_shift);

syncroniser_isp #(
     .WIDTH        (PIXEL_WIDTH * PIXEL_TAP_NUM + 1+PIXEL_AXIS_USER_WIDTH),
	 .SYNC_LATENCY (5 )
)
u_sync_stream
(	 .i_clk        (i_pixel_clk                     ),
	 .i_in         ({i_s_axis_tvalid,i_s_axis_tdata,i_s_axis_tuser}),
	 .i_condition  (i_m_axis_tready                 ),
	 .o_out        ({r_s_axis_tvalid,r_s_axis_tdata,r_s_axis_tuser})
);

 
fifo_top_isp #(
    .FIFO_MODE   ("FWFT"                          ),//or "FWFT" "STANDARD"
	.DATA_WIDTH	 (PIXEL_WIDTH * PIXEL_TAP_NUM     ),
	.ADDR_WIDTH	 ($clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM))
)
u_line_fifo
(
	.i_wr_clk     (i_pixel_clk                      ),
	.i_wr_rst_n   (frame_rst_n      				),	
	.i_wr_en      (r_s_axis_tvalid & i_m_axis_tready),
	.i_wr_data    (r_s_axis_tdata                   ),
	.o_wr_full    (                                 ),
	.i_rd_clk     (i_pixel_clk                      ),
	.i_rd_rst_n   (frame_rst_n      				),
	.i_rd_en      (r_s_axis_tvalid & i_m_axis_tready & (|cnt_y)),//cnt_y > 0
	.o_rd_data    (ago_line_video_data              ),
	.o_rd_empty   (                                 )
);
 
 
 

// x0 x1
// x1 x3      
 always @ (*) begin
  for(int i = 0; i < PIXEL_TAP_NUM/2; i++) begin   
	 bayer_matrix[i][0] = ago_line_video_data[i*2];
	 bayer_matrix[i][1] = ago_line_video_data[i*2+1];
	 bayer_matrix[i][2] = r_s_axis_tdata     [i*2];
	 bayer_matrix[i][3] = r_s_axis_tdata     [i*2+1]; 
    end	
  end	
  
  always @ (posedge i_pixel_clk) begin 
         if(o_s_axis_tready)
             r0_bayer_matrix <= bayer_matrix;
  end
  

/*  always @ (*) 
  begin 
  for(i = 0; i < PIXEL_TAP_NUM/2; i++)
    begin 	     
	 r1_pixel_data[i][1] = r_ago_line_video_data[3 + DIVIDER_LATENCY][2 * (i+1) *  PIXEL_WIDTH - 1 -: PIXEL_WIDTH];
	 r1_pixel_data[i][0] = r_ago_line_video_data[3 + DIVIDER_LATENCY][2 * (i+1) *  PIXEL_WIDTH - PIXEL_WIDTH-1 -: PIXEL_WIDTH];
	 r1_pixel_data[i][3] = r_s_axis_tdata[4 + DIVIDER_LATENCY][2 * (i+1) * PIXEL_WIDTH - 1 -: PIXEL_WIDTH];
	 r1_pixel_data[i][2] = r_s_axis_tdata[4 + DIVIDER_LATENCY][2 * (i+1) * PIXEL_WIDTH - PIXEL_WIDTH-1 -: PIXEL_WIDTH];	 
    end	
  end  

*/
  
//delay 1	
  always @ (posedge i_pixel_clk) begin         
    for(int i = 0; i < PIXEL_TAP_NUM/2; i++) begin          
         if(cnt_y[0] & r_s_axis_tvalid & i_m_axis_tready) begin      
		   case(i_bayer_mode)
		     2'd0 : bayer_matrix_avg_g[i] <= (bayer_matrix[i][1] + bayer_matrix[i][2])>>1'b1;//RGGB                
		     2'd1 : bayer_matrix_avg_g[i] <= (bayer_matrix[i][0] + bayer_matrix[i][3])>>1'b1;//GRBG                       
		     2'd2 : bayer_matrix_avg_g[i] <= (bayer_matrix[i][1] + bayer_matrix[i][2])>>1'b1;//BGGR                   
		     2'd3 : bayer_matrix_avg_g[i] <= (bayer_matrix[i][0] + bayer_matrix[i][3])>>1'b1;//GBRG    
           endcase				  
         end
    end
  end 
  
//delay 2	
  always @ (posedge i_pixel_clk)begin          
    for(int i = 0; i < PIXEL_TAP_NUM/2; i++) begin          
         if(r0_cnt_y[0] & r0_s_axis_tvalid & i_m_axis_tready) begin      
		     case(i_bayer_mode)
		        2'd0 : begin //RGGB
                         any_absolute_value[i][0] <= absolute_value(r0_bayer_matrix[i][0],bayer_matrix_avg_g[i]);
                         any_absolute_value[i][1] <= absolute_value(r0_bayer_matrix[i][0],r0_bayer_matrix[i][3]);
		                 any_absolute_value[i][2] <= absolute_value(bayer_matrix_avg_g[i],r0_bayer_matrix[i][3]);
                         		                               
                         any_big_one_value [i][0] <= big_one(r0_bayer_matrix[i][0],bayer_matrix_avg_g[i]);
                         any_big_one_value [i][1] <= big_one(r0_bayer_matrix[i][0],r0_bayer_matrix[i][3]);
		                 any_big_one_value [i][2] <= big_one(bayer_matrix_avg_g[i],r0_bayer_matrix[i][3]);
		              end
		        2'd1 : begin //GRBG
                         any_absolute_value[i][0] <= absolute_value(r0_bayer_matrix[i][1],bayer_matrix_avg_g[i]);
                         any_absolute_value[i][1] <= absolute_value(r0_bayer_matrix[i][1],r0_bayer_matrix[i][2]);
		                 any_absolute_value[i][2] <= absolute_value(bayer_matrix_avg_g[i],r0_bayer_matrix[i][2]);
                         		                               
                         any_big_one_value [i][0] <= big_one(r0_bayer_matrix[i][1],bayer_matrix_avg_g[i]);
                         any_big_one_value [i][1] <= big_one(r0_bayer_matrix[i][1],r0_bayer_matrix[i][2]);
		                 any_big_one_value [i][2] <= big_one(bayer_matrix_avg_g[i],r0_bayer_matrix[i][2]);
		              end
		        2'd2 : begin //BGGR
                         any_absolute_value[i][0] <= absolute_value(r0_bayer_matrix[i][3],bayer_matrix_avg_g[i]);
                         any_absolute_value[i][1] <= absolute_value(r0_bayer_matrix[i][0],r0_bayer_matrix[i][3]);
		                 any_absolute_value[i][2] <= absolute_value(bayer_matrix_avg_g[i],r0_bayer_matrix[i][0]);
                         		                               
                         any_big_one_value [i][0] <= big_one(r0_bayer_matrix[i][3],bayer_matrix_avg_g[i]);
                         any_big_one_value [i][1] <= big_one(r0_bayer_matrix[i][0],r0_bayer_matrix[i][3]);
		                 any_big_one_value [i][2] <= big_one(bayer_matrix_avg_g[i],r0_bayer_matrix[i][0]);
		              end
		        2'd3 : begin //GBRG
                         any_absolute_value[i][0] <= absolute_value(r0_bayer_matrix[i][2],bayer_matrix_avg_g[i]);
                         any_absolute_value[i][1] <= absolute_value(r0_bayer_matrix[i][2],r0_bayer_matrix[i][1]);
		                 any_absolute_value[i][2] <= absolute_value(bayer_matrix_avg_g[i],r0_bayer_matrix[i][1]);
                         		                               
                         any_big_one_value [i][0] <= big_one(r0_bayer_matrix[i][2],bayer_matrix_avg_g[i]);
                         any_big_one_value [i][1] <= big_one(r0_bayer_matrix[i][2],r0_bayer_matrix[i][1]);
		                 any_big_one_value [i][2] <= big_one(bayer_matrix_avg_g[i],r0_bayer_matrix[i][1]);
		              end
             endcase				  
         end
    end		 	 
  end	
  //delay 2 + DIVIDER_LATENCY  
  genvar k,l;
  generate  
     for(l = 0; l < PIXEL_TAP_NUM/2; l++) begin : lpm_divide_distance_percent_for1  
        for(k = 0; k < 3; k++) begin : lpm_divide_distance_percent_for2 	 
		 divider_top_isp #(
          .DEVICE_VENDOR   (DEVICE_VENDOR               ),
          .DEVICE_SERIES   (DEVICE_VENDOR               ),
          .WIDTH_NUMER     (PIXEL_WIDTH + DECIMALS_WIDTH),
          .WIDTH_DENOM     (PIXEL_WIDTH                 ),
	      .LATENCY         (DIVIDER_LATENCY             ) 
         )
		 u_divider_top_isp
         (
	      .i_clk           (i_pixel_clk                 ),
	      .i_rst_n         (i_pixel_rst_n               ),
	      .i_clk_en        (i_m_axis_tready             ),
	      .i_data_n        ({any_absolute_value[l][k],{DECIMALS_WIDTH{1'b0}}}),
	      .i_data_d        (any_big_one_value[l][k]         ),
	      .o_div_out       (any_distance_percent_value[l][k]),
	      .o_remainder     (                                )                    
         ); 
        end
     end
  endgenerate 
  
 
  
//delay 3 + DIVIDER_LATENCY 
  always @ (posedge i_pixel_clk) begin
     for(int i = 0; i < PIXEL_TAP_NUM/2; i++) begin    
        for(int j = 0; j < 3; j++) begin  
		 if(i_m_axis_tready) begin 
			if(any_distance_percent_value[i][j] > i_color_deviation_percentage)
				any_distance_percent_flag[i][j] <= 1'b1;
			else 
				any_distance_percent_flag[i][j] <= 1'b0;
         end				
		end 
     end
  end	 
  
//delay 4 + DIVIDER_LATENCY 
//color_deviation  	
  always @ (posedge i_pixel_clk) begin 
    for(int i = 0; i < PIXEL_TAP_NUM/2; i++)begin  
		 if(i_m_axis_tready) begin 
            if(|any_distance_percent_flag[i])
		       color_deviation_flag[i] <= 1'b1;
	        else    
		       color_deviation_flag[i] <= 1'b0;	
         end			   
    end	
  end		

  syncroniser_isp #(
     .WIDTH        ((PIXEL_TAP_NUM/2)*4*PIXEL_WIDTH),
  	 .SYNC_LATENCY (2+DIVIDER_LATENCY)
  )
  u_sync_r_bayer_matrix
  (	 .i_clk        (i_pixel_clk     ),
  	 .i_in         (r0_bayer_matrix ),
  	 .i_condition  (i_m_axis_tready ),
  	 .o_out        (r1_bayer_matrix )
  );
	
//too_bright too_dark
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
	  for(int i = 0; i < PIXEL_TAP_NUM/2; i++)begin  
			 if(r1_bayer_matrix[i][0] > i_threshold_value_max && 
				r1_bayer_matrix[i][1] > i_threshold_value_max && 
				r1_bayer_matrix[i][2] > i_threshold_value_max && 
				r1_bayer_matrix[i][3] > i_threshold_value_max)
				begin 
				too_dark_flag  [i] <= 1'b0;
				too_bright_flag[i] <= 1'b1;
				to_cnt_valid   [i] <= 1'b0;       
				end
		else if(r1_bayer_matrix[i][0] < i_threshold_value_min && 
				r1_bayer_matrix[i][1] < i_threshold_value_min && 
				r1_bayer_matrix[i][2] < i_threshold_value_min && 
				r1_bayer_matrix[i][3] < i_threshold_value_min)
				begin 
				too_dark_flag  [i] <= 1'b1;
				too_bright_flag[i] <= 1'b0;
				to_cnt_valid   [i] <= 1'b0;       
				end
		else begin 
				too_dark_flag  [i] <= 1'b0;
				too_bright_flag[i] <= 1'b0;
				to_cnt_valid   [i] <= 1'b1;       
				end	
			end	
	  end		
  end	

  syncroniser_isp #(
     .WIDTH        (10               ),
  	 .SYNC_LATENCY (3+DIVIDER_LATENCY)
  )
  u_sync_r0_block_en
  (	 .i_clk        (i_pixel_clk      ),
  	 .i_in         ({roi_en,block_en}),
  	 .i_condition  (i_m_axis_tready  ),
  	 .o_out        ({r0_roi_en,r0_block_en})
  );	
  
  always @ (posedge i_pixel_clk) begin       
    for(int i=0; i<9;i++) begin
      for(int j=0; j<PIXEL_TAP_NUM/2; j++)begin  	
	    if(~frame_rst_n) begin	   
			 num_color_deviation[i][j] <= 'd0;
			 num_too_dark       [i][j] <= 'd0;
			 num_too_bright     [i][j] <= 'd0;
			 num_valid          [i][j] <= 'd0;		 
        end else if(i_m_axis_tready & r0_block_en[i]) begin 
		     if(color_deviation_flag[j])
			 begin 			 
			   num_color_deviation[i][j] <= num_color_deviation [i][j]+ 1'b1;
			   num_too_dark       [i][j] <= num_too_dark        [i][j]      ;
			   num_too_bright     [i][j] <= num_too_bright      [i][j]      ;
			   num_valid          [i][j] <= num_valid           [i][j]      ;
		     end
		else if(too_dark_flag[j])
			 begin 			 
			   num_color_deviation[i][j] <= num_color_deviation[i][j]       ; 
			   num_too_dark       [i][j] <= num_too_dark       [i][j] + 1'b1;
			   num_too_bright     [i][j] <= num_too_bright     [i][j]       ;
			   num_valid          [i][j] <= num_valid          [i][j]       ;
		     end		 
		else if(too_bright_flag[j])
			 begin 			 
			   num_color_deviation[i][j] <= num_color_deviation[i][j]       ;
			   num_too_dark       [i][j] <= num_too_dark       [i][j]       ;
			   num_too_bright     [i][j] <= num_too_bright     [i][j] + 1'b1;
			   num_valid          [i][j] <= num_valid          [i][j]       ;
		     end
		else if(to_cnt_valid)
			 begin 		 
			   num_color_deviation[i][j] <= num_color_deviation[i][j]       ;
			   num_too_dark       [i][j] <= num_too_dark       [i][j]       ;
			   num_too_bright     [i][j] <= num_too_bright     [i][j]       ;
			   num_valid          [i][j] <= num_valid          [i][j] + 1'b1;
		     end		 		 
         end  		 
       end
    end
  end

  syncroniser_isp #(
     .WIDTH        ((PIXEL_TAP_NUM/2)*4*PIXEL_WIDTH),
  	 .SYNC_LATENCY (1)
  )
  u_sync_r2_bayer_matrix
  (	 .i_clk        (i_pixel_clk     ),
  	 .i_in         (r1_bayer_matrix ),
  	 .i_condition  (i_m_axis_tready ),
  	 .o_out        (r2_bayer_matrix )
  );

  always @ (posedge i_pixel_clk) begin 
    for(int i=0; i<9;i++) begin
      for(int j=0; j<PIXEL_TAP_NUM/2;j++) begin
	  	if(~frame_rst_n)begin	
		  	 sum_r <= 'd0;
			 sum_g <= 'd0;
			 sum_b <= 'd0; 		 
        end else if(i_m_axis_tready & r0_block_en[i] & to_cnt_valid[j] & (~color_deviation_flag[j])) begin
			case(i_bayer_mode)
		     2'd0: begin //RGGB
			         sum_r[i][j] <= sum_r[i][j] + r2_bayer_matrix[j][0]; 
	 		         sum_g[i][j] <= sum_g[i][j] + r2_bayer_matrix[j][1] + r2_bayer_matrix[j][2]; 
           		     sum_b[i][j] <= sum_b[i][j] + r2_bayer_matrix[j][3];
				   end
		     2'd1: begin //GRBG
			         sum_r[i][j] <= sum_r[i][j] + r2_bayer_matrix[j][1]; 
	 		         sum_g[i][j] <= sum_g[i][j] + r2_bayer_matrix[j][0] + r2_bayer_matrix[j][3]; 
           		     sum_b[i][j] <= sum_b[i][j] + r2_bayer_matrix[j][2];
				   end
		     2'd2: begin //BGGR
			         sum_r[i][j] <= sum_r[i][j] + r2_bayer_matrix[j][3]; 
	 		         sum_g[i][j] <= sum_g[i][j] + r2_bayer_matrix[j][1] + r2_bayer_matrix[j][2]; 
           		     sum_b[i][j] <= sum_b[i][j] + r2_bayer_matrix[j][0];
				   end
		     2'd3: begin //GBRG
			         sum_r[i][j] <= sum_r[i][j] + r2_bayer_matrix[j][2]; 
	 		         sum_g[i][j] <= sum_g[i][j] + r2_bayer_matrix[j][0] + r2_bayer_matrix[j][3]; 
           		     sum_b[i][j] <= sum_b[i][j] + r2_bayer_matrix[j][1];
				   end				   
			endcase	   
		end
      end
    end
  end
 
  
 
//roi	
  always @ (posedge i_pixel_clk) begin
    for(int i=0; i<PIXEL_TAP_NUM/2; i++) begin 	
	    if(~frame_rst_n) begin	   
			   num_color_deviation[9][i] <= 'd0;
			   num_too_dark       [9][i] <= 'd0;
			   num_too_bright     [9][i] <= 'd0;
			   num_valid          [9][i] <= 'd0;		 
        end 
    else if(i_m_axis_tready & r0_roi_en) begin 
		     if(color_deviation_flag[i])
			 begin 			 
			   num_color_deviation[9][i] <= num_color_deviation[9][i] + 1'b1;
			   num_too_dark       [9][i] <= num_too_dark       [9][i]       ;
			   num_too_bright     [9][i] <= num_too_bright     [9][i]       ;
			   num_valid          [9][i] <= num_valid          [9][i]       ;
		     end                                                  
		else if(too_dark_flag[i])                                    
			 begin 			                                      
			   num_color_deviation[9][i] <= num_color_deviation[9][i]       ;
			   num_too_dark       [9][i] <= num_too_dark       [9][i] + 1'b1;
			   num_too_bright     [9][i] <= num_too_bright     [9][i]       ;
			   num_valid          [9][i] <= num_valid          [9][i]       ;
		     end		                                      
		else if(too_bright_flag[i])                              
			 begin 			                                  
			   num_color_deviation[9][i] <= num_color_deviation[9][i]       ;
			   num_too_dark       [9][i] <= num_too_dark       [9][i]       ;
			   num_too_bright     [9][i] <= num_too_bright     [9][i] + 1'b1;
			   num_valid          [9][i] <= num_valid          [9][i]       ;
		     end                                              
		else if(to_cnt_valid[i])                                                 
			 begin 			                                  
			   num_color_deviation[9][i] <= num_color_deviation[9][i]       ;
			   num_too_dark       [9][i] <= num_too_dark       [9][i]       ;
			   num_too_bright     [9][i] <= num_too_bright     [9][i]       ;
			   num_valid          [9][i] <= num_valid          [9][i] + 1'b1;
		     end		 		 
         end  		 
    end
  end

  always @ (posedge i_pixel_clk) begin       
    for(int i=0; i<PIXEL_TAP_NUM/2; i++) begin  	
	    if(~frame_rst_n) begin	   
			 sum_r[9][i] <= 'd0;
			 sum_g[9][i] <= 'd0;
			 sum_b[9][i] <= 'd0; 		 
        end 
    else if(i_m_axis_tready & r0_roi_en & to_cnt_valid[i] & (~color_deviation_flag[i])) 
	     begin 
		     case(i_bayer_mode)
		     2'd0: begin //RGGB
			         sum_r[9][i] <= sum_r[9][i] + r2_bayer_matrix[i][0]; 
	 		         sum_g[9][i] <= sum_g[9][i] + r2_bayer_matrix[i][1] + r2_bayer_matrix[i][2]; 
           		     sum_b[9][i] <= sum_b[9][i] + r2_bayer_matrix[i][3];
				   end                                                      
		     2'd1: begin //GRBG                                             
			         sum_r[9][i] <= sum_r[9][i] + r2_bayer_matrix[i][1]; 
	 		         sum_g[9][i] <= sum_g[9][i] + r2_bayer_matrix[i][0] + r2_bayer_matrix[i][3]; 
           		     sum_b[9][i] <= sum_b[9][i] + r2_bayer_matrix[i][2];
				   end                                                      
		     2'd2: begin //BGGR                                             
			         sum_r[9][i] <= sum_r[9][i] + r2_bayer_matrix[i][3]; 
	 		         sum_g[9][i] <= sum_g[9][i] + r2_bayer_matrix[i][1] + r2_bayer_matrix[i][2]; 
           		     sum_b[9][i] <= sum_b[9][i] + r2_bayer_matrix[i][0];
				   end                                                      
		     2'd3: begin //GBRG                                             
			         sum_r[9][i] <= sum_r[9][i] + r2_bayer_matrix[i][2]; 
	 		         sum_g[9][i] <= sum_g[9][i] + r2_bayer_matrix[i][0] + r2_bayer_matrix[i][3]; 
           		     sum_b[9][i] <= sum_b[9][i] + r2_bayer_matrix[i][1];
				   end				   
			endcase	   
		 end
     end
  end

											   
logic [9:0][31:0] result_sum_r                =0;               
logic [9:0][31:0] result_sum_g                =0;               	
logic [9:0][31:0] result_sum_b                =0;               	
logic [9:0][31:0] result_num_color_deviation  =0;	
logic [9:0][31:0] result_num_too_dark         =0;	
logic [9:0][31:0] result_num_too_bright       =0;	
logic [9:0][31:0] result_num_valid            =0;	
	


generate 
if(PIXEL_TAP_NUM == 2) begin 
  always @ (posedge i_pixel_clk) begin 
    for(int i=0; i<10;i++)
    begin
         if(`i_sof & `i_pixel_valid)
         begin 
             result_num_color_deviation[i] <= num_color_deviation[i] ;
             result_num_too_dark       [i] <= num_too_dark       [i] ;
             result_num_too_bright     [i] <= num_too_bright     [i] ;
             result_num_valid          [i] <= num_valid          [i] ;
			 result_sum_r              [i] <= sum_r[i] ;
			 result_sum_g              [i] <= sum_g[i] ;		 
			 result_sum_b              [i] <= sum_b[i] ;	
         end
    end  
  end
end	
else if(PIXEL_TAP_NUM == 4) begin :  PIXEL_TAP_NUMIS4

     logic [9:0][31:0] r0_sum_r                =0;               
     logic [9:0][31:0] r0_sum_g                =0;               	
     logic [9:0][31:0] r0_sum_b                =0;               	
     logic [9:0][31:0] r0_num_color_deviation  =0;	
     logic [9:0][31:0] r0_num_too_dark         =0;	
     logic [9:0][31:0] r0_num_too_bright       =0;	
     logic [9:0][31:0] r0_num_valid            =0;	                           

     always @ (posedge i_pixel_clk) begin 
	   for(int i=0; i<10;i++) begin 
	     r0_num_color_deviation[i] <= num_color_deviation[i][0] + num_color_deviation[i][1];
	     r0_num_too_dark       [i] <= num_too_dark       [i][0] + num_too_dark       [i][1];
	     r0_num_too_bright     [i] <= num_too_bright     [i][0] + num_too_bright     [i][1];
	     r0_num_valid          [i] <= num_valid          [i][0] + num_valid          [i][1];
		 r0_sum_r              [i] <= sum_r              [i][0] + sum_r              [i][1];
		 r0_sum_g              [i] <= sum_g              [i][0] + sum_g              [i][1];
		 r0_sum_b              [i] <= sum_b              [i][0] + sum_b              [i][1];		 
	   end		
	 end		
			
   always @ (posedge i_pixel_clk) begin 
    for(int i=0; i<10;i++)
    begin
         if(`i_sof & `i_pixel_valid)
         begin 
             result_num_color_deviation[i] <= r0_num_color_deviation[i];
             result_num_too_dark       [i] <= r0_num_too_dark       [i];
             result_num_too_bright     [i] <= r0_num_too_bright     [i];
             result_num_valid          [i] <= r0_num_valid          [i];
			 result_sum_r              [i] <= r0_sum_r              [i];
			 result_sum_g              [i] <= r0_sum_g              [i];		 
			 result_sum_b              [i] <= r0_sum_b              [i];	
	 
         end
    end  
  end			
			
			
end	
else if(PIXEL_TAP_NUM == 8) begin 

     reg [9:0][31:0] r0_num_color_deviation =0;
	 reg [9:0][31:0] r0_num_too_dark        =0;		
	 reg [9:0][31:0] r0_num_too_bright      =0;		
	 reg [9:0][31:0] r0_num_valid           =0;		 
	 reg [9:0][31:0] r0_sum_r               =0;
	 reg [9:0][31:0] r0_sum_g               =0;
	 reg [9:0][31:0] r0_sum_b               =0;	
         
     reg [9:0][31:0] r1_num_color_deviation =0;
	 reg [9:0][31:0] r1_num_too_dark        =0;		
	 reg [9:0][31:0] r1_num_too_bright      =0;		
	 reg [9:0][31:0] r1_num_valid           =0;	
	 reg [9:0][31:0] r1_sum_r               =0;
	 reg [9:0][31:0] r1_sum_g               =0;
	 reg [9:0][31:0] r1_sum_b               =0;	
	     
     reg [9:0][31:0] r_num_color_deviation  =0;
	 reg [9:0][31:0] r_num_too_dark         =0;		
	 reg [9:0][31:0] r_num_too_bright       =0;		
	 reg [9:0][31:0] r_num_valid            =0;	
	 reg [9:0][31:0] r_sum_r                =0;
	 reg [9:0][31:0] r_sum_g                =0;
	 reg [9:0][31:0] r_sum_b                =0;	 
	 
	 
     always @ (posedge i_pixel_clk) begin  
	 for(int i=0; i<10;i++) begin 
	     r0_num_color_deviation[i]<= num_color_deviation[i][0] + num_color_deviation[i][1];
	     r0_num_too_dark       [i]<= num_too_dark       [i][0] + num_too_dark       [i][1];
	     r0_num_too_bright     [i]<= num_too_bright     [i][0] + num_too_bright     [i][1];
	     r0_num_valid          [i]<= num_valid          [i][0] + num_valid          [i][1];
		 r0_sum_r              [i]<= sum_r              [i][0] + sum_r              [i][1];
		 r0_sum_g              [i]<= sum_g              [i][0] + sum_g              [i][1];
		 r0_sum_b              [i]<= sum_b              [i][0] + sum_b              [i][1];	

	     r1_num_color_deviation[i]<= num_color_deviation[i][2] + num_color_deviation[i][3];
	     r1_num_too_dark       [i]<= num_too_dark       [i][2] + num_too_dark       [i][3];
	     r1_num_too_bright     [i]<= num_too_bright     [i][2] + num_too_bright     [i][3];
	     r1_num_valid          [i]<= num_valid          [i][2] + num_valid          [i][3];
		 r1_sum_r              [i]<= sum_r              [i][2] + sum_r              [i][3];
		 r1_sum_g              [i]<= sum_g              [i][2] + sum_g              [i][3];
		 r1_sum_b              [i]<= sum_b              [i][2] + sum_b              [i][3]; 
	 end		
	 end		
			
   always @ (posedge i_pixel_clk) begin 
    for(int i=0; i<10;i++)
    begin
	     r_num_color_deviation [i] <= r0_num_color_deviation[i] +  r1_num_color_deviation[i];
		 r_num_too_dark        [i] <= r0_num_too_dark       [i] +  r1_num_too_dark       [i];
		 r_num_too_bright      [i] <= r0_num_too_bright     [i] +  r1_num_too_bright     [i];
		 r_num_valid           [i] <= r0_num_valid          [i] +  r1_num_valid          [i];
		 r_sum_r               [i] <= r0_sum_r              [i] +  r1_sum_r              [i];
		 r_sum_g               [i] <= r0_sum_g              [i] +  r1_sum_g              [i];
		 r_sum_b               [i] <= r0_sum_b              [i] +  r1_sum_b              [i];
         if(`i_sof & `i_pixel_valid)
         begin 
             result_num_color_deviation[i] <= r_num_color_deviation[i];
             result_num_too_dark       [i] <= r_num_too_dark       [i];
             result_num_too_bright     [i] <= r_num_too_bright     [i];
             result_num_valid          [i] <= r_num_valid          [i];
			 result_sum_r              [i] <= r_sum_r              [i];
			 result_sum_g              [i] <= r_sum_g              [i];		 
			 result_sum_b              [i] <= r_sum_b              [i];	
	 
         end
    end  
  end			
					
end	
else if(PIXEL_TAP_NUM == 16) begin 
		
     reg [9:0] [31:0] r0_num_color_deviation =0;
	 reg [9:0] [31:0] r0_num_too_dark        =0;		
	 reg [9:0] [31:0] r0_num_too_bright      =0;		
	 reg [9:0] [31:0] r0_num_valid           =0;		 
	 reg [9:0] [31:0] r0_sum_r               =0;
	 reg [9:0] [31:0] r0_sum_g               =0;
	 reg [9:0] [31:0] r0_sum_b               =0;	
         
     reg [9:0] [31:0] r1_num_color_deviation =0;
	 reg [9:0] [31:0] r1_num_too_dark        =0;		
	 reg [9:0] [31:0] r1_num_too_bright      =0;		
	 reg [9:0] [31:0] r1_num_valid           =0;	
	 reg [9:0] [31:0] r1_sum_r               =0;
	 reg [9:0] [31:0] r1_sum_g               =0;
	 reg [9:0] [31:0] r1_sum_b               =0;	
	     
	     
     reg [9:0] [31:0] r2_num_color_deviation =0;
	 reg [9:0] [31:0] r2_num_too_dark        =0;		
	 reg [9:0] [31:0] r2_num_too_bright      =0;		
	 reg [9:0] [31:0] r2_num_valid           =0;		 
	 reg [9:0] [31:0] r2_sum_r               =0;
	 reg [9:0] [31:0] r2_sum_g               =0;
	 reg [9:0] [31:0] r2_sum_b               =0;	
         
     reg [9:0] [31:0] r3_num_color_deviation =0;
	 reg [9:0] [31:0] r3_num_too_dark        =0;		
	 reg [9:0] [31:0] r3_num_too_bright      =0;		
	 reg [9:0] [31:0] r3_num_valid           =0;	
	 reg [9:0] [31:0] r3_sum_r               =0;
	 reg [9:0] [31:0] r3_sum_g               =0;
	 reg [9:0] [31:0] r3_sum_b               =0;	 
	  
     reg [9:0][31:0] rx_num_color_deviation  =0;
	 reg [9:0][31:0] rx_num_too_dark         =0;		
	 reg [9:0][31:0] rx_num_too_bright       =0;		
	 reg [9:0][31:0] rx_num_valid            =0;	
	 reg [9:0][31:0] rx_sum_r                =0;
	 reg [9:0][31:0] rx_sum_g                =0;
	 reg [9:0][31:0] rx_sum_b                =0;
         
     reg [9:0][31:0] ry_num_color_deviation  =0;
	 reg [9:0][31:0] ry_num_too_dark         =0;		
	 reg [9:0][31:0] ry_num_too_bright       =0;		
	 reg [9:0][31:0] ry_num_valid            =0;	
	 reg [9:0][31:0] ry_sum_r                =0;
	 reg [9:0][31:0] ry_sum_g                =0;
	 reg [9:0][31:0] ry_sum_b                =0;
         
         
     reg [9:0][31:0] r_num_color_deviation   =0;
	 reg [9:0][31:0] r_num_too_dark          =0;		
	 reg [9:0][31:0] r_num_too_bright        =0;		
	 reg [9:0][31:0] r_num_valid             =0;	
	 reg [9:0][31:0] r_sum_r                 =0;
	 reg [9:0][31:0] r_sum_g                 =0;
	 reg [9:0][31:0] r_sum_b                 =0;
 
     always @ (posedge i_pixel_clk) begin 
	 for(int i=0; i<10;i++) begin 
	     r0_num_color_deviation[i]<= num_color_deviation[i][0] + num_color_deviation[i][1];
	     r0_num_too_dark       [i]<= num_too_dark       [i][0] + num_too_dark       [i][1];
	     r0_num_too_bright     [i]<= num_too_bright     [i][0] + num_too_bright     [i][1];
	     r0_num_valid          [i]<= num_valid          [i][0] + num_valid          [i][1];
		 r0_sum_r              [i]<= sum_r              [i][0] + sum_r              [i][1];
		 r0_sum_g              [i]<= sum_g              [i][0] + sum_g              [i][1];
		 r0_sum_b              [i]<= sum_b              [i][0] + sum_b              [i][1];	

	     r1_num_color_deviation[i]<= num_color_deviation[i][2] + num_color_deviation[i][3];
	     r1_num_too_dark       [i]<= num_too_dark       [i][2] + num_too_dark       [i][3];
	     r1_num_too_bright     [i]<= num_too_bright     [i][2] + num_too_bright     [i][3];
	     r1_num_valid          [i]<= num_valid          [i][2] + num_valid          [i][3];
		 r1_sum_r              [i]<= sum_r              [i][2] + sum_r              [i][3];
		 r1_sum_g              [i]<= sum_g              [i][2] + sum_g              [i][3];
		 r1_sum_b              [i]<= sum_b              [i][2] + sum_b              [i][3]; 
		 
	     r2_num_color_deviation[i]<= num_color_deviation[i][4] + num_color_deviation[i][5];
	     r2_num_too_dark       [i]<= num_too_dark       [i][4] + num_too_dark       [i][5];
	     r2_num_too_bright     [i]<= num_too_bright     [i][4] + num_too_bright     [i][5];
	     r2_num_valid          [i]<= num_valid          [i][4] + num_valid          [i][5];
		 r2_sum_r              [i]<= sum_r              [i][4] + sum_r              [i][5];
		 r2_sum_g              [i]<= sum_g              [i][4] + sum_g              [i][5];
		 r2_sum_b              [i]<= sum_b              [i][4] + sum_b              [i][5];	

	     r3_num_color_deviation[i]<= num_color_deviation[i][6] + num_color_deviation[i][7];
	     r3_num_too_dark       [i]<= num_too_dark       [i][6] + num_too_dark       [i][7];
	     r3_num_too_bright     [i]<= num_too_bright     [i][6] + num_too_bright     [i][7];
	     r3_num_valid          [i]<= num_valid          [i][6] + num_valid          [i][7];
		 r3_sum_r              [i]<= sum_r              [i][6] + sum_r              [i][7];
		 r3_sum_g              [i]<= sum_g              [i][6] + sum_g              [i][7];
		 r3_sum_b              [i]<= sum_b              [i][6] + sum_b              [i][7];		  
	 end		
	 end		
			
   always @ (posedge i_pixel_clk) begin 
    for(int i=0; i<10;i++)
    begin
	     rx_num_color_deviation [i] <= r0_num_color_deviation[i] +  r1_num_color_deviation[i];
		 rx_num_too_dark        [i] <= r0_num_too_dark       [i] +  r1_num_too_dark       [i];
		 rx_num_too_bright      [i] <= r0_num_too_bright     [i] +  r1_num_too_bright     [i];
		 rx_num_valid           [i] <= r0_num_valid          [i] +  r1_num_valid          [i];
		 rx_sum_r               [i] <= r0_sum_r              [i] +  r1_sum_r              [i];
		 rx_sum_g               [i] <= r0_sum_g              [i] +  r1_sum_g              [i];
		 rx_sum_b               [i] <= r0_sum_b              [i] +  r1_sum_b              [i];
		 
	     ry_num_color_deviation [i] <= r2_num_color_deviation[i] +  r3_num_color_deviation[i];
		 ry_num_too_dark        [i] <= r2_num_too_dark       [i] +  r3_num_too_dark       [i];
		 ry_num_too_bright      [i] <= r2_num_too_bright     [i] +  r3_num_too_bright     [i];
		 ry_num_valid           [i] <= r2_num_valid          [i] +  r3_num_valid          [i];
		 ry_sum_r               [i] <= r2_sum_r              [i] +  r3_sum_r              [i];
		 ry_sum_g               [i] <= r2_sum_g              [i] +  r3_sum_g              [i];
		 ry_sum_b               [i] <= r2_sum_b              [i] +  r3_sum_b              [i];		 

         r_num_color_deviation	[i]	<= rx_num_color_deviation [i] + ry_num_color_deviation [i];
         r_num_too_dark       	[i]	<= rx_num_too_dark        [i] + ry_num_too_dark        [i];
         r_num_too_bright     	[i]	<= rx_num_too_bright      [i] + ry_num_too_bright      [i];
         r_num_valid          	[i]	<= rx_num_valid           [i] + ry_num_valid           [i];
         r_sum_r              	[i]	<= rx_sum_r               [i] + ry_sum_r               [i];
         r_sum_g              	[i]	<= rx_sum_g               [i] + ry_sum_g               [i];
         r_sum_b              	[i]	<= rx_sum_b               [i] + ry_sum_b               [i];
         if(`i_sof & `i_pixel_valid)
         begin 
             result_num_color_deviation[i] <= r_num_color_deviation[i];
             result_num_too_dark       [i] <= r_num_too_dark       [i];
             result_num_too_bright     [i] <= r_num_too_bright     [i];
             result_num_valid          [i] <= r_num_valid          [i];
			 result_sum_r              [i] <= r_sum_r              [i];
			 result_sum_g              [i] <= r_sum_g              [i];		 
			 result_sum_b              [i] <= r_sum_b              [i];	
	 
         end
    end  
  end	     
  
end	

endgenerate 
  
  always @ (posedge i_pixel_clk) 
         if(i_wb_update_out) 
		    begin 
             o_sum_r                 <= result_sum_r                ;
             o_sum_g                 <= result_sum_g                ;
             o_sum_b                 <= result_sum_b                ;
             o_num_color_deviation   <= result_num_color_deviation  ;	
             o_num_too_dark          <= result_num_too_dark         ;	
             o_num_too_bright        <= result_num_too_bright       ;	
             o_num_valid             <= result_num_valid            ;	
	        end		

 
  
syncroniser_isp #(
     .WIDTH        (PIXEL_WIDTH * PIXEL_TAP_NUM + 1+PIXEL_AXIS_USER_WIDTH+32),
	 .SYNC_LATENCY (1 )
)
u_sync_stream_r0
(	 .i_clk        (i_pixel_clk                     ),
	 .i_in         ({cnt_x,cnt_y,r_s_axis_tvalid,r_s_axis_tdata,r_s_axis_tuser}),
	 .i_condition  (i_m_axis_tready                 ),
	 .o_out        ({r0_cnt_x,r0_cnt_y,r0_s_axis_tvalid,r0_s_axis_tdata,r0_s_axis_tuser})
);
  


`ifdef SIMULATION 

  wire [31:0] cal_sum_r = result_sum_r[0] + result_sum_r[1] + result_sum_r[2]+ result_sum_r[3]+ result_sum_r[4]+ result_sum_r[5]+ result_sum_r[6]+ result_sum_r[7]+ result_sum_r[8];
  wire [31:0] cal_sum_g = result_sum_g[0] + result_sum_g[1] + result_sum_g[2]+ result_sum_g[3]+ result_sum_g[4]+ result_sum_g[5]+ result_sum_g[6]+ result_sum_g[7]+ result_sum_g[8];
  wire [31:0] cal_sum_b = result_sum_b[0] + result_sum_b[1] + result_sum_b[2]+ result_sum_b[3]+ result_sum_b[4]+ result_sum_b[5]+ result_sum_b[6]+ result_sum_b[7]+ result_sum_b[8];
   
  wire [31:0] cal_num_valid           = result_num_valid          [0] + result_num_valid          [1] + result_num_valid          [2] + result_num_valid          [3] + result_num_valid          [4] + result_num_valid          [5] + result_num_valid          [6] + result_num_valid          [7] + result_num_valid          [8];  
  wire [31:0] cal_num_color_deviation = result_num_color_deviation[0] + result_num_color_deviation[1] + result_num_color_deviation[2] + result_num_color_deviation[3] + result_num_color_deviation[4] + result_num_color_deviation[5] + result_num_color_deviation[6] + result_num_color_deviation[7] + result_num_color_deviation[8]; 
  wire [31:0] cal_num_too_dark        = result_num_too_dark       [0] + result_num_too_dark       [1] + result_num_too_dark       [2] + result_num_too_dark       [3] + result_num_too_dark       [4] + result_num_too_dark       [5] + result_num_too_dark       [6] + result_num_too_dark       [7] + result_num_too_dark       [8]; 
  wire [31:0] cal_num_too_bright      = result_num_too_bright     [0] + result_num_too_bright     [1] + result_num_too_bright     [2] + result_num_too_bright     [3] + result_num_too_bright     [4] + result_num_too_bright     [5] + result_num_too_bright     [6] + result_num_too_bright     [7] + result_num_too_bright     [8]; 

  always @ (posedge i_pixel_clk) begin  
         if(r_s_axis_tuser[`SOF] & r_s_axis_tvalid & i_m_axis_tready) begin
			$display("calculate the number valid of 3x3 %0d ", cal_num_valid);
			$display("calculate the number valid of ROI ",result_num_valid[9]);
			$display("true number of a frame pixel %0d ",i_x_max*i_y_max/4);
			
			$display("calculate the cal_num_color_deviation of 3x3 %0d ",cal_num_color_deviation);	 
			$display("calculate the cal_num_too_dark        of 3x3 %0d ",cal_num_too_dark       );
			$display("calculate the cal_num_too_bright      of 3x3 %0d ",cal_num_too_bright     );	
		
			$display("calculate the num right of 3x3 ?  %0d__%0d ",cal_num_too_bright + cal_num_too_dark + cal_num_color_deviation + cal_num_valid,i_x_max*i_y_max/4);
			
			$display("calculate the cal_num_color_deviation of roi %0d ",result_num_color_deviation[9]);	 
			$display("calculate the cal_num_too_dark        of roi %0d ",result_num_too_dark       [9]);
			$display("calculate the cal_num_too_bright      of roi %0d ",result_num_too_bright     [9]);
			
			$display("calculate the sum_r of 3x3 %0d ",cal_sum_r);	 
			$display("calculate the sum_g of 3x3 %0d ",cal_sum_g);
			$display("calculate the sum_b of 3x3 %0d ",cal_sum_b);	
		
			$display("calculate the sum_r of roi %0d ",result_sum_r[9]);	 
			$display("calculate the sum_g of roi %0d ",result_sum_g[9]);
			$display("calculate the sum_b of roi %0d ",result_sum_b[9]);
			$display("calculate the sum_all of roi %0d ",result_sum_r[9]+result_sum_g[9]+result_sum_b[9]);
			$display("calculate the avg_all of roi %0d ",(result_sum_r[9]+result_sum_g[9]+result_sum_b[9])/(i_roi_x_width*i_roi_y_height));
			$display("-------------------------------------------------");
 	 end
  end	

`endif

 

 
endmodule
