module isp_signal_sync#(
   parameter DELAY_TIMES = 2,
   parameter WIDTH       = 8
)
(
  input    			  i_clk     ,
  input               i_clk_en  ,
  input   [WIDTH-1:0] i_data    ,
  output  [WIDTH-1:0] o_data    ,
  output              o_data_neg,
  output              o_data_pos
);

  (* ASYNC_REG = "TRUE" *)reg [DELAY_TIMES-1:0] [WIDTH-1:0] data=0;
  
generate if(DELAY_TIMES > 1) 
begin 

  always @ (posedge i_clk) begin 
    if(i_clk_en) begin 
		for(int i=0;i<DELAY_TIMES;i++)begin
			data[0] <= i_data;
			data[i] <= data[i-1];
		end
	end
  end
  
end else begin 

  always @ (posedge i_clk)begin 
    if(i_clk_en) begin 
		for(int i=0;i<DELAY_TIMES;i++)begin
			data[0] <= i_data;
		end
	end
  end
end
endgenerate 

  assign o_data     = data[DELAY_TIMES-1];
  assign o_data_pos = WIDTH == 1 ? ~data[DELAY_TIMES-1] &    data[DELAY_TIMES-2]  : 0;
  assign o_data_neg = WIDTH == 1 ?  data[DELAY_TIMES-1] &  (~data[DELAY_TIMES-2]) : 0;
  
endmodule
