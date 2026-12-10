////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/5/17 
// Module Name           :       FFC_TOP
// Tool Versions         :       modelsim 10.4d
// Description           :       FFC_TOP   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/17            v1.0     :     File Created                     zhouyang  
module FFC_TOP#(
     parameter    DEVICE_VENDOR          	= "Xilinx"	,
     parameter    DEVICE_SERIES          	= "artixuplus" 	,
     parameter    PIXEL_WIDTH            	= 10        ,
     parameter    PIXEL_TAP_NUM          	= 2         ,  
     parameter    PIXEL_LINE_WIDTH_MAX   	= 5120      ,
     parameter    PIXEL_LINE_HEIGHT_MAX   	= 4096      ,
     parameter    PIXEL_AXIS_USER_WIDTH  	= 4  		,
     parameter    DSNU_START_ADDR        	= 0			,
     parameter    PRNU_START_ADDR        	= 0			,
     parameter    FFC_STA_START_ADDR		= 0			,
	 parameter    AXI_ADDR_WIDTH            = 32   		, 
//switch
     parameter    EN_PFFC                   = 1    		,
	 parameter    EN_CFFC                   = 1    		,
     parameter    EN_LFFC                   = 1    		,
     parameter    EN_LFFC_ON_CARD           = 1    		, 
	 parameter    EN_STATISTIC              = 0	   		,
	 parameter    EN_LFFFC_AXIF_IF			= 1			,
	 parameter    ACT_BLOCK_SIZE 			= 128		,
	 parameter    MAX_SEQUENCE_NUM 			= 2000		,
	 parameter    AXI_DATA_WIDTH			= 256		
)    
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width           ,//
     input  logic [15:0]								 i_x_start         ,
     input  logic [15:0]                                 i_height          ,//
     input  logic [15:0]                                 i_y_start         , 
     input  logic										 i_y_sensor_flip   ,
     input  logic										 i_first_frame_flag_neg,
	 input  logic 										 i_pffc_sta_start	,					  
	 output logic 										 o_pffc_sta_done	,					  
	 input  logic [ 7:0]								 i_pffc_sta_fra_num	,				  
	 input  logic										 i_pffc_dsnu_en	    ,                  
	 input  logic										 i_pffc_prnu_en	      ,     
	 input  logic                                        i_dsnu_en          ,
     input  logic                                        i_dsnu_sta_once    ,//once one frame statistic
     output logic                                        o_dsnu_sta_done    ,//once statistic done 
	 input  logic                                        i_prnu_en          ,   
     input  logic                                        i_prnu_sta_once    ,//once one frame statistic
     output logic                                        o_prnu_sta_done    ,//once statistic done  
	 input  logic        	                             i_dsnu_lut_wr_en	,
	 input  logic [31:0]	                             i_dsnu_lut_wr_addr	,
	 input  logic [31:0]	                             i_dsnu_lut_wr_din	,
	 input  logic 	    	                             i_dsnu_lut_rd_en	,
	 input  logic [31:0]	                             i_dsnu_lut_rd_addr	,
	 output logic [31:0]	                             o_dsnu_lut_rd_dout	,
	 output logic 			                             o_dsnu_lut_rd_valid,	
	 input  logic 	   	 	                             i_prnu_lut_wr_en	,
	 input  logic [31:0]	                             i_prnu_lut_wr_addr	,
	 input  logic [31:0]	                             i_prnu_lut_wr_din	,
	 input  logic 	    	                             i_prnu_lut_rd_en	,
	 input  logic [31:0]	                             i_prnu_lut_rd_addr	,
	 output logic [31:0]	                             o_prnu_lut_rd_dout	,
	 output logic 			                             o_prnu_lut_rd_valid,	 
//LF_FFC	 
     input  logic                                        i_lf_ffc_en        	,
     input  logic                                        i_lf_ffc_mode      	,	
     input  logic                                        i_lf_ffc_sta_once      ,
     output logic                                        o_lf_ffc_sta_done      ,
	 input  logic [15:0]								 i_seq_max_num	  		,
	 output logic [15:0]                                 o_x_block_num_act      ,                                       
	 output logic [15:0]         						 o_y_block_num_act      ,  
	 output logic [15:0]                                 o_x_block_num_max      ,                                       
	 output logic [15:0]         						 o_y_block_num_max      ,  	 
	 input  logic 	   	 	                             i_lf_ffc_lut_wr_en     ,
	 input  logic [31:0]	                             i_lf_ffc_lut_wr_addr   ,
	 input  logic [31:0]	                             i_lf_ffc_lut_wr_din    ,
	 input  logic 	    	                             i_lf_ffc_lut_rd_en	    ,
	 input  logic [31:0]	                             i_lf_ffc_lut_rd_addr   ,
	 output logic [31:0]	                             o_lf_ffc_lut_rd_dout   ,
	 output logic 			                             o_lf_ffc_lut_rd_valid 	, 
     input  logic                                        i_s_axis_tvalid 		,//
     output logic                                        o_s_axis_tready 		,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  		,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  		,//
     output logic                                        o_m_axis_tvalid 		,//
     input  logic                                        i_m_axis_tready 		,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  		,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  		,// 
	 input  logic                         				 i_axi_clk	      		,
	 input  logic                         				 i_axi_rst_n 	  		,
	 
	 output logic [31:0] 			     			  	 o_m_ffc_sta_axi_araddr ,
	 output logic [7:0]  			     			  	 o_m_ffc_sta_axi_arlen  ,
	 output logic [2:0]  			     			  	 o_m_ffc_sta_axi_arsize ,
	 output logic [1:0]  			     			  	 o_m_ffc_sta_axi_arburst,
	 output logic [1:0]  			     			  	 o_m_ffc_sta_axi_arlock ,
	 output logic [3:0]  			     			  	 o_m_ffc_sta_axi_arcache,
	 output logic [2:0]  			     			  	 o_m_ffc_sta_axi_arprot ,
	 output logic [3:0]  			     			  	 o_m_ffc_sta_axi_arqos  ,
	 output logic       			     			  	 o_m_ffc_sta_axi_arvalid,
	 input  logic         			     			  	 i_m_ffc_sta_axi_arready,
	 input  logic [AXI_DATA_WIDTH-1:0]  			  	 i_m_ffc_sta_axi_rdata  ,
	 input  logic [1:0]   			     			  	 i_m_ffc_sta_axi_rresp  ,
	 input  logic         			     			  	 i_m_ffc_sta_axi_rlast  ,
	 input  logic         			     			  	 i_m_ffc_sta_axi_rvalid ,
	 output logic         			     			   	 o_m_ffc_sta_axi_rready ,
	 
	 output logic [31:0] 			     			  	 o_m_lfffc_dsnu_axi_araddr ,
	 output logic [7:0]  			     			  	 o_m_lfffc_dsnu_axi_arlen  ,
	 output logic [2:0]  			     			  	 o_m_lfffc_dsnu_axi_arsize ,
	 output logic [1:0]  			     			  	 o_m_lfffc_dsnu_axi_arburst,
	 output logic [1:0]  			     			  	 o_m_lfffc_dsnu_axi_arlock ,
	 output logic [3:0]  			     			  	 o_m_lfffc_dsnu_axi_arcache,
	 output logic [2:0]  			     			  	 o_m_lfffc_dsnu_axi_arprot ,
	 output logic [3:0]  			     			  	 o_m_lfffc_dsnu_axi_arqos  ,
	 output logic       			     			  	 o_m_lfffc_dsnu_axi_arvalid,
	 input  logic         			     			  	 i_m_lfffc_dsnu_axi_arready,
	 input  logic [AXI_DATA_WIDTH-1:0]  			  	 i_m_lfffc_dsnu_axi_rdata  ,
	 input  logic [1:0]   			     			  	 i_m_lfffc_dsnu_axi_rresp  ,
	 input  logic         			     			  	 i_m_lfffc_dsnu_axi_rlast  ,
	 input  logic         			     			  	 i_m_lfffc_dsnu_axi_rvalid ,
	 output logic         			     			   	 o_m_lfffc_dsnu_axi_rready ,
	 
	 output logic [31:0] 			     			  	 o_m_ffc_prnu_axi_araddr ,
	 output logic [7:0]  			     			  	 o_m_ffc_prnu_axi_arlen  ,
	 output logic [2:0]  			     			  	 o_m_ffc_prnu_axi_arsize ,
	 output logic [1:0]  			     			  	 o_m_ffc_prnu_axi_arburst,
	 output logic [1:0]  			     			  	 o_m_ffc_prnu_axi_arlock ,
	 output logic [3:0]  			     			  	 o_m_ffc_prnu_axi_arcache,
	 output logic [2:0]  			     			  	 o_m_ffc_prnu_axi_arprot ,
	 output logic [3:0]  			     			  	 o_m_ffc_prnu_axi_arqos  ,
	 output logic       			     			  	 o_m_ffc_prnu_axi_arvalid,
	 input  logic         			     			  	 i_m_ffc_prnu_axi_arready,
	 input  logic [AXI_DATA_WIDTH-1:0]  			  	 i_m_ffc_prnu_axi_rdata  ,
	 input  logic [1:0]   			     			  	 i_m_ffc_prnu_axi_rresp  ,
	 input  logic         			     			  	 i_m_ffc_prnu_axi_rlast  ,
	 input  logic         			     			  	 i_m_ffc_prnu_axi_rvalid ,
	 output logic         			     			   	 o_m_ffc_prnu_axi_rready ,

 
	 output logic [31:0]                				 o_m_ffc_sta_axi_awaddr	,
	 output logic [ 7:0]                				 o_m_ffc_sta_axi_awlen 	,  
	 output logic [ 2:0]                				 o_m_ffc_sta_axi_awsize	,  
	 output logic [ 1:0]                				 o_m_ffc_sta_axi_awburst,  
	 output logic                       				 o_m_ffc_sta_axi_awlock	,  
	 output logic [ 3:0]                				 o_m_ffc_sta_axi_awcache,  
	 output logic [ 2:0]                				 o_m_ffc_sta_axi_awprot	,  
	 output logic [ 3:0]                				 o_m_ffc_sta_axi_awqos	,  
	 output logic                       				 o_m_ffc_sta_axi_awvalid,
	 input  logic                       				 i_m_ffc_sta_axi_awready,
	 output logic [AXI_DATA_WIDTH-1:0]  				 o_m_ffc_sta_axi_wdata	,
	 output logic [AXI_DATA_WIDTH/8-1:0]				 o_m_ffc_sta_axi_wstrb	,
	 output logic                       				 o_m_ffc_sta_axi_wlast	,
	 output logic                       				 o_m_ffc_sta_axi_wvalid	,
	 input  logic                       				 i_m_ffc_sta_axi_wready	,
	 input  logic [ 1:0]                				 i_m_ffc_sta_axi_bresp	,
	 input  logic                       				 i_m_ffc_sta_axi_bvalid	,
	 output logic                       				 o_m_ffc_sta_axi_bready ,
	 
	 output logic [31:0]                				 o_m1_ffc_sta_axi_awaddr	,
	 output logic [ 7:0]                				 o_m1_ffc_sta_axi_awlen 	,  
	 output logic [ 2:0]                				 o_m1_ffc_sta_axi_awsize	,  
	 output logic [ 1:0]                				 o_m1_ffc_sta_axi_awburst	,  
	 output logic                       				 o_m1_ffc_sta_axi_awlock	,  
	 output logic [ 3:0]                				 o_m1_ffc_sta_axi_awcache	,  
	 output logic [ 2:0]                				 o_m1_ffc_sta_axi_awprot	,  
	 output logic [ 3:0]                				 o_m1_ffc_sta_axi_awqos		,  
	 output logic                       				 o_m1_ffc_sta_axi_awvalid	,
	 input  logic                       				 i_m1_ffc_sta_axi_awready	,
	 output logic [AXI_DATA_WIDTH-1:0]  				 o_m1_ffc_sta_axi_wdata		,
	 output logic [AXI_DATA_WIDTH/8-1:0]				 o_m1_ffc_sta_axi_wstrb		,
	 output logic                       				 o_m1_ffc_sta_axi_wlast		,
	 output logic                       				 o_m1_ffc_sta_axi_wvalid	,
	 input  logic                       				 i_m1_ffc_sta_axi_wready	,
	 input  logic [ 1:0]                				 i_m1_ffc_sta_axi_bresp		,
	 input  logic                       				 i_m1_ffc_sta_axi_bvalid	,
	 output logic                       				 o_m1_ffc_sta_axi_bready  
	 
);
 
  `include "./../define_isp.sv"
  `include "./pixel_based_FFC/axif_id_define.sv"
  
  parameter RD_USER_NUM   = 6;
  parameter WR_USER_NUM   = 2;
  parameter RD_USER_WIDTH = $clog2(RD_USER_NUM) == 0 ? 1 : $clog2(RD_USER_NUM);
  //pixel_based_FFC axis 
  logic                                       	pffc_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	pffc_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	pffc_axis_tuser ;
  logic  							           	pffc_axis_tready;
  
  //column_based_FFC axis  	
  logic                                       	cffc_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	cffc_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	cffc_axis_tuser ;
  logic 							           	cffc_axis_tready;
  //low_frequency_FFC axis 	
  logic                                       	lffc_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	lffc_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	lffc_axis_tuser ;
  logic 							           	lffc_axis_tready;
   
  logic [RD_USER_NUM-1:0]                    	fbr_axif_rd_start ;
  logic [RD_USER_NUM-1:0] [31:0]             	fbr_axif_rd_adrs  ;
  logic [RD_USER_NUM-1:0] [ 7:0]             	fbr_axif_rd_len   ; 
  logic [RD_USER_NUM-1:0] 						fbr_axif_rd_dfull ;
  logic [RD_USER_NUM-1:0] 						fbr_axif_rd_dvalid;
  logic [RD_USER_NUM-1:0] [AXI_DATA_WIDTH-1:0]	fbr_axif_rd_data  ;
  logic [RD_USER_NUM-1:0] 						fbr_axif_rd_done  ;


  logic [WR_USER_NUM-1:0]						axif_wr_start 		;
  logic [WR_USER_NUM-1:0][31:0]					axif_wr_adrs  		;
  logic [WR_USER_NUM-1:0][ 7:0]					axif_wr_len   		;
  logic [WR_USER_NUM-1:0]						axif_wr_dvalid		;
  logic [WR_USER_NUM-1:0][AXI_DATA_WIDTH-1:0] 	axif_wr_data  		;
  logic [WR_USER_NUM-1:0]						axif_wr_done  		;
				
generate if(EN_PFFC) begin : PFFC_MODULE        //synthesis pffcium_filter 
			
pixel_based_FFC #(
     .DEVICE_VENDOR         	(DEVICE_VENDOR         	),
     .DEVICE_SERIES         	(DEVICE_SERIES         	),
     .PIXEL_WIDTH           	(PIXEL_WIDTH           	),
     .PIXEL_TAP_NUM         	(PIXEL_TAP_NUM         	),
     .PIXEL_LINE_WIDTH_MAX  	(PIXEL_LINE_WIDTH_MAX  	),
	 .PIXEL_LINE_HEIGHT_MAX 	(PIXEL_LINE_HEIGHT_MAX 	),
     .PIXEL_AXIS_USER_WIDTH 	(PIXEL_AXIS_USER_WIDTH 	),
     .DSNU_START_ADDR       	(DSNU_START_ADDR       	),
     .PRNU_START_ADDR       	(PRNU_START_ADDR       	),
	 .FFC_STA_START_ADDR		(FFC_STA_START_ADDR	   	),
	 .AXI_ADDR_WIDTH        	(AXI_ADDR_WIDTH        	),
	 .AXI_DATA_WIDTH        	(AXI_DATA_WIDTH        	) 
)
u_pixel_based_FFC
(
     .i_pixel_clk	  			(i_pixel_clk			),//    
     .i_pixel_rst_n    			(i_pixel_rst_n			),//
	 .i_y_sensor_flip			(0						),
     .i_width          			(i_width      			),//
     .i_x_start        			(i_x_start    			),
     .i_height         			(i_height     			),//
     .i_y_start        			(i_y_start    			), 
     .i_dsnu_en    	  			(i_pffc_dsnu_en			),
     .i_prnu_en    	  			(i_pffc_prnu_en			), 
     .i_ffc_sta_start			(i_pffc_sta_start		),
	 .o_ffc_sta_done			(o_pffc_sta_done		),
	 .i_statistic_frame_num		(i_pffc_sta_fra_num	  	),
     .i_s_axis_tvalid 			(i_s_axis_tvalid 		),//
     .o_s_axis_tready 			(o_s_axis_tready 		),//
     .i_s_axis_tdata  			(i_s_axis_tdata  		),//
     .i_s_axis_tuser  			(i_s_axis_tuser  		),//
     .o_m_axis_tvalid 			(pffc_axis_tvalid		),//
     .i_m_axis_tready 			(pffc_axis_tready		),//	
     .o_m_axis_tdata  			(pffc_axis_tdata		),//
     .o_m_axis_tuser  			(pffc_axis_tuser		),//
     .i_axi_clk	  				(i_axi_clk	 			),//    
     .i_axi_rst_n    			(i_axi_rst_n			),//
     .o_axif_rd_start 			(fbr_axif_rd_start 		[4:0]),	
     .o_axif_rd_adrs			(fbr_axif_rd_adrs		[4:0]),
     .o_axif_rd_len				(fbr_axif_rd_len		[4:0]),
     .o_axif_rd_dfull			(fbr_axif_rd_dfull		[4:0]),
     .i_axif_rd_dvalid  		(fbr_axif_rd_dvalid  	[4:0]), 
     .i_axif_rd_data    		(fbr_axif_rd_data    	[4:0]), 
     .i_axif_rd_done    		(fbr_axif_rd_done    	[4:0]),
	 .o_axif_wr_start   		(axif_wr_start  		[1:0]),
	 .o_axif_wr_adrs    		(axif_wr_adrs   		[1:0]),
	 .o_axif_wr_len     		(axif_wr_len    		[1:0]),
	 .i_axif_wr_dvalid  		(axif_wr_dvalid 		[1:0]),
	 .o_axif_wr_data  			(axif_wr_data  			[1:0]),
	 .i_axif_wr_done    		(axif_wr_done   		[1:0]) 
);  
 
end else begin   
  assign pffc_axis_tvalid = i_s_axis_tvalid ;	 
  assign pffc_axis_tdata  = i_s_axis_tdata  ;	 
  assign pffc_axis_tuser  = i_s_axis_tuser  ;
  assign o_s_axis_tready  = pffc_axis_tready;
  
end  

    if(EN_CFFC & (EN_PFFC==0)) begin : CFFC_MODULE//synthesis column _based_FFC              
               
column_based_FFC #(
     .DEVICE_VENDOR          (DEVICE_VENDOR        ),
     .DEVICE_SERIES          (DEVICE_SERIES        ),
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),  
     .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX ),
     .PIXEL_LINE_HEIGHT_MAX  (PIXEL_LINE_HEIGHT_MAX ),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
	 .EN_STATISTIC           (EN_STATISTIC         )
)
u_column_based_FFC
(
     .i_pixel_clk	       (i_pixel_clk	         ), 
     .i_pixel_rst_n        (i_pixel_rst_n        ),
     .i_width              (i_width              ),
     .i_x_start            (i_x_start            ),
     .i_height             (i_height             ),
     .i_y_start            (i_y_start            ),
     .i_dsnu_en    	       (i_dsnu_en    	     ),
	 .i_dsnu_sta_once      (i_dsnu_sta_once      ),
	 .o_dsnu_sta_done      (o_dsnu_sta_done      ),
     .i_prnu_en    	       (i_prnu_en    	     ), 
	 .i_prnu_sta_once      (i_prnu_sta_once      ),
	 .o_prnu_sta_done      (o_prnu_sta_done      ),
	 .i_dsnu_lut_wr_en	   (i_dsnu_lut_wr_en	 ),
	 .i_dsnu_lut_wr_addr   (i_dsnu_lut_wr_addr   ),
	 .i_dsnu_lut_wr_din	   (i_dsnu_lut_wr_din	 ),
	 .i_dsnu_lut_rd_en	   (i_dsnu_lut_rd_en	 ),
	 .i_dsnu_lut_rd_addr   (i_dsnu_lut_rd_addr   ),
	 .o_dsnu_lut_rd_dout   (o_dsnu_lut_rd_dout   ),
	 .o_dsnu_lut_rd_valid  (o_dsnu_lut_rd_valid  ),
	 .i_prnu_lut_wr_en	   (i_prnu_lut_wr_en	 ),
	 .i_prnu_lut_wr_addr   (i_prnu_lut_wr_addr   ),
	 .i_prnu_lut_wr_din	   (i_prnu_lut_wr_din	 ),
	 .i_prnu_lut_rd_en	   (i_prnu_lut_rd_en	 ),
	 .i_prnu_lut_rd_addr   (i_prnu_lut_rd_addr   ),
	 .o_prnu_lut_rd_dout   (o_prnu_lut_rd_dout   ),
	 .o_prnu_lut_rd_valid  (o_prnu_lut_rd_valid  ),
     .i_s_axis_tvalid      (pffc_axis_tvalid     ),
     .o_s_axis_tready      (pffc_axis_tready	 ),
     .i_s_axis_tdata       (pffc_axis_tdata      ),
     .i_s_axis_tuser       (pffc_axis_tuser      ),
     .o_m_axis_tvalid      (cffc_axis_tvalid     ),
     .i_m_axis_tready 	   (cffc_axis_tready 	 ),
     .o_m_axis_tdata       (cffc_axis_tdata      ),
     .o_m_axis_tuser       (cffc_axis_tuser      )
);
	
end else begin 
  assign cffc_axis_tvalid  = pffc_axis_tvalid ;
  assign cffc_axis_tdata   = pffc_axis_tdata  ;	 
  assign cffc_axis_tuser   = pffc_axis_tuser  ;
  assign pffc_axis_tready  = cffc_axis_tready ;
  
  always @ (posedge i_pixel_clk) begin 
       o_dsnu_lut_rd_valid <= i_dsnu_lut_rd_en;
       o_prnu_lut_rd_valid <= i_prnu_lut_rd_en;
  end
  
end  

    if(EN_LFFC) begin : LF_MODULE         //synthesis low_frequency_FFC


low_frequency_FFC_AXIF #(
     .DEVICE_VENDOR          (DEVICE_VENDOR        	),
     .DEVICE_SERIES          (DEVICE_SERIES        	),
     .PIXEL_WIDTH            (PIXEL_WIDTH          	),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        	),  
     .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX 	),
     .PIXEL_LINE_HEIGHT_MAX  (PIXEL_LINE_HEIGHT_MAX	),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH	),
	 .EN_STATISTIC           (EN_STATISTIC         	), 
	 .EN_LFFFC_AXIF_IF	     (EN_LFFFC_AXIF_IF		),
	 .ACT_BLOCK_SIZE 	     (ACT_BLOCK_SIZE 		),
	 .MAX_SEQUENCE_NUM 	     (MAX_SEQUENCE_NUM 		),
	 .AXI_DATA_WIDTH	     (AXI_DATA_WIDTH		)
)
u_low_frequency_FFC
(
     .i_pixel_clk	    	 (i_pixel_clk	      	),//    
     .i_pixel_rst_n     	 (i_pixel_rst_n       	),//
     .i_width           	 (i_width             	),//
     .i_x_start         	 (i_x_start           	),
     .i_height          	 (i_height            	),//
     .i_y_start         	 (i_y_start           	),
	 .i_y_sensor_flip		 (i_y_sensor_flip		),
	 .i_first_frame_flag_neg (i_first_frame_flag_neg),
     .i_lffc_en    	    	 (i_lf_ffc_en    	  	),
     .i_statistic_once  	 (i_lf_ffc_sta_once   	),
     .o_statistic_done  	 (o_lf_ffc_sta_done   	), 
	 .o_x_block_num     	 (o_x_block_num_act   	),
	 .o_y_block_num     	 (o_y_block_num_act   	), 
	 .i_seq_max_num			 (i_seq_max_num			),
	 .i_lut_wr_en	    	 (i_lf_ffc_lut_wr_en  	),
	 .i_lut_wr_addr	    	 (i_lf_ffc_lut_wr_addr	),
	 .i_lut_wr_din	    	 (i_lf_ffc_lut_wr_din 	),
	 .i_lut_rd_en	    	 (i_lf_ffc_lut_rd_en  	),
	 .i_lut_rd_addr	    	 (i_lf_ffc_lut_rd_addr	),
	 .o_lut_rd_dout	    	 (o_lf_ffc_lut_rd_dout	),
	 .o_lut_rd_valid    	 (o_lf_ffc_lut_rd_valid	),		 
     .i_s_axis_tvalid   	 (cffc_axis_tvalid    	),//
     .o_s_axis_tready   	 (cffc_axis_tready		),//
     .i_s_axis_tdata    	 (cffc_axis_tdata     	),//
     .i_s_axis_tuser    	 (cffc_axis_tuser     	),//
     .o_m_axis_tvalid   	 (lffc_axis_tvalid    	),//
     .i_m_axis_tready   	 (lffc_axis_tready     	),//	
     .o_m_axis_tdata    	 (lffc_axis_tdata     	),//
     .o_m_axis_tuser    	 (lffc_axis_tuser     	), 
	 .i_axi_clk	             (i_axi_clk	 			),
	 .i_axi_rst_n            (i_axi_rst_n			),
	 .o_axif_rd_start 	     (fbr_axif_rd_start [`LFC_RD0]	),
	 .o_axif_rd_adrs		 (fbr_axif_rd_adrs  [`LFC_RD0]	),
	 .o_axif_rd_len		     (fbr_axif_rd_len   [`LFC_RD0]	),
	 .o_axif_rd_dfull	     (fbr_axif_rd_dfull [`LFC_RD0]	),
	 .i_axif_rd_dvalid       (fbr_axif_rd_dvalid[`LFC_RD0] 	),
	 .i_axif_rd_data         (fbr_axif_rd_data  [`LFC_RD0] 	),
	 .i_axif_rd_done         (fbr_axif_rd_done  [`LFC_RD0]	)
);


end else if(EN_LFFC_ON_CARD) begin : LF_ON_CARD_MODULE         //synthesis low_frequency_FFC


low_frequency_FFC_base_grabber_card #(
     .DEVICE_VENDOR          (DEVICE_VENDOR        ),
     .DEVICE_SERIES          (DEVICE_SERIES        ),
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),  
     .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX ),
     .PIXEL_LINE_HEIGHT_MAX  (PIXEL_LINE_HEIGHT_MAX),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH) 
)
u_low_frequency_FFC
(
     .i_pixel_clk	    (i_pixel_clk	      ),//    
     .i_pixel_rst_n     (i_pixel_rst_n        ),//
	 .i_y_sensor_flip	(i_y_sensor_flip	  ),
     .i_width           (i_width              ),//
     .i_height          (i_height             ),//
     .i_lffc_en    	    (i_lf_ffc_en    	  ),
	 .o_x_block_num_act (o_x_block_num_act    ),
	 .o_y_block_num_act (o_y_block_num_act    ),
	 .o_x_block_num_max (o_x_block_num_max	  ),
	 .o_y_block_num_max (o_y_block_num_max	  ),
	 .i_lut_wr_en	    (i_lf_ffc_lut_wr_en   ),
	 .i_lut_wr_addr	    (i_lf_ffc_lut_wr_addr ),
	 .i_lut_wr_din	    (i_lf_ffc_lut_wr_din  ),
	 .i_lut_rd_en	    (i_lf_ffc_lut_rd_en	  ),
	 .i_lut_rd_addr	    (i_lf_ffc_lut_rd_addr ),
	 .o_lut_rd_dout	    (o_lf_ffc_lut_rd_dout ),
	 .o_lut_rd_valid    (o_lf_ffc_lut_rd_valid),		 
     .i_s_axis_tvalid   (cffc_axis_tvalid     ),//
     .o_s_axis_tready   (cffc_axis_tready	  ),//
     .i_s_axis_tdata    (cffc_axis_tdata      ),//
     .i_s_axis_tuser    (cffc_axis_tuser      ),//
     .o_m_axis_tvalid   (lffc_axis_tvalid     ),//
     .i_m_axis_tready   (lffc_axis_tready     ),//	
     .o_m_axis_tdata    (lffc_axis_tdata      ),//
     .o_m_axis_tuser    (lffc_axis_tuser      ) //
);

end else begin 
  assign lffc_axis_tvalid  = cffc_axis_tvalid ;
  assign lffc_axis_tdata   = cffc_axis_tdata  ;	 
  assign lffc_axis_tuser   = cffc_axis_tuser  ;
  assign cffc_axis_tready  = lffc_axis_tready ; 
  
  always @ (posedge i_pixel_clk) begin 
       o_lf_ffc_lut_rd_valid <= i_lf_ffc_lut_rd_en;
  end
  
end

endgenerate 

  assign o_m_axis_tvalid = lffc_axis_tvalid;
  assign o_m_axis_tdata  = lffc_axis_tdata ;
  assign o_m_axis_tuser  = lffc_axis_tuser ; 
  assign lffc_axis_tready= i_m_axis_tready ;


///////axi rd arbit//////////////////
axi_req_to_axi_read#(
     .USER_NUM           (2 					),  
     .USER_WIDTH         (1 					),
	 .AXI_DATA_WIDTH     (AXI_DATA_WIDTH		)  
)
u_axi_ffc_sta_read 
(
  .i_axi_clk             (i_axi_clk			  	 ), 
  .i_axi_rst_n           (i_axi_rst_n		  	 ),
  .i_axif_req_start      ({fbr_axif_rd_start [`STA_RD0],fbr_axif_rd_start  	[`PRN_RD0]}), 	
  .i_axif_req_adrs       ({fbr_axif_rd_adrs  [`STA_RD0],fbr_axif_rd_adrs   	[`PRN_RD0]}), 
  .i_axif_req_len        ({fbr_axif_rd_len	 [`STA_RD0],fbr_axif_rd_len		[`PRN_RD0]}), 
  .i_start_condition     (1					  	 ), 
  .o_axif_rd_done        ({fbr_axif_rd_done	 [`STA_RD0],fbr_axif_rd_done	[`PRN_RD0]}),  
  .o_axif_rd_dvalid		 ({fbr_axif_rd_dvalid[`STA_RD0],fbr_axif_rd_dvalid	[`PRN_RD0]}),  
  .o_axif_rd_data	     ({fbr_axif_rd_data	 [`STA_RD0],fbr_axif_rd_data	[`PRN_RD0]}),  
  .o_m_axi_araddr 		 (o_m_ffc_sta_axi_araddr ),
  .o_m_axi_arlen  		 (o_m_ffc_sta_axi_arlen  ),
  .o_m_axi_arsize 		 (o_m_ffc_sta_axi_arsize ),
  .o_m_axi_arburst		 (o_m_ffc_sta_axi_arburst),
  .o_m_axi_arlock 		 (o_m_ffc_sta_axi_arlock ),
  .o_m_axi_arcache		 (o_m_ffc_sta_axi_arcache),
  .o_m_axi_arprot 		 (o_m_ffc_sta_axi_arprot ),
  .o_m_axi_arqos  		 (o_m_ffc_sta_axi_arqos  ),
  .o_m_axi_arvalid		 (o_m_ffc_sta_axi_arvalid),
  .i_m_axi_arready		 (i_m_ffc_sta_axi_arready),
  .i_m_axi_rdata  		 (i_m_ffc_sta_axi_rdata  ),
  .i_m_axi_rresp  		 (i_m_ffc_sta_axi_rresp  ),
  .i_m_axi_rlast  		 (i_m_ffc_sta_axi_rlast  ),
  .i_m_axi_rvalid 		 (i_m_ffc_sta_axi_rvalid ),
  .o_m_axi_rready 		 (o_m_ffc_sta_axi_rready )  
);
   
axi_req_to_axi_read#(
     .USER_NUM           (2 					),  
     .USER_WIDTH         (1 					),
	 .AXI_DATA_WIDTH     (AXI_DATA_WIDTH		)  
)
u1_axi_ffc_sta_read 
(
  .i_axi_clk             (i_axi_clk			  	 ), 
  .i_axi_rst_n           (i_axi_rst_n		  	 ),
  .i_axif_req_start      ({fbr_axif_rd_start [`STA_RD1],fbr_axif_rd_start  	[`PRN_RD1]}), 	
  .i_axif_req_adrs       ({fbr_axif_rd_adrs  [`STA_RD1],fbr_axif_rd_adrs   	[`PRN_RD1]}), 
  .i_axif_req_len        ({fbr_axif_rd_len	 [`STA_RD1],fbr_axif_rd_len		[`PRN_RD1]}), 
  .i_start_condition     (1					  	 ), 
  .o_axif_rd_done        ({fbr_axif_rd_done	 [`STA_RD1],fbr_axif_rd_done	[`PRN_RD1]}),  
  .o_axif_rd_dvalid		 ({fbr_axif_rd_dvalid[`STA_RD1],fbr_axif_rd_dvalid	[`PRN_RD1]}),  
  .o_axif_rd_data	     ({fbr_axif_rd_data	 [`STA_RD1],fbr_axif_rd_data	[`PRN_RD1]}),  
  .o_m_axi_araddr 		 (o_m_ffc_prnu_axi_araddr ),
  .o_m_axi_arlen  		 (o_m_ffc_prnu_axi_arlen  ),
  .o_m_axi_arsize 		 (o_m_ffc_prnu_axi_arsize ),
  .o_m_axi_arburst		 (o_m_ffc_prnu_axi_arburst),
  .o_m_axi_arlock 		 (o_m_ffc_prnu_axi_arlock ),
  .o_m_axi_arcache		 (o_m_ffc_prnu_axi_arcache),
  .o_m_axi_arprot 		 (o_m_ffc_prnu_axi_arprot ),
  .o_m_axi_arqos  		 (o_m_ffc_prnu_axi_arqos  ),
  .o_m_axi_arvalid		 (o_m_ffc_prnu_axi_arvalid),
  .i_m_axi_arready		 (i_m_ffc_prnu_axi_arready),
  .i_m_axi_rdata  		 (i_m_ffc_prnu_axi_rdata  ),
  .i_m_axi_rresp  		 (i_m_ffc_prnu_axi_rresp  ),
  .i_m_axi_rlast  		 (i_m_ffc_prnu_axi_rlast  ),
  .i_m_axi_rvalid 		 (i_m_ffc_prnu_axi_rvalid ),
  .o_m_axi_rready 		 (o_m_ffc_prnu_axi_rready )  
);   
 
axi_req_to_axi_read#(
     .USER_NUM           (2 					  ),  
     .USER_WIDTH         (1 					  ),
	 .AXI_DATA_WIDTH     (AXI_DATA_WIDTH		  )  
)
u_axi_ffc_dsnu_lfffc_read 
(
  .i_axi_clk             (i_axi_clk			  	  ), 
  .i_axi_rst_n           (i_axi_rst_n		  	  ),
  .i_axif_req_start      ({fbr_axif_rd_start [`DSN_RD0],fbr_axif_rd_start [`LFC_RD0]}), 	
  .i_axif_req_adrs       ({fbr_axif_rd_adrs  [`DSN_RD0],fbr_axif_rd_adrs  [`LFC_RD0]}), 
  .i_axif_req_len        ({fbr_axif_rd_len   [`DSN_RD0],fbr_axif_rd_len   [`LFC_RD0]}), 
  .i_start_condition     (1					 	  ), 
  .o_axif_rd_done        ({fbr_axif_rd_done	 [`DSN_RD0],fbr_axif_rd_done  [`LFC_RD0]}),  
  .o_axif_rd_dvalid		 ({fbr_axif_rd_dvalid[`DSN_RD0],fbr_axif_rd_dvalid[`LFC_RD0]}),  
  .o_axif_rd_data	     ({fbr_axif_rd_data	 [`DSN_RD0],fbr_axif_rd_data  [`LFC_RD0]}),  
  .o_m_axi_araddr 		 (o_m_lfffc_dsnu_axi_araddr ),
  .o_m_axi_arlen  		 (o_m_lfffc_dsnu_axi_arlen  ),
  .o_m_axi_arsize 		 (o_m_lfffc_dsnu_axi_arsize ),
  .o_m_axi_arburst		 (o_m_lfffc_dsnu_axi_arburst),
  .o_m_axi_arlock 		 (o_m_lfffc_dsnu_axi_arlock ),
  .o_m_axi_arcache		 (o_m_lfffc_dsnu_axi_arcache),
  .o_m_axi_arprot 		 (o_m_lfffc_dsnu_axi_arprot ),
  .o_m_axi_arqos  		 (o_m_lfffc_dsnu_axi_arqos  ),
  .o_m_axi_arvalid		 (o_m_lfffc_dsnu_axi_arvalid),
  .i_m_axi_arready		 (i_m_lfffc_dsnu_axi_arready),
  .i_m_axi_rdata  		 (i_m_lfffc_dsnu_axi_rdata  ),
  .i_m_axi_rresp  		 (i_m_lfffc_dsnu_axi_rresp  ),
  .i_m_axi_rlast  		 (i_m_lfffc_dsnu_axi_rlast  ),
  .i_m_axi_rvalid 		 (i_m_lfffc_dsnu_axi_rvalid ),
  .o_m_axi_rready 		 (o_m_lfffc_dsnu_axi_rready )  
); 
   
   
   
   
   
///////axi wr arbit//////////////////

//axi full master 
axi_master_write_isp#(
 .AXI_DATA_WIDTH   (AXI_DATA_WIDTH)
)
u_axi_master_write
(
  .ARESETN        (i_axi_rst_n    	),   
  .ACLK           (i_axi_clk      	),
  .M_AXI_AWID     (               	),
  .M_AXI_AWADDR   (o_m_ffc_sta_axi_awaddr 	), 
  .M_AXI_AWLEN    (o_m_ffc_sta_axi_awlen  	),
  .M_AXI_AWSIZE   (o_m_ffc_sta_axi_awsize 	),
  .M_AXI_AWBURST  (o_m_ffc_sta_axi_awburst	),
  .M_AXI_AWLOCK   (o_m_ffc_sta_axi_awlock 	),
  .M_AXI_AWCACHE  (o_m_ffc_sta_axi_awcache	),
  .M_AXI_AWPROT   (o_m_ffc_sta_axi_awprot 	),
  .M_AXI_AWQOS    (o_m_ffc_sta_axi_awqos  	),
  .M_AXI_AWUSER   (					),
  .M_AXI_AWVALID  (o_m_ffc_sta_axi_awvalid	),
  .M_AXI_AWREADY  (i_m_ffc_sta_axi_awready	),
  .M_AXI_WDATA    (o_m_ffc_sta_axi_wdata	), 
  .M_AXI_WSTRB    (o_m_ffc_sta_axi_wstrb	), 
  .M_AXI_WLAST    (o_m_ffc_sta_axi_wlast	), 
  .M_AXI_WUSER    (              	),	
  .M_AXI_WVALID   (o_m_ffc_sta_axi_wvalid	),	
  .M_AXI_WREADY   (i_m_ffc_sta_axi_wready	),	
  .M_AXI_BID      (              	),	
  .M_AXI_BRESP    (i_m_ffc_sta_axi_bresp 	),	 
  .M_AXI_BUSER    (	             	),   
  .M_AXI_BVALID   (i_m_ffc_sta_axi_bvalid	),   
  .M_AXI_BREADY   (o_m_ffc_sta_axi_bready	),   
  .WR_START       (axif_wr_start [0]),   
  .WR_ADRS        (axif_wr_adrs  [0]),   
  .WR_LEN         (axif_wr_len   [0]),
  .WR_FIFO_RE     (axif_wr_dvalid[0]),
  .WR_FIFO_EMPTY  (0		        ),//fifo_empty
  .WR_FIFO_DATA   (axif_wr_data  [0]),
  .WR_DONE        (axif_wr_done  [0])
);
 

axi_master_write_isp#(
 .AXI_DATA_WIDTH   (AXI_DATA_WIDTH)
)
u1_axi_master_write
(
  .ARESETN        (i_axi_rst_n    	),   
  .ACLK           (i_axi_clk      	),
  .M_AXI_AWID     (               	),
  .M_AXI_AWADDR   (o_m1_ffc_sta_axi_awaddr 	), 
  .M_AXI_AWLEN    (o_m1_ffc_sta_axi_awlen  	),
  .M_AXI_AWSIZE   (o_m1_ffc_sta_axi_awsize 	),
  .M_AXI_AWBURST  (o_m1_ffc_sta_axi_awburst	),
  .M_AXI_AWLOCK   (o_m1_ffc_sta_axi_awlock 	),
  .M_AXI_AWCACHE  (o_m1_ffc_sta_axi_awcache	),
  .M_AXI_AWPROT   (o_m1_ffc_sta_axi_awprot 	),
  .M_AXI_AWQOS    (o_m1_ffc_sta_axi_awqos  	),
  .M_AXI_AWUSER   (					),
  .M_AXI_AWVALID  (o_m1_ffc_sta_axi_awvalid	),
  .M_AXI_AWREADY  (i_m1_ffc_sta_axi_awready	),
  .M_AXI_WDATA    (o_m1_ffc_sta_axi_wdata	), 
  .M_AXI_WSTRB    (o_m1_ffc_sta_axi_wstrb	), 
  .M_AXI_WLAST    (o_m1_ffc_sta_axi_wlast	), 
  .M_AXI_WUSER    (              	),	
  .M_AXI_WVALID   (o_m1_ffc_sta_axi_wvalid	),	
  .M_AXI_WREADY   (i_m1_ffc_sta_axi_wready	),	
  .M_AXI_BID      (              	),	
  .M_AXI_BRESP    (i_m1_ffc_sta_axi_bresp 	),	 
  .M_AXI_BUSER    (	             	),   
  .M_AXI_BVALID   (i_m1_ffc_sta_axi_bvalid	),   
  .M_AXI_BREADY   (o_m1_ffc_sta_axi_bready	),   
  .WR_START       (axif_wr_start    [1]),   
  .WR_ADRS        (axif_wr_adrs     [1]),   
  .WR_LEN         (axif_wr_len      [1]),
  .WR_FIFO_RE     (axif_wr_dvalid	[1]),
  .WR_FIFO_EMPTY  (0		           ),//fifo_empty
  .WR_FIFO_DATA   (axif_wr_data 	[1]),
  .WR_DONE        (axif_wr_done     [1])
);
 



endmodule
