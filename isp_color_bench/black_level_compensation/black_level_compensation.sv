////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       
// Module Name           :       black_level_compensation
// Tool Versions         :       modelsim 10.4
// Description           :       black_level_compensation     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//          v1.0     :     File Created                       zhouyang  
module black_level_compensation #(
     parameter    DEVICE_VERSION         = 20240001   ,//2024 first version
     parameter    DEVICE_VENDOR          = "Anlu"     ,//Anlu,Altera  
     parameter    DEVICE_SERIES          = "PH1"      ,
     parameter    PIXEL_WIDTH            = 8          ,
     parameter    PIXEL_TAP_NUM          = 8          ,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 640        ,
     parameter    PIXEL_CLK_FREQUENCE    = 100_000_000,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4          ,
     parameter    AXI4_LITE_ADDR_WIDTH   = 32         ,
     parameter    AXI4_LITE_DATA_WIDTH   = 32         
)
(
     input                                         i_pixel_clk	   ,//    
     input                                         i_pixel_rst_n   ,//
     input  [15:0]                                 i_width         ,//
     input  [15:0]                                 i_height        ,//
     input                                         i_s_axis_tvalid ,//
     output                                        o_s_axis_tready ,//
     input  [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//sol = s_axis_tuser[0];eol = s_axis_tuser[1];sof = s_axis_tuser[2];eof = s_axis_tuser[3];，
     output                                        o_m_axis_tvalid ,//
     input                                         i_m_axis_tready ,//	
     output [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  ,//
     output [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser   //
);

  assign o_m_axis_tvalid = i_s_axis_tvalid;
  assign o_s_axis_tready = i_m_axis_tready;
  assign o_m_axis_tdata  = i_s_axis_tdata ;
  assign o_m_axis_tuser  = i_s_axis_tuser ;













endmodule
