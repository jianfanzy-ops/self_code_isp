////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15
// Module Name           :       roi
// Tool Versions         :       modelsim 10.4
// Description           :       region of interest     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/15     v1.0     :     File Created                       zhouyang
module roi #(
     parameter    PIXEL_WIDTH            = 10          ,
     parameter    PIXEL_TAP_NUM          = 1         ,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4          
)
(
     input  logic                                        i_pixel_clk	 ,//    
     input  logic                                        i_pixel_rst_n   ,//
     input  logic [15:0]                                 i_roi_width     ,//
     input  logic [15:0]                                 i_roi_height    ,//
     input  logic [15:0]                                 i_x_offset      ,
     input  logic [15:0]                                 i_y_offset      ,
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//
     output logic                                        o_m_axis_tvalid =0,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  =0,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  =0//
);

  `include "./../define_isp.sv"

  reg [15:0] cnt_x = 50;
  reg [15:0] cnt_y = 50;
  
  logic [15:0] x_star=0;
  logic [15:0] y_star=0;  
  logic [15:0] x_end=0;
  logic [15:0] y_end=0;

  logic                                       r_s_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] r_s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           r_s_axis_tuser ;


  always @ (posedge i_pixel_clk) begin 
       if(`i_pixel_valid &`i_sof)
  	    begin 
             x_star<= i_x_offset;		
             y_star<= i_y_offset;		
             x_end <= i_x_offset + i_roi_width ;
             y_end <= i_y_offset + i_roi_height;			                   
  		end
  end
  
  always @ (posedge i_pixel_clk) begin  
         if(i_m_axis_tready)
	        begin 
			 r_s_axis_tvalid <= i_s_axis_tvalid  ;
			 r_s_axis_tdata  <= i_s_axis_tdata   ;
			 r_s_axis_tuser  <= i_s_axis_tuser   ;
            end
  end

  assign o_s_axis_tready = i_m_axis_tready;
		 
  always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tuser[`SOL] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_x <= 0; 
	else if(r_s_axis_tvalid & i_m_axis_tready)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM;
  end		 
			 
  always @ (posedge i_pixel_clk) begin 
         if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_y <= 0; 
	else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid & i_m_axis_tready)
		     cnt_y <= cnt_y + 1'b1;
  end 

  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
         if(cnt_x >= x_star && cnt_x < x_end && cnt_y >= y_star &&  cnt_y < y_end) 	
            begin 
			 o_m_axis_tvalid <= r_s_axis_tvalid; 
			 o_m_axis_tdata  <= r_s_axis_tdata ;
			end 
    else begin 
	         o_m_axis_tvalid <= 1'b0;
			end 
	end
  end  
  
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready)
		   begin 
             `o_sol <= cnt_x == x_star;
             `o_eol <= cnt_x == x_end - PIXEL_TAP_NUM;
             `o_sof <= cnt_x == x_star && cnt_y == y_star;
             `o_eof <= cnt_x == x_end - PIXEL_TAP_NUM && cnt_y == y_end - 1;
           end		   
  end
  
endmodule 





