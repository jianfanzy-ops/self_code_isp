////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/6/4 
// Module Name           :       pixel_based_prnu
// Tool Versions         :       modelsim 10.4
// Description           :       pixel_based_prnu     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/4             v1.0     :   File Created                       zhouyang
//2026/1/14            v2.0     :   File Created                       zhouyang
module pixel_based_prnu_2AXIF #(
     parameter  DEVICE_VENDOR    		= "Xilinx"	   ,
     parameter  DEVICE_SERIES    		= "artixuplus" ,
     parameter	PIXEL_WIDTH				= 8  	,
     parameter	PIXEL_TAP_NUM			= 8  	,  
	 parameter	PIXEL_LINE_WIDTH_MAX	= 4096	, 
	 parameter	PIXEL_LINE_HEIGHT_MAX	= 4096	,
	 parameter	PIXEL_AXIS_USER_WIDTH	= 4  	,    
	 parameter	AXI_DATA_WIDTH			= 0	 	,
	 parameter	AXI_MAX_BURST_LEN 		= AXI_DATA_WIDTH/8 * 256 > 4096 ? 4096/(AXI_DATA_WIDTH/8) : 256,
	 parameter	ONE_MAX_BURST_BYTE		= AXI_MAX_BURST_LEN * AXI_DATA_WIDTH/8 
)
(
     input  logic                                        	i_pixel_clk	 				,//    
     input  logic                                        	i_pixel_rst_n   			,//  
     input  logic [15:0]                                 	i_y_start       			,
     input  logic [15:0]                                 	i_height        			,//	 
	 input  logic											i_y_sensor_flip				,
	 input  logic  								 		 	i_prnu_en       			,	  
	 input  logic [31:0] 								 	i_frame_read_start_addr 	,
	 input  logic [ 3:0] 								 	i_line_max_burst_times		, 
	 input  logic [ 8:0] 								 	i_line_end_burst_len		,
	 input  logic [ 7:0]								 	i_line_axi_end_beat_Bnum	,  
     input  logic                                        	i_s_axis_tvalid 			,//
     output logic                                        	o_s_axis_tready 			,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  	i_s_axis_tdata  			,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            	i_s_axis_tuser  			,//
     output logic                                        	o_m_axis_tvalid 			,//
     input  logic                                        	i_m_axis_tready 			,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  	o_m_axis_tdata  			,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            	o_m_axis_tuser  			,//
	 input  logic                         					i_axi_clk	       			,
	 input  logic                         					i_axi_rst_n 	   			,  
     output logic											o_axif_rd_start 			,	
     output logic [31:0]									o_axif_rd_adrs				,
     output logic [ 7:0] 									o_axif_rd_len				,
     output logic											o_axif_rd_dfull				,	
     input  logic  											i_axif_rd_dvalid   			, 
     input  logic [AXI_DATA_WIDTH-1:0]						i_axif_rd_data     			, 
     input  logic											i_axif_rd_done    		    , 
     output logic											o_axif1_rd_start 			,	
     output logic [31:0]									o_axif1_rd_adrs				,
     output logic [ 7:0] 									o_axif1_rd_len				,
     output logic											o_axif1_rd_dfull			,	
     input  logic  											i_axif1_rd_dvalid   		, 
     input  logic [AXI_DATA_WIDTH-1:0]						i_axif1_rd_data     		, 
     input  logic											i_axif1_rd_done    		  
	 
	 
	 
);


  `include "./../../define_isp.sv" 
//DSNU coe data width 
  parameter PRNU_WIDTH        = 16; 
  parameter DECIMAL_WIDTH	  = 12; 
  
  parameter ONE_LINE_BYTE_NUM = PIXEL_LINE_WIDTH_MAX*(PRNU_WIDTH/8);
  parameter ONE_LINE_NEED_ADDR= ONE_LINE_BYTE_NUM%4096 > 0 ? (ONE_LINE_BYTE_NUM/4096 + 1)*4096 : ONE_LINE_BYTE_NUM;
  
  localparam LATENCY = 4;   
 
  logic 	   frar_frame_sync  = 0;
  logic [15:0] y_start0 = 0;
  logic [15:0] y_start1 = 0;
  
  logic                                       	frar_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PRNU_WIDTH-1:0]	frar_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	frar_axis_tuser ;
  logic 										frar_axis_tready;

  logic                                       	frar1_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PRNU_WIDTH-1:0]	frar1_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	frar1_axis_tuser ;
  logic 										frar1_axis_tready;
  
  logic 										frar_fifo_in_sel	=0;
  logic 										frar_fifo_in_tvalid   ;
  logic [PIXEL_TAP_NUM-1:0] [PRNU_WIDTH-1:0]	frar_fifo_in_tdata    ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	frar_fifo_in_tuser    ;
  
  
  logic                                       	s_axis_tvalid; 
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]	s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	s_axis_tuser ;

  logic                                       	m_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PRNU_WIDTH-1:0]	m_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	m_axis_tuser ;
  

  logic											s_axis_fifo_rd_en ;
  logic  										s_axis_fifo_full  ;
  logic  										s_axis_fifo_empty ;
  logic  										m_axis_fifo_full  ;
  logic  										m_axis_fifo_empty ;  
  logic 										m_axis_fifo_rd_en ;
  
  logic                                        	out_axis_tvalid    ; 
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  	out_axis_tdata   =0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            	out_axis_tuser     ;
  logic											out_axis_tready	   ;
  logic										 	toggle_en;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+PRNU_WIDTH -1:0] prnu_mult_data;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] 	r_s_axis_tdata;

  always @ (posedge i_pixel_clk) begin 
		 if(~i_pixel_rst_n)
			 frar_frame_sync <= 1'b0;
	else if(o_m_axis_tuser[`EOF] & o_m_axis_tvalid & i_m_axis_tready)
			 frar_frame_sync <= 1'b0;
	else     
			 frar_frame_sync <= toggle_en;
  end
 
isp_framebuffer_read#( 
  .DEVICE_VENDOR            (DEVICE_VENDOR				),
  .DEVICE_SERIES            (DEVICE_SERIES				),
  .AXIS_DATA_WIDTH			(PIXEL_TAP_NUM*PRNU_WIDTH	), 
  .AXI_DATA_WIDTH			(AXI_DATA_WIDTH				),
  .AXI_MAX_BURST_LEN 		(AXI_MAX_BURST_LEN 			), 
  .ONE_MAX_BURST_BYTE		(ONE_MAX_BURST_BYTE			),
  .ONE_LINE_NEED_ADDR		(ONE_LINE_NEED_ADDR			),
  .AXIF_NUM					(2							),
  .PIXEL_LINE_WIDTH_MAX		(PIXEL_LINE_WIDTH_MAX		),
  .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX		)
)
u_isp_framebuffer_read
(
  .i_pixel_clk       		(i_pixel_clk   				), 
  .i_pixel_rst_n     		(i_pixel_rst_n 				), 
  .i_frame_sync				(frar_frame_sync			), 
  .i_y_height				({1'b0,i_height[15:1]}		),  
  .i_y_start       			(y_start0					), 
  .i_y_sensor_flip	 		(i_y_sensor_flip			), 
  .i_frame_read_start_addr	(i_frame_read_start_addr	),
  .i_line_max_burst_times	(i_line_max_burst_times		),
  .i_line_end_burst_len		(i_line_end_burst_len		),
  .i_line_axi_end_beat_Bnum	(i_line_axi_end_beat_Bnum	),//axi burst line end last beat valid stream pixel num 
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
 
isp_framebuffer_read#( 
  .DEVICE_VENDOR            (DEVICE_VENDOR				),
  .DEVICE_SERIES            (DEVICE_SERIES				),
  .AXIS_DATA_WIDTH			(PIXEL_TAP_NUM*PRNU_WIDTH	), 
  .AXI_DATA_WIDTH			(AXI_DATA_WIDTH				),
  .AXI_MAX_BURST_LEN 		(AXI_MAX_BURST_LEN 			), 
  .ONE_MAX_BURST_BYTE		(ONE_MAX_BURST_BYTE			), 
  .ONE_LINE_NEED_ADDR		(ONE_LINE_NEED_ADDR			),
  .AXIF_NUM					(2							),
  .PIXEL_LINE_WIDTH_MAX		(PIXEL_LINE_WIDTH_MAX		),
  .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX		)
)
u1_isp_framebuffer_read
(
  .i_pixel_clk       		(i_pixel_clk   				), 
  .i_pixel_rst_n     		(i_pixel_rst_n 				), 
  .i_frame_sync				(frar_frame_sync			), 
  .i_y_start       			(y_start1					), 
  .i_y_sensor_flip	 		(i_y_sensor_flip			), 
  .i_y_height				({1'b0,i_height[15:1]}		), 
  .i_frame_read_start_addr	(i_frame_read_start_addr	),
  .i_line_max_burst_times	(i_line_max_burst_times		),
  .i_line_end_burst_len		(i_line_end_burst_len		),
  .i_line_axi_end_beat_Bnum	(i_line_axi_end_beat_Bnum	),//axi burst line end last beat valid stream pixel num 
  .o_m_axis_tvalid    		(frar1_axis_tvalid			), 
  .o_m_axis_tuser			(frar1_axis_tuser			), 
  .o_m_axis_tdata			(frar1_axis_tdata			),
  .i_m_axis_tready    		(frar1_axis_tready			),
  .i_axi_clk	       		(i_axi_clk					),
  .i_axi_rst_n 	   			(i_axi_rst_n				),  
  .o_axif_rd_start          (o_axif1_rd_start  			),
  .o_axif_rd_adrs	        (o_axif1_rd_adrs			),
  .o_axif_rd_len	        (o_axif1_rd_len				),
  .o_axif_rd_dfull	        (o_axif1_rd_dfull			),
  .i_axif_rd_dvalid         (i_axif1_rd_dvalid 			),
  .i_axif_rd_data           (i_axif1_rd_data   			),
  .i_axif_rd_done           (i_axif1_rd_done   			)   
);  
 
 
  assign o_s_axis_tready =  i_pixel_rst_n ? ~s_axis_fifo_full : 1'b1; 
  assign s_axis_tvalid   = ~s_axis_fifo_empty;
  
  assign s_axis_fifo_rd_en = toggle_en ? s_axis_tvalid & m_axis_tvalid & out_axis_tready : s_axis_tvalid & out_axis_tready;
  
isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*PIXEL_WIDTH) ,
     .FIFO_DEPTH     (8					  )
)
u_s_axis_fifo
(
     .Reset          ((~i_pixel_rst_n) 					), //System Reset
     .WrClk          (i_pixel_clk           		 	), //(I)Wirte Clock
     .WrEn           (i_s_axis_tvalid & o_s_axis_tready	), //(I)Write Enable
     .WrData         ({i_s_axis_tdata,i_s_axis_tuser}	), //(I)Write Data
     .WrDNum         (								 	), //(O)Write Data Number In Fifo
     .WrFull         (s_axis_fifo_full					), //(O)Write Full
     .RdClk          (i_pixel_clk        			 	), //(I)Read Clock
     .RdEn           (s_axis_fifo_rd_en					), //(I)Read Enable
     .RdData         ({s_axis_tdata,s_axis_tuser}		), //(O)Read Data
     .DataVal        (                    				), //(O)Data Valid
     .RdDNum         (									), //(O)Radd Data Number In Fifo
     .RdEmpty        (s_axis_fifo_empty					)  //(O)Read FifoEmpty
);	
 
  assign frar_axis_tready  = i_pixel_rst_n ? (~m_axis_fifo_full) & (~frar_fifo_in_sel) : 1'b1;
  assign frar1_axis_tready = i_pixel_rst_n ? (~m_axis_fifo_full) & ( frar_fifo_in_sel) : 1'b1;
  
  always @ (posedge i_pixel_clk) begin 
		 if((~i_pixel_rst_n)|(~frar_frame_sync))
			 frar_fifo_in_sel <= i_y_sensor_flip;
	else if(frar_fifo_in_tvalid && frar_fifo_in_tuser[`EOL] &&  (~m_axis_fifo_full))		 
			 frar_fifo_in_sel <= ~frar_fifo_in_sel;
  end 

 
  assign frar_fifo_in_tdata = frar_fifo_in_sel ? frar1_axis_tdata  : frar_axis_tdata ;
  assign frar_fifo_in_tuser = frar_fifo_in_sel ? {frar1_axis_tuser[PIXEL_AXIS_USER_WIDTH-1:1],1'b0} : {frar_axis_tuser[PIXEL_AXIS_USER_WIDTH-1:`EOF+1],1'b0,frar_axis_tuser[`EOF-1:0]}; 
  assign frar_fifo_in_tvalid= frar_fifo_in_sel ? frar1_axis_tvalid : frar_axis_tvalid;
 
  always @ (posedge i_pixel_clk) begin 
	y_start0 <= ~i_y_sensor_flip ? i_y_start : i_y_start + 1'b1;	 
	y_start1 <=  i_y_sensor_flip ? i_y_start : i_y_start + 1'b1;	   
  end
   
  assign m_axis_tvalid	  = ~m_axis_fifo_empty;
  assign m_axis_fifo_rd_en= s_axis_tvalid & m_axis_tvalid & out_axis_tready & toggle_en;
  
isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*PRNU_WIDTH	) ,
     .FIFO_DEPTH     (8					  )
)
u_m_axis_fifo
(
     .Reset          ((~i_pixel_rst_n)|(~frar_frame_sync)), //System Reset
     .WrClk          (i_pixel_clk           		 	), //(I)Wirte Clock
     .WrEn           (frar_fifo_in_tvalid && (~m_axis_fifo_full)), //(I)Write Enable
     .WrData         ({frar_fifo_in_tdata,frar_fifo_in_tuser}), //(I)Write Data
     .WrDNum         (								 	), //(O)Write Data Number In Fifo
     .WrFull         (m_axis_fifo_full					), //(O)Write Full
     .RdClk          (i_pixel_clk        			 	), //(I)Read Clock
     .RdEn           (m_axis_fifo_rd_en					), //(I)Read Enable
     .RdData         ({m_axis_tdata,m_axis_tuser}		), //(O)Read Data
     .DataVal        (                    				), //(O)Data Valid
     .RdDNum         (									), //(O)Radd Data Number In Fifo
     .RdEmpty        (m_axis_fifo_empty					)  //(O)Read FifoEmpty
);
 

///////////////////////debug/////////////////////////////////////
 logic [31:0] cnt_s=0;
 
 always @ (posedge i_pixel_clk) begin
	if(s_axis_fifo_rd_en & s_axis_tuser[`SOF])
		 cnt_s <= PIXEL_TAP_NUM;
	else if(s_axis_fifo_rd_en)
		 cnt_s <= cnt_s + PIXEL_TAP_NUM;
 end
 
 
 logic [31:0] cnt_m=0;
 
 always @ (posedge i_pixel_clk) begin
	if(m_axis_fifo_rd_en & m_axis_tuser[`SOF])
		 cnt_m <= PIXEL_TAP_NUM;
	else if(m_axis_fifo_rd_en)
		 cnt_m <= cnt_m + PIXEL_TAP_NUM;
 end 
///////////////////////debug///////////////////////////////////// 


genvar j;
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : PRNU_MULT
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (PIXEL_WIDTH  ),
             .WIDTH_IN_B    (PRNU_WIDTH   ),
        	 .LATENCY       (LATENCY      )
        )
        u_multiplier_top
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (out_axis_tready  ),
        	 .i_data_a      (s_axis_tdata[j]  ),
        	 .i_data_b      (m_axis_tdata[j]  ),
        	 .o_data_r      (prnu_mult_data[j])	 
        );
    end 
endgenerate

 
syncroniser_isp #(
     .WIDTH        (PIXEL_AXIS_USER_WIDTH + 1),
	 .SYNC_LATENCY (LATENCY + 1)
)
u_delay_stream
(	 .i_clk        (i_pixel_clk						),
	 .i_in         ({s_axis_fifo_rd_en,s_axis_tuser}),
	 .i_condition  (out_axis_tready					),
	 .o_out        ({out_axis_tvalid,out_axis_tuser})
);

syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM*PIXEL_WIDTH),
	 .SYNC_LATENCY (LATENCY)
)
u1_delay_stream
(	 .i_clk        (i_pixel_clk		),
	 .i_in         ({s_axis_tdata}	),
	 .i_condition  (out_axis_tready	),
	 .o_out        ({r_s_axis_tdata})
);
 
  always @ (posedge i_pixel_clk) begin  
	for(int i=0; i<PIXEL_TAP_NUM;i++) begin 
		 if(out_axis_tready) begin   
			if(toggle_en && (|(prnu_mult_data[i][PIXEL_WIDTH+PRNU_WIDTH -1 -:(PRNU_WIDTH - DECIMAL_WIDTH)]))) 
				 out_axis_tdata[i] <= {PIXEL_WIDTH{1'b1}} ;
			else if(toggle_en)
				 out_axis_tdata[i] <= prnu_mult_data[i][PIXEL_WIDTH+DECIMAL_WIDTH -1 -:PIXEL_WIDTH];
			else 
				 out_axis_tdata[i] <= r_s_axis_tdata[i];
		 end	 
	end
  end  
///////////////////////debug///////////////////////////////////// 


 logic [31:0] cnt_out=0;
 
 always @ (posedge i_pixel_clk) begin
	if(out_axis_tvalid & out_axis_tready & out_axis_tuser[`SOF])
		 cnt_out <= PIXEL_TAP_NUM;
	else if(out_axis_tvalid & out_axis_tready)
		 cnt_out <= cnt_out + PIXEL_TAP_NUM;
 end 
///////////////////////debug///////////////////////////////////// 
 

  stream_fifo_add_line_gap#(
     .TOTAL_WIDTH       (PIXEL_TAP_NUM*PIXEL_WIDTH+PIXEL_AXIS_USER_WIDTH), 
     .LINE_GAP_CYCLE    (8)
  )   
  u_stream_fifo_add_line_gap
  (    
     .i_pixel_clk	  	(i_pixel_clk		),//    
     .i_pixel_rst_n		(i_pixel_rst_n		), 
     .i_s_axis_tvalid  	(out_axis_tvalid	),//
     .o_s_axis_tready  	(out_axis_tready 	),//
     .i_s_axis_tdata   	({out_axis_tuser,out_axis_tdata}),//
     .i_s_axis_eol   	(out_axis_tuser[`EOL]	),//
     .o_m_axis_tvalid   (o_m_axis_tvalid		),//  
     .i_m_axis_tready   (i_m_axis_tready		),//  	
     .o_m_axis_tdata    ({o_m_axis_tuser,o_m_axis_tdata}),//  
     .o_m_axis_eol      (	) //  
  );
///////////////////////debug///////////////////////////////////// 


 logic [31:0] cnt_prnu_out=0;
 
 always @ (posedge i_pixel_clk) begin
	if(o_m_axis_tvalid & i_m_axis_tready & o_m_axis_tuser[`SOF])
		 cnt_prnu_out <= PIXEL_TAP_NUM;
	else if(o_m_axis_tvalid & i_m_axis_tready)
		 cnt_prnu_out <= cnt_prnu_out + PIXEL_TAP_NUM;
 end 
///////////////////////debug///////////////////////////////////// 
 
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk         	),//    
     .i_pixel_rst_n     (i_pixel_rst_n       	),//
     .i_toggle_signal   (i_prnu_en           	),//
     .i_axis_valid_bac  (o_m_axis_tvalid     	),//
     .i_axis_tuser_bac  (o_m_axis_tuser      	),//
     .i_axis_valid_fro  (s_axis_tvalid			),//
     .i_axis_tuser_fro  (s_axis_tuser			),//
     .i_axis_ready      (i_m_axis_tready		),   	 
     .o_toggle_signal   (toggle_en				) 
);


endmodule
