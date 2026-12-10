////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/6/12 
// Module Name           :       column_based_FFC
// Tool Versions         :       modelsim 10.4
// Description           :       column_based_FFC     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/12             v1.0     :   File Created                       zhouyang

module column_based_FFC #(
     parameter    DEVICE_VENDOR          = "Xilinx" ,
     parameter    DEVICE_SERIES          = "artixuplus"  ,
     parameter    PIXEL_WIDTH            = 10      ,
     parameter    PIXEL_TAP_NUM          = 1       ,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 5120    ,
     parameter    PIXEL_LINE_HEIGHT_MAX  = 4096    ,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4  	   ,
     parameter    DECIMAL                = 12      ,
	 parameter    EN_STATISTIC           = 0        
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width          ,//
     input  logic [15:0]								 i_x_start        ,
     input  logic [15:0]                                 i_height         ,//
     input  logic [15:0]                                 i_y_start        ,
     input  logic                                        i_dsnu_en    	  ,
     input  logic                                        i_dsnu_sta_once  ,//once one frame statistic
     output logic                                        o_dsnu_sta_done  ,//once statistic done
     input  logic                                        i_prnu_en    	  , 
     input  logic                                        i_prnu_sta_once  ,//once one frame statistic
     output logic                                        o_prnu_sta_done  ,//once statistic done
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
 
	 
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//
     output logic                                        o_m_axis_tvalid ,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser   //
);

  // axis 
  logic                                      dsnu_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] dsnu_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          dsnu_axis_tuser ;



column_based_dsnu #(
     .DEVICE_VENDOR         (DEVICE_VENDOR        ),
     .DEVICE_SERIES         (DEVICE_SERIES        ),
     .PIXEL_WIDTH           (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),  
     .PIXEL_LINE_WIDTH_MAX  (PIXEL_LINE_WIDTH_MAX ),
     .PIXEL_LINE_HEIGHT_MAX (PIXEL_LINE_HEIGHT_MAX ),
     .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
     .DECIMAL               (DECIMAL              ),
	 .EN_STATISTIC          (EN_STATISTIC         )
)
u_column_based_dsnu
(
     .i_pixel_clk	      (i_pixel_clk	       ),
     .i_pixel_rst_n       (i_pixel_rst_n       ),
     .i_width             (i_width             ),
     .i_x_start           (i_x_start           ),
     .i_height            (i_height            ),
     .i_y_start           (i_y_start           ),
     .i_dsnu_en    	      (i_dsnu_en    	   ),
	 .i_statistic_once    (i_dsnu_sta_once     ),
	 .o_statistic_done    (o_dsnu_sta_done     ),
	 .i_lut_wr_en	      (i_dsnu_lut_wr_en	   ),
	 .i_lut_wr_addr       (i_dsnu_lut_wr_addr  ),
	 .i_lut_wr_din	      (i_dsnu_lut_wr_din   ),
	 .i_lut_rd_en	      (i_dsnu_lut_rd_en	   ),
	 .i_lut_rd_addr       (i_dsnu_lut_rd_addr  ),
	 .o_lut_rd_dout       (o_dsnu_lut_rd_dout  ),
	 .o_lut_rd_valid      (o_dsnu_lut_rd_valid ),
     .i_s_axis_tvalid     (i_s_axis_tvalid     ),
     .o_s_axis_tready     (                    ),
     .i_s_axis_tdata      (i_s_axis_tdata      ),
     .i_s_axis_tuser      (i_s_axis_tuser      ),
     .o_m_axis_tvalid     (dsnu_axis_tvalid    ),
     .i_m_axis_tready 	  (i_m_axis_tready 	   ),
     .o_m_axis_tdata      (dsnu_axis_tdata     ),
     .o_m_axis_tuser      (dsnu_axis_tuser     )
);                        


column_based_prnu #(
     .DEVICE_VENDOR         (DEVICE_VENDOR        ),
     .DEVICE_SERIES         (DEVICE_SERIES        ),
     .PIXEL_WIDTH           (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),  
     .PIXEL_LINE_WIDTH_MAX  (PIXEL_LINE_WIDTH_MAX ),
     .PIXEL_LINE_HEIGHT_MAX (PIXEL_LINE_HEIGHT_MAX),
     .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
     .DECIMAL               (DECIMAL              )
)
u_column_based_prnu
(
     .i_pixel_clk	      (i_pixel_clk	       ),
     .i_pixel_rst_n       (i_pixel_rst_n       ),
     .i_width             (i_width             ),
     .i_x_start           (i_x_start           ),
     .i_height            (i_height            ),
     .i_y_start           (i_y_start           ),
     .i_prnu_en    	      (i_prnu_en    	   ), 
	 .i_statistic_once    (i_prnu_sta_once     ),
	 .o_statistic_done    (o_prnu_sta_done     ),
	 .i_lut_wr_en	      (i_prnu_lut_wr_en	   ),
	 .i_lut_wr_addr       (i_prnu_lut_wr_addr  ),
	 .i_lut_wr_din	      (i_prnu_lut_wr_din   ),
	 .i_lut_rd_en	      (i_prnu_lut_rd_en	   ),
	 .i_lut_rd_addr       (i_prnu_lut_rd_addr  ),
	 .o_lut_rd_dout       (o_prnu_lut_rd_dout  ),
	 .o_lut_rd_valid      (o_prnu_lut_rd_valid ),
     .i_s_axis_tvalid     (dsnu_axis_tvalid    ),
     .o_s_axis_tready     (o_s_axis_tready     ),
     .i_s_axis_tdata      (dsnu_axis_tdata     ),
     .i_s_axis_tuser      (dsnu_axis_tuser     ),
     .o_m_axis_tvalid     (o_m_axis_tvalid     ),
     .i_m_axis_tready 	  (i_m_axis_tready 	   ),
     .o_m_axis_tdata      (o_m_axis_tdata      ),
     .o_m_axis_tuser      (o_m_axis_tuser      )
);  



endmodule
