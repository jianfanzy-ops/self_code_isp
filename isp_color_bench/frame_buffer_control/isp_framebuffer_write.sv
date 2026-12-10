////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/1/8  
// Module Name           :       isp_framebuffer_write
// Tool Versions         :       modelsim 10.4
// Description           :       isp_framebuffer_write     
// Vresion 1.0           :       File Created     
//-------------------- Modification History -----------------------------------
//2026/1/8             v1.0     :     File Created                     zhouyang 
module isp_framebuffer_write#( 
  parameter AXIS_DATA_WIDTH			= 10   			,
  parameter AXIS_USER_WIDTH     	= 4   			,    
  parameter AXI_DATA_WIDTH			= 0	  			,
  parameter AXI_MAX_BURST_LEN 		= AXI_DATA_WIDTH/8 * 256 > 4096 ? 4096/(AXI_DATA_WIDTH/8) : 256,
  parameter ONE_MAX_BURST_BYTE		= AXI_MAX_BURST_LEN * AXI_DATA_WIDTH/8,
  parameter AXIF_NUM				= 1   ,
  parameter PIXEL_LINE_WIDTH_MAX	= 4096 //unit: pixels, sets the FIFO depth
)		
(			 						 
  input  logic                       				i_pixel_clk        		, 
  input  logic                       				i_pixel_rst_n      		,  
  input  logic [15:0]								i_y_height				, 
  input  logic [31:0]                   			i_frame_write_start_addr,
  input  logic [ 3:0]                   			i_line_max_burst_times	,
  input  logic [ 8:0]                   			i_line_end_burst_len	, 
  input  logic                       				i_s_axis_tvalid    		, 
  input  logic [AXIS_USER_WIDTH-1:0] 				i_s_axis_tuser     		,
  input  logic [AXIS_DATA_WIDTH-1:0] 				i_s_axis_tdata     		,
  output logic                       				o_s_axis_tready    		,
  input  logic                       				i_axi_clk	       		,
  input  logic                       				i_axi_rst_n 	   		,  
  output logic  									o_axif_wr_start     	,
  output logic [31:0] 								o_axif_wr_adrs      	,
  output logic [ 7:0] 								o_axif_wr_len       	,
  input  logic  	  								i_axif_wr_dvalid  		,
  output logic [AXI_DATA_WIDTH-1:0]					o_axif_wr_data    		,
  input  logic 										i_axif_wr_done    	 
);

  `include "./../define_isp.sv" 
 
  localparam FIFO_RESET_CYCLE = 8;
  localparam FBC_FIFO_DEPTH_NUM = (PIXEL_LINE_WIDTH_MAX*2+4096-1)/4096;//unit: AXI_MAX_BURST_LEN, one 16-bit line
  parameter  FIFO_DEPTH = FBC_FIFO_DEPTH_NUM*AXI_MAX_BURST_LEN; 
 
  localparam S_WR_IDLE     = 4'b0_001;//wr idle
  localparam S_WR_COMMON   = 4'b0_010;//common burst
  localparam S_WR_LAST     = 4'b0_100;//last burst
  localparam S_WR          = 4'b1_000;//AXI write  
  
  logic [3:0] fbw_c_state=S_WR_IDLE;
  logic [3:0] fbw_n_state;
 
  logic                                	   	fifo_full         ;
  logic [$clog2(FIFO_DEPTH):0]             	fifo_rd_num       ; 
  logic [$clog2(FIFO_DEPTH):0]             	fifo_wr_num       ;  
  logic [AXI_DATA_WIDTH	 -1:0]				fifo_rd_data	  ; 
  logic										fifo_empty		  ; 
  logic										fifo_rd_en		  ; 
  
  logic [FIFO_RESET_CYCLE-1:0]             	fifo_rst_shift =0 ;                   
  logic                                    	fifo_frame_rst    ;  
  logic                                    	fifo_frame_rst_cdc;
  logic                                    	fifo_burst_flag   ;//fifo rd_num >  AXI_MAX_BURST_LEN  
  logic                                    	line_end_burst_flag;//last burst fifo rd_num < AXI_MAX_BURST_LEN 
    
  logic [AXIS_USER_WIDTH-1:0]    			r_s_axis_tuser ;
  logic [AXIS_DATA_WIDTH-1:0]    			r_s_axis_tdata ;
  logic                          			r_s_axis_tvalid;
		
  logic [AXIS_USER_WIDTH-1:0]    			dwc_axis_tuser ;
  logic [AXI_DATA_WIDTH	-1:0]    			dwc_axis_tdata ;
  logic                          			dwc_axis_tvalid;
		
  logic                          			r0_sof_valid   ; 
			 
  logic [ 3:0]                   			line_max_burst_times	;
  logic [ 8:0]                   			line_end_burst_len      ;
  logic [15:0]								y_height				;
  logic [31:0]								frame_write_start_addr ; 
  
  logic [11:0] 								line_wr_over_cnt = 0	;
  logic [ 7:0] 								line_burst_cnt = 0;     
    
  logic  									fin_frame_wr_over         ;
  logic  									fin_frame_wr_over_lengthen;
  logic  									fin_frame_wr_over_lengthen_cdc;
   
  logic                                   	axif_wr_start 	=0;
  logic [31:0]                            	axif_wr_adrs  	=0;
  logic [ 7:0]                            	axif_wr_len   	=0;
  logic                                   	axif_wr_done  	  ;
  logic 									end_stream_flag	=0; 
 
 
  
//FIFO proces	
//lengthen axi burst end one frame; redy pull down o_s_axis_tready
 
isp_signal_lengthen#(
  .LENGTHEN_CYCLE (8)
)
u_signal_lengthen
(
  .i_clk     (i_axi_clk),
  .i_signal  (fin_frame_wr_over),
  .o_signal  (fin_frame_wr_over_lengthen)
);

//cross clock now burst information
isp_signal_sync #(
   .DELAY_TIMES (2),
   .WIDTH       (1)
)
u_sync_burst_cnt
(
   .i_clk   (i_pixel_clk),
   .i_clk_en(1'b1),
   .i_data  ({fin_frame_wr_over_lengthen}),
   .o_data  ({fin_frame_wr_over_lengthen_cdc})
);

//delay one clock image stream 
isp_signal_sync #(
   .DELAY_TIMES (1                ),
   .WIDTH       (1+AXIS_USER_WIDTH+AXIS_DATA_WIDTH)
)
u_sync_stream
(
   .i_clk   (i_pixel_clk),
   .i_clk_en(o_s_axis_tready),
   .i_data  ({i_s_axis_tvalid,i_s_axis_tuser,i_s_axis_tdata}),
   .o_data  ({r_s_axis_tvalid,r_s_axis_tuser,r_s_axis_tdata})
);
 
 
//gen reset when frame start
  always @ (posedge i_pixel_clk) begin 
         r0_sof_valid   <= (i_s_axis_tvalid & i_s_axis_tuser[`SOF] & o_s_axis_tready);
         fifo_rst_shift <= {fifo_rst_shift[FIFO_RESET_CYCLE-2:0],(~r0_sof_valid & (i_s_axis_tvalid & o_s_axis_tready & i_s_axis_tuser[`SOF]))};       
  end
  
//gen reset when frame start
  assign fifo_frame_rst = (|fifo_rst_shift);  
//data with converter
 	
isp_stream_width_converter_upsizer#(
     .PIXEL_AXIS_USER_WIDTH  (4  				),
	 .S_STREAM_WIDTH		 (AXIS_DATA_WIDTH	),	//8/16/32/64/128/256
	 .M_STREAM_WIDTH         (AXI_DATA_WIDTH	)
)
u_isp_stream_width_converter_upsizer
(
     .i_pixel_clk	  		(i_pixel_clk		),//    
     .i_pixel_rst_n     	(~fifo_frame_rst	),//
     .i_s_axis_tvalid   	(r_s_axis_tvalid	), 
     .o_s_axis_tready   	(					), 
     .i_s_axis_tdata    	(r_s_axis_tdata		), 
     .i_s_axis_tuser    	(r_s_axis_tuser		),  
     .o_m_axis_tvalid   	(dwc_axis_tvalid	), 
     .i_m_axis_tready   	(o_s_axis_tready	), 
     .o_m_axis_tdata   		(dwc_axis_tdata		), 
     .o_m_axis_tuser    	(dwc_axis_tuser		)
);
 
 
//input stream over
  always @ (posedge i_pixel_clk) begin
         if(~i_pixel_rst_n)  
                 end_stream_flag <= 1'b0; 
         else if(fin_frame_wr_over_lengthen_cdc)
		         end_stream_flag <= 1'b0; 
		 else if(dwc_axis_tvalid & dwc_axis_tuser[`EOF] & o_s_axis_tready)
                 end_stream_flag <= 1'b1;		 
  end
   
//wr_data_fifo
isp_dc_fifo
# (
    .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
    .DATA_WIDTH     (AXI_DATA_WIDTH      ) ,
    .FIFO_DEPTH     (FIFO_DEPTH          )
)
u_wr_data_fifo
(
    .Reset          (fifo_frame_rst   	) , //System Reset
    .WrClk          (i_pixel_clk      	) , //(I)Wirte Clock
    .WrEn           (dwc_axis_tvalid & o_s_axis_tready) , //(I)Write Enable
    .WrData         (dwc_axis_tdata 	) , //(I)Write Data
    .WrDNum         (fifo_wr_num    	) , //(O)Write Data Number In Fifo
    .WrFull         (fifo_full      	) , //(O)Write Full
    .RdClk          (i_axi_clk      	) , //(I)Read Clock
    .RdEn           (fifo_rd_en	    	) , //(I)Read Enable
    .RdData         (fifo_rd_data   	) , //(O)Read Data
    .DataVal        (               	) , //(O)Data Valid
    .RdDNum         (fifo_rd_num    	) , //(O)Radd Data Number In Fifo
    .RdEmpty        (fifo_empty			)   //(O)Read FifoEmpty
);
  
// o_s_axis_tready gen 
  assign  o_s_axis_tready = (~fifo_full) & (~end_stream_flag);

///////////////////AXI DDR clk domain////////////////////
//cdc trans_disable
isp_signal_sync #(
   .DELAY_TIMES (3),
   .WIDTH       (16+1+4+9+32)
)
u_sync_axi_clk
(
   .i_clk        (i_axi_clk          ),
   .i_clk_en     (1'b1               ),
   .i_data       ({i_y_height,fifo_frame_rst	 ,i_line_max_burst_times,i_line_end_burst_len,i_frame_write_start_addr}), 
   .o_data       ({  y_height,fifo_frame_rst_cdc,  line_max_burst_times,  line_end_burst_len ,  frame_write_start_addr}),      
   .o_data_pos   (                   ),
   .o_data_neg   (					 )
);

//3 steps statemachine one: fbw_c_state <= fbw_n_state;   
  always @ (posedge i_axi_clk) 
		 if(~i_axi_rst_n) 
  			fbw_c_state <= S_WR_IDLE;
  else		fbw_c_state <= fbw_n_state;   
//3 steps statemachine two: fbw_n_state  combinatorial logic 
 always @ (*) 
         case(fbw_c_state)
                S_WR_IDLE  :     if(fifo_burst_flag)        
				                                     fbw_n_state = S_WR_COMMON;
							else if(line_end_burst_flag)	
													 fbw_n_state = S_WR_LAST  ; 
				            else                     fbw_n_state = S_WR_IDLE  ;	
                S_WR_COMMON :                        fbw_n_state = S_WR       ;	
                S_WR_LAST   :                        fbw_n_state = S_WR       ; 	
                S_WR  :           if(axif_wr_done)	 fbw_n_state = S_WR_IDLE  ;	
                            else                     fbw_n_state = S_WR       ; 	
         default : fbw_n_state = S_WR_IDLE;
  endcase
//3 steps statemachine three: Sequential logic 
  always @ (posedge i_axi_clk) begin 
         case(fbw_n_state)
             S_WR_IDLE  : begin 
							fifo_burst_flag         <= fifo_rd_num >= AXI_MAX_BURST_LEN && line_burst_cnt  < line_max_burst_times - 1'b1; 
		                    line_end_burst_flag	    <= fifo_rd_num >= line_end_burst_len&& line_burst_cnt == line_max_burst_times - 1'b1;          					  							
							
							fin_frame_wr_over		<= line_wr_over_cnt == y_height;
	 
							//change line_wr_over_cnt 
							if(fifo_frame_rst_cdc) begin
								 line_wr_over_cnt 	<= 0;
								 line_burst_cnt 	<= 0;
								 axif_wr_adrs		<= frame_write_start_addr;	
							end
							 
                          end	
			 S_WR_COMMON :  begin 
                                 fifo_burst_flag 	<= 0;			 
			                     axif_wr_len  		<= AXI_MAX_BURST_LEN - 1'b1;
								 line_burst_cnt 	<= line_burst_cnt + 1'b1;					 
						    end
			 S_WR_LAST :  begin 	
			                     line_end_burst_flag<= 0;  
			                     axif_wr_len  		<= line_end_burst_len - 1'b1; 
								 line_burst_cnt 	<= line_burst_cnt + 1'b1;
						  end			
             S_WR  :      begin   
			 
							if(axif_wr_start && line_burst_cnt == line_max_burst_times) begin 
								 line_burst_cnt <= 0;
							end 
							
							if(axif_wr_start && AXIF_NUM == 2 && line_burst_cnt == line_max_burst_times) begin 
									 axif_wr_start <= 1'b0;
									 axif_wr_adrs  <= axif_wr_adrs + ONE_MAX_BURST_BYTE + {line_max_burst_times,{$clog2(ONE_MAX_BURST_BYTE){1'b0}}}; 		
						    end else if(axif_wr_start) begin 
									 axif_wr_start <= 1'b0;
									 axif_wr_adrs  <= axif_wr_adrs + ONE_MAX_BURST_BYTE;  	 
							end else if(fbw_c_state == S_WR_COMMON || fbw_c_state == S_WR_LAST) begin
			                         axif_wr_start <= 1'b1;	 
									 axif_wr_adrs  <= axif_wr_adrs; 
							end 
							  
			                if(fbw_c_state == S_WR_LAST) begin 
								 line_wr_over_cnt <= line_wr_over_cnt +1'b1;	
							end  
			             end 
             default : ;						  
         endcase  
  end
  
  assign o_axif_wr_start = axif_wr_start	 ;
  assign o_axif_wr_adrs  = axif_wr_adrs 	 ;
  assign o_axif_wr_len   = axif_wr_len  	 ; 
  assign o_axif_wr_data  = fifo_rd_data		 ; 
  
  assign fifo_rd_en      = i_axif_wr_dvalid  ; 
  assign axif_wr_done	 = i_axif_wr_done 	 ;
  
  
endmodule 
