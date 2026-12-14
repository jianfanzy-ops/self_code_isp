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
//2026/12/14            v2.0     :     R / G / B ratio tables in param_seq_lut, host writes staged and committed by i_ratio_update,
//                                     sequence index from the top (i_seq_idx); i_seq_rst / i_seq_num / i_frame_count removed
//2026/12/14            v2.1     :     stream stopped (i_pixel_rst_n low): host writes go to the tables directly, no update needed
//2026/12/14            v2.2     :     param_seq_lut renamed param_seq_lut_isp
//2026/12/15            v2.3     :     table write signals declared with the other signals (were declared in the generate block)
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
     input  [((SEQ_MAX_NUM > 1) ? $clog2(SEQ_MAX_NUM) : 1)-1:0]   i_seq_idx                   ,//ratio group of the next frame, stable before its SOF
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
     //ratio tables: byte address offset i*0x10 + k*4 (k 0: R 1: G 2: B), writes staged, committed by i_ratio_update
     input  logic                                               i_ratio_update              ,//pulse: staged group into the tables
     input  logic                                               i_lut_wr_en                 ,
     input  logic [31:0]                                        i_lut_wr_addr               ,
     input  logic [31:0]                                        i_lut_wr_din                ,
     input  logic                                               i_lut_rd_en                 ,
     input  logic [31:0]                                        i_lut_rd_addr               ,
     output logic [31:0]                                        o_lut_rd_dout               ,//committed values
     output logic                                               o_lut_rd_valid              ,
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

  localparam SEQ_IDX_WIDTH = (SEQ_MAX_NUM > 1) ? $clog2(SEQ_MAX_NUM) : 1;

  //ratio tables: one group staged by the host writes, committed to the three tables in one clock
  logic [SEQ_IDX_WIDTH-1:0]               wr_idx            ;
  logic [1:0]                             wr_k              ;//0: R 1: G 2: B
  logic [SEQ_IDX_WIDTH-1:0]               rd_idx            ;
  logic [1:0]                             r_rd_k        = 0 ;
  logic [SEQ_IDX_WIDTH-1:0]               stage_idx     = 0 ;
  logic [2:0][15:0]                       stage_ratio   = 0 ;//{B,G,R}
  logic [2:0]                             stage_dirty   = 0 ;//components written since the last update
  logic [2:0][31:0]                       ratio_rd_dout     ;
  logic [2:0]                             ratio_rd_valid    ;
  logic [2:0][15:0]                       seq_ratio         ;//{B,G,R} of i_seq_idx
  logic                                   cfg_direct        ;//stream stopped: host writes to the tables directly
  logic [2:0]                             ratio_lut_wr_en   ;//per table, {B,G,R}
  logic [2:0][31:0]                       ratio_lut_wr_addr ;
  logic [2:0][31:0]                       ratio_lut_wr_din  ;

  assign wr_idx = i_lut_wr_addr[SEQ_IDX_WIDTH+3:4];
  assign wr_k   = i_lut_wr_addr[3:2];
  assign rd_idx = i_lut_rd_addr[SEQ_IDX_WIDTH+3:4];
  assign cfg_direct = !i_pixel_rst_n;

  //a write to another group drops the components staged for the previous one
  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n | i_ratio_update)
             stage_dirty <= 3'b000;
    else if(i_lut_wr_en & (wr_k != 2'd3))
             stage_dirty <= ((wr_idx == stage_idx) ? stage_dirty : 3'b000) | (3'b001 << wr_k);
  end

  always @ (posedge i_pixel_clk) begin
         if(i_lut_wr_en & (wr_k != 2'd3)) begin
             stage_idx          <= wr_idx;
             stage_ratio[wr_k]  <= i_lut_wr_din[15:0];
         end
  end

generate
    for(genvar k=0;k<3;k++) begin : GEN_RATIO_LUT
        //stopped: the host write itself, running: the staged group at i_ratio_update
        assign ratio_lut_wr_en  [k] = cfg_direct ? (i_lut_wr_en & (wr_k == k)) : (i_ratio_update & stage_dirty[k]);
        assign ratio_lut_wr_addr[k] = 32'({(cfg_direct ? wr_idx : stage_idx), 2'b00});
        assign ratio_lut_wr_din [k] = cfg_direct ? i_lut_wr_din : 32'(stage_ratio[k]);

        param_seq_lut_isp #(
            .SEQ_MAX          (SEQ_MAX_NUM                       ),
            .DATA_WIDTH       (16                                ),
            .EN_FRAME_LUT     (0                                 )
        )
        u_ratio_lut (
            .i_sys_clk        (i_pixel_clk                       ),
            .i_sys_rst_n      (i_pixel_rst_n                     ),
            .i_lut_wr_en      (ratio_lut_wr_en  [k]              ),
            .i_lut_wr_addr    (ratio_lut_wr_addr[k]              ),
            .i_lut_wr_din     (ratio_lut_wr_din [k]              ),
            .i_lut_rd_en_a    (i_lut_rd_en                       ),
            .i_lut_rd_addr_a  (32'({rd_idx, 2'b00})              ),
            .o_lut_rd_dout_a  (ratio_rd_dout[k]                  ),
            .o_lut_rd_valid_a (ratio_rd_valid[k]                 ),
            .i_lut_rd_en_b    (1'b1                              ),
            .i_lut_rd_addr_b  (32'({i_seq_idx, 2'b00})           ),//read all the time: ready before the SOF
            .o_lut_rd_dout_b  (seq_ratio[k]                      ),
            .o_lut_rd_valid_b (                                  )
        );
    end
endgenerate

  //readback: component k of the read address, 0 for the unused word k = 3
  always @ (posedge i_pixel_clk) begin
         if(i_lut_rd_en)
             r_rd_k <= i_lut_rd_addr[3:2];
  end

  assign o_lut_rd_valid = ratio_rd_valid[0];
  assign o_lut_rd_dout  = (r_rd_k == 2'd3) ? 32'd0 : ratio_rd_dout[r_rd_k];
 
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
	 .DECIMALS_WIDTH          (DECIMALS_WIDTH        ) 
)
u_bayer_white_balance_transformation
(
     .i_pixel_clk              (i_pixel_clk         ),
	 .i_pixel_rst_n            (i_pixel_rst_n       ),
	 .i_transform_en           (i_transform_en      ),
	 .i_bayer_mode             (i_bayer_mode        ), //0: rggb 1: grbg 2: bggr 3: gbrg
     .i_balance_ratio_r        (seq_ratio[0]        ), 
     .i_balance_ratio_g        (seq_ratio[1]        ), 
     .i_balance_ratio_b        (seq_ratio[2]        ), 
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
