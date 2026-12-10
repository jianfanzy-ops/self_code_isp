module axi4_full_5mux1 #(  
  parameter AXI_ADDR_WIDTH = 32 ,
  parameter AXI_DATA_WIDTH = 256, 
  parameter AXI_ID_WIDTH   = 4  ,  
  parameter AXI_USER_WIDTH = 4    
) 
(
  input  logic                                i_axi_clk       ,
  input  logic                                i_axi_rst_n     ,
  input  logic [4:0] [AXI_ID_WIDTH  -1 : 0]   i_s_axi_awid    ,
  input  logic [4:0] [AXI_ADDR_WIDTH-1 : 0]   i_s_axi_awaddr  ,
  input  logic [4:0]                [7 : 0]   i_s_axi_awlen   ,
  input  logic [4:0]                [2 : 0]   i_s_axi_awsize  ,
  input  logic [4:0]                [1 : 0]   i_s_axi_awburst ,
  input  logic [4:0]                          i_s_axi_awlock  ,
  input  logic [4:0]                [3 : 0]   i_s_axi_awcache ,
  input  logic [4:0]                [2 : 0]   i_s_axi_awprot  ,
  input  logic [4:0]                [3 : 0]   i_s_axi_awqos   ,
  input  logic [4:0] [AXI_USER_WIDTH-1 : 0]   i_s_axi_awuser  ,
  input  logic [4:0]                          i_s_axi_awvalid ,
  output logic [4:0]                          o_s_axi_awready ,
  input  logic [4:0] [AXI_DATA_WIDTH  -1:0]   i_s_axi_wdata   ,
  input  logic [4:0] [AXI_DATA_WIDTH/8-1:0]   i_s_axi_wstrb   ,
  input  logic [4:0]                          i_s_axi_wlast   ,
  input  logic [4:0] [AXI_USER_WIDTH -1: 0]   i_s_axi_wuser   ,
  input  logic [4:0]                          i_s_axi_wvalid  ,
  output logic [4:0]                          o_s_axi_wready  ,
  output logic [4:0] [AXI_ID_WIDTH   -1 : 0]  o_s_axi_bid     ,
  output logic [4:0] [                1 : 0]  o_s_axi_bresp   ,
  output logic [4:0] [AXI_USER_WIDTH -1 : 0]  o_s_axi_buser   ,
  output logic [4:0]                          o_s_axi_bvalid  ,
  input  logic [4:0]                          i_s_axi_bready  ,
  input  logic [4:0] [AXI_ID_WIDTH  -1 : 0]   i_s_axi_arid    ,
  input  logic [4:0] [AXI_ADDR_WIDTH-1 : 0]   i_s_axi_araddr  ,
  input  logic [4:0] [               7 : 0]   i_s_axi_arlen   ,
  input  logic [4:0] [               2 : 0]   i_s_axi_arsize  ,
  input  logic [4:0] [               1 : 0]   i_s_axi_arburst ,
  input  logic [4:0]                          i_s_axi_arlock  ,
  input  logic [4:0] [               3 : 0]   i_s_axi_arcache ,
  input  logic [4:0] [               2 : 0]   i_s_axi_arprot  ,
  input  logic [4:0] [               3 : 0]   i_s_axi_arqos   ,
  input  logic [4:0] [AXI_USER_WIDTH-1 : 0]   i_s_axi_aruser  ,
  input  logic [4:0]                          i_s_axi_arvalid ,
  output logic [4:0]                          o_s_axi_arready ,
  output logic [4:0] [AXI_ID_WIDTH   -1 :0]   o_s_axi_rid     ,
  output logic [4:0] [AXI_DATA_WIDTH -1 :0]   o_s_axi_rdata   ,
  output logic [4:0] [                1 :0]   o_s_axi_rresp   ,
  output logic [4:0]                          o_s_axi_rlast   ,
  output logic [4:0] [AXI_USER_WIDTH -1 :0]   o_s_axi_ruser   ,
  output logic [4:0]                          o_s_axi_rvalid  ,
  input  logic [4:0]                          i_s_axi_rready  ,
  output logic       [AXI_ID_WIDTH  -1 : 0]   o_m_axi_awid    ,
  output logic       [AXI_ADDR_WIDTH-1 : 0]   o_m_axi_awaddr  ,
  output logic                      [7 : 0]   o_m_axi_awlen   ,
  output logic                      [2 : 0]   o_m_axi_awsize  ,
  output logic                      [1 : 0]   o_m_axi_awburst ,
  output logic                                o_m_axi_awlock  ,
  output logic                      [3 : 0]   o_m_axi_awcache ,
  output logic                      [2 : 0]   o_m_axi_awprot  ,
  output logic                      [3 : 0]   o_m_axi_awqos   ,
  output logic       [AXI_USER_WIDTH-1 : 0]   o_m_axi_awuser  ,
  output logic                                o_m_axi_awvalid ,
  input  logic                                i_m_axi_awready ,
  output logic       [AXI_DATA_WIDTH  -1:0]   o_m_axi_wdata   ,
  output logic       [AXI_DATA_WIDTH/8-1:0]   o_m_axi_wstrb   ,
  output logic                                o_m_axi_wlast   ,
  output logic       [AXI_USER_WIDTH -1: 0]   o_m_axi_wuser   ,
  output logic                                o_m_axi_wvalid  ,
  input  logic                                i_m_axi_wready  ,
  input  logic       [AXI_ID_WIDTH   -1 : 0]  i_m_axi_bid     ,
  input  logic       [                1 : 0]  i_m_axi_bresp   ,
  input  logic       [AXI_USER_WIDTH -1 : 0]  i_m_axi_buser   ,
  input  logic                                i_m_axi_bvalid  ,
  output logic                                o_m_axi_bready  ,
  output logic       [AXI_ID_WIDTH  -1 : 0]   o_m_axi_arid    ,
  output logic       [AXI_ADDR_WIDTH-1 : 0]   o_m_axi_araddr  ,
  output logic       [               7 : 0]   o_m_axi_arlen   ,
  output logic       [               2 : 0]   o_m_axi_arsize  ,
  output logic       [               1 : 0]   o_m_axi_arburst ,
  output logic                                o_m_axi_arlock  ,
  output logic       [               3 : 0]   o_m_axi_arcache ,
  output logic       [               2 : 0]   o_m_axi_arprot  ,
  output logic       [               3 : 0]   o_m_axi_arqos   ,
  output logic       [AXI_USER_WIDTH-1 : 0]   o_m_axi_aruser  ,
  output logic                                o_m_axi_arvalid ,
  input  logic                                i_m_axi_arready ,
  input  logic       [AXI_ID_WIDTH   -1 :0]   i_m_axi_rid     ,
  input  logic       [AXI_DATA_WIDTH -1 :0]   i_m_axi_rdata   ,
  input  logic       [                1 :0]   i_m_axi_rresp   ,
  input  logic                                i_m_axi_rlast   ,
  input  logic       [AXI_USER_WIDTH -1 :0]   i_m_axi_ruser   ,
  input  logic                                i_m_axi_rvalid  ,
  output logic                                o_m_axi_rready

);



axi4_full_5mux1_wr_arbit #(  
  .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
  .AXI_DATA_WIDTH (AXI_DATA_WIDTH), 
  .AXI_ID_WIDTH   (AXI_ID_WIDTH  ),  
  .AXI_USER_WIDTH (AXI_USER_WIDTH)  
) 
u_axi4_full_5mux1_wr_arbit
(
  .i_axi_clk        (i_axi_clk      ),
  .i_axi_rst_n      (i_axi_rst_n    ),
  .i_s_axi_awid     (i_s_axi_awid   ),
  .i_s_axi_awaddr   (i_s_axi_awaddr ),
  .i_s_axi_awlen    (i_s_axi_awlen  ),
  .i_s_axi_awsize   (i_s_axi_awsize ),
  .i_s_axi_awburst  (i_s_axi_awburst),
  .i_s_axi_awlock   (i_s_axi_awlock ),
  .i_s_axi_awcache  (i_s_axi_awcache),
  .i_s_axi_awprot   (i_s_axi_awprot ),
  .i_s_axi_awqos    (i_s_axi_awqos  ),
  .i_s_axi_awuser   (i_s_axi_awuser ),
  .i_s_axi_awvalid  (i_s_axi_awvalid),
  .o_s_axi_awready  (o_s_axi_awready),
  .i_s_axi_wdata    (i_s_axi_wdata  ),
  .i_s_axi_wstrb    (i_s_axi_wstrb  ),
  .i_s_axi_wlast    (i_s_axi_wlast  ),
  .i_s_axi_wuser    (i_s_axi_wuser  ),
  .i_s_axi_wvalid   (i_s_axi_wvalid ),
  .o_s_axi_wready   (o_s_axi_wready ),
  .o_s_axi_bid      (o_s_axi_bid    ),
  .o_s_axi_bresp    (o_s_axi_bresp  ),
  .o_s_axi_buser    (o_s_axi_buser  ),
  .o_s_axi_bvalid   (o_s_axi_bvalid ),
  .i_s_axi_bready   (i_s_axi_bready ),
  .o_m_axi_awid     (o_m_axi_awid   ),
  .o_m_axi_awaddr   (o_m_axi_awaddr ),
  .o_m_axi_awlen    (o_m_axi_awlen  ),
  .o_m_axi_awsize   (o_m_axi_awsize ),
  .o_m_axi_awburst  (o_m_axi_awburst),
  .o_m_axi_awlock   (o_m_axi_awlock ),
  .o_m_axi_awcache  (o_m_axi_awcache),
  .o_m_axi_awprot   (o_m_axi_awprot ),
  .o_m_axi_awqos    (o_m_axi_awqos  ),
  .o_m_axi_awuser   (o_m_axi_awuser ),
  .o_m_axi_awvalid  (o_m_axi_awvalid),
  .i_m_axi_awready  (i_m_axi_awready),
  .o_m_axi_wdata    (o_m_axi_wdata  ),
  .o_m_axi_wstrb    (o_m_axi_wstrb  ),
  .o_m_axi_wlast    (o_m_axi_wlast  ),
  .o_m_axi_wuser    (o_m_axi_wuser  ),
  .o_m_axi_wvalid   (o_m_axi_wvalid ),
  .i_m_axi_wready   (i_m_axi_wready ),
  .i_m_axi_bid      (i_m_axi_bid    ),
  .i_m_axi_bresp    (i_m_axi_bresp  ),
  .i_m_axi_buser    (i_m_axi_buser  ),
  .i_m_axi_bvalid   (i_m_axi_bvalid ),
  .o_m_axi_bready   (o_m_axi_bready )

);	   
	
axi4_full_5mux1_rd_arbit #(  
  .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
  .AXI_DATA_WIDTH (AXI_DATA_WIDTH), 
  .AXI_ID_WIDTH   (AXI_ID_WIDTH  ),  
  .AXI_USER_WIDTH (AXI_USER_WIDTH)  
) 
u_axi4_full_5mux1_rd_arbit
(
  .i_axi_clk       (i_axi_clk       ),
  .i_axi_rst_n     (i_axi_rst_n     ),
  .i_s_axi_arid    (i_s_axi_arid    ),
  .i_s_axi_araddr  (i_s_axi_araddr  ),
  .i_s_axi_arlen   (i_s_axi_arlen   ),
  .i_s_axi_arsize  (i_s_axi_arsize  ),
  .i_s_axi_arburst (i_s_axi_arburst ),
  .i_s_axi_arlock  (i_s_axi_arlock  ),
  .i_s_axi_arcache (i_s_axi_arcache ),
  .i_s_axi_arprot  (i_s_axi_arprot  ),
  .i_s_axi_arqos   (i_s_axi_arqos   ),
  .i_s_axi_aruser  (i_s_axi_aruser  ),
  .i_s_axi_arvalid (i_s_axi_arvalid ),
  .o_s_axi_arready (o_s_axi_arready ),
  .o_s_axi_rid     (o_s_axi_rid     ),
  .o_s_axi_rdata   (o_s_axi_rdata   ),
  .o_s_axi_rresp   (o_s_axi_rresp   ),
  .o_s_axi_rlast   (o_s_axi_rlast   ),
  .o_s_axi_ruser   (o_s_axi_ruser   ),
  .o_s_axi_rvalid  (o_s_axi_rvalid  ),
  .i_s_axi_rready  (i_s_axi_rready  ),
  .o_m_axi_arid    (o_m_axi_arid    ),
  .o_m_axi_araddr  (o_m_axi_araddr  ),
  .o_m_axi_arlen   (o_m_axi_arlen   ),
  .o_m_axi_arsize  (o_m_axi_arsize  ),
  .o_m_axi_arburst (o_m_axi_arburst ),
  .o_m_axi_arlock  (o_m_axi_arlock  ),
  .o_m_axi_arcache (o_m_axi_arcache ),
  .o_m_axi_arprot  (o_m_axi_arprot  ),
  .o_m_axi_arqos   (o_m_axi_arqos   ),
  .o_m_axi_aruser  (o_m_axi_aruser  ),
  .o_m_axi_arvalid (o_m_axi_arvalid ),
  .i_m_axi_arready (i_m_axi_arready ),
  .i_m_axi_rid     (i_m_axi_rid     ),
  .i_m_axi_rdata   (i_m_axi_rdata   ),
  .i_m_axi_rresp   (i_m_axi_rresp   ),
  .i_m_axi_rlast   (i_m_axi_rlast   ),
  .i_m_axi_ruser   (i_m_axi_ruser   ),
  .i_m_axi_rvalid  (i_m_axi_rvalid  ),
  .o_m_axi_rready  (o_m_axi_rready  )
);	 










endmodule

module axi4_full_5mux1_rd_arbit #(  
  parameter AXI_ADDR_WIDTH = 32 ,
  parameter AXI_DATA_WIDTH = 256, 
  parameter AXI_ID_WIDTH   = 4  ,  
  parameter AXI_USER_WIDTH = 4    
) 
(
  input  logic                                i_axi_clk       ,
  input  logic                                i_axi_rst_n     ,
  input  logic [4:0] [AXI_ID_WIDTH  -1 : 0]   i_s_axi_arid    ,
  input  logic [4:0] [AXI_ADDR_WIDTH-1 : 0]   i_s_axi_araddr  ,
  input  logic [4:0] [               7 : 0]   i_s_axi_arlen   ,
  input  logic [4:0] [               2 : 0]   i_s_axi_arsize  ,
  input  logic [4:0] [               1 : 0]   i_s_axi_arburst ,
  input  logic [4:0]                          i_s_axi_arlock  ,
  input  logic [4:0] [               3 : 0]   i_s_axi_arcache ,
  input  logic [4:0] [               2 : 0]   i_s_axi_arprot  ,
  input  logic [4:0] [               3 : 0]   i_s_axi_arqos   ,
  input  logic [4:0] [AXI_USER_WIDTH-1 : 0]   i_s_axi_aruser  ,
  input  logic [4:0]                          i_s_axi_arvalid ,
  output logic [4:0]                          o_s_axi_arready =0,
  output logic [4:0] [AXI_ID_WIDTH   -1 :0]   o_s_axi_rid     ,
  output logic [4:0] [AXI_DATA_WIDTH -1 :0]   o_s_axi_rdata   ,
  output logic [4:0] [                1 :0]   o_s_axi_rresp   ,
  output logic [4:0]                          o_s_axi_rlast   ,
  output logic [4:0] [AXI_USER_WIDTH -1 :0]   o_s_axi_ruser   ,
  output logic [4:0]                          o_s_axi_rvalid  ,
  input  logic [4:0]                          i_s_axi_rready  ,
  output logic       [AXI_ID_WIDTH  -1 : 0]   o_m_axi_arid    ,
  output logic       [AXI_ADDR_WIDTH-1 : 0]   o_m_axi_araddr  ,
  output logic       [               7 : 0]   o_m_axi_arlen   ,
  output logic       [               2 : 0]   o_m_axi_arsize  ,
  output logic       [               1 : 0]   o_m_axi_arburst ,
  output logic                                o_m_axi_arlock  ,
  output logic       [               3 : 0]   o_m_axi_arcache ,
  output logic       [               2 : 0]   o_m_axi_arprot  ,
  output logic       [               3 : 0]   o_m_axi_arqos   ,
  output logic       [AXI_USER_WIDTH-1 : 0]   o_m_axi_aruser  ,
  output logic                                o_m_axi_arvalid =0,
  input  logic                                i_m_axi_arready ,
  input  logic       [AXI_ID_WIDTH   -1 :0]   i_m_axi_rid     ,
  input  logic       [AXI_DATA_WIDTH -1 :0]   i_m_axi_rdata   ,
  input  logic       [                1 :0]   i_m_axi_rresp   ,
  input  logic                                i_m_axi_rlast   ,
  input  logic       [AXI_USER_WIDTH -1 :0]   i_m_axi_ruser   ,
  input  logic                                i_m_axi_rvalid  ,
  output logic                                o_m_axi_rready

);


  localparam IDLE        = 6'b000_001;
  localparam PROC_SLAVE0 = 6'b000_010;
  localparam PROC_SLAVE1 = 6'b000_100;
  localparam PROC_SLAVE2 = 6'b001_000;
  localparam PROC_SLAVE3 = 6'b010_000;
  localparam PROC_SLAVE4 = 6'b100_000;
  
  localparam MUX_SLAVE_0 = 5'b00_001; 
  localparam MUX_SLAVE_1 = 5'b00_010; 
  localparam MUX_SLAVE_2 = 5'b00_100; 
  localparam MUX_SLAVE_3 = 5'b01_000; 
  localparam MUX_SLAVE_4 = 5'b10_000; 
  
  logic [5:0] c_state ;
  logic [5:0] n_state ;
  logic [4:0] slave_mux_en =0;//2'b01: slave 0;2'b10: slave 1;

  logic       skip_en=0;


  always @ (posedge i_axi_clk) begin 
         if(!i_axi_rst_n) 
		     c_state <= IDLE   ;
	else     c_state <= n_state;
  end 

  always @ (*) begin 
     case(c_state)   
       IDLE :         if(slave_mux_en == MUX_SLAVE_0)
		                 n_state = PROC_SLAVE0;
		         else if(slave_mux_en == MUX_SLAVE_1)
		                 n_state = PROC_SLAVE1;
		         else if(slave_mux_en == MUX_SLAVE_2)
		                 n_state = PROC_SLAVE2;
		         else if(slave_mux_en == MUX_SLAVE_3)
		                 n_state = PROC_SLAVE3;
		         else if(slave_mux_en == MUX_SLAVE_4)
		                 n_state = PROC_SLAVE4;
				 else    n_state = IDLE;		 						
       PROC_SLAVE0 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE0;
       PROC_SLAVE1 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE1; 
       PROC_SLAVE2 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE2;
       PROC_SLAVE3 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE3;
       PROC_SLAVE4 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE4; 
       default :  n_state = IDLE;
     endcase 
  end

  always @ (posedge i_axi_clk) begin 
         if(!i_axi_rst_n) 
		     slave_mux_en <= 0;
	else case(n_state)
	        IDLE : begin       
                              skip_en <= 0;		
							  
			              if(i_s_axi_arvalid[0]) begin
	                         slave_mux_en    <= MUX_SLAVE_0;
							 o_s_axi_arready[0] <= 1'b1;
							 
						     o_m_axi_arvalid <= 1'b1;
                             o_m_axi_arid    <= i_s_axi_arid   [0];
						     o_m_axi_araddr  <= i_s_axi_araddr [0];
						     o_m_axi_arlen   <= i_s_axi_arlen  [0];
						     o_m_axi_arsize  <= i_s_axi_arsize [0];
						     o_m_axi_arburst <= i_s_axi_arburst[0];
						     o_m_axi_arlock  <= i_s_axi_arlock [0];
						     o_m_axi_arcache <= i_s_axi_arcache[0];
						     o_m_axi_arprot  <= i_s_axi_arprot [0];
						     o_m_axi_arqos   <= i_s_axi_arqos  [0];
	                         o_m_axi_aruser  <= i_s_axi_aruser [0];
							end	 
					else  if(i_s_axi_arvalid[1]) begin 		 
							 o_s_axi_arready[1] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_1;
						     o_m_axi_arvalid <= 1'b1;
                             o_m_axi_arid    <= i_s_axi_arid   [1];
						     o_m_axi_araddr  <= i_s_axi_araddr [1];
						     o_m_axi_arlen   <= i_s_axi_arlen  [1];
						     o_m_axi_arsize  <= i_s_axi_arsize [1];
						     o_m_axi_arburst <= i_s_axi_arburst[1];
						     o_m_axi_arlock  <= i_s_axi_arlock [1];
						     o_m_axi_arcache <= i_s_axi_arcache[1];
						     o_m_axi_arprot  <= i_s_axi_arprot [1];
						     o_m_axi_arqos   <= i_s_axi_arqos  [1];
	                         o_m_axi_aruser  <= i_s_axi_aruser [1];
						    end	 
					else  if(i_s_axi_arvalid[2]) begin 		 
							 o_s_axi_arready[2] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_2;
						     o_m_axi_arvalid <= 1'b1;
                             o_m_axi_arid    <= i_s_axi_arid   [2];
						     o_m_axi_araddr  <= i_s_axi_araddr [2];
						     o_m_axi_arlen   <= i_s_axi_arlen  [2];
						     o_m_axi_arsize  <= i_s_axi_arsize [2];
						     o_m_axi_arburst <= i_s_axi_arburst[2];
						     o_m_axi_arlock  <= i_s_axi_arlock [2];
						     o_m_axi_arcache <= i_s_axi_arcache[2];
						     o_m_axi_arprot  <= i_s_axi_arprot [2];
						     o_m_axi_arqos   <= i_s_axi_arqos  [2];
	                         o_m_axi_aruser  <= i_s_axi_aruser [2];
						    end	 
					else  if(i_s_axi_arvalid[3]) begin 		 
							 o_s_axi_arready[3] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_3;
						     o_m_axi_arvalid <= 1'b1;
                             o_m_axi_arid    <= i_s_axi_arid   [3];
						     o_m_axi_araddr  <= i_s_axi_araddr [3];
						     o_m_axi_arlen   <= i_s_axi_arlen  [3];
						     o_m_axi_arsize  <= i_s_axi_arsize [3];
						     o_m_axi_arburst <= i_s_axi_arburst[3];
						     o_m_axi_arlock  <= i_s_axi_arlock [3];
						     o_m_axi_arcache <= i_s_axi_arcache[3];
						     o_m_axi_arprot  <= i_s_axi_arprot [3];
						     o_m_axi_arqos   <= i_s_axi_arqos  [3];
	                         o_m_axi_aruser  <= i_s_axi_aruser [3];
						    end	 				
					else  if(i_s_axi_arvalid[4]) begin 		 
							 o_s_axi_arready[4] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_4;
						     o_m_axi_arvalid <= 1'b1;
                             o_m_axi_arid    <= i_s_axi_arid   [4];
						     o_m_axi_araddr  <= i_s_axi_araddr [4];
						     o_m_axi_arlen   <= i_s_axi_arlen  [4];
						     o_m_axi_arsize  <= i_s_axi_arsize [4];
						     o_m_axi_arburst <= i_s_axi_arburst[4];
						     o_m_axi_arlock  <= i_s_axi_arlock [4];
						     o_m_axi_arcache <= i_s_axi_arcache[4];
						     o_m_axi_arprot  <= i_s_axi_arprot [4];
						     o_m_axi_arqos   <= i_s_axi_arqos  [4];
	                         o_m_axi_aruser  <= i_s_axi_aruser [4];
						    end	 				
	                else    begin 
							 o_s_axi_arready <= 0;
            			     slave_mux_en    <= 0;
							 o_m_axi_arvalid <= 0;
                            end		   
		   end
	        PROC_SLAVE0 : begin   
			                     o_s_axi_arready <= 0;
			                     slave_mux_en    <= 0;
						     if(i_m_axi_arready & o_m_axi_arvalid) begin
							     o_m_axi_arvalid <= 1'b0;
							 end 
							     
							 if(o_m_axi_rready & i_m_axi_rvalid & i_m_axi_rlast)
                                 skip_en <= 1;							  
								 
                          end
	        PROC_SLAVE1 : begin   
			                     o_s_axi_arready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_arready & o_m_axi_arvalid) begin
							     o_m_axi_arvalid <= 1'b0;
							 end
							 if(o_m_axi_rready & i_m_axi_rvalid & i_m_axi_rlast)
                                 skip_en <= 1;
                          end
	        PROC_SLAVE2 : begin   
			                     o_s_axi_arready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_arready & o_m_axi_arvalid) begin
							     o_m_axi_arvalid <= 1'b0;
							 end
							 if(o_m_axi_rready & i_m_axi_rvalid & i_m_axi_rlast)
                                 skip_en <= 1;
                          end
	        PROC_SLAVE3 : begin   
			                     o_s_axi_arready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_arready & o_m_axi_arvalid) begin
							     o_m_axi_arvalid <= 1'b0;
							 end
							 if(o_m_axi_rready & i_m_axi_rvalid & i_m_axi_rlast)
                                 skip_en <= 1;
                          end
	        PROC_SLAVE4 : begin   
			                     o_s_axi_arready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_arready & o_m_axi_arvalid) begin
							     o_m_axi_arvalid <= 1'b0;
							 end
							 if(o_m_axi_rready & i_m_axi_rvalid & i_m_axi_rlast)
                                 skip_en <= 1;
                          end
			default :;			    
	endcase
	end


assign o_s_axi_rid   [0] = c_state == PROC_SLAVE0 ? i_m_axi_rid    : 0;
assign o_s_axi_rdata [0] = c_state == PROC_SLAVE0 ? i_m_axi_rdata  : 0;
assign o_s_axi_rresp [0] = c_state == PROC_SLAVE0 ? i_m_axi_rresp  : 0;
assign o_s_axi_rlast [0] = c_state == PROC_SLAVE0 ? i_m_axi_rlast  : 0;
assign o_s_axi_ruser [0] = c_state == PROC_SLAVE0 ? i_m_axi_ruser  : 0;
assign o_s_axi_rvalid[0] = c_state == PROC_SLAVE0 ? i_m_axi_rvalid : 0;

assign o_s_axi_rid   [1] = c_state == PROC_SLAVE1 ? i_m_axi_rid    : 0;
assign o_s_axi_rdata [1] = c_state == PROC_SLAVE1 ? i_m_axi_rdata  : 0;
assign o_s_axi_rresp [1] = c_state == PROC_SLAVE1 ? i_m_axi_rresp  : 0;
assign o_s_axi_rlast [1] = c_state == PROC_SLAVE1 ? i_m_axi_rlast  : 0;
assign o_s_axi_ruser [1] = c_state == PROC_SLAVE1 ? i_m_axi_ruser  : 0;
assign o_s_axi_rvalid[1] = c_state == PROC_SLAVE1 ? i_m_axi_rvalid : 0;

assign o_s_axi_rid   [2] = c_state == PROC_SLAVE2 ? i_m_axi_rid    : 0;
assign o_s_axi_rdata [2] = c_state == PROC_SLAVE2 ? i_m_axi_rdata  : 0;
assign o_s_axi_rresp [2] = c_state == PROC_SLAVE2 ? i_m_axi_rresp  : 0;
assign o_s_axi_rlast [2] = c_state == PROC_SLAVE2 ? i_m_axi_rlast  : 0;
assign o_s_axi_ruser [2] = c_state == PROC_SLAVE2 ? i_m_axi_ruser  : 0;
assign o_s_axi_rvalid[2] = c_state == PROC_SLAVE2 ? i_m_axi_rvalid : 0;

assign o_s_axi_rid   [3] = c_state == PROC_SLAVE3 ? i_m_axi_rid    : 0;
assign o_s_axi_rdata [3] = c_state == PROC_SLAVE3 ? i_m_axi_rdata  : 0;
assign o_s_axi_rresp [3] = c_state == PROC_SLAVE3 ? i_m_axi_rresp  : 0;
assign o_s_axi_rlast [3] = c_state == PROC_SLAVE3 ? i_m_axi_rlast  : 0;
assign o_s_axi_ruser [3] = c_state == PROC_SLAVE3 ? i_m_axi_ruser  : 0;
assign o_s_axi_rvalid[3] = c_state == PROC_SLAVE3 ? i_m_axi_rvalid : 0;

assign o_s_axi_rid   [4] = c_state == PROC_SLAVE4 ? i_m_axi_rid    : 0;
assign o_s_axi_rdata [4] = c_state == PROC_SLAVE4 ? i_m_axi_rdata  : 0;
assign o_s_axi_rresp [4] = c_state == PROC_SLAVE4 ? i_m_axi_rresp  : 0;
assign o_s_axi_rlast [4] = c_state == PROC_SLAVE4 ? i_m_axi_rlast  : 0;
assign o_s_axi_ruser [4] = c_state == PROC_SLAVE4 ? i_m_axi_ruser  : 0;
assign o_s_axi_rvalid[4] = c_state == PROC_SLAVE4 ? i_m_axi_rvalid : 0;

assign o_m_axi_rready = c_state == PROC_SLAVE0 ? i_s_axi_rready[0] : 
                        c_state == PROC_SLAVE1 ? i_s_axi_rready[1] : 
                        c_state == PROC_SLAVE2 ? i_s_axi_rready[2] :
                        c_state == PROC_SLAVE3 ? i_s_axi_rready[3] :
                        c_state == PROC_SLAVE4 ? i_s_axi_rready[4] :
						0;





endmodule

module axi4_full_5mux1_wr_arbit #(  
  parameter AXI_ADDR_WIDTH = 32 ,
  parameter AXI_DATA_WIDTH = 256, 
  parameter AXI_ID_WIDTH   = 4  ,  
  parameter AXI_USER_WIDTH = 4    
) 
(
  input  logic                                i_axi_clk       ,
  input  logic                                i_axi_rst_n     ,
  input  logic [4:0] [AXI_ID_WIDTH  -1 : 0]   i_s_axi_awid    ,
  input  logic [4:0] [AXI_ADDR_WIDTH-1 : 0]   i_s_axi_awaddr  ,
  input  logic [4:0]                [7 : 0]   i_s_axi_awlen   ,
  input  logic [4:0]                [2 : 0]   i_s_axi_awsize  ,
  input  logic [4:0]                [1 : 0]   i_s_axi_awburst ,
  input  logic [4:0]                          i_s_axi_awlock  ,
  input  logic [4:0]                [3 : 0]   i_s_axi_awcache ,
  input  logic [4:0]                [2 : 0]   i_s_axi_awprot  ,
  input  logic [4:0]                [3 : 0]   i_s_axi_awqos   ,
  input  logic [4:0] [AXI_USER_WIDTH-1 : 0]   i_s_axi_awuser  ,
  input  logic [4:0]                          i_s_axi_awvalid ,
  output logic [4:0]                          o_s_axi_awready =0,
  input  logic [4:0] [AXI_DATA_WIDTH  -1:0]   i_s_axi_wdata   ,
  input  logic [4:0] [AXI_DATA_WIDTH/8-1:0]   i_s_axi_wstrb   ,
  input  logic [4:0]                          i_s_axi_wlast   ,
  input  logic [4:0] [AXI_USER_WIDTH -1: 0]   i_s_axi_wuser   ,
  input  logic [4:0]                          i_s_axi_wvalid  ,
  output logic [4:0]                          o_s_axi_wready  ,
  output logic [4:0] [AXI_ID_WIDTH   -1 : 0]  o_s_axi_bid     ,
  output logic [4:0] [                1 : 0]  o_s_axi_bresp   ,
  output logic [4:0] [AXI_USER_WIDTH -1 : 0]  o_s_axi_buser   ,
  output logic [4:0]                          o_s_axi_bvalid  ,
  input  logic [4:0]                          i_s_axi_bready  ,
  output logic       [AXI_ID_WIDTH  -1 : 0]   o_m_axi_awid    ,
  output logic       [AXI_ADDR_WIDTH-1 : 0]   o_m_axi_awaddr  ,
  output logic                      [7 : 0]   o_m_axi_awlen   ,
  output logic                      [2 : 0]   o_m_axi_awsize  ,
  output logic                      [1 : 0]   o_m_axi_awburst ,
  output logic                                o_m_axi_awlock  ,
  output logic                      [3 : 0]   o_m_axi_awcache ,
  output logic                      [2 : 0]   o_m_axi_awprot  ,
  output logic                      [3 : 0]   o_m_axi_awqos   ,
  output logic       [AXI_USER_WIDTH-1 : 0]   o_m_axi_awuser  ,
  output logic                                o_m_axi_awvalid =0,
  input  logic                                i_m_axi_awready ,
  output logic       [AXI_DATA_WIDTH  -1:0]   o_m_axi_wdata   ,
  output logic       [AXI_DATA_WIDTH/8-1:0]   o_m_axi_wstrb   ,
  output logic                                o_m_axi_wlast   ,
  output logic       [AXI_USER_WIDTH -1: 0]   o_m_axi_wuser   ,
  output logic                                o_m_axi_wvalid  ,
  input  logic                                i_m_axi_wready  ,
  input  logic       [AXI_ID_WIDTH   -1 : 0]  i_m_axi_bid     ,
  input  logic       [                1 : 0]  i_m_axi_bresp   ,
  input  logic       [AXI_USER_WIDTH -1 : 0]  i_m_axi_buser   ,
  input  logic                                i_m_axi_bvalid  ,
  output logic                                o_m_axi_bready  

);


  localparam IDLE        = 6'b000_001;
  localparam PROC_SLAVE0 = 6'b000_010;
  localparam PROC_SLAVE1 = 6'b000_100;
  localparam PROC_SLAVE2 = 6'b001_000;
  localparam PROC_SLAVE3 = 6'b010_000;
  localparam PROC_SLAVE4 = 6'b100_000;
  
  
  localparam MUX_SLAVE_0 = 5'b00_001; 
  localparam MUX_SLAVE_1 = 5'b00_010; 
  localparam MUX_SLAVE_2 = 5'b00_100; 
  localparam MUX_SLAVE_3 = 5'b01_000; 
  localparam MUX_SLAVE_4 = 5'b10_000; 
  
  
  
  logic [5:0] c_state ;
  logic [5:0] n_state ;
  logic [4:0] slave_mux_en =0;//2'b01: slave 0;2'b10: slave 1;

  logic       skip_en=0;
  logic       wr_stop=0;

  always @ (posedge i_axi_clk) begin 
         if(!i_axi_rst_n) 
		     c_state <= IDLE   ;
	else     c_state <= n_state;
  end 

  always @ (*) begin 
     case(c_state)   
       IDLE :         if(slave_mux_en == MUX_SLAVE_0)
		                 n_state = PROC_SLAVE0;
		         else if(slave_mux_en == MUX_SLAVE_1)
		                 n_state = PROC_SLAVE1;
		         else if(slave_mux_en == MUX_SLAVE_2)
		                 n_state = PROC_SLAVE2;
		         else if(slave_mux_en == MUX_SLAVE_3)
		                 n_state = PROC_SLAVE3;
		         else if(slave_mux_en == MUX_SLAVE_4)
		                 n_state = PROC_SLAVE4;
				 else    n_state = IDLE;		 						
       PROC_SLAVE0 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE0;
       PROC_SLAVE1 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE1; 
       PROC_SLAVE2 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE2; 
       PROC_SLAVE3 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE3; 
       PROC_SLAVE4 :  if(skip_en)
		                 n_state = IDLE;
		         else    n_state = PROC_SLAVE4; 
       default :  n_state = IDLE;
     endcase 
  end

  always @ (posedge i_axi_clk) begin 
        case(n_state)
	        IDLE : begin       
                              skip_en <= 0;		
							  wr_stop <= 0;
			              if(i_s_axi_awvalid[0]) begin
	                         slave_mux_en    <= MUX_SLAVE_0;
							 o_s_axi_awready[0] <= 1'b1;
							 
						     o_m_axi_awvalid <= 1'b1;
                             o_m_axi_awid    <= i_s_axi_awid   [0];
						     o_m_axi_awaddr  <= i_s_axi_awaddr [0];
						     o_m_axi_awlen   <= i_s_axi_awlen  [0];
						     o_m_axi_awsize  <= i_s_axi_awsize [0];
						     o_m_axi_awburst <= i_s_axi_awburst[0];
						     o_m_axi_awlock  <= i_s_axi_awlock [0];
						     o_m_axi_awcache <= i_s_axi_awcache[0];
						     o_m_axi_awprot  <= i_s_axi_awprot [0];
						     o_m_axi_awqos   <= i_s_axi_awqos  [0];
	                         o_m_axi_awuser  <= i_s_axi_awuser [0];
							end	 
					else  if(i_s_axi_awvalid[1]) begin 		 
							 o_s_axi_awready[1] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_1;
						     o_m_axi_awvalid <= 1'b1;
                             o_m_axi_awid    <= i_s_axi_awid   [1];
						     o_m_axi_awaddr  <= i_s_axi_awaddr [1];
						     o_m_axi_awlen   <= i_s_axi_awlen  [1];
						     o_m_axi_awsize  <= i_s_axi_awsize [1];
						     o_m_axi_awburst <= i_s_axi_awburst[1];
						     o_m_axi_awlock  <= i_s_axi_awlock [1];
						     o_m_axi_awcache <= i_s_axi_awcache[1];
						     o_m_axi_awprot  <= i_s_axi_awprot [1];
						     o_m_axi_awqos   <= i_s_axi_awqos  [1];
	                         o_m_axi_awuser  <= i_s_axi_awuser [1];
						    end	
					else  if(i_s_axi_awvalid[2]) begin 		 
							 o_s_axi_awready[2] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_2;
						     o_m_axi_awvalid <= 1'b1;
                             o_m_axi_awid    <= i_s_axi_awid   [2];
						     o_m_axi_awaddr  <= i_s_axi_awaddr [2];
						     o_m_axi_awlen   <= i_s_axi_awlen  [2];
						     o_m_axi_awsize  <= i_s_axi_awsize [2];
						     o_m_axi_awburst <= i_s_axi_awburst[2];
						     o_m_axi_awlock  <= i_s_axi_awlock [2];
						     o_m_axi_awcache <= i_s_axi_awcache[2];
						     o_m_axi_awprot  <= i_s_axi_awprot [2];
						     o_m_axi_awqos   <= i_s_axi_awqos  [2];
	                         o_m_axi_awuser  <= i_s_axi_awuser [2];
						    end	 
					else  if(i_s_axi_awvalid[3]) begin 		 
							 o_s_axi_awready[3] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_3;
						     o_m_axi_awvalid <= 1'b1;
                             o_m_axi_awid    <= i_s_axi_awid   [3];
						     o_m_axi_awaddr  <= i_s_axi_awaddr [3];
						     o_m_axi_awlen   <= i_s_axi_awlen  [3];
						     o_m_axi_awsize  <= i_s_axi_awsize [3];
						     o_m_axi_awburst <= i_s_axi_awburst[3];
						     o_m_axi_awlock  <= i_s_axi_awlock [3];
						     o_m_axi_awcache <= i_s_axi_awcache[3];
						     o_m_axi_awprot  <= i_s_axi_awprot [3];
						     o_m_axi_awqos   <= i_s_axi_awqos  [3];
	                         o_m_axi_awuser  <= i_s_axi_awuser [3];
						    end	 
					else  if(i_s_axi_awvalid[4]) begin 		 
							 o_s_axi_awready[4] <= 1'b1;
					
	                         slave_mux_en    <= MUX_SLAVE_4;
						     o_m_axi_awvalid <= 1'b1;
                             o_m_axi_awid    <= i_s_axi_awid   [4];
						     o_m_axi_awaddr  <= i_s_axi_awaddr [4];
						     o_m_axi_awlen   <= i_s_axi_awlen  [4];
						     o_m_axi_awsize  <= i_s_axi_awsize [4];
						     o_m_axi_awburst <= i_s_axi_awburst[4];
						     o_m_axi_awlock  <= i_s_axi_awlock [4];
						     o_m_axi_awcache <= i_s_axi_awcache[4];
						     o_m_axi_awprot  <= i_s_axi_awprot [4];
						     o_m_axi_awqos   <= i_s_axi_awqos  [4];
	                         o_m_axi_awuser  <= i_s_axi_awuser [4];
						    end	 
	                else    begin 
							 o_s_axi_awready <= 0;
            			     slave_mux_en    <= 0;
							 o_m_axi_awvalid <= 0;
                            end		   
		   end
	        PROC_SLAVE0 : begin   
			                     o_s_axi_awready <= 0;
			                     slave_mux_en    <= 0;
						     if(i_m_axi_awready & o_m_axi_awvalid) begin
							     o_m_axi_awvalid <= 1'b0;
							 end 
							 
							 if(o_m_axi_wvalid & i_m_axi_wready & o_m_axi_wlast)  
							     wr_stop <= 1'b1;
							     
								 
							 if(o_m_axi_bready & i_m_axi_bvalid)
                                 skip_en <= 1;							  
								 
                          end
	        PROC_SLAVE1 : begin   
			                     o_s_axi_awready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_awready & o_m_axi_awvalid) begin
							     o_m_axi_awvalid <= 1'b0;
							 end
							 
							 if(o_m_axi_wvalid & i_m_axi_wready & o_m_axi_wlast)  
							     wr_stop <= 1'b1;
							 
							 if(o_m_axi_bready & i_m_axi_bvalid)
                                 skip_en <= 1;
                          end
	        PROC_SLAVE2 : begin   
			                     o_s_axi_awready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_awready & o_m_axi_awvalid) begin
							     o_m_axi_awvalid <= 1'b0;
							 end
							 
							 if(o_m_axi_wvalid & i_m_axi_wready & o_m_axi_wlast)  
							     wr_stop <= 1'b1;
							 
							 if(o_m_axi_bready & i_m_axi_bvalid)
                                 skip_en <= 1;
                          end			  
	        PROC_SLAVE3 : begin   
			                     o_s_axi_awready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_awready & o_m_axi_awvalid) begin
							     o_m_axi_awvalid <= 1'b0;
							 end
							 
							 if(o_m_axi_wvalid & i_m_axi_wready & o_m_axi_wlast)  
							     wr_stop <= 1'b1;
							 
							 if(o_m_axi_bready & i_m_axi_bvalid)
                                 skip_en <= 1;
                          end	
	        PROC_SLAVE4 : begin   
			                     o_s_axi_awready <= 0; 
								 slave_mux_en    <= 0;
						     if(i_m_axi_awready & o_m_axi_awvalid) begin
							     o_m_axi_awvalid <= 1'b0;
							 end
							 
							 if(o_m_axi_wvalid & i_m_axi_wready & o_m_axi_wlast)  
							     wr_stop <= 1'b1;
							 
							 if(o_m_axi_bready & i_m_axi_bvalid)
                                 skip_en <= 1;
                          end
			default     :;		  			  
	endcase
	end
	
  assign o_m_axi_wdata   = c_state == PROC_SLAVE0 ? i_s_axi_wdata [0] : 
                           c_state == PROC_SLAVE1 ? i_s_axi_wdata [1] : 
                           c_state == PROC_SLAVE2 ? i_s_axi_wdata [2] : 
                           c_state == PROC_SLAVE3 ? i_s_axi_wdata [3] : 		   
                           c_state == PROC_SLAVE4 ? i_s_axi_wdata [4] : 
						   0;
						   
  assign o_m_axi_wstrb   = c_state == PROC_SLAVE0 ? i_s_axi_wstrb [0] : 
                           c_state == PROC_SLAVE1 ? i_s_axi_wstrb [1] :
                           c_state == PROC_SLAVE2 ? i_s_axi_wstrb [2] :					   
                           c_state == PROC_SLAVE3 ? i_s_axi_wstrb [3] :				   
                           c_state == PROC_SLAVE4 ? i_s_axi_wstrb [4] :				   
 						   0;
						   
  assign o_m_axi_wlast   = c_state == PROC_SLAVE0 ? i_s_axi_wlast [0] : 
                           c_state == PROC_SLAVE1 ? i_s_axi_wlast [1] : 
                           c_state == PROC_SLAVE2 ? i_s_axi_wlast [2] : 
                           c_state == PROC_SLAVE3 ? i_s_axi_wlast [3] : 	   
                           c_state == PROC_SLAVE4 ? i_s_axi_wlast [4] : 
						   0;
						   
  assign o_m_axi_wuser   = c_state == PROC_SLAVE0 ? i_s_axi_wuser [0] : 
                           c_state == PROC_SLAVE1 ? i_s_axi_wuser [1] : 
                           c_state == PROC_SLAVE2 ? i_s_axi_wuser [2] : 
                           c_state == PROC_SLAVE3 ? i_s_axi_wuser [3] : 	   
                           c_state == PROC_SLAVE4 ? i_s_axi_wuser [4] : 
						   0;	

  assign o_m_axi_bready  = c_state == PROC_SLAVE0 ? i_s_axi_bready [0] : 
                           c_state == PROC_SLAVE1 ? i_s_axi_bready [1] : 
                           c_state == PROC_SLAVE2 ? i_s_axi_bready [2] : 
                           c_state == PROC_SLAVE3 ? i_s_axi_bready [3] : 	   
                           c_state == PROC_SLAVE4 ? i_s_axi_bready [4] : 
						   0;
						   
						   
  assign o_m_axi_wvalid   = wr_stop ? 1'b0 :(  
                            c_state == PROC_SLAVE0 ? i_s_axi_wvalid [0] : 
                            c_state == PROC_SLAVE1 ? i_s_axi_wvalid [1] : 
                            c_state == PROC_SLAVE2 ? i_s_axi_wvalid [2] : 
                            c_state == PROC_SLAVE3 ? i_s_axi_wvalid [3] : 	   
                            c_state == PROC_SLAVE4 ? i_s_axi_wvalid [4] : 
						    0);				   
						   
						  
  assign o_s_axi_wready[0]  = (c_state == PROC_SLAVE0 && ~wr_stop) ? i_m_axi_wready : 0;	
  assign o_s_axi_bid   [0]  =  c_state == PROC_SLAVE0 ?              i_m_axi_bid    : 0;	
  assign o_s_axi_bresp [0]  =  c_state == PROC_SLAVE0 ?              i_m_axi_bresp  : 0;	
  assign o_s_axi_buser [0]  =  c_state == PROC_SLAVE0 ?              i_m_axi_buser  : 0;	
  assign o_s_axi_bvalid[0]  =  c_state == PROC_SLAVE0 ?              i_m_axi_bvalid : 0;		
  	                                   
  assign o_s_axi_wready[1]  = (c_state == PROC_SLAVE1 && ~wr_stop) ? i_m_axi_wready : 0;	
  assign o_s_axi_bid   [1]  =  c_state == PROC_SLAVE1 ?              i_m_axi_bid    : 0;	
  assign o_s_axi_bresp [1]  =  c_state == PROC_SLAVE1 ?              i_m_axi_bresp  : 0;	
  assign o_s_axi_buser [1]  =  c_state == PROC_SLAVE1 ?              i_m_axi_buser  : 0;	
  assign o_s_axi_bvalid[1]  =  c_state == PROC_SLAVE1 ?              i_m_axi_bvalid : 0;		
	
  assign o_s_axi_wready[2]  = (c_state == PROC_SLAVE2 && ~wr_stop) ? i_m_axi_wready : 0;	
  assign o_s_axi_bid   [2]  =  c_state == PROC_SLAVE2 ?              i_m_axi_bid    : 0;	
  assign o_s_axi_bresp [2]  =  c_state == PROC_SLAVE2 ?              i_m_axi_bresp  : 0;	
  assign o_s_axi_buser [2]  =  c_state == PROC_SLAVE2 ?              i_m_axi_buser  : 0;	
  assign o_s_axi_bvalid[2]  =  c_state == PROC_SLAVE2 ?              i_m_axi_bvalid : 0;	
 
  assign o_s_axi_wready[3]  = (c_state == PROC_SLAVE3 && ~wr_stop) ? i_m_axi_wready : 0;	
  assign o_s_axi_bid   [3]  =  c_state == PROC_SLAVE3 ?              i_m_axi_bid    : 0;	
  assign o_s_axi_bresp [3]  =  c_state == PROC_SLAVE3 ?              i_m_axi_bresp  : 0;	
  assign o_s_axi_buser [3]  =  c_state == PROC_SLAVE3 ?              i_m_axi_buser  : 0;	
  assign o_s_axi_bvalid[3]  =  c_state == PROC_SLAVE3 ?              i_m_axi_bvalid : 0;	

  assign o_s_axi_wready[4]  = (c_state == PROC_SLAVE4 && ~wr_stop) ? i_m_axi_wready : 0;	
  assign o_s_axi_bid   [4]  =  c_state == PROC_SLAVE4 ?              i_m_axi_bid    : 0;	
  assign o_s_axi_bresp [4]  =  c_state == PROC_SLAVE4 ?              i_m_axi_bresp  : 0;	
  assign o_s_axi_buser [4]  =  c_state == PROC_SLAVE4 ?              i_m_axi_buser  : 0;	
  assign o_s_axi_bvalid[4]  =  c_state == PROC_SLAVE4 ?              i_m_axi_bvalid : 0;	



 

endmodule
