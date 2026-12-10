////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/6/20
// Module Name           :       stream_width_converter_downsizer
// Tool Versions         :       modelsim 10.4
// Description           :       stream_width_converter_downsizer     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/6/20     v1.0     :     File Created                            zhouyang
`timescale 1ns/1ns
module isp_stream_width_converter_downsizer#(
     parameter           PIXEL_AXIS_USER_WIDTH = 4  ,
	 parameter  	 	 S_STREAM_WIDTH	       = 256,	//8/16/32/64/128/256
	 parameter           M_STREAM_WIDTH        = 128
)
(
     input  logic                                       i_pixel_clk	      ,//    
     input  logic                                       i_pixel_rst_n     ,//
	 input  logic [ 7:0]                   				i_line_axi_end_beat_Bnum,
     input  logic                                       i_s_axis_tvalid   , 
     output                                             o_s_axis_tready   , 
     input logic [S_STREAM_WIDTH-1:0]                   i_s_axis_tdata    , 
     input logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser    , 
																			 
     output logic                                       o_m_axis_tvalid   , 
     input  logic                                       i_m_axis_tready   , 
     output logic [M_STREAM_WIDTH-1:0]                  o_m_axis_tdata    , 
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]           o_m_axis_tuser     
);
 
  `define SOF 0
  `define SOL 1 
  `define EOL 2 
  `define EOF 3 
 
  logic [$clog2(S_STREAM_WIDTH/M_STREAM_WIDTH)-1:0] stream_handshake_cnt =0;
  
  logic [ 7:0] line_end_sh_cnt_max;
  
  logic [PIXEL_AXIS_USER_WIDTH-1:0]    r_i_s_axis_tuser =0;
  logic [S_STREAM_WIDTH-1:0]           r_i_s_axis_tdata =0;
  logic                                r_i_s_axis_tvalid=0;
  
  logic [PIXEL_AXIS_USER_WIDTH-1:0]    m_axis_tuser ;
  logic [M_STREAM_WIDTH-1:0]           m_axis_tdata ;
  logic                                m_axis_tvalid;
  
  assign o_s_axis_tready = i_m_axis_tready & (stream_handshake_cnt==0);
  
generate if(S_STREAM_WIDTH > M_STREAM_WIDTH) begin 
  

  initial begin 
	 o_m_axis_tvalid <= 0;
	 o_m_axis_tdata  <= 0;
	 o_m_axis_tuser  <= 0;
  end
  
  assign line_end_sh_cnt_max = i_line_axi_end_beat_Bnum[7:$clog2(M_STREAM_WIDTH/8)];
  
  always @ (posedge i_pixel_clk) begin
    if(o_s_axis_tready) begin 
		 r_i_s_axis_tuser  <= i_s_axis_tuser ;
		 r_i_s_axis_tdata  <= i_s_axis_tdata ;
		 r_i_s_axis_tvalid <= i_s_axis_tvalid;
	end	 
  end
  
  always @ (posedge i_pixel_clk) begin
		 if(~i_pixel_rst_n)
		     stream_handshake_cnt <= 0;
    else if(m_axis_tvalid & i_m_axis_tready)  
			 stream_handshake_cnt <= stream_handshake_cnt + 1'b1;			 
  end
 
  always @ (*) begin
        case (stream_handshake_cnt)
              00      :m_axis_tdata =   i_s_axis_tdata[M_STREAM_WIDTH*01-1 -:M_STREAM_WIDTH];
              01      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*02-1 -:M_STREAM_WIDTH];
              02      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*03-1 -:M_STREAM_WIDTH];
              03      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*04-1 -:M_STREAM_WIDTH];
              04      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*05-1 -:M_STREAM_WIDTH];
              05      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*06-1 -:M_STREAM_WIDTH];
              06      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*07-1 -:M_STREAM_WIDTH];
              07      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*08-1 -:M_STREAM_WIDTH];
              08      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*09-1 -:M_STREAM_WIDTH];
              09      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*10-1 -:M_STREAM_WIDTH];
              10      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*11-1 -:M_STREAM_WIDTH];
              11      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*12-1 -:M_STREAM_WIDTH];
              12      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*13-1 -:M_STREAM_WIDTH];
              13      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*14-1 -:M_STREAM_WIDTH];
              14      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*15-1 -:M_STREAM_WIDTH];
              15      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*16-1 -:M_STREAM_WIDTH];
              16      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*17-1 -:M_STREAM_WIDTH];
              17      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*18-1 -:M_STREAM_WIDTH];
              18      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*19-1 -:M_STREAM_WIDTH];
              19      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*20-1 -:M_STREAM_WIDTH];
              20      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*21-1 -:M_STREAM_WIDTH];
              21      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*22-1 -:M_STREAM_WIDTH];
              22      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*23-1 -:M_STREAM_WIDTH];
              23      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*24-1 -:M_STREAM_WIDTH];
              24      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*25-1 -:M_STREAM_WIDTH];
              25      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*26-1 -:M_STREAM_WIDTH];
              26      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*27-1 -:M_STREAM_WIDTH];
              27      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*28-1 -:M_STREAM_WIDTH];
              28      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*29-1 -:M_STREAM_WIDTH];
              29      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*30-1 -:M_STREAM_WIDTH];
              30      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*31-1 -:M_STREAM_WIDTH];
              31      :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*32-1 -:M_STREAM_WIDTH];
              default :m_axis_tdata = r_i_s_axis_tdata[M_STREAM_WIDTH*01-1 -:M_STREAM_WIDTH];
          endcase
  end
  
  assign m_axis_tvalid = i_m_axis_tready & ((i_s_axis_tvalid) || (|stream_handshake_cnt));  	  
  
  assign m_axis_tuser[`SOF] = 	i_s_axis_tuser[`SOF] && stream_handshake_cnt == 0;
  assign m_axis_tuser[`SOL] = 	i_s_axis_tuser[`SOL] && stream_handshake_cnt == 0;                                
  assign m_axis_tuser[`EOL] =  (i_s_axis_tuser[`EOL] && (stream_handshake_cnt==0)) || (r_i_s_axis_tuser[`EOL] && (|stream_handshake_cnt));
  assign m_axis_tuser[`EOF] =  (i_s_axis_tuser[`EOF] && (stream_handshake_cnt==0)) || (r_i_s_axis_tuser[`EOF] && (|stream_handshake_cnt));
  
  always @ (posedge i_pixel_clk) begin
		 if(~i_pixel_rst_n)begin  
			 o_m_axis_tdata   <= m_axis_tdata ;
			 o_m_axis_tuser   <= 0;
			 o_m_axis_tvalid  <= 0;
	end	else if(i_m_axis_tready)begin  
			 o_m_axis_tdata   		<=  m_axis_tdata ; 
			 o_m_axis_tuser[`SOF]   <=  m_axis_tuser [`SOF] ;
			 o_m_axis_tuser[`SOL]   <=  m_axis_tuser [`SOL] ;
			 o_m_axis_tuser[`EOL] 	<=  m_axis_tuser [`EOL] && stream_handshake_cnt == line_end_sh_cnt_max - 1'b1;
			 o_m_axis_tuser[`EOF] 	<=  m_axis_tuser [`EOF] && stream_handshake_cnt == line_end_sh_cnt_max - 1'b1;
			 o_m_axis_tvalid  		<=  ~m_axis_tuser [`EOL] ? m_axis_tvalid : m_axis_tvalid && stream_handshake_cnt <= line_end_sh_cnt_max - 1'b1;
	end		 
  end
  
end else begin 

  assign o_m_axis_tvalid = i_s_axis_tvalid;
  assign o_m_axis_tuser  = i_s_axis_tuser ;
  assign o_m_axis_tdata  = i_s_axis_tdata ;

end
endgenerate

 
 

endmodule
