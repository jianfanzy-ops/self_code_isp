 ////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/4/9 
// Module Name           :       bayer_white_balance_top.sv
// Tool Versions         :       quartus2 18.1 pro & modelsim 10.6d
// Description           :       bayer_white_balance_top.sv     
// Vresion 1.0           :       File Created     

//-------------------- Modification History ----------------------------------- 
//2025/4/9             v1.0	    :     File Created                     zhouyang
//2026/12/11            v1.1     :     i_seq_num [$clog2(SEQ_MAX_NUM):0], holds SEQ_MAX_NUM when it is a power of 2
module bayer_white_balance_top
#(
     parameter    DEVICE_VENDOR             = "Xilinx"     ,//Anlu,Altera,Xilinx
     parameter    DEVICE_SERIES             = "artixuplus" ,//artixuplus
     parameter    PIXEL_WIDTH               = 10         ,
     parameter    BAYER_WB_STA_PIXEL_WIDTH  = 8          ,
     parameter    PIXEL_TAP_NUM             = 4          ,  
     parameter    PIXEL_LINE_WIDTH_MAX      = 5120       ,
	 parameter    PIXEL_AXIS_USER_WIDTH     = 4          ,
     parameter    DECIMALS_WIDTH            = 8          ,
	 parameter    EN_BAYER_WB_STA           = 1          ,
	 parameter    SEQ_MAX_NUM				= 0             
)
(  
     input                                                   	i_pixel_clk	                ,//    
     input                                                   	i_pixel_rst_n               ,//
     input                     	                             	i_wb_update_out             ,
     input                                                      i_seq_rst                   ,	 
	 input  [$clog2(SEQ_MAX_NUM):0]						 	i_seq_num			  		,
     input  [SEQ_MAX_NUM-1:0][15:0]                             i_frame_count               ,
	 input  [1:0]              	                             	i_bayer_mode                ,//0: rggb 1: grbg 2: bggr 3: gbrg
	 input  [PIXEL_WIDTH - 1 : 0]                            	i_threshold_value_min       ,// 
	 input  [PIXEL_WIDTH - 1 : 0]                            	i_threshold_value_max       ,//  
	 input  [DECIMALS_WIDTH  : 0]                            	i_color_deviation_percentage,//DECIMALS_WIDTH = 10
     input  [15:0]                                           	i_roi_x                     ,//region of interest Start x_coordinate 
     input  [15:0]                                           	i_roi_x_width               ,//  
     input  [15:0]                                           	i_roi_y                     ,   
     input  [15:0]                                           	i_roi_y_height              ,   
	 input  [15:0]                                           	i_x_max                     ,
     input  [15:0]                                           	i_y_max                     ,                        					   
	 output logic [9:0][31:0]                           		o_sum_r                     ,//0:8 : from left to right,top to bottom  [9]:roi
     output logic [9:0][31:0]                           		o_sum_g                     ,
     output logic [9:0][31:0]                           		o_sum_b                     ,	                                      
     output logic [9:0][31:0]                           		o_num_color_deviation       ,
     output logic [9:0][31:0]                           		o_num_too_dark              ,
     output logic [9:0][31:0]                           		o_num_too_bright            ,
	 output logic [9:0][31:0]                           		o_num_valid                 ,	  
	 input                                                   	i_transform_en              ,
     input  [SEQ_MAX_NUM-1:0][15:0]                        	 	i_balance_ratio_r           , 
     input  [SEQ_MAX_NUM-1:0][15:0]                        	 	i_balance_ratio_g           , 
     input  [SEQ_MAX_NUM-1:0][15:0]                        	 	i_balance_ratio_b           , 
     input  logic                                            	i_s_axis_tvalid  	         , 
     output logic                                            	o_s_axis_tready  	         , 
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      	i_s_axis_tdata   	         , 
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                	i_s_axis_tuser   	         , 
     output logic                                            	o_m_axis_tvalid             , 
     input  logic                                            	i_m_axis_tready             , 
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  	 	o_m_axis_tdata              , 
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                	o_m_axis_tuser         
);
 
  logic [PIXEL_TAP_NUM-1:0][BAYER_WB_STA_PIXEL_WIDTH-1:0] s_axis_tdata; 	          
 
  always @ (*) begin 
    for(int i=0; i<PIXEL_TAP_NUM;i++) begin  
	     s_axis_tdata[i] = i_s_axis_tdata[i][PIXEL_WIDTH-1-:BAYER_WB_STA_PIXEL_WIDTH];
    end 
  end 
 
generate if(EN_BAYER_WB_STA) begin : BAYER_WB_STA
bayer_white_balance_sum
#(
     .DEVICE_VENDOR               (DEVICE_VENDOR            ),//Anlu,Altera,Xilinx
     .DEVICE_SERIES               (DEVICE_SERIES            ),//artixuplus
     .PIXEL_WIDTH                 (BAYER_WB_STA_PIXEL_WIDTH ),
     .PIXEL_TAP_NUM               (PIXEL_TAP_NUM            ),  
     .PIXEL_LINE_WIDTH_MAX        (PIXEL_LINE_WIDTH_MAX     ),
	 .PIXEL_AXIS_USER_WIDTH       (PIXEL_AXIS_USER_WIDTH    ),
     .DECIMALS_WIDTH              (DECIMALS_WIDTH           ) 
)
u_bayer_white_balance_sum
(  
     .i_pixel_clk	              (i_pixel_clk          ),//    
     .i_pixel_rst_n               (i_pixel_rst_n        ),//
	 .i_s_axis_tvalid             (i_s_axis_tvalid      ),
	 .o_s_axis_tready             (                     ),
     .i_s_axis_tdata              (i_s_axis_tdata       ),//
     .i_s_axis_tuser              (i_s_axis_tuser       ),//
     .i_m_axis_tready             (i_m_axis_tready      ),//	
     .i_wb_update_out             (i_wb_update_out      ),	 
	 .i_bayer_mode                (i_bayer_mode         ),//0: rggb 1: grbg 2: bggr 3: gbrg
	 .i_threshold_value_min       (i_threshold_value_min),// 
	 .i_threshold_value_max       (i_threshold_value_max),//  
	 .i_color_deviation_percentage(i_color_deviation_percentage),// 
     .i_roi_x                     (i_roi_x               ),
     .i_roi_x_width               (i_roi_x_width         ),
     .i_roi_y                     (i_roi_y               ),
     .i_roi_y_height              (i_roi_y_height        ),
	 .i_x_max                     (i_x_max               ),
     .i_y_max                     (i_y_max               ),	    
	 .o_sum_r                     (o_sum_r               ),
     .o_sum_g                     (o_sum_g               ),
     .o_sum_b                     (o_sum_b               ),
     .o_num_color_deviation       (o_num_color_deviation ),
     .o_num_too_dark              (o_num_too_dark        ),
     .o_num_too_bright            (o_num_too_bright      ),
	 .o_num_valid                 (o_num_valid           ) 	  
);

end
endgenerate 
 
bayer_white_balance_transformation #(
     .DEVICE_VENDOR           (DEVICE_VENDOR         ),
     .DEVICE_SERIES           (DEVICE_SERIES         ),
   	 .PIXEL_WIDTH             (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM           (PIXEL_TAP_NUM         ),
     .PIXEL_AXIS_USER_WIDTH   (PIXEL_AXIS_USER_WIDTH ),
	 .DECIMALS_WIDTH          (DECIMALS_WIDTH        ),
	 .SEQ_MAX_NUM			  (SEQ_MAX_NUM			 )	 
)
u_bayer_white_balance_transformation
(
     .i_pixel_clk              (i_pixel_clk         ),
	 .i_pixel_rst_n            (i_pixel_rst_n       ),
	 .i_seq_rst                (i_seq_rst           ),
	 .i_seq_num				   (i_seq_num			),
     .i_frame_count            (i_frame_count       ),	
	 .i_transform_en           (i_transform_en      ),
	 .i_bayer_mode             (i_bayer_mode        ), //0: rggb 1: grbg 2: bggr 3: gbrg
     .i_balance_ratio_r        (i_balance_ratio_r   ), 
     .i_balance_ratio_g        (i_balance_ratio_g   ), 
     .i_balance_ratio_b        (i_balance_ratio_b   ), 
     .i_s_axis_tvalid  	       (i_s_axis_tvalid  	), 
     .o_s_axis_tready  	       (o_s_axis_tready  	), 
     .i_s_axis_tdata   	       (i_s_axis_tdata   	), 
     .i_s_axis_tuser   	       (i_s_axis_tuser   	), 
     .o_m_axis_tvalid          (o_m_axis_tvalid     ), 
     .i_m_axis_tready          (i_m_axis_tready     ), 
     .o_m_axis_tdata           (o_m_axis_tdata      ), 
     .o_m_axis_tuser           (o_m_axis_tuser      ) 
);







endmodule
