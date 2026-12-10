////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/2/9  
// Module Name           :       axi_req_to_axi_write
// Tool Versions         :       modelsim 10.4
// Description           :       axi_req_to_axi_write   
// Vresion 1.0           :       File Created     
//-------------------- Modification History -----------------------------------
//2026/2/9             v1.0     :     File Created                     zhouyang 
module axi_req_to_axi_write#(
     parameter USER_NUM       =   4,  
     parameter USER_WIDTH     =   2,
	 parameter AXI_DATA_WIDTH = 256  
)
(
  input  logic                                  i_axi_clk           ,
  input  logic                                  i_axi_rst_n         ,
  input  logic [USER_NUM-1:0]                   i_axif_req_start    ,
  input  logic [USER_NUM-1:0][31:0]             i_axif_req_adrs     ,
  input  logic [USER_NUM-1:0][ 7:0]             i_axif_req_len      ,
  input  logic                                  i_start_condition    
);
 
 
  
 
 
  
 
 
 
 
 
endmodule
