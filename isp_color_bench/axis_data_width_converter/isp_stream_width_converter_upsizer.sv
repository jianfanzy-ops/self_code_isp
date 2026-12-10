////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/3/14
// Module Name           :       stream_width_converter
// Tool Versions         :       modelsim 10.4
// Description           :       stream_width_converter     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/3/14     v1.0     :     File Created                            zhouyang
`timescale 1ns/1ns
module isp_stream_width_converter_upsizer#(
     parameter           PIXEL_AXIS_USER_WIDTH = 4  ,
	 parameter  	 	 S_STREAM_WIDTH	       = 128,	//8/16/32/64/128/256
	 parameter           M_STREAM_WIDTH        = 256
)
(
     input  logic                                       i_pixel_clk	      ,//    
     input  logic                                       i_pixel_rst_n     ,//
     input logic                                        i_s_axis_tvalid   , 
     output                                             o_s_axis_tready   , 
     input logic [S_STREAM_WIDTH-1:0]                   i_s_axis_tdata    , 
     input logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser    , 
																			 
     output logic                                       o_m_axis_tvalid   , 
     input  logic                                       i_m_axis_tready   , 
     output logic [M_STREAM_WIDTH-1:0]                  o_m_axis_tdata   , 
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]           o_m_axis_tuser    
);
 
  `define SOF 0
  `define SOL 1 
  `define EOL 2 
  `define EOF 3 
 
  logic [$clog2(M_STREAM_WIDTH/S_STREAM_WIDTH)-1:0] stream_handshake_cnt =1;
   
  logic [PIXEL_AXIS_USER_WIDTH-1:0]    r_s_axis_tuser ;
  logic [S_STREAM_WIDTH-1:0]           r_s_axis_tdata ;
  logic                                r_s_axis_tvalid;
  
  assign o_s_axis_tready = i_m_axis_tready;
 
generate if(S_STREAM_WIDTH < M_STREAM_WIDTH) begin 


  initial begin 
	 o_m_axis_tvalid <= 0;
	 o_m_axis_tdata  <= 0;
	 o_m_axis_tuser  <= 0;
  end
 
  always @ (posedge i_pixel_clk) begin
         if(o_s_axis_tready) begin
             r_s_axis_tvalid <= i_s_axis_tvalid;
             r_s_axis_tuser  <= i_s_axis_tuser ;
             r_s_axis_tdata  <= i_s_axis_tdata ;
	     end  
  end
 
  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n)
					stream_handshake_cnt <= 0;
    else if(o_s_axis_tready) begin
				if(i_s_axis_tvalid & i_s_axis_tuser[`SOL])
					stream_handshake_cnt <= 0;
			else  if(r_s_axis_tvalid)
					stream_handshake_cnt <= stream_handshake_cnt + 1'b1;			 
			end  
  end
 
   always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tvalid & i_s_axis_tuser[`SOL] & o_s_axis_tready)
		     o_m_axis_tdata <= 0;
	 else if(o_s_axis_tready & r_s_axis_tvalid)
	         case(stream_handshake_cnt)
              00      :o_m_axis_tdata[S_STREAM_WIDTH*01-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              01      :o_m_axis_tdata[S_STREAM_WIDTH*02-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              02      :o_m_axis_tdata[S_STREAM_WIDTH*03-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              03      :o_m_axis_tdata[S_STREAM_WIDTH*04-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              04      :o_m_axis_tdata[S_STREAM_WIDTH*05-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              05      :o_m_axis_tdata[S_STREAM_WIDTH*06-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              06      :o_m_axis_tdata[S_STREAM_WIDTH*07-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              07      :o_m_axis_tdata[S_STREAM_WIDTH*08-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              08      :o_m_axis_tdata[S_STREAM_WIDTH*09-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              09      :o_m_axis_tdata[S_STREAM_WIDTH*10-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              10      :o_m_axis_tdata[S_STREAM_WIDTH*11-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              11      :o_m_axis_tdata[S_STREAM_WIDTH*12-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              12      :o_m_axis_tdata[S_STREAM_WIDTH*13-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              13      :o_m_axis_tdata[S_STREAM_WIDTH*14-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              14      :o_m_axis_tdata[S_STREAM_WIDTH*15-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              15      :o_m_axis_tdata[S_STREAM_WIDTH*16-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              16      :o_m_axis_tdata[S_STREAM_WIDTH*17-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              17      :o_m_axis_tdata[S_STREAM_WIDTH*18-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              18      :o_m_axis_tdata[S_STREAM_WIDTH*19-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              19      :o_m_axis_tdata[S_STREAM_WIDTH*20-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              20      :o_m_axis_tdata[S_STREAM_WIDTH*21-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              21      :o_m_axis_tdata[S_STREAM_WIDTH*22-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              22      :o_m_axis_tdata[S_STREAM_WIDTH*23-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              23      :o_m_axis_tdata[S_STREAM_WIDTH*24-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              24      :o_m_axis_tdata[S_STREAM_WIDTH*25-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              25      :o_m_axis_tdata[S_STREAM_WIDTH*26-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              26      :o_m_axis_tdata[S_STREAM_WIDTH*27-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              27      :o_m_axis_tdata[S_STREAM_WIDTH*28-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              28      :o_m_axis_tdata[S_STREAM_WIDTH*29-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              29      :o_m_axis_tdata[S_STREAM_WIDTH*30-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              30      :o_m_axis_tdata[S_STREAM_WIDTH*31-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              31      :o_m_axis_tdata[S_STREAM_WIDTH*32-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
              default :o_m_axis_tdata[S_STREAM_WIDTH*01-1 -:S_STREAM_WIDTH] <= r_s_axis_tdata;
          endcase
      end
 

  always @ (posedge i_pixel_clk) begin
         if(o_s_axis_tready)  
          o_m_axis_tvalid <= ((&stream_handshake_cnt)|| r_s_axis_tuser[`EOL]) & r_s_axis_tvalid  ; 	  
  end
 
 
  always @ (posedge i_pixel_clk) begin
    for(int i=0;i<PIXEL_AXIS_USER_WIDTH;i++) begin 
         if(r_s_axis_tuser[i] & r_s_axis_tvalid & o_s_axis_tready) 
		    o_m_axis_tuser[i] <= 1'b1;
    else if(o_m_axis_tuser[i] & o_m_axis_tvalid & o_s_axis_tready)  
	        o_m_axis_tuser[i] <= 1'b0;
	end		
  end

end else begin 

  assign o_m_axis_tvalid = i_s_axis_tvalid;
  assign o_m_axis_tuser  = i_s_axis_tuser ;
  assign o_m_axis_tdata  = i_s_axis_tdata ;

end
endgenerate

  
 
endmodule
