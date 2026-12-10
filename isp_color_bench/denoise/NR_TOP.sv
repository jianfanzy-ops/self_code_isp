////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/5/17 
// Module Name           :       NR_TOP
// Tool Versions         :       modelsim 10.4d
// Description           :       NR_TOP   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/17            v1.0     :     File Created                     zhouyang  
//2026/12/10            v1.1     :     i_medf_mode input to medium_filter
module NR_TOP#(
     parameter    DEVICE_VENDOR          = "Anlu",
     parameter    DEVICE_SERIES          = "Ph1" ,
     parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 8	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048 ,
	 parameter    EN_MEDF                = 1    ,
     parameter    EN_GF                  = 1    ,
	 parameter    EN_BF                  = 1    ,
     parameter    EN_SP                  = 1    
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		,
     input  logic [1 :0]                                     i_filter_sel 		,
     input  logic                                            i_medf_mode 		,//0:3x3 1:"+"
     input  logic [2 :0]	                                 i_sp_weight        , 
     input  logic [15:0] 									 i_x_width          ,
     input  logic [15:0] 									 i_y_height         , 
     input  logic                                            i_s_axis_tvalid  	,//
     output logic                                            o_s_axis_tready  	,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      i_s_axis_tdata   	,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser   	,//
     output logic                                            o_m_axis_tvalid    ,//
     input  logic                                            i_m_axis_tready    , //	
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  	 o_m_axis_tdata     ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser     ,//
	 
	 input	logic 			                                 i_bf_lut_wr_en		 ,
	 input 	logic	[31:0] 	                                 i_bf_lut_wr_addr	 ,
	 input 	logic	[31:0]	                                 i_bf_lut_wr_din	 ,
	 input 	logic			                                 i_bf_lut_rd_en		 ,
	 input	logic 	[31:0] 	                                 i_bf_lut_rd_addr	 ,
	 output	logic	[31:0] 	                                 o_bf_lut_rd_dout	 ,	
     output	logic                                            o_bf_lut_rd_valid	
);  
  `include "./../define_isp.sv"
  
  //medium_filter axis 
  logic                                       med_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] med_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           med_axis_tuser ;
  //gauss_filter axis  
  logic                                       gs_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] gs_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           gs_axis_tuser ;
  //bilateral_filter axis 
  logic                                       bf_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] bf_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           bf_axis_tuser ;
  
  //sharpen_usm axis 
  logic                                       sp_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] sp_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           sp_axis_tuser ;
 
  
generate if(EN_MEDF) begin : MEDF_MODULE        //synthesis medium_filter 
			
medium_filter#(
     .PIXEL_WIDTH             (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM           (PIXEL_TAP_NUM        ),  
     .PIXEL_AXIS_USER_WIDTH   (PIXEL_AXIS_USER_WIDTH),
     .PIXEL_LINE_WIDTH_MAX	  (PIXEL_LINE_WIDTH_MAX )
) 
u_medium_filter  
(    
     .i_pixel_clk	    (i_pixel_clk	  ),
     .i_pixel_rst_n		(i_pixel_rst_n	  ),  
     .i_filter_en 		(i_filter_sel == 1),
     .i_medf_mode 		(i_medf_mode      ),
     .i_x_width         (i_x_width        ),
     .i_y_height	    (i_y_height       ),
     .i_s_axis_tvalid   (i_s_axis_tvalid  ),
     .o_s_axis_tready   (                 ),
     .i_s_axis_tdata    (i_s_axis_tdata   ),
     .i_s_axis_tuser    (i_s_axis_tuser   ),
     .o_m_axis_tvalid   (med_axis_tvalid  ),
     .i_m_axis_tready   (i_m_axis_tready  ),
     .o_m_axis_tdata    (med_axis_tdata   ),
     .o_m_axis_tuser    (med_axis_tuser   )
);                      
			
end else begin   
  assign med_axis_tvalid = i_s_axis_tvalid;	 
  assign med_axis_tdata  = i_s_axis_tdata ;	 
  assign med_axis_tuser  = i_s_axis_tuser ;
end  

    if(EN_GF) begin : GF_MODULE  //synthesis gauss_filter              
gauss_filter#(
     .PIXEL_WIDTH            (PIXEL_WIDTH            ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM          ),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH  ),
     .PIXEL_LINE_WIDTH_MAX	 (PIXEL_LINE_WIDTH_MAX	 )
)  
u_gauss_filter         
(    
     .i_pixel_clk	    (i_pixel_clk	  ),
     .i_pixel_rst_n		(i_pixel_rst_n	  ),  
     .i_filter_en 		(i_filter_sel == 2), 
     .i_x_width         (i_x_width        ),
     .i_y_height	    (i_y_height       ),	 
     .i_s_axis_tvalid   (med_axis_tvalid  ),
     .o_s_axis_tready   (                 ),              
     .i_s_axis_tdata    (med_axis_tdata   ),
     .i_s_axis_tuser    (med_axis_tuser   ),
     .o_m_axis_tvalid   (gs_axis_tvalid   ),
     .i_m_axis_tready   (i_m_axis_tready  ),
     .o_m_axis_tdata    (gs_axis_tdata    ),
     .o_m_axis_tuser    (gs_axis_tuser    )
); 	                    
	
end else begin 
  assign gs_axis_tvalid  = med_axis_tvalid ;
  assign gs_axis_tdata   = med_axis_tdata  ;	 
  assign gs_axis_tuser   = med_axis_tuser  ;
end  

    if(EN_BF) begin : BF_MODULE         //synthesis bilateral_filter
 bilateral_filter#(
     .DEVICE_VENDOR         (DEVICE_VENDOR        ),
     .DEVICE_SERIES         (DEVICE_SERIES        ),
	 .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
	 .PIXEL_WIDTH	        (PIXEL_WIDTH	      ),
	 .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
	 .PIXEL_LINE_WIDTH_MAX  (PIXEL_LINE_WIDTH_MAX ),
	 .DECIMAL_WIDTH         (8                    )
)
u_bilateral_filter    
(    
	 .i_pixel_clk       (i_pixel_clk        ),
	 .i_pixel_rst_n     (i_pixel_rst_n      ),
	 .i_filter_en       (i_filter_sel == 3  ),
     .i_x_width         (i_x_width            ),
     .i_y_height        (i_y_height           ),
     .i_s_axis_tvalid   (gs_axis_tvalid     ),
     .o_s_axis_tready   (                   ),
     .i_s_axis_tdata    (gs_axis_tdata      ),
     .i_s_axis_tuser    (gs_axis_tuser      ),
     .o_m_axis_tvalid   (bf_axis_tvalid     ),
     .i_m_axis_tready   (i_m_axis_tready    ),
     .o_m_axis_tdata    (bf_axis_tdata      ),
     .o_m_axis_tuser    (bf_axis_tuser      ),											
	 .i_lut_wr_en		(i_bf_lut_wr_en	    ), 
	 .i_lut_wr_addr	    (i_bf_lut_wr_addr	),
	 .i_lut_wr_din	    (i_bf_lut_wr_din	),
	 .i_lut_rd_en		(i_bf_lut_rd_en	    ), 
	 .i_lut_rd_addr	    (i_bf_lut_rd_addr	),
	 .o_lut_rd_dout	    (o_bf_lut_rd_dout	),
     .o_lut_rd_valid	(o_bf_lut_rd_valid  )
); 
	
	
end else begin 
  assign bf_axis_tvalid  = gs_axis_tvalid ;
  assign bf_axis_tdata   = gs_axis_tdata  ;	 
  assign bf_axis_tuser   = gs_axis_tuser  ;
  
  always @ (posedge i_pixel_clk) 
       o_bf_lut_rd_valid <= i_bf_lut_rd_en;
  end

    if(EN_SP) begin : SP_MODULE          //synthesis sharpen_usm module
	
sharpen_usm#(
     .PIXEL_WIDTH            (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
     .PIXEL_LINE_WIDTH_MAX	 (PIXEL_LINE_WIDTH_MAX	)
) 
u_sharpen_usm   
(    
     .i_pixel_clk	  	 (i_pixel_clk	 ),//    
     .i_pixel_rst_n		 (i_pixel_rst_n	 ),  
     .i_x_width          (i_x_width      ),
     .i_y_height         (i_y_height     ), 
	 .i_sp_weight	     (i_sp_weight	 ),
     .i_s_axis_tvalid    (bf_axis_tvalid ),//
     .o_s_axis_tready    (               ),//
     .i_s_axis_tdata     (bf_axis_tdata  ),//
     .i_s_axis_tuser     (bf_axis_tuser  ),//
     .o_m_axis_tvalid    (sp_axis_tvalid ),//
     .i_m_axis_tready    (i_m_axis_tready), //	
     .o_m_axis_tdata     (sp_axis_tdata  ),//
     .o_m_axis_tuser     (sp_axis_tuser  ) //
);
	
end else begin 
  assign sp_axis_tvalid  = bf_axis_tvalid ;
  assign sp_axis_tdata   = bf_axis_tdata  ;	 
  assign sp_axis_tuser   = bf_axis_tuser  ;
end



endgenerate 

  assign o_m_axis_tvalid = sp_axis_tvalid;
  assign o_m_axis_tdata  = sp_axis_tdata ;
  assign o_m_axis_tuser  = sp_axis_tuser ;
  assign o_s_axis_tready = i_m_axis_tready;

endmodule
