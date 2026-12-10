`timescale 1 ns / 1 ps
module axi_slave_sim_model#
(
	parameter   AXI_DATA_BYTE_NUM 	= 32,
	parameter   AXI_DATA_WIDTH		= 32,
	parameter   AXI_ADDR_WIDTH		= 10,
	parameter   AXI_USER_WIDTH		= 1 ,
    parameter	RAM_INITIAL_DATA	= 0 , 
    parameter	RAM_INITIAL_ZERO	= 0  
)	
(	
	input  wire  						   	s_axi_aclk      ,
	input  wire  						   	s_axi_aresetn   ,
	input  wire [AXI_ADDR_WIDTH-1 : 0]     	s_axi_awaddr	,
	input  wire [7 : 0] 				   	s_axi_awlen		,
	input  wire [2 : 0] 				   	s_axi_awsize	,
	input  wire [1 : 0] 				   	s_axi_awburst   ,
	input  wire         					s_axi_awlock,
	input  wire [3 : 0] 					s_axi_awcache,
	input  wire [2 : 0] 					s_axi_awprot,
	input  wire [3 : 0] 					s_axi_awqos,
	input  wire [3 : 0] 					s_axi_awregion,
	input  wire [AXI_USER_WIDTH-1 : 0]     	s_axi_awuser	,
	input  wire  						   	s_axi_awvalid   ,
	output wire  						   	s_axi_awready   ,
	input  wire [AXI_DATA_WIDTH-1 : 0]     	s_axi_wdata		,
	input  wire [(AXI_DATA_WIDTH/8)-1 : 0] 	s_axi_wstrb		,
	input  wire  						   	s_axi_wlast 	,
	input  wire [AXI_USER_WIDTH-1 : 0] 		s_axi_wuser     ,
	input  wire                        		s_axi_wvalid    ,
	output wire                        		s_axi_wready    ,
	output wire [1 : 0]                     s_axi_bresp     ,
	output wire [AXI_USER_WIDTH-1 : 0]      s_axi_buser     ,
	output wire                             s_axi_bvalid    ,
	input  wire                             s_axi_bready    ,
	input  wire [AXI_ADDR_WIDTH-1 : 0]      s_axi_araddr    ,
	input  wire [7 : 0]                     s_axi_arlen     ,
	input  wire [2 : 0]                     s_axi_arsize    ,
	input  wire [1 : 0]                     s_axi_arburst   ,
	input  wire                             s_axi_arlock    ,
	input  wire [3 : 0]                     s_axi_arcache   ,
	input  wire [2 : 0]                     s_axi_arprot    ,
	input  wire [3 : 0]                     s_axi_arqos     ,
	input  wire [3 : 0]                     s_axi_arregion  ,
	input  wire [AXI_USER_WIDTH-1 : 0]      s_axi_aruser    ,
	input  wire                             s_axi_arvalid   ,
	output wire                             s_axi_arready   ,
	output wire                             s_axi_rid       ,
	output wire [AXI_DATA_WIDTH-1 : 0]      s_axi_rdata     ,  
	output wire [1 : 0]                     s_axi_rresp     ,  
	output wire                             s_axi_rlast     ,  
	output wire [AXI_USER_WIDTH-1 : 0]      s_axi_ruser     ,  
	output wire                             s_axi_rvalid    ,  
	input  wire                             s_axi_rready    
	
);

	// AXI4FULL signals
	reg [AXI_ADDR_WIDTH-1 : 0] 	axi_awaddr;
	reg  	axi_awready;
	reg  	axi_wready;
	reg [1 : 0] 	axi_bresp;
	reg [AXI_USER_WIDTH-1 : 0] 	axi_buser;
	reg  	axi_bvalid;
	reg [AXI_ADDR_WIDTH-1 : 0] 	axi_araddr;
	reg  	axi_arready;
	reg [AXI_DATA_WIDTH-1 : 0] 	axi_rdata;
	reg [1 : 0] 	axi_rresp;
	wire  	axi_rlast;
	reg [AXI_USER_WIDTH-1 : 0] 	axi_ruser;
	reg  	axi_rvalid;
	// aw_wrap_en determines wrap boundary and enables wrapping
	wire aw_wrap_en;
	// ar_wrap_en determines wrap boundary and enables wrapping
	wire ar_wrap_en;
	// aw_wrap_size is the size of the write transfer, the
	// write address wraps to a lower address if upper address
	// limit is reached
	wire [31:0]  aw_wrap_size ; 
	// ar_wrap_size is the size of the read transfer, the
	// read address wraps to a lower address if upper address
	// limit is reached
	wire [31:0]  ar_wrap_size ; 
	// The axi_awv_awr_flag flag marks the presence of write address valid
	reg axi_awv_awr_flag;
	//The axi_arv_arr_flag flag marks the presence of read address valid
	reg axi_arv_arr_flag; 
	// The axi_awlen_cntr internal write address counter to keep track of beats in a burst transaction
	reg [7:0] axi_awlen_cntr;
	//The axi_arlen_cntr internal read address counter to keep track of beats in a burst transaction
	reg [7:0] axi_arlen_cntr;
	reg [1:0] axi_arburst;
	reg [1:0] axi_awburst;
	reg [7:0] axi_arlen;
	reg [7:0] axi_awlen;


	//----------------------------------------------
	//-- Signals for user logic memory space example
	//------------------------------------------------



	// I/O Connections assignments

	assign s_axi_awready	= axi_awready;
	assign s_axi_wready	= axi_wready;
	assign s_axi_bresp	= axi_bresp;
	assign s_axi_buser	= axi_buser;
	assign s_axi_bvalid	= axi_bvalid;
	assign s_axi_arready	= axi_arready;
	assign s_axi_rdata	= axi_rdata;
	assign s_axi_rresp	= axi_rresp;
	assign s_axi_rlast	= axi_rlast;
	assign s_axi_ruser	= axi_ruser;
	assign s_axi_rvalid	= axi_rvalid;
	assign  aw_wrap_size = (AXI_DATA_WIDTH/8 * (axi_awlen)); 
	assign  ar_wrap_size = (AXI_DATA_WIDTH/8 * (axi_arlen)); 
	assign  aw_wrap_en = ((axi_awaddr & aw_wrap_size) == aw_wrap_size)? 1'b1: 1'b0;
	assign  ar_wrap_en = ((axi_araddr & ar_wrap_size) == ar_wrap_size)? 1'b1: 1'b0;

	// Implement axi_awready generation

	// axi_awready is asserted for one s_axi_aclk clock cycle when both
	// s_axi_awvalid and s_axi_wvalid are asserted. axi_awready is
	// de-asserted when reset is low.

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_awready <= 1'b0;
	      axi_awv_awr_flag <= 1'b0;
	    end 
	  else
	    begin    
	      if (~axi_awready && s_axi_awvalid && ~axi_awv_awr_flag && ~axi_arv_arr_flag)
	        begin
	          // slave is ready to accept an address and
	          // associated control signals
	          axi_awready <= 1'b1;
	          axi_awv_awr_flag  <= 1'b1; 
	          // used for generation of bresp() and bvalid
	        end
	      else if (s_axi_wlast && axi_wready && s_axi_wvalid)          
	      // preparing to accept next address after current write burst tx completion
	        begin
	          axi_awv_awr_flag  <= 1'b0;
	        end
	      else        
	        begin
	          axi_awready <= 1'b0;
	        end
	    end 
	end       
	// Implement axi_awaddr latching

	// This process is used to latch the address when both 
	// s_axi_awvalid and s_axi_wvalid are valid. 

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_awaddr <= 0;
	      axi_awlen_cntr <= 0;
	      axi_awburst <= 0;
	      axi_awlen <= 0;
	    end 
	  else
	    begin    
	      if (~axi_awready && s_axi_awvalid && ~axi_awv_awr_flag)
	        begin
	          // address latching 
	           axi_awaddr <= s_axi_awaddr[AXI_ADDR_WIDTH - 1:0];  
	           axi_awburst <= s_axi_awburst; 
	           axi_awlen <= s_axi_awlen;     
	          // start address of transfer
	          axi_awlen_cntr <= 0;
	        end   
	      else if((axi_awlen_cntr <= axi_awlen) && axi_wready && s_axi_wvalid)        
	        begin

	          axi_awlen_cntr <= axi_awlen_cntr + 1;

	          case (axi_awburst)
	            2'b00: // fixed burst
	            // The write address for all the beats in the transaction are fixed
	              begin
	                axi_awaddr <= axi_awaddr;          
	                //for awsize = 4 bytes (010)
	              end   
	            2'b01: //incremental burst
	            // The write address for all the beats in the transaction are increments by awsize
	              begin
	                axi_awaddr <= axi_awaddr + AXI_DATA_WIDTH/8; 

	              end                        
	            default: //reserved (incremental burst for example)
	              begin
	                //for awsize = 4 bytes (010)
	              end
	          endcase              
	        end
	    end 
	end       
	// Implement axi_wready generation

	// axi_wready is asserted for one s_axi_aclk clock cycle when both
	// s_axi_awvalid and s_axi_wvalid are asserted. axi_wready is 
	// de-asserted when reset is low. 

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_wready <= 1'b0;
	    end 
	  else
	    begin    
	      if ( ~axi_wready && s_axi_wvalid && axi_awv_awr_flag)
	        begin
	          // slave can accept the write data
	          axi_wready <= 1'b1;
	        end
	      //else if (~axi_awv_awr_flag)
	      else if (s_axi_wlast && axi_wready && s_axi_wvalid)
	        begin
	          axi_wready <= 1'b0;
	        end
	    end 
	end       
	// Implement write response logic generation

	// The write response and response valid signals are asserted by the slave 
	// when axi_wready, s_axi_wvalid, axi_wready and s_axi_wvalid are asserted.  
	// This marks the acceptance of address and indicates the status of 
	// write transaction.

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_bvalid <= 0;
	      axi_bresp <= 2'b0;
	      axi_buser <= 0;
	    end 
	  else
	    begin    
	      if (axi_awv_awr_flag && axi_wready && s_axi_wvalid && ~axi_bvalid && s_axi_wlast )
	        begin
	          axi_bvalid <= 1'b1;
	          axi_bresp  <= 2'b0; 
	          // 'OKAY' response 
	        end                   
	      else
	        begin
	          if (s_axi_bready && axi_bvalid) 
	          //check if bready is asserted while bvalid is high) 
	          //(there is a possibility that bready is always asserted high)   
	            begin
	              axi_bvalid <= 1'b0; 
	            end  
	        end
	    end
	 end   
	// Implement axi_arready generation

	// axi_arready is asserted for one s_axi_aclk clock cycle when
	// s_axi_arvalid is asserted. axi_awready is 
	// de-asserted when reset (active low) is asserted. 
	// The read address is also latched when s_axi_arvalid is 
	// asserted. axi_araddr is reset to zero on reset assertion.

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_arready <= 1'b0;
	      axi_arv_arr_flag <= 1'b0;
	    end 
	  else
	    begin    
	      if (~axi_arready && s_axi_arvalid && ~axi_awv_awr_flag && ~axi_arv_arr_flag)
	        begin
	          axi_arready <= 1'b1;
	          axi_arv_arr_flag <= 1'b1;
	        end
	      else if (axi_rvalid && s_axi_rready && axi_arlen_cntr == axi_arlen)
	      // preparing to accept next address after current read completion
	        begin
	          axi_arv_arr_flag  <= 1'b0;
	        end
	      else        
	        begin
	          axi_arready <= 1'b0;
	        end
	    end 
	end       
	// Implement axi_araddr latching

	//This process is used to latch the address when both 
	//s_axi_arvalid and s_axi_rvalid are valid. 
	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_araddr <= 0;
	      axi_arlen_cntr <= 0;
	      axi_arburst <= 0;
	      axi_arlen <= 0;
	      axi_ruser <= 0;
	    end 
	  else
	    begin    
	      if (~axi_arready && s_axi_arvalid && ~axi_arv_arr_flag)
	        begin
	          // address latching 
	          axi_araddr <= s_axi_araddr[AXI_ADDR_WIDTH - 1:0]; 
	          axi_arburst <= s_axi_arburst; 
	          axi_arlen <= s_axi_arlen;     
	          // start address of transfer
	          axi_arlen_cntr <= 0;
	        end   
	      else if((axi_arlen_cntr <= axi_arlen) && axi_rvalid && s_axi_rready)        
	        begin
	         
	          axi_arlen_cntr <= axi_arlen_cntr + 1;
	          case (axi_arburst)
	            2'b00: // fixed burst
	             // The read address for all the beats in the transaction are fixed
	              begin
	                axi_araddr       <= axi_araddr;        
	                //for arsize = 4 bytes (010)
	              end   
	            2'b01: //incremental burst
	            // The read address for all the beats in the transaction are increments by awsize
	              begin
	                axi_araddr <= axi_araddr + AXI_DATA_WIDTH/8; 
  
	                //for awsize = 4 bytes (010)
	              end                        
	            default: //reserved (incremental burst for example)
	              begin
	              end
	          endcase              
	        end         
	    end 
	end    
	
	assign axi_rlast = axi_arlen_cntr == axi_arlen;

	
	// Implement axi_arvalid generation

	// axi_rvalid is asserted for one s_axi_aclk clock cycle when both 
	// s_axi_arvalid and axi_arready are asserted. The slave registers 
	// data are available on the axi_rdata bus at this instance. The 
	// assertion of axi_rvalid marks the validity of read data on the 
	// bus and axi_rresp indicates the status of read transaction.axi_rvalid 
	// is deasserted on reset (active low). axi_rresp and axi_rdata are 
	// cleared to zero on reset (active low).  

	always @( posedge s_axi_aclk )
	begin
	  if ( s_axi_aresetn == 1'b0 )
	    begin
	      axi_rvalid <= 0;
	      axi_rresp  <= 0;
	    end 
	  else
	    begin    
	      if (axi_arv_arr_flag && ~axi_rvalid)
	        begin
	          axi_rvalid <= 1'b1;
	          axi_rresp  <= 2'b0; 
	          // 'OKAY' response
	        end   
	      else if (axi_rvalid && s_axi_rready)
	        begin
	          axi_rvalid <= 1'b0;
	        end            
	    end
	end    


	// implement Block RAM(s)

    reg  [8-1:0] byte_ram [0 : AXI_DATA_BYTE_NUM-1];

    initial
    begin
	   if(RAM_INITIAL_ZERO) begin
	       for(int i=0;i< AXI_DATA_BYTE_NUM;i++)
                byte_ram[i] = 0;
	   end else 
       $readmemh(RAM_INITIAL_DATA,byte_ram); 	
    end 

  

    always @ (posedge s_axi_aclk)
	       for(int i=0;i< AXI_DATA_WIDTH/8;i++)
	       if(axi_wready & s_axi_wvalid & s_axi_wstrb[i]) 
		     byte_ram[axi_awaddr+i] <= s_axi_wdata[(i+1)*8 -1 -: 8];


	always @(*)
	for(int i=0;i< AXI_DATA_WIDTH/8;i++)
	begin
	  if (axi_rvalid) 
	    begin
	      // Read address mux
	      axi_rdata[(i+1)*8 -1 -: 8] = byte_ram[axi_araddr+i];
	    end   
	  else
	    begin
	      axi_rdata = 32'h00000000;
	    end       
	end    













endmodule
