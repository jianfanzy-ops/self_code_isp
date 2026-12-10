////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15 
// Module Name           :       fifo_top
// Tool Versions         :       modelsim 10.4
// Description           :       fifo_top     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/15           v1.0     :     File Created                     zhouyang  
module fifo_top_isp #(
    parameter   FIFO_MODE       = "STANDARD",//or "FWFT"
	parameter	DATA_WIDTH	    = 32,
	parameter	ADDR_WIDTH	    =  8,
	parameter   DATA_RD_LATENCY =  1
)
(
	//write interface	
	input  wire					 i_wr_clk  ,
	input  wire					 i_wr_rst_n,	
	input  wire					 i_wr_en   ,
	input  wire [DATA_WIDTH-1:0] i_wr_data ,
	output wire					 o_wr_full ,
	
	//read interface
	input  wire					 i_rd_clk  ,
	input  wire					 i_rd_rst_n,
	input  wire					 i_rd_en   ,
	output reg  [DATA_WIDTH-1:0] o_rd_data ,
	output wire					 o_rd_empty
);


  logic                    fwft_fifo_empty    ;
  logic                    fwft_fifo_rd_en    ;
  logic                    standard_fifo_empty;
  logic                    standard_fifo_rd_en;

generate if(FIFO_MODE == "FWFT") begin 

  reg standard_fifo_empty_r1;
		 
  always @(posedge i_rd_clk) begin
    standard_fifo_empty_r1 <= standard_fifo_empty;
  end
 
  
  wire standard_fifo_empty_nedge = ~standard_fifo_empty && standard_fifo_empty_r1;

  assign standard_fifo_rd_en = (standard_fifo_empty_nedge & fwft_fifo_empty)  || (~standard_fifo_empty && fwft_fifo_rd_en);

  always @(posedge i_rd_clk) begin
    if (!i_rd_rst_n)
      fwft_fifo_empty <= 1'b1;
    else if (standard_fifo_rd_en)
      fwft_fifo_empty <= 1'b0;
    else if (fwft_fifo_rd_en && standard_fifo_empty)
      fwft_fifo_empty <= 1'b1;
    else
      fwft_fifo_empty <= fwft_fifo_empty;
  end
  
  assign o_rd_empty = fwft_fifo_empty;
  assign fwft_fifo_rd_en = i_rd_en;

standard_async_fifo_isp #(
   .DATA_WIDTH      (DATA_WIDTH	   ),		// Data in/out width
   .ADDR_WIDTH      (ADDR_WIDTH    ),
   .DATA_RD_LATENCY (1             )//fwft_fifo can't change
)
u_standard_async_fifo
(	
   .rst		   ((~i_wr_rst_n )| (~i_rd_rst_n)),// Asynchronous reset
   .wr_clk	   (i_wr_clk                     ),// Write clock
   .wr_en	   (i_wr_en                      ),// Write enable
   .wr_data	   (i_wr_data                    ),// Write data
   .wr_full	   (o_wr_full                    ),// FIFO full flag
   .rd_clk	   (i_rd_clk                     ),// Read clock
   .rd_en	   (standard_fifo_rd_en          ),// Read enable
   .rd_data	   (o_rd_data                    ),// Read data
   .rd_empty   (standard_fifo_empty          )		// FIFO empty flag
);


end else begin

standard_async_fifo_isp #(
   .DATA_WIDTH      (DATA_WIDTH	    ),		// Data in/out width
   .ADDR_WIDTH      (ADDR_WIDTH     ),
   .DATA_RD_LATENCY (DATA_RD_LATENCY)
)
u_standard_async_fifo
(	
   .rst		   ((~i_wr_rst_n )| (~i_rd_rst_n)),// Asynchronous reset
   .wr_clk	   (i_wr_clk                     ),// Write clock
   .wr_en	   (i_wr_en                      ),// Write enable
   .wr_data	   (i_wr_data                    ),// Write data
   .wr_full	   (o_wr_full                    ),// FIFO full flag
   .rd_clk	   (i_rd_clk                     ),// Read clock
   .rd_en	   (i_rd_en                      ),// Read enable
   .rd_data	   (o_rd_data                    ),// Read data
   .rd_empty   (o_rd_empty                   )		// FIFO empty flag
);

end 
endgenerate


endmodule


