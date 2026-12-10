////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/12 
// Module Name           :       axi_lite_master
// Tool Versions         :       modelsim 10.4
// Description           :       axi_lite_master     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/12            v1.0     :     File Created                     zhouyang  

module axi_lite_master #(
     parameter    AXI4_LITE_ADDR_WIDTH   = 32         ,
     parameter    AXI4_LITE_DATA_WIDTH   = 32         
)
(
     input     logic                                  i_axilite_clk	     ,//    
     input     logic                                  i_axilite_rst_n    ,
     input     logic                                  i_wr_en            ,
     input     logic [AXI4_LITE_ADDR_WIDTH-1:0]       i_wr_addr          ,
     input     logic [AXI4_LITE_DATA_WIDTH-1:0]       i_wr_data          ,
	 output    logic                                  o_wr_busy          ,
     input     logic                                  i_rd_en            ,
     input     logic [AXI4_LITE_ADDR_WIDTH-1:0]       i_rd_addr          ,
	 output    logic [AXI4_LITE_DATA_WIDTH-1:0]       o_rd_data          ,
	 output    logic                                  o_rd_valid         ,
	 output    logic                                  o_rd_busy          ,
     output    logic [AXI4_LITE_ADDR_WIDTH-1:0]       o_m_axilite_awaddr =0,
     output    logic [2:0]                            o_m_axilite_awprot =0,
     output    logic                                  o_m_axilite_awvalid=0,
     input     logic                                  i_m_axilite_awready  ,
     output    logic [AXI4_LITE_DATA_WIDTH-1:0]       o_m_axilite_wdata  =0,
     output    logic [3:0]                            o_m_axilite_wstrb    ,
     output    logic                                  o_m_axilite_wvalid =0,
     input     logic                                  i_m_axilite_wready ,
     input     logic [1:0]                            i_m_axilite_bresp  ,
     input     logic                                  i_m_axilite_bvalid ,
     output    logic                                  o_m_axilite_bready =0,
     output    logic [AXI4_LITE_ADDR_WIDTH-1:0]       o_m_axilite_araddr =0,
     output    logic [2:0]                            o_m_axilite_arprot =0,
     output    logic                                  o_m_axilite_arvalid=0,
     input     logic                                  i_m_axilite_arready,
     input     logic [AXI4_LITE_DATA_WIDTH-1:0]       i_m_axilite_rdata  ,
     input     logic [1:0]                            i_m_axilite_rresp  ,
     input     logic                                  i_m_axilite_rvalid ,
     output    logic                                  o_m_axilite_rready =0
);

  logic rd_busy = 0;
                     
  assign o_m_axilite_wstrb = {(AXI4_LITE_DATA_WIDTH/8){1'b1}};


  always @ (posedge i_axilite_clk)
         if(i_wr_en & (~o_wr_busy))
         begin 		 
             o_m_axilite_awvalid <= 1'b1;
             o_m_axilite_wvalid  <= 1'b1;
			 o_m_axilite_awaddr  <= i_wr_addr;
			 o_m_axilite_wdata   <= i_wr_data;
         end
    else if(o_m_axilite_wvalid & i_m_axilite_wready)		 
         begin 		 
             o_m_axilite_awvalid <= 1'b0;
             o_m_axilite_wvalid  <= 1'b0;
         end  
		 
  always @ (posedge i_axilite_clk)
         if(i_m_axilite_bvalid & o_m_axilite_bready)
             o_m_axilite_bready <= 1'b0;	
    else if(i_m_axilite_bvalid) 
	         o_m_axilite_bready <= 1'b1;		 

  assign o_wr_busy = o_m_axilite_wvalid | i_m_axilite_wready | o_m_axilite_bready | i_m_axilite_bvalid;

  always @ (posedge i_axilite_clk)
         if(i_rd_en & (~o_rd_busy))
		    begin 
             o_m_axilite_arvalid <= 1'b1;
			 o_m_axilite_araddr  <= i_rd_addr;
            end			 
    else if(i_m_axilite_arready) 
	         o_m_axilite_arvalid <= 1'b0;	

  always @ (posedge i_axilite_clk)
         if(i_m_axilite_rvalid & (o_m_axilite_rready))
             o_m_axilite_rready <= 1'b0;	
    else if(i_m_axilite_rvalid) 
	         o_m_axilite_rready <= 1'b1;



  assign o_rd_data = i_m_axilite_rdata;
  assign o_rd_busy = o_m_axilite_arvalid | rd_busy;

  always @ (posedge i_axilite_clk)
         if(o_m_axilite_arvalid) 
		     rd_busy <= 1'b1;
    else if(o_m_axilite_rready & i_m_axilite_rvalid)
             rd_busy <= 1'b0;



  assign o_rd_valid = i_m_axilite_rvalid & o_m_axilite_rready;
                      

endmodule

