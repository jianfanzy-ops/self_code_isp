////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/12/19 
// Module Name           :       stream_fifo_add_line_gap
// Tool Versions         :       modelsim 10.4
// Description           :       stream_fifo_add_line_gap     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/12/19           v1.0     :   File Created                       zhouyang  
module stream_fifo_add_line_gap#(
     parameter    TOTAL_WIDTH            = 10	, 
     parameter    LINE_GAP_CYCLE         = 8	
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		,
     input  logic                                            i_s_axis_tvalid  	,//
     output logic                                            o_s_axis_tready  	,//
     input  logic [TOTAL_WIDTH-1:0]                          i_s_axis_tdata   	,//
     input  logic                                            i_s_axis_eol   	,//
     output logic                                            o_m_axis_tvalid    ,//
     input  logic                                            i_m_axis_tready    , //	
     output logic [TOTAL_WIDTH-1:0]                          o_m_axis_tdata     ,//
     output logic                                            o_m_axis_eol        //
);  

  `include "./define_isp.sv"
  logic [$clog2(LINE_GAP_CYCLE):0] gap_cnt = 0;

  always @ (posedge i_pixel_clk) begin 
         if(`i_pixel_valid & i_s_axis_eol)
             gap_cnt <= LINE_GAP_CYCLE;
	else if(gap_cnt > 0)
             gap_cnt <= gap_cnt - 1'b1;			 
  end

  assign o_m_axis_tvalid = |gap_cnt ? 1'b0 : i_s_axis_tvalid;
  assign o_m_axis_tdata  = i_s_axis_tdata ;
  assign o_m_axis_eol    = i_s_axis_eol   ;
  
  assign o_s_axis_tready = |gap_cnt ? 1'b0 : i_m_axis_tready;


endmodule
