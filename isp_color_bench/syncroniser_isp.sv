////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/17
// Module Name           :       syncroniser_isp
// Tool Versions         :       modelsim 10.4
// Description           :       syncroniser_isp     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/17     v1.0     :     File Created                            zhouyang

`timescale 1ns / 1ns
module syncroniser_isp #(
    parameter WIDTH         = 4,
	parameter SYNC_LATENCY  = 2
)
(	input					i_clk,		// Input clock
	input	[WIDTH-1:0]		i_in , 		// Input
	input                   i_condition,//
	output  [WIDTH-1:0]  	o_out
);		


(* ASYNC_REG = "TRUE" *)logic [SYNC_LATENCY-1:0][WIDTH-1:0] in;


generate if(SYNC_LATENCY == 0) begin 
     assign in[0] = i_in;
end else begin
	 initial begin 
		 in = 0;
	 end   
	 
     always @ (posedge i_clk)	
	 if(i_condition)begin
         in[0] <= i_in   ;
		 
       if(SYNC_LATENCY > 1)	begin 	 
        for(int i=1;i<SYNC_LATENCY;i++) begin
		 in[i] <= in[i-1];
        end
	   end	
     end
end  
endgenerate  
  
  assign o_out = in[SYNC_LATENCY-1]; 
  
  
endmodule

