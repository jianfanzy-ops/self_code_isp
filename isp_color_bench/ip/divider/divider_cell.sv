module divider_cell#(
      parameter WIDTH_NUMER=5,
      parameter WIDTH_DENOM=3
)
(
      input                                    i_clk        ,
      input                                    i_rst_n      ,
      input                                    i_clk_en     ,
      input      [WIDTH_DENOM:0]               i_data_n     ,
      input      [WIDTH_DENOM-1:0]             i_data_d     ,
      input      [WIDTH_NUMER-1:0]             i_merchant_ci,
      input      [WIDTH_NUMER-1-1:0]           i_dividend_ci, 
      output reg [WIDTH_NUMER-1-1:0]           o_dividend_kp, 
      output reg [WIDTH_DENOM-1:0]             o_divisor_kp ,  
      output reg [WIDTH_NUMER-1:0]             o_merchant   , 
      output reg [WIDTH_DENOM-1:0]             o_remainder  
    );

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_merchant       <= 'b0 ;
            o_remainder      <= 'b0 ;
            o_divisor_kp     <= 'b0 ;
            o_dividend_kp    <= 'b0 ;
        end
        else if (i_clk_en) begin
            o_divisor_kp     <= i_data_d ;  
            o_dividend_kp    <= i_dividend_ci ;  
            if (i_data_n >= {1'b0, i_data_d}) begin
                o_merchant    <= {i_merchant_ci,1'b0} + 1'b1 ;
                o_remainder   <= i_data_n - {1'b0, i_data_d} ; 
            end
            else begin
                o_merchant    <= {i_merchant_ci,1'b0} ;  
                o_remainder   <= i_data_n ;        
            end
        end
    end 

endmodule
