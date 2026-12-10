////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/6/4 
// Module Name           :       pixel_based_FFC
// Tool Versions         :       modelsim 10.4
// Description           :       pixel_based_FFC     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/4             v1.0     :   File Created                       zhouyang

module pixel_based_FFC #(
     parameter	DEVICE_VENDOR          = "Xilinx"	,
     parameter	DEVICE_SERIES          = "artixuplus" 	,
     parameter	PIXEL_WIDTH            = 10  	,
     parameter	PIXEL_TAP_NUM          = 4  	,  
     parameter	PIXEL_LINE_WIDTH_MAX   = 5120	,
	 parameter	PIXEL_LINE_HEIGHT_MAX  = 4096	,
     parameter	PIXEL_AXIS_USER_WIDTH  = 4		, 
     parameter	DSNU_START_ADDR        = 0		,
     parameter	PRNU_START_ADDR        = 0		,
	 parameter	FFC_STA_START_ADDR	   = 0		,
	 parameter	AXI_ADDR_WIDTH         = 32		,
	 parameter	AXI_DATA_WIDTH         = 256	 
)
(
     input  logic                                        i_pixel_clk	  	,//    
     input  logic                                        i_pixel_rst_n    	,//
     input  logic										 i_y_sensor_flip	,			 
     input  logic [15:0]                                 i_width          	,//
     input  logic [15:0]								 i_x_start        	,
     input  logic [15:0]                                 i_height         	,//
     input  logic [15:0]                                 i_y_start        	, 
     input  logic                                        i_dsnu_en    	  	,
     input  logic                                        i_prnu_en    	  	, 
     input  logic                                        i_ffc_sta_start	, 
	 output logic										 o_ffc_sta_done		,
	 input  logic [7:0]									 i_statistic_frame_num,
     input  logic                                        i_s_axis_tvalid 	,//
     output logic                                        o_s_axis_tready 	,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  	,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  	,//
     output logic                                        o_m_axis_tvalid 	,//
     input  logic                                        i_m_axis_tready 	,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  	,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  	,//
     input  logic                                        i_axi_clk	  		,//    
     input  logic                                        i_axi_rst_n    	,//
     output logic [4:0]									 o_axif_rd_start 	,	
     output logic [4:0] [31:0]							 o_axif_rd_adrs		,
     output logic [4:0] [ 7:0] 							 o_axif_rd_len		,
     output logic [4:0]									 o_axif_rd_dfull	,
     input  logic [4:0]  								 i_axif_rd_dvalid   , 
     input  logic [4:0] [AXI_DATA_WIDTH-1:0]			 i_axif_rd_data     , 
     input  logic [4:0]									 i_axif_rd_done     ,
	 output logic [1:0]									 o_axif_wr_start    ,
	 output logic [1:0][31:0]							 o_axif_wr_adrs     ,
	 output logic [1:0][ 7:0]							 o_axif_wr_len      ,
	 input  logic [1:0]									 i_axif_wr_dvalid   ,
	 output logic [1:0][AXI_DATA_WIDTH-1:0]				 o_axif_wr_data  	,
	 input  logic [1:0]									 i_axif_wr_done     
); 
  `include "./axif_id_define.sv"
  parameter ONE_MAX_BURST_BYTE = AXI_DATA_WIDTH/8*256>4096 ? 4096 : AXI_DATA_WIDTH/8*256;
  parameter AXI_MAX_BURST_LEN  = ONE_MAX_BURST_BYTE/(AXI_DATA_WIDTH/8);
  parameter D_PIXEL_WIDTH = 8; 
  parameter D_ONE_LINE_BYTE_NUM = PIXEL_LINE_WIDTH_MAX*(D_PIXEL_WIDTH/8);  
  parameter D_LINE_MAX_BURST_TIMES	= (D_ONE_LINE_BYTE_NUM + ONE_MAX_BURST_BYTE - 1)/ONE_MAX_BURST_BYTE;   
  parameter D_LINE_END_BURST_LEN	= ((D_ONE_LINE_BYTE_NUM%ONE_MAX_BURST_BYTE)+(AXI_DATA_WIDTH/8)-1)/(AXI_DATA_WIDTH/8);
  parameter D_LINE_AXI_END_BEAT_BNUM=  D_ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8) == 0 ?
                                       (AXI_DATA_WIDTH/8) : 
                                       D_ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8);

  parameter P_PIXEL_WIDTH = 16; 
  parameter P_ONE_LINE_BYTE_NUM = PIXEL_LINE_WIDTH_MAX*(P_PIXEL_WIDTH/8);  
  parameter P_LINE_MAX_BURST_TIMES	= (P_ONE_LINE_BYTE_NUM + ONE_MAX_BURST_BYTE - 1)/ONE_MAX_BURST_BYTE;   
  parameter P_LINE_END_BURST_LEN	= ((P_ONE_LINE_BYTE_NUM%ONE_MAX_BURST_BYTE)+(AXI_DATA_WIDTH/8)-1)/(AXI_DATA_WIDTH/8);
  parameter P_LINE_AXI_END_BEAT_BNUM=  P_ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8) == 0 ?
                                       (AXI_DATA_WIDTH/8) : 
                                       P_ONE_LINE_BYTE_NUM%(AXI_DATA_WIDTH/8);
									   
  parameter ONE_LINE_NEED_ADDR= P_ONE_LINE_BYTE_NUM%4096 > 0 ? (P_ONE_LINE_BYTE_NUM/4096 + 1)*4096 : P_ONE_LINE_BYTE_NUM;
  
  parameter AXIF_NUM = 2;								   
									   
  //pixel_based_FFC axis 
  logic                                      dsnu_axis_tvalid;
  logic                                      dsnu_axis_tready;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] dsnu_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          dsnu_axis_tuser ;
   
  logic  s_dsnu_axis_tready;
   
  logic [AXIF_NUM-1:0]									   sta_axis_tready; 
  logic [AXIF_NUM-1:0]                                     sta_axis_tvalid; 
  logic [AXIF_NUM-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] sta_axis_tdata ;
  logic [AXIF_NUM-1:0][PIXEL_AXIS_USER_WIDTH-1:0]          sta_axis_tuser ;
   
generate if(AXIF_NUM == 2) 
begin : STA_PROC_2AXIF
 
 
decimation_y #(
     .PIXEL_WIDTH            (PIXEL_WIDTH			),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM			),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ), 
	 .DECIMATION_NUM		 (AXIF_NUM				) 
)
u_decimation_y
(
     .i_pixel_clk	  		 (i_pixel_clk			), 
     .i_pixel_rst_n    		 (i_pixel_rst_n			), 
	 .i_y_hegiht			 (i_height				),
     .i_s_axis_tvalid   	 (i_s_axis_tvalid		), 
     .o_s_axis_tready   	 ( 						), 
     .i_s_axis_tdata    	 (i_s_axis_tdata		), 
     .i_s_axis_tuser    	 (i_s_axis_tuser		), 
     .o_m_axis_tvalid   	 (sta_axis_tvalid		), 
     .i_m_axis_tready   	 (o_s_axis_tready		), 
     .o_m_axis_tdata    	 (sta_axis_tdata		), 
     .o_m_axis_tuser    	 (sta_axis_tuser		)  
);

  assign o_s_axis_tready = sta_axis_tready[0] & sta_axis_tready[1] & s_dsnu_axis_tready;
 
pixel_based_statistic #( 
	 .DEVICE_VENDOR			(DEVICE_VENDOR			),
	 .DEVICE_SERIES			(DEVICE_SERIES			),
     .PIXEL_WIDTH          	(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM        	(PIXEL_TAP_NUM			),  
	 .PIXEL_AXIS_USER_WIDTH	(PIXEL_AXIS_USER_WIDTH	), 
	 .AXI_ADDR_WIDTH       	(AXI_ADDR_WIDTH       	),
	 .AXI_DATA_WIDTH       	(AXI_DATA_WIDTH       	),//
	 .FRAME_START_ADDR		(FFC_STA_START_ADDR		),
	 .MAX_STATISTIC_FNUM	(16						),
	 .PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX	),
	 .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX	),
	 .AXIF_NUM				(AXIF_NUM				)
)
u_pixel_based_statistic
(
     .i_pixel_clk	  	 	(i_pixel_clk			),//  
     .i_pixel_rst_n			(i_pixel_rst_n			),//  
	 .i_y_height			({1'b0,i_height[15:1]}	), 
     .i_y_start				(0						),
     .i_statistic_frame_num	(i_statistic_frame_num	),//	 
     .i_statistic_start		(i_ffc_sta_start		),// 
     .i_statistic_stop		(0						),//	 
	 .o_statistic_over   	(						),//  
     .i_s_axis_tvalid 		(sta_axis_tvalid[0]&o_s_axis_tready),//
     .o_s_axis_tready 		(sta_axis_tready[0]		),//
     .i_s_axis_tdata  		(sta_axis_tdata [0]		),//
     .i_s_axis_tuser  		(sta_axis_tuser [0]		),// 
	 .i_axi_clk	       		(i_axi_clk				),
	 .i_axi_rst_n 	   		(i_axi_rst_n			),
	 .o_axif_rd_start 		(o_axif_rd_start 	[`STA_RD0] ),
	 .o_axif_rd_adrs		(o_axif_rd_adrs		[`STA_RD0] ),
	 .o_axif_rd_len			(o_axif_rd_len		[`STA_RD0] ),
	 .o_axif_rd_dfull		(o_axif_rd_dfull	[`STA_RD0] ),
	 .i_axif_rd_dvalid		(i_axif_rd_dvalid	[`STA_RD0] ),
	 .i_axif_rd_data  		(i_axif_rd_data  	[`STA_RD0] ),
	 .i_axif_rd_done  		(i_axif_rd_done  	[`STA_RD0] ),
	 .o_axif_wr_start       (o_axif_wr_start 	[`STA_WR0] ),
	 .o_axif_wr_adrs        (o_axif_wr_adrs  	[`STA_WR0] ),
	 .o_axif_wr_len         (o_axif_wr_len   	[`STA_WR0] ),
	 .i_axif_wr_dvalid      (i_axif_wr_dvalid	[`STA_WR0] ),
	 .o_axif_wr_data  	    (o_axif_wr_data  	[`STA_WR0] ),
	 .i_axif_wr_done        (i_axif_wr_done  	[`STA_WR0] ) 
); 

pixel_based_statistic #( 
	 .DEVICE_VENDOR			(DEVICE_VENDOR			),
	 .DEVICE_SERIES			(DEVICE_SERIES			),
     .PIXEL_WIDTH          	(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM        	(PIXEL_TAP_NUM			),  
	 .PIXEL_AXIS_USER_WIDTH	(PIXEL_AXIS_USER_WIDTH	), 
	 .AXI_ADDR_WIDTH       	(AXI_ADDR_WIDTH       	),
	 .AXI_DATA_WIDTH       	(AXI_DATA_WIDTH       	),//
	 .FRAME_START_ADDR		(FFC_STA_START_ADDR+ONE_LINE_NEED_ADDR),
	 .MAX_STATISTIC_FNUM	(16						),
	 .PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX	),
	 .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX	),
	 .AXIF_NUM				(AXIF_NUM				)
)
u1_pixel_based_statistic
(
     .i_pixel_clk	  	 	(i_pixel_clk			),//  
     .i_pixel_rst_n			(i_pixel_rst_n			),//  
	 .i_y_height			({1'b0,i_height[15:1]}	),
     .i_y_start				(0						),
     .i_statistic_frame_num	(i_statistic_frame_num	),//	 
     .i_statistic_start		(i_ffc_sta_start		),// 
     .i_statistic_stop		(0						),//	 
	 .o_statistic_over   	(o_ffc_sta_done			),//  
     .i_s_axis_tvalid 		(sta_axis_tvalid[1]&o_s_axis_tready),//
     .o_s_axis_tready 		(sta_axis_tready[1]		),//
     .i_s_axis_tdata  		(sta_axis_tdata [1]		),//
     .i_s_axis_tuser  		(sta_axis_tuser [1]		),// 
	 .i_axi_clk	       		(i_axi_clk				),
	 .i_axi_rst_n 	   		(i_axi_rst_n			),
	 .o_axif_rd_start 		(o_axif_rd_start 	[`STA_RD1] ),
	 .o_axif_rd_adrs		(o_axif_rd_adrs		[`STA_RD1] ),
	 .o_axif_rd_len			(o_axif_rd_len		[`STA_RD1] ),
	 .o_axif_rd_dfull		(o_axif_rd_dfull	[`STA_RD1] ),
	 .i_axif_rd_dvalid		(i_axif_rd_dvalid	[`STA_RD1] ),
	 .i_axif_rd_data  		(i_axif_rd_data  	[`STA_RD1] ),
	 .i_axif_rd_done  		(i_axif_rd_done  	[`STA_RD1] ),
	 .o_axif_wr_start       (o_axif_wr_start 	[`STA_WR1] ),
	 .o_axif_wr_adrs        (o_axif_wr_adrs  	[`STA_WR1] ),
	 .o_axif_wr_len         (o_axif_wr_len   	[`STA_WR1] ),
	 .i_axif_wr_dvalid      (i_axif_wr_dvalid	[`STA_WR1] ),
	 .o_axif_wr_data  	    (o_axif_wr_data  	[`STA_WR1] ),
	 .i_axif_wr_done        (i_axif_wr_done  	[`STA_WR1] ) 
);  
   
  
end else begin : STA_PROC

  assign o_s_axis_tready = sta_axis_tready[0] & s_dsnu_axis_tready;
  
pixel_based_statistic #( 
	 .DEVICE_VENDOR			(DEVICE_VENDOR			),
	 .DEVICE_SERIES			(DEVICE_SERIES			),
     .PIXEL_WIDTH          	(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM        	(PIXEL_TAP_NUM			),  
	 .PIXEL_AXIS_USER_WIDTH	(PIXEL_AXIS_USER_WIDTH	), 
	 .AXI_ADDR_WIDTH       	(AXI_ADDR_WIDTH       	),
	 .AXI_DATA_WIDTH       	(AXI_DATA_WIDTH       	),//
	 .FRAME_START_ADDR		(FFC_STA_START_ADDR		),
	 .MAX_STATISTIC_FNUM	(16						),
	 .PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX	),
	 .PIXEL_LINE_HEIGHT_MAX	(PIXEL_LINE_HEIGHT_MAX	),
	 .AXIF_NUM				(1						)
)
u_pixel_based_statistic
(
     .i_pixel_clk	  	 	(i_pixel_clk			),//  
     .i_pixel_rst_n			(i_pixel_rst_n			),//  
	 .i_y_height			(i_height				),
     .i_y_start				(1						),
     .i_statistic_frame_num	(i_statistic_frame_num	),//	 
     .i_statistic_start		(i_ffc_sta_start		),// 
     .i_statistic_stop		(0						),//	 
	 .o_statistic_over   	(o_ffc_sta_done			),//  
     .i_s_axis_tvalid 		(i_s_axis_tvalid&o_s_axis_tready),//
     .o_s_axis_tready 		(sta_axis_tready[0]		),//
     .i_s_axis_tdata  		(i_s_axis_tdata 		),//
     .i_s_axis_tuser  		(i_s_axis_tuser 		),// 
	 .i_axi_clk	       		(i_axi_clk				),
	 .i_axi_rst_n 	   		(i_axi_rst_n			),
	 .o_axif_rd_start 		(o_axif_rd_start 	[`STA_RD0] ),
	 .o_axif_rd_adrs		(o_axif_rd_adrs		[`STA_RD0] ),
	 .o_axif_rd_len			(o_axif_rd_len		[`STA_RD0] ),
	 .o_axif_rd_dfull		(o_axif_rd_dfull	[`STA_RD0] ),
	 .i_axif_rd_dvalid		(i_axif_rd_dvalid	[`STA_RD0] ),
	 .i_axif_rd_data  		(i_axif_rd_data  	[`STA_RD0] ),
	 .i_axif_rd_done  		(i_axif_rd_done  	[`STA_RD0] ),
	 .o_axif_wr_start       (o_axif_wr_start 	[`STA_WR0] ),
	 .o_axif_wr_adrs        (o_axif_wr_adrs  	[`STA_WR0] ),
	 .o_axif_wr_len         (o_axif_wr_len   	[`STA_WR0] ),
	 .i_axif_wr_dvalid      (i_axif_wr_dvalid	[`STA_WR0] ),
	 .o_axif_wr_data  	    (o_axif_wr_data  	[`STA_WR0] ),
	 .i_axif_wr_done        (i_axif_wr_done  	[`STA_WR0] )  
); 

 
end
endgenerate


pixel_based_dsnu #(                 
	 .DEVICE_VENDOR                 (DEVICE_VENDOR 			),
	 .DEVICE_SERIES                 (DEVICE_SERIES 			),
     .PIXEL_WIDTH					(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM					(PIXEL_TAP_NUM			),
	 .PIXEL_LINE_WIDTH_MAX			(PIXEL_LINE_WIDTH_MAX	), 
	 .PIXEL_LINE_HEIGHT_MAX			(PIXEL_LINE_HEIGHT_MAX	),
	 .PIXEL_AXIS_USER_WIDTH			(PIXEL_AXIS_USER_WIDTH	),
	 .AXI_DATA_WIDTH				(AXI_DATA_WIDTH			),
	 .AXI_MAX_BURST_LEN 			(AXI_MAX_BURST_LEN		),
	 .ONE_MAX_BURST_BYTE			(ONE_MAX_BURST_BYTE		)
)
u_pixel_based_dsnu
(
     .i_pixel_clk	 				(i_pixel_clk			),//    
     .i_pixel_rst_n   				(i_pixel_rst_n			),// 
	 .i_y_sensor_flip				(i_y_sensor_flip		),
     .i_y_start       				(i_y_start				),
     .i_height        				(i_height				),//	 
	 .i_dsnu_en       				(i_dsnu_en				),	  
	 .i_frame_read_start_addr 		(DSNU_START_ADDR		),
	 .i_line_max_burst_times		(D_LINE_MAX_BURST_TIMES	), 
	 .i_line_end_burst_len			(D_LINE_END_BURST_LEN	),
	 .i_line_axi_end_beat_Bnum		(D_LINE_AXI_END_BEAT_BNUM),
     .i_s_axis_tvalid 				(i_s_axis_tvalid & o_s_axis_tready),//
     .o_s_axis_tready 				(s_dsnu_axis_tready		),//
     .i_s_axis_tdata  				(i_s_axis_tdata 		),//
     .i_s_axis_tuser  				(i_s_axis_tuser 		),//
     .o_m_axis_tvalid 				(dsnu_axis_tvalid 		),//
     .i_m_axis_tready 				(dsnu_axis_tready 		),//	
     .o_m_axis_tdata  				(dsnu_axis_tdata 		),//
     .o_m_axis_tuser  				(dsnu_axis_tuser  		),// 
	 .i_axi_clk	       				(i_axi_clk	 			),
	 .i_axi_rst_n 	   				(i_axi_rst_n 			), 
	 .o_axif_rd_start 				(o_axif_rd_start 	[`DSN_RD0] ),
	 .o_axif_rd_adrs				(o_axif_rd_adrs		[`DSN_RD0] ),
	 .o_axif_rd_len					(o_axif_rd_len		[`DSN_RD0] ),
	 .o_axif_rd_dfull				(o_axif_rd_dfull	[`DSN_RD0] ),
	 .i_axif_rd_dvalid				(i_axif_rd_dvalid	[`DSN_RD0] ),
	 .i_axif_rd_data  				(i_axif_rd_data  	[`DSN_RD0] ),
	 .i_axif_rd_done  				(i_axif_rd_done  	[`DSN_RD0] )
);	
 
/* pixel_based_prnu #(
     .DEVICE_VENDOR                 (DEVICE_VENDOR			),
	 .DEVICE_SERIES                 (DEVICE_SERIES			),
     .PIXEL_WIDTH					(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM					(PIXEL_TAP_NUM			),
	 .PIXEL_LINE_WIDTH_MAX			(PIXEL_LINE_WIDTH_MAX	), 
	 .PIXEL_AXIS_USER_WIDTH			(PIXEL_AXIS_USER_WIDTH	),
	 .AXI_DATA_WIDTH				(AXI_DATA_WIDTH			),
	 .AXI_MAX_BURST_LEN 			(AXI_MAX_BURST_LEN		),
	 .ONE_MAX_BURST_BYTE			(ONE_MAX_BURST_BYTE		)
)
u_pixel_based_prnu
(
     .i_pixel_clk	 				(i_pixel_clk			),//    
     .i_pixel_rst_n   				(i_pixel_rst_n			),// 
     .i_y_start       				(i_y_start				),
     .i_height        				(i_height				),//	 
	 .i_prnu_en       				(i_prnu_en				),	  
	 .i_frame_read_start_addr 		(PRNU_START_ADDR		),
	 .i_line_max_burst_times		(P_LINE_MAX_BURST_TIMES	), 
	 .i_line_end_burst_len			(P_LINE_END_BURST_LEN	),
	 .i_line_axi_end_beat_Bnum		(P_LINE_AXI_END_BEAT_BNUM),
     .i_s_axis_tvalid 				(dsnu_axis_tvalid		),//
     .o_s_axis_tready 				(dsnu_axis_tready		),//
     .i_s_axis_tdata  				(dsnu_axis_tdata 		),//
     .i_s_axis_tuser  				(dsnu_axis_tuser 		),//
     .o_m_axis_tvalid 				(o_m_axis_tvalid 		),//
     .i_m_axis_tready 				(i_m_axis_tready 		),//	
     .o_m_axis_tdata  				(o_m_axis_tdata  		),//
     .o_m_axis_tuser  				(o_m_axis_tuser  		),// 
	 .i_axi_clk	       				(i_axi_clk	 			),
	 .i_axi_rst_n 	   				(i_axi_rst_n 			), 
	 .o_axif_rd_start 				(o_axif_rd_start 	[2] ),
	 .o_axif_rd_adrs				(o_axif_rd_adrs		[2] ),
	 .o_axif_rd_len					(o_axif_rd_len		[2] ),
	 .o_axif_rd_dfull				(o_axif_rd_dfull	[2] ),
	 .i_axif_rd_dvalid				(i_axif_rd_dvalid	[2] ),
	 .i_axif_rd_data  				(i_axif_rd_data  	[2] ),
	 .i_axif_rd_done  				(i_axif_rd_done  	[2] ) 
); */

pixel_based_prnu_2AXIF#(
     .DEVICE_VENDOR                 (DEVICE_VENDOR			),
	 .DEVICE_SERIES                 (DEVICE_SERIES			),
     .PIXEL_WIDTH					(PIXEL_WIDTH			),
     .PIXEL_TAP_NUM					(PIXEL_TAP_NUM			),
	 .PIXEL_LINE_WIDTH_MAX			(PIXEL_LINE_WIDTH_MAX	), 
	 .PIXEL_LINE_HEIGHT_MAX			(PIXEL_LINE_HEIGHT_MAX	),
	 .PIXEL_AXIS_USER_WIDTH			(PIXEL_AXIS_USER_WIDTH	),
	 .AXI_DATA_WIDTH				(AXI_DATA_WIDTH			),
	 .AXI_MAX_BURST_LEN 			(AXI_MAX_BURST_LEN		),
	 .ONE_MAX_BURST_BYTE			(ONE_MAX_BURST_BYTE		)
)
u_pixel_based_prnu
(
     .i_pixel_clk	 				(i_pixel_clk			),//    
     .i_pixel_rst_n   				(i_pixel_rst_n			),// 
     .i_y_start       				(i_y_start				),
     .i_height        				(i_height				),// 
     .i_y_sensor_flip	 			(i_y_sensor_flip		),
	 .i_prnu_en       				(i_prnu_en				),	  
	 .i_frame_read_start_addr 		(PRNU_START_ADDR		),
	 .i_line_max_burst_times		(P_LINE_MAX_BURST_TIMES	), 
	 .i_line_end_burst_len			(P_LINE_END_BURST_LEN	),
	 .i_line_axi_end_beat_Bnum		(P_LINE_AXI_END_BEAT_BNUM),
     .i_s_axis_tvalid 				(dsnu_axis_tvalid		),//
     .o_s_axis_tready 				(dsnu_axis_tready		),//
     .i_s_axis_tdata  				(dsnu_axis_tdata 		),//
     .i_s_axis_tuser  				(dsnu_axis_tuser 		),//
     .o_m_axis_tvalid 				(o_m_axis_tvalid 		),//
     .i_m_axis_tready 				(i_m_axis_tready 		),//	
     .o_m_axis_tdata  				(o_m_axis_tdata  		),//
     .o_m_axis_tuser  				(o_m_axis_tuser  		),// 
	 .i_axi_clk	       				(i_axi_clk	 			),
	 .i_axi_rst_n 	   				(i_axi_rst_n 			), 
	 .o_axif_rd_start 				(o_axif_rd_start 	[`PRN_RD0] ),
	 .o_axif_rd_adrs				(o_axif_rd_adrs		[`PRN_RD0] ),
	 .o_axif_rd_len					(o_axif_rd_len		[`PRN_RD0] ),
	 .o_axif_rd_dfull				(o_axif_rd_dfull	[`PRN_RD0] ),
	 .i_axif_rd_dvalid				(i_axif_rd_dvalid	[`PRN_RD0] ),
	 .i_axif_rd_data  				(i_axif_rd_data  	[`PRN_RD0] ),
	 .i_axif_rd_done  				(i_axif_rd_done  	[`PRN_RD0] ),
	 .o_axif1_rd_start 				(o_axif_rd_start 	[`PRN_RD1] ),
	 .o_axif1_rd_adrs				(o_axif_rd_adrs		[`PRN_RD1] ),
	 .o_axif1_rd_len				(o_axif_rd_len		[`PRN_RD1] ),
	 .o_axif1_rd_dfull				(o_axif_rd_dfull	[`PRN_RD1] ),
	 .i_axif1_rd_dvalid				(i_axif_rd_dvalid	[`PRN_RD1] ),
	 .i_axif1_rd_data  				(i_axif_rd_data  	[`PRN_RD1] ),
	 .i_axif1_rd_done  				(i_axif_rd_done  	[`PRN_RD1] ) 
);





















endmodule
