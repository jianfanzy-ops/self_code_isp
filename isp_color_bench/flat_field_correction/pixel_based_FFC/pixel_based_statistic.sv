////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/1/8 
// Module Name           :       pixel_based_statistic
// Tool Versions         :       modelsim 10.4
// Description           :       pixel_based_statistic     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2026/1/8 			   v1.0     :   File Created                       zhouyang
module pixel_based_statistic #(
     parameter	DEVICE_VENDOR        	= "Anlu"	,
     parameter	DEVICE_SERIES        	= "Ph1" 	,
     parameter	PIXEL_WIDTH          	= 8  		,
     parameter	PIXEL_TAP_NUM        	= 8  		,  
	 parameter	PIXEL_AXIS_USER_WIDTH	= 4  		, 
	 parameter	AXI_ADDR_WIDTH       	= 32   		,
	 parameter	AXI_DATA_WIDTH       	= 256  		,//
	 parameter	FRAME_START_ADDR		= 0			,
	 parameter  MAX_STATISTIC_FNUM		= 16  		,
	 parameter	PIXEL_LINE_WIDTH_MAX    = 4096		,
	 parameter  PIXEL_LINE_HEIGHT_MAX   = 4096		,
	 parameter	AXIF_NUM				= 2
)
(
     input  logic                                       	i_pixel_clk	  	 	,//  
     input  logic                                       	i_pixel_rst_n		,//
  	 input	logic [15:0]									i_y_start	 		,
  	 input	logic [15:0]									i_y_height			,
     input  logic [$clog2(MAX_STATISTIC_FNUM):0]			i_statistic_frame_num,//	 
     input  logic                                       	i_statistic_start	,// 
     input  logic                                       	i_statistic_stop	,//	 
	 output logic                                       	o_statistic_over=0  ,//  
     input  logic                                       	i_s_axis_tvalid 	,//
     output logic                                       	o_s_axis_tready 	,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	i_s_axis_tdata  	,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	i_s_axis_tuser  	,// 
	 input  logic                         					i_axi_clk	       	,
	 input  logic                         					i_axi_rst_n 	   	, 
     output logic											o_axif_rd_start 	,	
     output logic [31:0]									o_axif_rd_adrs		,
     output logic [ 7:0] 									o_axif_rd_len		,
     output logic											o_axif_rd_dfull		,	
     input  logic  											i_axif_rd_dvalid	, 
     input  logic [AXI_DATA_WIDTH-1:0]						i_axif_rd_data  	, 
     input  logic											i_axif_rd_done  	, 
	 output logic  											o_axif_wr_start     ,
	 output logic [31:0] 									o_axif_wr_adrs      ,
	 output logic [ 7:0] 									o_axif_wr_len       ,
	 input  logic  	  										i_axif_wr_dvalid    ,
	 output logic [AXI_DATA_WIDTH-1:0]						o_axif_wr_data  	,
	 input  logic 											i_axif_wr_done    
); 
  `include "./../../define_isp.sv"  
  
  parameter AXI_MAX_BURST_LEN	= AXI_DATA_WIDTH/8 * 256 > 4096 ? 4096/(AXI_DATA_WIDTH/8) : 256;
  parameter ONE_MAX_BURST_BYTE	= AXI_MAX_BURST_LEN * AXI_DATA_WIDTH/8 ;
  
  parameter M_PIXEL_WIDTH = 16; 
  parameter ONE_LINE_BYTE_NUM = PIXEL_LINE_WIDTH_MAX*(M_PIXEL_WIDTH/8); 

  parameter LINE_MAX_BURST_TIMES	= (ONE_LINE_BYTE_NUM + ONE_MAX_BURST_BYTE - 1)/ONE_MAX_BURST_BYTE;   
  parameter LINE_END_BURST_LEN		= ((ONE_LINE_BYTE_NUM%ONE_MAX_BURST_BYTE)+(AXI_DATA_WIDTH/8)-1)/(AXI_DATA_WIDTH/8);
  parameter LINE_AXI_END_BEAT_BNUM  =  ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8) == 0 ?
                                       (AXI_DATA_WIDTH/8) : 
                                       ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8);
  parameter ONE_LINE_NEED_ADDR = LINE_MAX_BURST_TIMES * ONE_MAX_BURST_BYTE;								   
  
  parameter ST_IDLE		 = 3'b001; 
  parameter ST_WAIT_SOF  = 3'b010;  
  parameter ST_STS_ING 	 = 3'b100;  
    
  logic 		frar_frame_sync=0; 
  
  logic [2:0] 	sts_c_state;
  logic [2:0] 	sts_n_state;

  logic [$clog2(MAX_STATISTIC_FNUM):0]			statistic_frame_cnt=0;
 
  logic                                       	r_s_axis_tvalid=0;
  logic [PIXEL_TAP_NUM-1:0] [M_PIXEL_WIDTH-1:0]	r_s_axis_tdata =0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	r_s_axis_tuser =0;
 
  logic                                       	fraw_axis_tvalid=0;
  logic [PIXEL_TAP_NUM-1:0] [M_PIXEL_WIDTH-1:0]	fraw_axis_tdata =0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	fraw_axis_tuser =0;
  logic 										fraw_axis_tready;
  
  logic                                       	frar_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [M_PIXEL_WIDTH-1:0]	frar_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	frar_axis_tuser ;
  logic 										frar_axis_tready;

  logic                                       	s_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [M_PIXEL_WIDTH-1:0]	s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	s_axis_tuser ;

  logic                                       	m_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [M_PIXEL_WIDTH-1:0]	m_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	m_axis_tuser ;
  
  logic  										s_axis_fifo_full  ;
  logic  										s_axis_fifo_empty ;
  logic  										m_axis_fifo_full  ;
  logic  										m_axis_fifo_empty ;  
  
  always @ (posedge i_pixel_clk) begin 
		 if(o_s_axis_tready) begin 
			 r_s_axis_tvalid <= i_s_axis_tvalid;
			 r_s_axis_tuser  <= i_s_axis_tuser ;
			 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
				 r_s_axis_tdata[i] <= i_s_axis_tdata[i];
			 end 
		 end 
  end 
  
 
//stage 1: sts_c_state  <= sts_n_state;   
  always @ (posedge i_pixel_clk) 
		 if(~i_pixel_rst_n) 
  			sts_c_state <= ST_IDLE;
  else		sts_c_state <= sts_n_state;   
//stage 2: sts_n_state change
 always @ (*) 
         case(sts_c_state)
                ST_IDLE  :       if(i_statistic_start)        
				                                     sts_n_state = ST_WAIT_SOF;
				            else                     sts_n_state = ST_IDLE;	
				ST_WAIT_SOF :	 if(~i_statistic_start)
													 sts_n_state = ST_IDLE;	  
							else if(i_s_axis_tvalid & i_s_axis_tuser[`SOF] & o_s_axis_tready)
				                                     sts_n_state = ST_STS_ING;
				            else                     sts_n_state = ST_WAIT_SOF;			
                ST_STS_ING  :	 if(~i_statistic_start)
													 sts_n_state = ST_IDLE;	
							else if(o_statistic_over)
													 sts_n_state = ST_IDLE;					 
                            else                     sts_n_state = ST_STS_ING;						 									 
         default : sts_n_state = ST_IDLE;
  endcase
//stage 3:;
  always @ (posedge i_pixel_clk) begin 
         case(sts_n_state)
             ST_IDLE  :
					 begin  
						 o_statistic_over   <= 0;
						 statistic_frame_cnt<= 0;
						 frar_frame_sync	<= 0;
					 end	 
			 ST_WAIT_SOF :;
             ST_STS_ING  : 
					begin   
						 if(sts_c_state == ST_WAIT_SOF)
							 frar_frame_sync <= 1'b1;
						 else if(fraw_axis_tready & fraw_axis_tvalid & fraw_axis_tuser[`EOF])
							 frar_frame_sync <= 1'b0; 
						 else 
							 frar_frame_sync <= statistic_frame_cnt <= i_statistic_frame_num;; 
						 
						 if(fraw_axis_tready & fraw_axis_tvalid & fraw_axis_tuser[`EOF])
							statistic_frame_cnt <= statistic_frame_cnt + 1'b1;		
					
						 o_statistic_over <= statistic_frame_cnt == i_statistic_frame_num;
						 
						 if(fraw_axis_tready)begin 
						 
							fraw_axis_tvalid <= s_axis_tvalid & m_axis_tvalid;
							fraw_axis_tuser  <= s_axis_tuser ;						
							for(int i=0; i<PIXEL_TAP_NUM;i++) begin 
								if(statistic_frame_cnt == 0) begin 
									fraw_axis_tdata[i] <= s_axis_tdata[i]; 
								end else begin 
									fraw_axis_tdata[i] <= s_axis_tdata[i] + m_axis_tdata[i];
								end 	 
							end
							
						 end	
					end							 
             default : ;						  
         endcase 
  end 
 
  assign o_s_axis_tready = sts_c_state == ST_STS_ING ? ~s_axis_fifo_full : 1'b1; 
  assign s_axis_tvalid   = ~s_axis_fifo_empty;
  
isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*M_PIXEL_WIDTH	) ,
     .FIFO_DEPTH     (8					  )
)
u_s_axis_fifo
(
     .Reset          ((~i_pixel_rst_n)|(sts_c_state == ST_IDLE)), //System Reset
     .WrClk          (i_pixel_clk           		 	), //(I)Wirte Clock
     .WrEn           (r_s_axis_tvalid & o_s_axis_tready	& (sts_c_state == ST_STS_ING)), //(I)Write Enable
     .WrData         ({r_s_axis_tdata,r_s_axis_tuser}	), //(I)Write Data
     .WrDNum         (								 	), //(O)Write Data Number In Fifo
     .WrFull         (s_axis_fifo_full					), //(O)Write Full
     .RdClk          (i_pixel_clk        			 	), //(I)Read Clock
     .RdEn           (s_axis_tvalid & m_axis_tvalid & fraw_axis_tready 	), //(I)Read Enable
     .RdData         ({s_axis_tdata,s_axis_tuser}		), //(O)Read Data
     .DataVal        (                    				), //(O)Data Valid
     .RdDNum         (									), //(O)Radd Data Number In Fifo
     .RdEmpty        (s_axis_fifo_empty					)  //(O)Read FifoEmpty
);	
 
  assign frar_axis_tready = sts_c_state == ST_STS_ING ? ~m_axis_fifo_full : 1'b1;
  assign m_axis_tvalid	  = ~m_axis_fifo_empty;
   
isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*M_PIXEL_WIDTH	) ,
     .FIFO_DEPTH     (8					  )
)
u_m_axis_fifo
(
     .Reset          ((~i_pixel_rst_n)|(sts_c_state == ST_IDLE)), //System Reset
     .WrClk          (i_pixel_clk           		 	), //(I)Wirte Clock
     .WrEn           (frar_axis_tvalid & frar_axis_tready	), //(I)Write Enable
     .WrData         ({frar_axis_tdata,frar_axis_tuser}	), //(I)Write Data
     .WrDNum         (								 	), //(O)Write Data Number In Fifo
     .WrFull         (m_axis_fifo_full					), //(O)Write Full
     .RdClk          (i_pixel_clk        			 	), //(I)Read Clock
     .RdEn           (s_axis_tvalid & m_axis_tvalid & fraw_axis_tready), //(I)Read Enable
     .RdData         ({m_axis_tdata,m_axis_tuser}		), //(O)Read Data
     .DataVal        (                    				), //(O)Data Valid
     .RdDNum         (									), //(O)Radd Data Number In Fifo
     .RdEmpty        (m_axis_fifo_empty					)  //(O)Read FifoEmpty
);


 
  
isp_framebuffer_write#( 
  .AXIS_DATA_WIDTH			(PIXEL_TAP_NUM*M_PIXEL_WIDTH), 
  .AXI_DATA_WIDTH			(AXI_DATA_WIDTH				),
  .AXI_MAX_BURST_LEN 		(AXI_MAX_BURST_LEN			), 
  .ONE_MAX_BURST_BYTE		(ONE_MAX_BURST_BYTE			),
  .AXIF_NUM					(AXIF_NUM					),
  .PIXEL_LINE_WIDTH_MAX		(PIXEL_LINE_WIDTH_MAX		)
)		
u_isp_framebuffer_write
(			 						 
  .i_pixel_clk        		(i_pixel_clk  				), 
  .i_pixel_rst_n      		(i_pixel_rst_n				),   
  .i_y_height				(i_y_height					), 
  .i_frame_write_start_addr (FRAME_START_ADDR			),
  .i_line_max_burst_times	(LINE_MAX_BURST_TIMES		),
  .i_line_end_burst_len	   	(LINE_END_BURST_LEN	 		), 
  .i_s_axis_tvalid    		(fraw_axis_tvalid			), 
  .i_s_axis_tuser     		(fraw_axis_tuser			),
  .i_s_axis_tdata     		(fraw_axis_tdata			),
  .o_s_axis_tready    		(fraw_axis_tready			),
  .i_axi_clk	       		(i_axi_clk					),
  .i_axi_rst_n 	   			(i_axi_rst_n				), 
  .o_axif_wr_start          (o_axif_wr_start   			),
  .o_axif_wr_adrs           (o_axif_wr_adrs    			),
  .o_axif_wr_len            (o_axif_wr_len     			),
  .i_axif_wr_dvalid			(i_axif_wr_dvalid    		),
  .o_axif_wr_data  	       	(o_axif_wr_data  			),
  .i_axif_wr_done           (i_axif_wr_done    			) 
);  
  
isp_framebuffer_read#( 
  .DEVICE_VENDOR            (DEVICE_VENDOR				),
  .DEVICE_SERIES            (DEVICE_SERIES				),
  .AXIS_DATA_WIDTH			(PIXEL_TAP_NUM*M_PIXEL_WIDTH), 
  .AXI_DATA_WIDTH			(AXI_DATA_WIDTH				),
  .AXI_MAX_BURST_LEN 		(AXI_MAX_BURST_LEN 			), 
  .ONE_MAX_BURST_BYTE		(ONE_MAX_BURST_BYTE			),
  .AXIF_NUM					(AXIF_NUM					),
  .ONE_LINE_NEED_ADDR		(ONE_LINE_NEED_ADDR			),
  .PIXEL_LINE_WIDTH_MAX		(PIXEL_LINE_WIDTH_MAX		),
  .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX		)
)
u_isp_framebuffer_read
(
  .i_pixel_clk       		(i_pixel_clk   				), 
  .i_pixel_rst_n     		(i_pixel_rst_n 				), 
  .i_frame_sync				(frar_frame_sync			), 
  .i_y_start				(i_y_start					),
  .i_y_height				(i_y_height					), 
  .i_y_sensor_flip			(0							),
  .i_frame_read_start_addr	(FRAME_START_ADDR			),
  .i_line_max_burst_times	(LINE_MAX_BURST_TIMES		),
  .i_line_end_burst_len		(LINE_END_BURST_LEN		  	),
  .i_line_axi_end_beat_Bnum	(LINE_AXI_END_BEAT_BNUM		),//axi burst line end last beat valid stream pixel num 
  .o_m_axis_tvalid    		(frar_axis_tvalid			), 
  .o_m_axis_tuser			(frar_axis_tuser			), 
  .o_m_axis_tdata			(frar_axis_tdata			),
  .i_m_axis_tready    		(frar_axis_tready			),
  .i_axi_clk	       		(i_axi_clk					),
  .i_axi_rst_n 	   			(i_axi_rst_n				),   
  .o_axif_rd_start          (o_axif_rd_start  			),
  .o_axif_rd_adrs	        (o_axif_rd_adrs				),
  .o_axif_rd_len	        (o_axif_rd_len				),
  .o_axif_rd_dfull	        (o_axif_rd_dfull			),
  .i_axif_rd_dvalid         (i_axif_rd_dvalid 			),
  .i_axif_rd_data           (i_axif_rd_data   			),
  .i_axif_rd_done           (i_axif_rd_done   			) 
);
  
  
  
///////////////////////debug/////////////////////////////////////
 logic [31:0] cnt_w=0;
 
 always @ (posedge i_pixel_clk) begin
	if(s_axis_tvalid & m_axis_tvalid & fraw_axis_tready & s_axis_tuser[`SOF])
		 cnt_w <= PIXEL_TAP_NUM;
	else if(s_axis_tvalid & m_axis_tvalid & fraw_axis_tready)
		 cnt_w <= cnt_w + PIXEL_TAP_NUM;
 end
 
 
 logic [31:0] cnt_r=0;
 
 always @ (posedge i_pixel_clk) begin
	if(s_axis_tvalid & m_axis_tvalid & fraw_axis_tready & m_axis_tuser[`SOF])
		 cnt_r <= PIXEL_TAP_NUM;
	else if(s_axis_tvalid & m_axis_tvalid & fraw_axis_tready)
		 cnt_r <= cnt_r + PIXEL_TAP_NUM;
 end 
///////////////////////debug/////////////////////////////////////
   
  
   

endmodule
