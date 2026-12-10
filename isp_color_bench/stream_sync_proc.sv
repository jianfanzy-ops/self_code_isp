////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/3/14
// Module Name           :       stream_sync_proc
// Tool Versions         :       modelsim 10.4
// Description           :       stream_sync_proc     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/3/14     v1.0     :     File Created                            zhouyang
`timescale 1ns/1ns
module stream_sync_proc#(
    parameter           PIXEL_AXIS_USER_WIDTH = 4  ,
	parameter  	 		STREAM_DATA_WIDTH	  = 256	//8/16/32/64/128/256
)
(
     input  logic                                        i_pixel_clk	 ,//    
     input  logic                                        i_pixel_rst_n   ,//  
     input  logic                                        i_transfer_en   ,//
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [STREAM_DATA_WIDTH-1:0]                i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,
     output logic                                        o_m_axis_tvalid =0,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [STREAM_DATA_WIDTH-1:0]                o_m_axis_tdata  =0,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  =0//
);
 
  `define SOF 0
  `define SOL 1 
  `define EOL 2 
  `define EOF 3 
  
  logic  transfer_en=0;
  assign o_s_axis_tready = transfer_en ? i_m_axis_tready : 1'b1;

//frame gap change en
  always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tvalid & o_s_axis_tready & i_m_axis_tready & i_s_axis_tuser[`SOF] & i_transfer_en) 
		     transfer_en <= 1;
	else if(~i_transfer_en)
             transfer_en <= 0;	
  end
 
  always @ (posedge i_pixel_clk) begin
		 if(o_s_axis_tready & i_m_axis_tready & transfer_en) begin 
			 o_m_axis_tuser  <= i_s_axis_tuser ;
			 o_m_axis_tdata  <= i_s_axis_tdata ;
		     o_m_axis_tvalid <= i_s_axis_tvalid;
	end else if(o_s_axis_tready & i_m_axis_tready & i_s_axis_tvalid & i_s_axis_tuser[`SOF]) begin		 
			 o_m_axis_tuser  <= i_s_axis_tuser ;
			 o_m_axis_tdata  <= i_s_axis_tdata ;
		     o_m_axis_tvalid <= i_s_axis_tvalid;	 
	end else if(~transfer_en)begin
			 o_m_axis_tuser  <= 0;
			 o_m_axis_tdata  <= 0;
		     o_m_axis_tvalid <= 0; 
	end		 
  end
 
  
 
endmodule
