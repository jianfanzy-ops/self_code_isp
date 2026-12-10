////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15 
// Module Name           :       en_draw
// Tool Versions         :       modelsim 10.4
// Description           :       en_draw     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/15           v1.0     :     File Created                     zhouyang  
module en_draw #(
     parameter DEC_TIMES = 2 //how many times i_valid, output o_valid ,even number
)
(
	input 				   i_clk   ,   
	input 				   i_rst_n ,
	input				   i_valid ,
 	output	 reg		   o_valid  
);
    reg [$clog2(DEC_TIMES)-1:0] count;

    //counter
    always @ (posedge i_clk or negedge i_rst_n) begin
        if(!i_rst_n) begin
           count <= 0; 
        end
        else begin
            if(i_valid) begin
                count <= count + 1; 
            end
        end
    end
    //convert
    always @ (*) 
           if(count == DEC_TIMES - 1)
			 o_valid = i_valid;
	    else 
             o_valid = 0;		
		
		
endmodule
