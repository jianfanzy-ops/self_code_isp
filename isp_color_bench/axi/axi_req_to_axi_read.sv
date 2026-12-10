////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/2/9  
// Module Name           :       axi_req_to_axi_read
// Tool Versions         :       modelsim 10.4
// Description           :       axi_req_to_axi_read   
// Vresion 1.0           :       File Created     
//-------------------- Modification History -----------------------------------
//2026/2/9             v1.0     :     File Created                     zhouyang 
module axi_req_to_axi_read#(
     parameter USER_NUM       =   4,  
     parameter USER_WIDTH     =   2,
	 parameter AXI_DATA_WIDTH = 256  
)
(
  input  logic                                  	i_axi_clk           ,
  input  logic                                  	i_axi_rst_n         ,
  input  logic [USER_NUM-1:0]                   	i_axif_req_start    ,
  input  logic [USER_NUM-1:0][31:0]             	i_axif_req_adrs     ,
  input  logic [USER_NUM-1:0][ 7:0]             	i_axif_req_len      ,
  input  logic                                  	i_start_condition   ,
  output logic [USER_NUM-1:0]                   	o_axif_rd_done      ,
  output logic [USER_NUM-1:0]						o_axif_rd_dvalid	,
  output logic [USER_NUM-1:0][AXI_DATA_WIDTH-1:0]	o_axif_rd_data	    ,
  
  output logic [31:0] 			     		    	o_m_axi_araddr 		,
  output logic [7:0]  			     		    	o_m_axi_arlen  		,
  output logic [2:0]  			     		    	o_m_axi_arsize 		,
  output logic [1:0]  			     		    	o_m_axi_arburst		,
  output logic [1:0]  			     		    	o_m_axi_arlock 		,
  output logic [3:0]  			     		    	o_m_axi_arcache		,
  output logic [2:0]  			     		    	o_m_axi_arprot 		,
  output logic [3:0]  			     		    	o_m_axi_arqos  		,
  output logic       			     		    	o_m_axi_arvalid		,
  input  logic         			     		    	i_m_axi_arready		,
  input  logic [AXI_DATA_WIDTH-1:0]  		    	i_m_axi_rdata  		,
  input  logic [1:0]   			     		    	i_m_axi_rresp  		,
  input  logic         			     		    	i_m_axi_rlast  		,
  input  logic         			     		    	i_m_axi_rvalid 		,
  output logic         			     		    	o_m_axi_rready 		  
);
 
  logic 									axif_rd_start		;
  logic [31:0]								axif_rd_adrs 		;
  logic [ 7:0]								axif_rd_len  		;
  logic [USER_WIDTH-1:0]					axif_rd_user_id 	;
  logic 									axif_rd_dvalid		;
  logic [AXI_DATA_WIDTH-1:0]				axif_rd_data		;
  logic 									axif_rd_done		;
 
 
 
 axi_req_arbiter_isp #(
     .USER_WIDTH          (USER_WIDTH  		),
	 .USER_NUM            (USER_NUM     	)
)
u_axi_FFC_sta_rd
(
     .i_axi_clk           (i_axi_clk        ),
     .i_axi_rst_n         (i_axi_rst_n      ),
     .i_axif_req_start    (i_axif_req_start ),
     .i_axif_req_adrs     (i_axif_req_adrs  ),
     .i_axif_req_len      (i_axif_req_len   ),
	 .i_start_condition   (i_start_condition),
     .o_axif_req_start    (axif_rd_start    ),
     .o_axif_req_adrs     (axif_rd_adrs     ),
     .o_axif_req_len      (axif_rd_len      ),
	 .o_axif_req_done     (o_axif_rd_done   ),
     .i_axif_trans_end    (axif_rd_done     ),
	 .o_out_user_id       (axif_rd_user_id	)
);


axi_master_read_isp #(
     .AXI_DATA_WIDTH    (AXI_DATA_WIDTH)
)
u_axi_master_read
(
     .ARESETN           (i_axi_rst_n      	),
     .ACLK              (i_axi_clk        	),
     .M_AXI_ARID        (                 	),
     .M_AXI_ARADDR      (o_m_axi_araddr   	),
     .M_AXI_ARLEN       (o_m_axi_arlen    	),
     .M_AXI_ARSIZE      (o_m_axi_arsize   	),
     .M_AXI_ARBURST     (o_m_axi_arburst  	),
     .M_AXI_ARLOCK      (o_m_axi_arlock   	),
     .M_AXI_ARCACHE     (o_m_axi_arcache  	),
     .M_AXI_ARPROT      (o_m_axi_arprot   	),
     .M_AXI_ARQOS       (o_m_axi_arqos    	),
     .M_AXI_ARUSER      (),               	
     .M_AXI_ARVALID     (o_m_axi_arvalid  	),
     .M_AXI_ARREADY     (i_m_axi_arready  	),
     .M_AXI_RID         (                 	),
     .M_AXI_RDATA       (i_m_axi_rdata    	),
     .M_AXI_RRESP       (i_m_axi_rresp    	),
     .M_AXI_RLAST       (i_m_axi_rlast    	),
     .M_AXI_RUSER       (					),               	
     .M_AXI_RVALID      (i_m_axi_rvalid   	),
     .M_AXI_RREADY      (o_m_axi_rready   	),
     .RD_START          (axif_rd_start		),  
     .RD_ADRS           (axif_rd_adrs		),   
     .RD_LEN            (axif_rd_len		),    
     .RD_FIFO_FULL      (0					),   
     .RD_FIFO_WE        (axif_rd_dvalid		),
     .RD_FIFO_DATA      (axif_rd_data		),
     .RD_DONE           (axif_rd_done		)
);
  
  always @ (posedge i_axi_clk) begin 
    for(int i=0;i<USER_NUM;i++)begin 
		 o_axif_rd_data   [i]  <=  axif_rd_user_id == i ? axif_rd_data   : 0;
		 o_axif_rd_dvalid [i]  <=  axif_rd_user_id == i ? axif_rd_dvalid : 0; 
	end 
  end
 
 
  
 
 
 
 
 
endmodule
