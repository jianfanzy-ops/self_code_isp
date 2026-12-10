module isp_signal_lengthen#(
   parameter LENGTHEN_CYCLE = 2
)
(
  input  logic  i_clk     ,
  input  logic  i_signal  ,
  output logic  o_signal 
);
  
  logic [LENGTHEN_CYCLE-1:0] reg_sigal;
  
  always @ (posedge i_clk) begin
         reg_sigal <= {reg_sigal[LENGTHEN_CYCLE-2:0],i_signal};  
  end
  
  always @ (posedge i_clk)
          o_signal <= |reg_sigal;
  
endmodule
