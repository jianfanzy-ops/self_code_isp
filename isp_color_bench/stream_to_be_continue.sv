////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15
// Module Name           :       stream_to_be_continue
// Tool Versions         :       modelsim 10.4
// Description           :       stream_to_be_continue 
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2026/01/07     v1.0     :      File Created                       zhouyang
module stream_to_be_continue #(
     parameter    PIXEL_WIDTH            = 10		 ,
     parameter    PIXEL_TAP_NUM          = 1         ,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4         ,
     parameter    PIXEL_LINE_WIDTH_MAX   = 2048           
)
(
     input  logic                                        i_pixel_clk	 ,//    
     input  logic                                        i_pixel_rst_n   ,// 
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//
     output logic                                        o_m_axis_tvalid ,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  //
);

  `include "./define_isp.sv"

  logic [2:0]  									   frame_rst_shift=0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       r_s_axis_tdata   ;
  logic                                            r_s_axis_tvalid  ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]				   r_s_axis_tuser   ;  
  
  logic fifo_can_rd_out = 0;
  logic [2:0]fifo_can_rd_out_cnt = 0;
  logic fifo_rd_empty	   ;
  logic fifo_rd_full 	   ;
  logic fifo_rd_en   	   ;
  logic fifo_have_eol	= 0;
  
  
//frame end reset fifo 
  always @ (posedge i_pixel_clk) begin
		 frame_rst_shift <= {frame_rst_shift[1:0],(`i_sof & `i_pixel_valid)};
  end	 
  
  assign frame_rst_n = ~(|frame_rst_shift);

  syncroniser_isp #(
	 .WIDTH        (PIXEL_WIDTH * PIXEL_TAP_NUM + 1 + PIXEL_AXIS_USER_WIDTH),
  	 .SYNC_LATENCY (5 )
  )
  u_delay_stream
  (	 .i_clk        (i_pixel_clk                     ),
  	 .i_in         ({i_s_axis_tvalid,i_s_axis_tdata,i_s_axis_tuser}),
  	 .i_condition  (o_s_axis_tready                 ),
  	 .o_out        ({r_s_axis_tvalid,r_s_axis_tdata,r_s_axis_tuser})
  );
  
  fifo_top_isp #(
    .FIFO_MODE    ("FWFT"                          ),//or "FWFT" "STANDARD"
  	.DATA_WIDTH	  (PIXEL_WIDTH * PIXEL_TAP_NUM + PIXEL_AXIS_USER_WIDTH),
  	.ADDR_WIDTH	  (($clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)))
  )
  u_fifo_top_isp
  (
  	.i_wr_clk     (i_pixel_clk                      ),
  	.i_wr_rst_n   (i_pixel_rst_n & frame_rst_n      ),	
  	.i_wr_en      (r_s_axis_tvalid & o_s_axis_tready),
  	.i_wr_data    ({r_s_axis_tdata,r_s_axis_tuser}	),
  	.o_wr_full    (fifo_rd_full						),
  	.i_rd_clk     (i_pixel_clk                      ),
  	.i_rd_rst_n   (i_pixel_rst_n & frame_rst_n      ),
  	.i_rd_en      (fifo_rd_en						),
  	.o_rd_data    ({o_m_axis_tdata,o_m_axis_tuser}	),
  	.o_rd_empty   (fifo_rd_empty					)
  );
  
  assign o_s_axis_tready = i_pixel_rst_n ? ~fifo_rd_full & (~(fifo_have_eol & r_s_axis_tuser[`EOL] & r_s_axis_tvalid)) : 1'b1;
   
  always @ (posedge i_pixel_clk) begin
		 if(fifo_can_rd_out_cnt == 1 || i_pixel_rst_n ==0)
		     fifo_can_rd_out <= 1'b1;
	else if(i_m_axis_tready & o_m_axis_tvalid & o_m_axis_tuser[`EOL])		 
		     fifo_can_rd_out <= 1'b0;
  end	

  always @ (posedge i_pixel_clk) begin
		 if(o_s_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOL])
		     fifo_can_rd_out_cnt <= 3'd7;
	else if(i_m_axis_tready && fifo_can_rd_out_cnt > 0)		 
		     fifo_can_rd_out_cnt <= fifo_can_rd_out_cnt - 1'b1;
  end
 

  always @ (posedge i_pixel_clk) begin
		 if(i_pixel_rst_n ==0)
		     fifo_have_eol <= 1'b0;
	else if(o_s_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOL])
		     fifo_have_eol <= 1'b1;
	else if(i_m_axis_tready & o_m_axis_tvalid & o_m_axis_tuser[`EOL])		 
		     fifo_have_eol <= 1'b0;
  end
     
  assign fifo_rd_en = ~fifo_rd_empty & fifo_can_rd_out & i_m_axis_tready;
 
  assign o_m_axis_tvalid = ~fifo_rd_empty & fifo_can_rd_out;
   

endmodule 





