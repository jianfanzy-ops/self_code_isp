////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/18 
// Module Name           :       multiplier_top
// Tool Versions         :       modelsim 10.4
// Description           :       multiplier     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/18            v1.0     :     File Created                       zhouyang  
//DEVICE_VERSION  = 20240001 ：Altera all;Anlu Ph1 "UNSIGNED"
module multiplier_top_isp #(
     parameter    DEVICE_VENDOR   = "Altera",
     parameter    DEVICE_SERIES   = ""      ,
     parameter    WIDTH_IN_A      = 16      ,
     parameter    WIDTH_IN_B      = 16      ,
	 parameter    LATENCY         = 4 
)
(
	 input                                i_clk       ,
	 input                                i_clk_en    ,
	 input [WIDTH_IN_A -1 :0]             i_data_a    ,
	 input [WIDTH_IN_B -1 :0]             i_data_b    ,
	 output[WIDTH_IN_A+WIDTH_IN_B -1 :0]  o_data_r    	 
);


generate 
     if(DEVICE_VENDOR == "Altera") begin : Altera
     lpm_mult #(
       .lpm_pipeline      (LATENCY                   ),
       .lpm_representation("UNSIGNED"                ),
       .lpm_widtha        (WIDTH_IN_A                ),
       .lpm_widthb        (WIDTH_IN_B                ),
       .lpm_widthp        (WIDTH_IN_A + WIDTH_IN_B   )
     )
     u_lpm_mult_altera(
       .clock             (i_clk                              ),
       .dataa             (i_data_a                           ),
       .datab             (i_data_b                           ),
       .result            (o_data_r                           ),
       .aclr              (1'b0                               ),
       .clken             (i_clk_en                           ),
       .sclr              (1'b0                               ),
       .sum               (1'b0                               )
     );
  
     end 
     else if(DEVICE_VENDOR == "Anlu") begin : Anlu
			 reg [LATENCY : 0][WIDTH_IN_A + WIDTH_IN_B - 1: 0] data_r=0;	 
             if(DEVICE_SERIES == "Ph1") begin : Ph1
                 PH1_LOGIC_MULT#(
                   .INPUT_WIDTH_A(WIDTH_IN_A             ),
                   .INPUT_WIDTH_B(WIDTH_IN_B             ),
                   .OUTPUT_WIDTH (WIDTH_IN_A + WIDTH_IN_B),
                   .INPUTFORMAT  ("UNSIGNED"             ),
                   .INPUTREGA    ("DISABLE"              ),
                   .INPUTREGB    ("DISABLE"              ),
                   .OUTPUTREG    ("DISABLE"              ),
                   .SRMODE       ("ASYNC"                ),
                   .IMPLEMENT    ("AUTO"                 )
				 )MULT_inst(
                   .p            (data_r[0]              ),
                   .a            (i_data_a               ),
                   .b            (i_data_b               ),
                   .cea          (1'b1                   ),
                   .ceb          (1'b1                   ),
                   .cepd         (1'b1                   ),
                   .clk          (i_clk                  ),
                   .rstan        (0                      ),
                   .rstbn        (0                      ),
                   .rstpdn       (0                      )
                 ); 
			
			always @ (posedge i_clk)
			       if(i_clk_en) begin 
			       for(int i=1;i<LATENCY+1;i++)
			           data_r[i] <= data_r[i-1]; 
				   end
				
			assign o_data_r = data_r[LATENCY];
         end 			
     end
	 else if(DEVICE_VENDOR == "Xilinx") begin : Xilinx
/*        mult_gen_xilinx #
	   ( 
	     .DATA_A_WIDTH    (WIDTH_IN_A),
	     .DATA_B_WIDTH    (WIDTH_IN_B),
	     .MULT_LATENCY    (LATENCY   ),
		 .C_XDEVICEFAMILY (DEVICE_SERIES)
	   )
	   u_mult_gen_xilinx (
         .CLK(i_clk     ),  // input wire CLK
         .A  (i_data_a  ),      // input wire [17 : 0] A    
         .B  (i_data_b  ),      // input wire [17 : 0] B    
         .CE (i_clk_en  ),    // input wire CE             
         .P  (o_data_r  )      // output wire [35 : 0] P
       );
 */ 
		if(DEVICE_SERIES == "UltraScale" || DEVICE_SERIES == "UltraScale+") begin:DSP48E2 
	
			multiplier_xilinx_DSP48E2 #
			( 
				.A_WIDTH		(WIDTH_IN_A		),
				.B_WIDTH		(WIDTH_IN_B		),
				.LATENCY		(LATENCY   		) 
			)
			u_multiplier_xilinx_DSP48E2 (
				.i_clk			(i_clk   		),  // input wire CLK
				.i_a 			(i_data_a		),      // input wire [17 : 0] A    
				.i_b 			(i_data_b		),      // input wire [17 : 0] B    
				.i_ce			(i_clk_en		),    // input wire CE             
				.o_p 			(o_data_r		)      // output wire [35 : 0] P
			); 
		
		end else begin     
			$error("The ISP platform does not support this series of devices");  
		end  
	
	end  
endgenerate

endmodule
	 
