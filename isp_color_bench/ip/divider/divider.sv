module divider #(
     parameter WIDTH_NUMER=5,
     parameter WIDTH_DENOM=3
)
(
     input                     i_clk      ,
     input                     i_rst_n    ,
     input                     i_clk_en   ,  //数据使能
     input [WIDTH_NUMER-1:0]   i_data_n   ,  //被除数
     input [WIDTH_DENOM-1:0]   i_data_d   ,  //除数 
     output [WIDTH_NUMER-1:0]  o_div_out  ,  
     output [WIDTH_DENOM-1:0]  o_remainder   //最终余数
); 

    wire [WIDTH_NUMER-1:0] [WIDTH_NUMER-1-1:0]   dividend_t   ;
    wire [WIDTH_NUMER-1:0] [WIDTH_DENOM-1:0]     divisor_t    ;
    wire [WIDTH_NUMER-1:0] [WIDTH_DENOM-1:0]     remainder_t  ;
    wire [WIDTH_NUMER-1:0] [WIDTH_NUMER-1:0]     merchant_t   ;

    //first step 
    divider_cell      #(
	  .WIDTH_NUMER(WIDTH_NUMER), 
	  .WIDTH_DENOM(WIDTH_DENOM)
	)
    u_divider_step0
    ( .i_clk              (i_clk                                           ),
      .i_rst_n            (i_rst_n                                         ),
      .i_clk_en           (i_clk_en                                        ),
      .i_data_n           ({{(WIDTH_DENOM){1'b0}}, i_data_n[WIDTH_NUMER-1]}), 
      .i_data_d           (i_data_d                                        ),                  
      .i_merchant_ci      ({(WIDTH_NUMER-1+1){1'b0}}                       ),   
      .i_dividend_ci      (i_data_n[WIDTH_NUMER-1-1:0]                     ),                                                  
      .o_dividend_kp      (dividend_t[WIDTH_NUMER-1]                       ),  
      .o_divisor_kp       (divisor_t[WIDTH_NUMER-1]                        ),   
      .o_merchant         (merchant_t[WIDTH_NUMER-1]                       ),   
      .o_remainder        (remainder_t[WIDTH_NUMER-1]                      ) 
      );

    genvar   i ;
    generate
        for(i=1; i<=WIDTH_NUMER-1; i=i+1) begin: sqrt_stepx
            divider_cell      #(.WIDTH_NUMER(WIDTH_NUMER), .WIDTH_DENOM(WIDTH_DENOM))
              u_divider_step
              (.i_clk             (i_clk                            ),
               .i_rst_n           (i_rst_n                          ),
               .i_clk_en          (i_clk_en                         ),
               .i_data_n          ({remainder_t[WIDTH_NUMER-1-i+1], dividend_t[WIDTH_NUMER-1-i+1][WIDTH_NUMER-1-i]}),   //余数与原始被除数单bit数据拼接
               .i_data_d          (divisor_t[WIDTH_NUMER-1-i+1]     ),
               .i_merchant_ci     (merchant_t[WIDTH_NUMER-1-i+1]    ), 
               .i_dividend_ci     (dividend_t[WIDTH_NUMER-1-i+1]    ), //output
               .o_dividend_kp     (dividend_t[WIDTH_NUMER-1-i]      ),
               .o_divisor_kp      (divisor_t[WIDTH_NUMER-1-i]       ),
               .o_merchant        (merchant_t[WIDTH_NUMER-1-i]      ),
               .o_remainder       (remainder_t[WIDTH_NUMER-1-i]     )
              );
        end // block: sqrt_stepx
    endgenerate

    assign o_div_out   = merchant_t[0];  
    assign o_remainder = remainder_t[0]; 

endmodule


