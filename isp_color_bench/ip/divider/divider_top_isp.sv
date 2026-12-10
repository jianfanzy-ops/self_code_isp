////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/18 
// Module Name           :       divider_isp
// Tool Versions         :       modelsim 10.4
// Description           :       multiplier     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/23            v1.0     :     File Created                       zhouyang  
//DEVICE_VERSION  = 20240001 ：Altera all;Anlu Ph1 "UNSIGNED"
module divider_top_isp #(
     parameter    DEVICE_VENDOR   = "",
     parameter    DEVICE_SERIES   = ""      ,
     parameter    WIDTH_NUMER     = 16      ,
     parameter    WIDTH_DENOM     = 16      ,
	 parameter    LATENCY         = 4 
)
(
	 input                                i_clk       ,
	 input                                i_rst_n     ,
	 input                                i_clk_en    ,
	 input [WIDTH_NUMER -1 :0]            i_data_n    ,
	 input [WIDTH_DENOM -1 :0]            i_data_d    ,
	 output[WIDTH_NUMER -1 :0]            o_div_out   ,
	 output[WIDTH_DENOM -1 :0]            o_remainder
	                             
);                               

generate 
     if(DEVICE_VENDOR == "Altera") begin : Altera	 
     lpm_divide#(
       .lpm_drepresentation  ("UNSIGNED"                  ),
       .lpm_hint             ("LPM_REMAINDERPOSITIVE=TRUE"),	
       .lpm_nrepresentation  ("UNSIGNED"                  ),	
       .lpm_pipeline         (LATENCY                     ),	
       .lpm_type             ("LPM_DIVIDE"                ),	
       .lpm_widthd           (WIDTH_DENOM                 ),	
       .lpm_widthn           (WIDTH_NUMER                 )	
     )u_div_gen_1(
       .clock    (i_clk                                   ),
       .denom    (i_data_d                                ),
       .numer    (i_data_n                                ),
       .quotient (o_div_out                               ),
       .remain   (o_remainder                             ),
       .aclr     (1'b0                                    ),
       .clken    (i_clk_en                                )
     );  

end else begin : ELSE  
	 
divider #(
     .WIDTH_NUMER          (WIDTH_NUMER),
     .WIDTH_DENOM          (WIDTH_DENOM)
)
u_divider
(
     .i_clk               (i_clk      ),
     .i_rst_n             (i_rst_n    ),
     .i_clk_en            (i_clk_en   ),  
     .i_data_n            (i_data_n   ),  
     .i_data_d            (i_data_d   ),  
     .o_div_out           (o_div_out  ),  
     .o_remainder         (o_remainder)   
); 
end
endgenerate

endmodule
	 
