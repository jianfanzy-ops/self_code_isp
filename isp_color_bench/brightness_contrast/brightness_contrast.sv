////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/18 
// Module Name           :       brightness_contrast
// Tool Versions         :       modelsim 10.4
// Description           :       brightness_contrast     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/18            v1.0     :     File Created                       zhouyang  
//OUT=IN*contrast – M*contrast +M* bright; M = 0.5*Gray_Max_Value
//OUT = {IN* i_contrast+( (i_bright- i_contrast) <<(PIXEL_WIDTH-1) ) }>> BC_DECIMAL_WIDTH
module brightness_contrast #(
     parameter    DEVICE_VENDOR          = "Anlu",
     parameter    DEVICE_SERIES          = "Ph1"   ,
     parameter    PIXEL_WIDTH            = 10,
     parameter    PIXEL_TAP_NUM          = 1,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4,
	 parameter    BC_WIDTH               = 7,
	 parameter    BC_DECIMAL_WIDTH       = 5
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [BC_WIDTH - 1 : 0]                     i_brightness     ,
     input  logic [BC_WIDTH - 1 : 0]                     i_contrast       ,  
     input  logic                                        i_s_axis_tvalid  ,//
     output logic                                        o_s_axis_tready  ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata   ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser   ,//sol = r_s_axis_tuser[0];eol = r_s_axis_tuser[1];sof = r_s_axis_tuser[2];eof = r_s_axis_tuser[3];，
     output                                              o_m_axis_tvalid  ,//
     input  logic                                        i_m_axis_tready  ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata=0 ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser    //
);
	`include "./../define_isp.sv"
	
  localparam LATENCY = 4;

  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+BC_WIDTH - 1 : 0] in_mul_con;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+BC_WIDTH : 0] bc_sum=0;
  logic [PIXEL_TAP_NUM-1:0][BC_WIDTH+PIXEL_WIDTH-2:0] abs_bc_shift=0;
  
  logic [LATENCY+1:0] 							 r_s_axis_tvalid =0;
  logic [LATENCY+1:0][PIXEL_AXIS_USER_WIDTH-1:0] r_s_axis_tuser  =0;  
  
  logic [BC_WIDTH - 1 : 0]                     	 r_brightness=0;
  logic [BC_WIDTH - 1 : 0]                     	 r_contrast  =0;
  
  logic                                        r_i_s_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  r_i_s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r_i_s_axis_tuser ;
  
  function logic [BC_WIDTH+PIXEL_WIDTH-2:0] function_abs (input [BC_WIDTH-1:0] a , b);
		  if(a < b)
            return b - a;
          else 
            return a - b;		  
  endfunction

  assign o_s_axis_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk) begin 
         if(`i_pixel_valid&i_s_axis_tuser[`SOF])begin 
			 r_brightness <= i_brightness;
			 r_contrast   <= i_contrast  ;
		 end
  end 
  
  always @ (posedge i_pixel_clk) begin 
         if(o_s_axis_tready)begin 
			 r_i_s_axis_tvalid  <= i_s_axis_tvalid; 
			 r_i_s_axis_tdata 	<= i_s_axis_tdata ; 		 
			 r_i_s_axis_tuser 	<= i_s_axis_tuser ; 	
		 end
  end 
 
//LATENCY
genvar j;
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : IN_MULT_CON
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (PIXEL_WIDTH  ),
             .WIDTH_IN_B    (BC_WIDTH     ),
        	 .LATENCY       (LATENCY      )
        )
        u_multiplier_top
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (r_i_s_axis_tdata[j]),
        	 .i_data_b      (r_contrast       ),
        	 .o_data_r      (in_mul_con[j]    )	 
        );
    end 
endgenerate

  always @ (posedge i_pixel_clk) begin 
         for(int i=0;i<PIXEL_TAP_NUM;i++)
         begin 
             abs_bc_shift[i]  <= function_abs(r_brightness,r_contrast) << (PIXEL_WIDTH-1);   
         end
  end 
//LATENCY+1
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready) begin 
            for(int i=0;i<PIXEL_TAP_NUM;i++)
            begin 
 			     if(bc_sum[i] > {PIXEL_WIDTH{1'b1}}) 
				     o_m_axis_tdata[i] <= {PIXEL_WIDTH{1'b1}};
		    else   	 o_m_axis_tdata[i] <= bc_sum[i]; 
				 
                 if(r_brightness >= r_contrast)
	        	     bc_sum[i] <= (in_mul_con[i] +  abs_bc_shift[i]) >> BC_DECIMAL_WIDTH;
            else if(in_mul_con[i] >= abs_bc_shift[i])
	                 bc_sum[i] <= (in_mul_con[i] -  abs_bc_shift[i]) >> BC_DECIMAL_WIDTH;
            else     bc_sum[i] <= 0;    			 
            end 			 
		 end
  end  
			 
  always @ (posedge i_pixel_clk) begin
    for(int i=1;i<LATENCY+2;i++) begin 
        if(i_m_axis_tready)
		    begin 
	   	     r_s_axis_tvalid[0] <= r_i_s_axis_tvalid;	 
             r_s_axis_tvalid[i] <= r_s_axis_tvalid[i-1];
	   	     r_s_axis_tuser[0]  <= r_i_s_axis_tuser;	 
             r_s_axis_tuser[i]  <= r_s_axis_tuser[i-1];
            end	
    end 	
  end 
	
  assign o_m_axis_tvalid = r_s_axis_tvalid [LATENCY+1];
  assign o_m_axis_tuser  = r_s_axis_tuser  [LATENCY+1];	
  
	 
endmodule
