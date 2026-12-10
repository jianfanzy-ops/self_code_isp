////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/8/5
// Module Name           :       frame_gap_toggle
// Tool Versions         :       modelsim 10.4
// Description           :       frame_gap_toggle
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/8/5      v1.0     :     File Created                       zhouyang
module frame_gap_toggle #(
     parameter    TOG_WIDTH              = 10 ,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4          
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [TOG_WIDTH-1:0]                        i_toggle_signal  ,//
     input  logic                                        i_axis_valid_bac ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_axis_tuser_bac ,//
     input  logic                                        i_axis_valid_fro ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_axis_tuser_fro ,//
     input  logic                                        i_axis_ready     ,   	 
     output logic [TOG_WIDTH-1:0]                        o_toggle_signal = 0  
);

  `include "./define_isp.sv"

  logic frame_gap_valid; //stream at frame gap
  
  always @ (posedge i_pixel_clk) begin 
    if(!i_pixel_rst_n)   
	     frame_gap_valid <= 1;
    else if(i_axis_ready) begin 
         if(i_axis_valid_bac & i_axis_tuser_bac[`EOF])
             frame_gap_valid <= 1'b1;
	else if(i_axis_valid_fro & i_axis_tuser_fro[`SOF])	 
             frame_gap_valid <= 1'b0;	 
    end 
  end 
   
  always @ (posedge i_pixel_clk) begin 
         if(frame_gap_valid & (~(i_axis_ready & i_axis_valid_fro & i_axis_tuser_fro[`SOF])))
             o_toggle_signal <= i_toggle_signal;
  end 	      	      






endmodule
