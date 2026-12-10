////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/12 
// Module Name           :       fld2axistream_video
// Tool Versions         :       modelsim 10.4
// Description           :       fld2axistream_video     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/22            v1.0     :   File Created                       zhouyang  
module fld2axistream_video #(
     parameter  PIXEL_WIDTH           = 1024,
     parameter  PIXEL_TAP_NUM         = 8   ,
	 parameter  PIXEL_AXIS_USER_WIDTH = 4   ,
	 parameter  PIXEL_LINE_WIDTH_MAX  = 2048,
	 parameter  DIMENSION             = 1
)
(
     input                                                                i_pixel_clk    ,
     input                                                                i_pixel_rst_n  , 
//axis2fl
	 input logic            [15:0]                                        i_height       , 
	 input logic                                                          i_fvalid       ,
	 input logic                                                          i_lvalid       ,
     input [DIMENSION-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH - 1 : 0]        i_data         ,		 							        
     input                                                                i_m_axis_tready,	 
     output logic                                                         o_m_axis_tvalid,
     output logic          [PIXEL_AXIS_USER_WIDTH - 1 : 0]                o_m_axis_tuser ,
     output logic [DIMENSION-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH - 1 : 0] o_m_axis_tdata ,
//fl2axis
     input                                                                i_s_axis_tready,	 
     input  logic                                                         i_s_axis_tvalid,
     input  logic          [PIXEL_AXIS_USER_WIDTH - 1 : 0]                i_s_axis_tuser ,
     input  logic [DIMENSION-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH - 1 : 0] i_s_axis_tdata , 
	 output logic                                                         o_fvalid       =0,
	 output logic                                                         o_lvalid       =0,
     output logic[DIMENSION-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH - 1 : 0]  o_data 
);
 `include "./define_isp.sv"  
  localparam   RAM_RD_LATENCY = 2; 
  logic        r_lvalid=0;
  reg   [15:0] cnt_y=0;  
  logic [15:0] axis2fl_wr_addr=0;
  logic [15:0] axis2fl_rd_addr;
  logic [15:0] axis2fl_cnt_y=0;
  logic [15:0] axis_width =0;
  logic [15:0] axis_height=0;	  
  logic eol = 0;  
  logic eof = 0;
  logic [RAM_RD_LATENCY-1:0] lvalid=0;
  wire o_s_axis_tready = i_s_axis_tready;
  
  always @ (posedge i_pixel_clk)
         if(~i_fvalid)
             cnt_y <= 0;
	else if(`o_eof)
             cnt_y <= 0;	
	else if(`o_eol) 	  
	         cnt_y <= cnt_y + 1'b1;
			 	 
  always @ (posedge i_pixel_clk)
         begin 
             r_lvalid <= i_lvalid;
         end
		 
  always @ (posedge i_pixel_clk) 
         `o_sol <= ~r_lvalid & i_lvalid;
		 
  always @ (posedge i_pixel_clk) 
         `o_sof <= ~r_lvalid && i_lvalid && cnt_y == 0;
  assign `o_eol = r_lvalid & (~i_lvalid);	
  assign `o_eof = r_lvalid & (~i_lvalid) && cnt_y == i_height - 1'b1;
  always @ (posedge i_pixel_clk) 
         o_m_axis_tdata	<= i_data;
		 
  always @ (posedge i_pixel_clk) o_m_axis_tvalid <=  i_lvalid & i_m_axis_tready;
   
  
  always @ (posedge i_pixel_clk) eol <= `i_eol & `i_pixel_valid; 

  always @ (posedge i_pixel_clk) 
         if(eol)
		     begin 
			 axis_width      <= axis2fl_wr_addr; 
		     axis2fl_wr_addr <= 0;
			 end
    else if(`i_pixel_valid)
		     axis2fl_wr_addr <= axis2fl_wr_addr + 1'b1;
 		
  always @ (posedge i_pixel_clk)
         if(eol) 
		     lvalid[0] <= 1'b1;
    else if(axis2fl_rd_addr == axis_width - 1)
             lvalid[0] <= 1'b0;
			 
  always @ (posedge i_pixel_clk)		 
		 if(lvalid[0]) 
		     axis2fl_rd_addr <= axis2fl_rd_addr + 1'b1;
    else     axis2fl_rd_addr <= 0;   			 

  always @ (posedge i_pixel_clk)	
         for(int i=1;i<RAM_RD_LATENCY;i++)
		 lvalid[i] <= lvalid[i-1];
		 
  always @ (posedge i_pixel_clk)
         o_lvalid <= lvalid[RAM_RD_LATENCY-1];
		 
		 
  always @ (posedge i_pixel_clk) 
         if(`i_eof & `i_pixel_valid)
		     eof <= 1'b1;
    else if(o_lvalid & (~lvalid[RAM_RD_LATENCY-1]) && eof)
             eof <= 1'b0;	
		 
  always @ (posedge i_pixel_clk)
         if(~o_lvalid & lvalid[RAM_RD_LATENCY-1] && axis2fl_cnt_y == 0)
		     o_fvalid <= 1'b1;  
	else if(o_lvalid & (~lvalid[RAM_RD_LATENCY-1]) && eof)	 
		     o_fvalid <= 1'b0;
			 
			 
  always @ (posedge i_pixel_clk)	 
	     if(o_lvalid & (~lvalid[RAM_RD_LATENCY-1]))
             axis2fl_cnt_y <= axis2fl_cnt_y + 1'b1;
    else if(~o_fvalid)			 
	         axis2fl_cnt_y <= 0; 
			 
two_port_ram_isp 
#(
    .DATA_WIDTH      (DIMENSION * PIXEL_TAP_NUM * PIXEL_WIDTH),  // Data Width
    .DATA_DEEPTH     (PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM     ),  // Data Depth   
	.DATA_RD_LATENCY (RAM_RD_LATENCY                         )  // Greater than 0
) 
u_axis2fl 
(
    .i_clk_wr     (i_pixel_clk      ),
    .i_wr_en      (`i_pixel_valid   ), 
    .i_wr_addr    (axis2fl_wr_addr  ),
    .i_din        (i_s_axis_tdata   ),
    .i_clk_rd     (i_pixel_clk      ),	
    .i_rd_en      (lvalid[0]        ),
	.i_rd_oce     (1'b1             ),
    .i_rd_addr    (axis2fl_rd_addr  ),	
    .o_dout       (o_data           )
);



endmodule
