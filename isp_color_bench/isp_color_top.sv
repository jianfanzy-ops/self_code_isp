////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/3/6 
// Module Name           :       isp_mono_top
// Tool Versions         :       modelsim 10.4
// Description           :       isp_mono_top     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/3/6             v1.0     :   File Created                       zhouyang  
//2026/12/09           v1.1     :   add test pattern (Mono8 / RGB8 / BGR8) after the ISP, output registered with i_m_axis_tready
//2026/12/10           v1.2     :   per-ISP settings from isp_config.sv and PIXEL_LINE_WIDTH_MAX / HEIGHT_MAX macros -> parameters
//2026/12/10           v1.3     :   isp_config.sv removed, its settings are parameters here
//2026/12/10           v1.4     :   every switch defaults to 0, instance template isp_color_top_inst_template.svh,
//                                  unused AXI_ADDR_WIDTH / MEDF_MODE removed, PIXEL_CLK_FREQUENCE kept (not used)
//2026/12/10           v1.5     :   median filter 3x3 / "+" mode from register ISP_REGA_by_medf_mode
//2026/12/10           v1.6     :   i_tsp_pixelformat removed, test pattern is RGB8 when by_dms_en = 1, Mono8 otherwise
//2026/12/10           v1.7     :   test pattern settings change only while the stream is stopped (ISP in reset):
//                                  frame gap switching, test pattern restart and ISP SOF alignment removed
//2026/12/10           v1.8     :   tuser bits [W-1:7] pass the ISP (were 0), PIXEL_AXIS_USER_WIDTH default 7
//2026/12/10           v1.9     :   elaboration error when PIXEL_AXIS_USER_WIDTH < `ISP_USER_WIDTH_MIN
//2026/12/11           v2.0     :   sequence inputs i_first_frame_flag / i_seq_rst / i_seq_num registered, CBG dig_gain i_seq_rst / i_frame_count tied
//2026/12/11           v2.1     :   i_seq_num width [$clog2(SEQ_MAX_NUM):0]
//2026/12/11           v2.2     :   sequence inputs: 2-FF sync with ASYNC_REG (were registered once)
//2026/12/12           v2.3     :   mono output: the PIXEL_WIDTH-bit value in the low bits (was the high 8 bits copied to R, G, B),
//                                  mono test pattern a PIXEL_WIDTH-bit ramp
//2026/12/14           v2.4     :   instantiate demosaic_bilinear_interpolation in EN_RGB_DMS (DMS_PIXEL_WIDTH=8), RGB8/BGR8 selected by by_rgb_type
//2026/12/14           v2.5     :   demosaic Bayer format follows the horizontal flip (by_reverse_x_en)
//2026/12/14           v2.6     :   DG gains, WB ratios and frame counts in param_seq_lut tables (were register arrays),
//                                  sequence index made here at the SOF into DG, WB ratios committed per group by update_en
//2026/12/14           v2.7     :   SEQ_MAX_NUM = 1 allowed again (DG uses its table with EN_GAIN_LUT = 1)
//2026/12/14           v2.8     :   param_seq_lut renamed param_seq_lut_isp
//2026/12/15           v2.9     :   RGB8 / BGR8 byte order (PFNC): RGB8 R in [7:0], BGR8 B in [7:0] (the two were swapped)
//2026/12/15           v3.0     :   CCM moved behind the LUT, in front of the demosaic (size o_width / o_height, format dms_bayer_format);
//                                  EN_BAYER_CCM_3X3: the demosaic takes the corrected 3x3 window of the CCM, no line buffer of its own
 
module isp_color_top #(
    parameter DEVICE_VENDOR            = "Xilinx"    ,//Anlu,Altera,Xilinx
    parameter DEVICE_SERIES            = "UltraScale",//Xilinx: UltraScale, UltraScale+
    parameter PIXEL_WIDTH              = 10          ,
    parameter PIXEL_TAP_NUM            = 4           ,
    parameter PIXEL_CLK_FREQUENCE      = 100_000_000 ,//not used
    parameter PIXEL_AXIS_USER_WIDTH    = 7           ,//>= `ISP_USER_WIDTH_MIN (define_isp.sv): [3:0] SOF SOL EOL EOF, ISP flags, higher bits passed to the output
    parameter AXI4_LITE_ADDR_WIDTH     = 32          ,
    parameter AXI4_LITE_DATA_WIDTH     = 32          ,
    parameter ADDR_WIDTH_AXI           = 32          ,
    parameter AXI_DATA_WIDTH           = 256         ,
    //settings that may differ between ISPs
    parameter PIXEL_LINE_WIDTH_MAX     = 640         ,//unit: pixels
    parameter PIXEL_LINE_HEIGHT_MAX    = 480         ,//unit: lines
    parameter PIXEL_TYPE               = "BAYER"     ,//"MONO","BAYER"
    //module switches
    parameter EN_BAYER_CBG             = 0           ,//0;
    parameter EN_BAYER_DPC             = 0           ,//1;
    parameter EN_BAYER_FFC             = 0           ,//1;
    parameter EN_BAYER_NR              = 0           ,//0;
    parameter EN_BAYER_DG              = 0           ,//1;
    parameter EN_BAYER_WB              = 0           ,//1;
    parameter EN_BAYER_CCM             = 0           ,//1;
    parameter EN_BAYER_ROI             = 0           ,//1;
    parameter EN_BAYER_BN_DCM          = 0           ,//1;
    parameter EN_BAYER_RVSX            = 0           ,//1;
    parameter EN_BAYER_GMC             = 0           ,//1;
    parameter EN_BAYER_BC              = 0           ,//1;
    parameter EN_BAYER_LUT             = 0           ,//1;
    //EN_STREAM_TO_BE_CONTINUE
    parameter EN_STREAM_TO_BE_CONTINUE = 0           ,
    //EN_BAYER_DPC
    parameter EN_DPC_STA               = 0           ,
    parameter EN_DPC_DYN               = 0           ,
    parameter SDP_NUM                  = 1024        ,
    //EN_BAYER_FFC
    parameter EN_PFFC                  = 0           ,
    parameter EN_CFFC                  = 0           ,
    parameter EN_LFFC                  = 0           ,
    parameter EN_LFFC_ON_CARD          = 0           ,
    parameter EN_STATISTIC             = 0           ,
    parameter EN_LFFFC_AXIF_IF         = 0           ,
    parameter ACT_BLOCK_SIZE           = 128         ,
    parameter MAX_SEQUENCE_NUM         = 2000        ,
    parameter FFC_DSNU_START_ADDR      = 32'h1800_0000,//DDR byte address of the pixel based DSNU table
    parameter FFC_PRNU_START_ADDR      = 32'h2000_0000,//DDR byte address of the pixel based PRNU table
    parameter FFC_STA_START_ADDR       = 32'h3000_0000,//DDR byte address of the pixel based statistic
    //EN_BAYER_NR
    parameter EN_MEDF                  = 0           ,
    parameter EN_GF                    = 0           ,
    parameter EN_BF                    = 0           ,
    parameter EN_SP                    = 0           ,
    //EN_BAYER_DG
    parameter BAYER_DG_DECIMAL_WIDTH   = 12          ,
    //EN_BAYER_ROI
    parameter EN_BAYER_ROI_X           = 0           ,
    parameter EN_BAYER_ROI_Y           = 0           ,
    //EN_BAYER_BN_DCM
    parameter EN_BN                    = 0           ,
    parameter BIN_OR_DEC_MAX_MODE      = "4x4"       ,
    //EN_BAYER_WB
    parameter EN_BAYER_WB_STA          = 0           ,
    parameter BAYER_WB_STA_PIXEL_WIDTH = 8           ,// <= PIXEL_WIDTH
    parameter BAYER_WB_WDECIMALS_WIDTH = 12          ,// <  12
    //EN_BAYER_CCM
    parameter BAYER_CCM_DECIMAIL_WIDTH = 12          ,
    parameter BAYER_CCM_INTEGER_WIDTH  = 4           ,
    //EN_BAYER_BC
    parameter BC_WIDTH                 = 7           ,
    parameter BC_DECIMAL_WIDTH         = 5           ,
    //EN_RGB_DMS
    parameter EN_RGB_DMS               = 0           ,
    parameter DMS_PIXEL_WIDTH          = 8           ,//bits per channel for demosaic interpolation
    parameter EN_BAYER_CCM_3X3         = 0           ,//1 (with EN_BAYER_CCM, EN_RGB_DMS): the demosaic takes the corrected 3x3 window of the CCM
    //RGB / YUV / output stages, not used yet
    parameter EN_RGB_CCM               = 0           ,
    parameter EN_RGB_LUT               = 0           ,
    parameter EN_YUV_R2Y               = 0           ,
    parameter EN_YUV_NR                = 0           ,
    parameter EN_YUV_EE                = 0           ,
    parameter EN_YUV_BC                = 0           ,
    parameter EN_YUV_Y_LUT             = 0           ,
    parameter EN_YUV_HS                = 0           ,
    parameter EN_OUT_SELE              = 0           ,
    parameter EN_OUT_CSC               = 0           ,
    //global
    parameter SEQ_MAX_NUM              = 32          ,
    //test pattern and output
    parameter EN_TEST_PATTERN          = 0           ,//1: test pattern can replace the ISP output
    parameter OUT_PIXEL_WIDTH          = 24           //bits per output pixel, >= PIXEL_WIDTH and 24: mono in the low PIXEL_WIDTH bits, RGB8: R in [7:0] (PFNC), BGR8: B in [7:0]
)
(
    input  logic                                           i_pixel_clk                  ,
    input  logic                                           i_pixel_rst_n                ,
    input  logic [15:0]                                    i_width                      ,
    input  logic [15:0]                                    i_x_start                    ,
    input  logic [15:0]                                    i_height                     ,
    input  logic [15:0]                                    i_y_start                    ,
    input  logic                                           i_y_sensor_flip              ,
    input  logic                                           i_first_frame_flag           ,
    input  logic                                           i_seq_rst                    ,
    input  logic [$clog2(SEQ_MAX_NUM):0]                   i_seq_num                    ,//1 to SEQ_MAX_NUM, 0 taken as 1
    output logic [15:0]                                    o_width                      ,
    output logic [15:0]                                    o_height                     ,
    output logic [7:0]                                     o_isp_en_info                ,
    input  logic                                           i_tsp_en                     ,//1: test pattern out, ISP output dropped
    input  logic                                           i_tsp_trigger_mode           ,//1: trigger mode 0: continuous mode
    input  logic                                           i_tsp_trigger_pulse          ,//rising edge outputs one frame in trigger mode
    input  logic [31:0]                                    i_tsp_x_width                ,
    input  logic [31:0]                                    i_tsp_y_height               ,
    input  logic [31:0]                                    i_tsp_line_blank             ,//unit: i_pixel_clk
    input  logic [31:0]                                    i_tsp_frame_blank            ,//unit: i_pixel_clk
    input  logic                                           i_s_axis_tvalid              ,
    output logic                                           o_s_axis_tready              ,
    input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]     i_s_axis_tdata               ,
    input  logic [PIXEL_AXIS_USER_WIDTH-1:0]               i_s_axis_tuser               ,
    output logic                                           o_m_axis_tvalid            =0,
    input  logic                                           i_m_axis_tready              ,
    output logic [PIXEL_TAP_NUM-1:0] [OUT_PIXEL_WIDTH-1:0] o_m_axis_tdata             =0,
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]               o_m_axis_tuser             =0,
    input  logic [AXI4_LITE_ADDR_WIDTH-1:0]                i_s_axilite_awaddr           ,
    input  logic                                           i_s_axilite_awvalid          ,
    output logic                                           o_s_axilite_awready        =0,
    input  logic [AXI4_LITE_DATA_WIDTH-1:0]                i_s_axilite_wdata            ,
    input  logic                                           i_s_axilite_wvalid           ,
    output logic                                           o_s_axilite_wready         =0,
    output logic [1:0]                                     o_s_axilite_bresp            ,
    output logic                                           o_s_axilite_bvalid         =0,
    input  logic                                           i_s_axilite_bready           ,
    input  logic [AXI4_LITE_ADDR_WIDTH-1:0]                i_s_axilite_araddr           ,
    input  logic                                           i_s_axilite_arvalid          ,
    output logic                                           o_s_axilite_arready        =0,
    output logic [AXI4_LITE_DATA_WIDTH-1:0]                o_s_axilite_rdata          =0,
    output logic [1:0]                                     o_s_axilite_rresp            ,
    output logic                                           o_s_axilite_rvalid         =0,
    input  logic                                           i_s_axilite_rready           ,
    input  logic                                           i_axi_clk                    ,
    input  logic                                           i_axi_rst_n                  ,
    output logic [31:0]                                    o_m_ffc_sta_axi_araddr       ,
    output logic [7:0]                                     o_m_ffc_sta_axi_arlen        ,
    output logic [2:0]                                     o_m_ffc_sta_axi_arsize       ,
    output logic [1:0]                                     o_m_ffc_sta_axi_arburst      ,
    output logic [1:0]                                     o_m_ffc_sta_axi_arlock       ,
    output logic [3:0]                                     o_m_ffc_sta_axi_arcache      ,
    output logic [2:0]                                     o_m_ffc_sta_axi_arprot       ,
    output logic [3:0]                                     o_m_ffc_sta_axi_arqos        ,
    output logic                                           o_m_ffc_sta_axi_arvalid      ,
    input  logic                                           i_m_ffc_sta_axi_arready      ,
    input  logic [AXI_DATA_WIDTH-1:0]                      i_m_ffc_sta_axi_rdata        ,
    input  logic [1:0]                                     i_m_ffc_sta_axi_rresp        ,
    input  logic                                           i_m_ffc_sta_axi_rlast        ,
    input  logic                                           i_m_ffc_sta_axi_rvalid       ,
    output logic                                           o_m_ffc_sta_axi_rready       ,
    output logic [31:0]                                    o_m_lfffc_dsnu_axi_araddr    ,
    output logic [7:0]                                     o_m_lfffc_dsnu_axi_arlen     ,
    output logic [2:0]                                     o_m_lfffc_dsnu_axi_arsize    ,
    output logic [1:0]                                     o_m_lfffc_dsnu_axi_arburst   ,
    output logic [1:0]                                     o_m_lfffc_dsnu_axi_arlock    ,
    output logic [3:0]                                     o_m_lfffc_dsnu_axi_arcache   ,
    output logic [2:0]                                     o_m_lfffc_dsnu_axi_arprot    ,
    output logic [3:0]                                     o_m_lfffc_dsnu_axi_arqos     ,
    output logic                                           o_m_lfffc_dsnu_axi_arvalid   ,
    input  logic                                           i_m_lfffc_dsnu_axi_arready   ,
    input  logic [AXI_DATA_WIDTH-1:0]                      i_m_lfffc_dsnu_axi_rdata     ,
    input  logic [1:0]                                     i_m_lfffc_dsnu_axi_rresp     ,
    input  logic                                           i_m_lfffc_dsnu_axi_rlast     ,
    input  logic                                           i_m_lfffc_dsnu_axi_rvalid    ,
    output logic                                           o_m_lfffc_dsnu_axi_rready    ,
    output logic [31:0]                                    o_m_ffc_prnu_axi_araddr      ,
    output logic [7:0]                                     o_m_ffc_prnu_axi_arlen       ,
    output logic [2:0]                                     o_m_ffc_prnu_axi_arsize      ,
    output logic [1:0]                                     o_m_ffc_prnu_axi_arburst     ,
    output logic [1:0]                                     o_m_ffc_prnu_axi_arlock      ,
    output logic [3:0]                                     o_m_ffc_prnu_axi_arcache     ,
    output logic [2:0]                                     o_m_ffc_prnu_axi_arprot      ,
    output logic [3:0]                                     o_m_ffc_prnu_axi_arqos       ,
    output logic                                           o_m_ffc_prnu_axi_arvalid     ,
    input  logic                                           i_m_ffc_prnu_axi_arready     ,
    input  logic [AXI_DATA_WIDTH-1:0]                      i_m_ffc_prnu_axi_rdata       ,
    input  logic [1:0]                                     i_m_ffc_prnu_axi_rresp       ,
    input  logic                                           i_m_ffc_prnu_axi_rlast       ,
    input  logic                                           i_m_ffc_prnu_axi_rvalid      ,
    output logic                                           o_m_ffc_prnu_axi_rready      ,
    output logic [31:0]                                    o_m_ffc_sta_axi_awaddr       ,
    output logic [7:0]                                     o_m_ffc_sta_axi_awlen        ,
    output logic [2:0]                                     o_m_ffc_sta_axi_awsize       ,
    output logic [1:0]                                     o_m_ffc_sta_axi_awburst      ,
    output logic                                           o_m_ffc_sta_axi_awlock       ,
    output logic [3:0]                                     o_m_ffc_sta_axi_awcache      ,
    output logic [2:0]                                     o_m_ffc_sta_axi_awprot       ,
    output logic [3:0]                                     o_m_ffc_sta_axi_awqos        ,
    output logic                                           o_m_ffc_sta_axi_awvalid      ,
    input  logic                                           i_m_ffc_sta_axi_awready      ,
    output logic [AXI_DATA_WIDTH-1:0]                      o_m_ffc_sta_axi_wdata        ,
    output logic [AXI_DATA_WIDTH/8-1:0]                    o_m_ffc_sta_axi_wstrb        ,
    output logic                                           o_m_ffc_sta_axi_wlast        ,
    output logic                                           o_m_ffc_sta_axi_wvalid       ,
    input  logic                                           i_m_ffc_sta_axi_wready       ,
    input  logic [1:0]                                     i_m_ffc_sta_axi_bresp        ,
    input  logic                                           i_m_ffc_sta_axi_bvalid       ,
    output logic                                           o_m_ffc_sta_axi_bready       ,
    output logic [31:0]                                    o_m1_ffc_sta_axi_awaddr      ,
    output logic [7:0]                                     o_m1_ffc_sta_axi_awlen       ,
    output logic [2:0]                                     o_m1_ffc_sta_axi_awsize      ,
    output logic [1:0]                                     o_m1_ffc_sta_axi_awburst     ,
    output logic                                           o_m1_ffc_sta_axi_awlock      ,
    output logic [3:0]                                     o_m1_ffc_sta_axi_awcache     ,
    output logic [2:0]                                     o_m1_ffc_sta_axi_awprot      ,
    output logic [3:0]                                     o_m1_ffc_sta_axi_awqos       ,
    output logic                                           o_m1_ffc_sta_axi_awvalid     ,
    input  logic                                           i_m1_ffc_sta_axi_awready     ,
    output logic [AXI_DATA_WIDTH-1:0]                      o_m1_ffc_sta_axi_wdata       ,
    output logic [AXI_DATA_WIDTH/8-1:0]                    o_m1_ffc_sta_axi_wstrb       ,
    output logic                                           o_m1_ffc_sta_axi_wlast       ,
    output logic                                           o_m1_ffc_sta_axi_wvalid      ,
    input  logic                                           i_m1_ffc_sta_axi_wready      ,
    input  logic [1:0]                                     i_m1_ffc_sta_axi_bresp       ,
    input  logic                                           i_m1_ffc_sta_axi_bvalid      ,
    output logic                                           o_m1_ffc_sta_axi_bready
);
 
`include "./define_isp.sv"
`include "./isp_color_register.sv"

  //sequence interface inputs from another clock domain: 2-FF sync, only the second stage is used
  (* ASYNC_REG = "TRUE" *) logic                         first_frame_flag0  = 0;
  (* ASYNC_REG = "TRUE" *) logic                         first_frame_flag1  = 0;
  (* ASYNC_REG = "TRUE" *) logic                         seq_rst0           = 0;
  (* ASYNC_REG = "TRUE" *) logic                         seq_rst1           = 0;
  (* ASYNC_REG = "TRUE" *) logic [$clog2(SEQ_MAX_NUM):0] seq_num0           = 1;
  (* ASYNC_REG = "TRUE" *) logic [$clog2(SEQ_MAX_NUM):0] seq_num1           = 1;
  logic                                                  r_first_frame_flag = 0;//first_frame_flag1 delayed, for the falling edge
  logic                                                  first_frame_flag_neg  ;
  logic                                                  axis_tuser_bit6    = 0;
  logic                                                  seq_rst               ;
  logic [$clog2(SEQ_MAX_NUM):0]                          seq_num               ;//0 taken as 1

  always @ (posedge i_pixel_clk) begin
         first_frame_flag1  <= first_frame_flag0;
         first_frame_flag0  <= i_first_frame_flag;
         r_first_frame_flag <= first_frame_flag1;
  end

  always @ (posedge i_pixel_clk) begin
         seq_rst1 <= seq_rst0;
         seq_rst0 <= i_seq_rst;
  end

  //i_seq_num changes only while the stream is stopped, a plain 2-FF sync is enough
  always @ (posedge i_pixel_clk) begin
         seq_num1 <= seq_num0;
         seq_num0 <= i_seq_num;
  end

  assign seq_rst = seq_rst1;
  assign seq_num = (seq_num1 == 0) ? 1 : seq_num1;

  always @ (posedge i_pixel_clk) begin 
		  if(first_frame_flag_neg) 
			 axis_tuser_bit6 <= 1'b1;
	else  if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & o_s_axis_tready) 
			 axis_tuser_bit6 <= 1'b0;  
  end
   
   
  assign first_frame_flag_neg = r_first_frame_flag & (~first_frame_flag1);

  //input tuser: first frame flag made here, the other bits pass (WB / CCM flags or-ed later, bits from `ISP_USER_WIDTH_MIN up to the output)
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           in_tuser;
  always_comb begin
      in_tuser             = i_s_axis_tuser;
      in_tuser[`FIR_FRAME] = axis_tuser_bit6;
  end

  //the ISP flags live in tuser: a narrower PIXEL_AXIS_USER_WIDTH stops the elaboration
  if(PIXEL_AXIS_USER_WIDTH < `ISP_USER_WIDTH_MIN) begin : CHK_USER_WIDTH
      $error("PIXEL_AXIS_USER_WIDTH = %0d, must be >= %0d (ISP flags in tuser, define_isp.sv)", PIXEL_AXIS_USER_WIDTH, `ISP_USER_WIDTH_MIN);
  end
  
  //EN_STREAM_TO_BE_CONTINUE
  logic                                       by_stc_tready;
  logic                                       by_stc_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_stc_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_stc_tuser ; 
  
  //EN_BAYER_CBG
  logic                                       by_cbg_tready;
  logic                                       by_cbg_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_cbg_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_cbg_tuser ;
  
  logic 									  by_cbg_gain_en;	
  logic [15:0]								  by_cbg_gain	;
  
   
  //EN_BAYER_DPC
  logic                                       by_dpc_tready;
  logic                                       by_dpc_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_dpc_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_dpc_tuser ;
  
  logic          by_dpc_en            =0;
  logic          by_bayer_format_en   =0;
  logic          by_dpc_tabe_clc_en	  =0;
  logic          by_dpc_tabe_clc_done   ;
  logic [15:0]   by_dpc_dyn_threshold =16'hffff;
  logic          by_dpc_lut_wr_en     =0;
  logic [31 :0]  by_dpc_lut_wr_addr   =0;
  logic [31 :0]  by_dpc_lut_wr_din    =0;
  logic          by_dpc_lut_rd_en     =0;
  logic [31 :0]  by_dpc_lut_rd_addr   =0;
  logic [31 :0]  by_dpc_lut_rd_dout     ;
  logic          by_dpc_lut_rd_valid    ;
  
  //EN_BAYER_FFC 
  logic                                       	by_ffc_tready;
  logic                                       	by_ffc_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	by_ffc_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	by_ffc_tuser ;
	
  logic       								  	by_pffc_sta_start	 =0;
  logic 									  	by_pffc_sta_done     ;
  logic [7:0] 								  	by_pffc_sta_fra_num=0; 
  logic										  	by_pffc_dsnu_en	 =0;
  logic										  	by_pffc_prnu_en	 =0;
	
  logic                                       	by_dsnu_en       =0;  
  logic                                       	by_dsnu_sta_once =0;
  logic                                       	by_dsnu_sta_done   ;
  logic                                       	by_prnu_en       =0;
  logic                                       	by_prnu_sta_once =0;
  logic                                       	by_prnu_sta_done   ; 
  logic                                       	by_lf_ffc_en       =0;
  logic                                       	by_lf_ffc_sta_once =0;
  logic                                       	by_lf_ffc_sta_done   ;
  logic [15 :0]                               	by_lf_ffc_x_block_num_act;
  logic [15 :0]                               	by_lf_ffc_y_block_num_act; 
  logic [15 :0]                               	by_lf_ffc_x_block_num_max;
  logic [15 :0]                               	by_lf_ffc_y_block_num_max; 
  logic [15 :0]								  	by_lf_ffc_seq_max_num=0	;
	
  logic                                       	by_cffc_dsnu_lut_wr_en     =0;
  logic [31 :0]                               	by_cffc_dsnu_lut_wr_addr   =0;
  logic [31 :0]                               	by_cffc_dsnu_lut_wr_din    =0;
  logic                                       	by_cffc_dsnu_lut_rd_en     =0;
  logic [31 :0]                               	by_cffc_dsnu_lut_rd_addr   =0;
  logic [31 :0]                               	by_cffc_dsnu_lut_rd_dout     ;
  logic                                       	by_cffc_dsnu_lut_rd_valid    ;
	
  logic                                       	by_cffc_prnu_lut_wr_en     =0;
  logic [31 :0]                               	by_cffc_prnu_lut_wr_addr   =0;
  logic [31 :0]                               	by_cffc_prnu_lut_wr_din    =0;
  logic                                       	by_cffc_prnu_lut_rd_en     =0;
  logic [31 :0]                               	by_cffc_prnu_lut_rd_addr   =0;
  logic [31 :0]                               	by_cffc_prnu_lut_rd_dout     ;
  logic                                       	by_cffc_prnu_lut_rd_valid    ;
	
  logic                                       	by_lffc_lut_wr_en         =0;
  logic [31 :0]                               	by_lffc_lut_wr_addr       =0;
  logic [31 :0]                               	by_lffc_lut_wr_din        =0;
  logic                                       	by_lffc_lut_rd_en         =0;
  logic [31 :0]                               	by_lffc_lut_rd_addr       =0;
  logic [31 :0]                               	by_lffc_lut_rd_dout         ;
  logic                                       	by_lffc_lut_rd_valid        ;
	
  //EN_BAYER_NR 	
  logic                                       	by_nr_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	by_nr_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	by_nr_tuser ;
  logic                                       	by_nr_tready;
	
  logic [1:0]								  	by_filter_sel     =0;
  logic      								  	by_medf_mode      =0;//0:3x3 1:"+"
  logic [2:0]								  	by_sp_weight      =0;
	
  logic                                       	by_bf_lut_wr_en     =0;
  logic [31 :0]                               	by_bf_lut_wr_addr   =0;
  logic [31 :0]                               	by_bf_lut_wr_din    =0;
  logic                                       	by_bf_lut_rd_en     =0;
  logic [31 :0]                               	by_bf_lut_rd_addr   =0;
  logic [31 :0]                               	by_bf_lut_rd_dout     ;
  logic                                       	by_bf_lut_rd_valid    ;
	
  //EN_BAYER_DG	
  logic                                       	by_dg_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	by_dg_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	by_dg_tuser ;
  logic                                       	by_dg_tready;
	
  logic										  	by_dg_gain_en=0;
	
	
  //EN_BAYER_WB	
  logic                                       	by_wb_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	by_wb_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	by_wb_tuser ;
  logic                                       	by_wb_tready;
	
  logic                                       	by_wb_wb_update_out             ;
  logic [1:0]                                 	by_wb_bayer_mode              =0;
  logic [BAYER_WB_STA_PIXEL_WIDTH-1:0]        	by_wb_threshold_value_min       ;
  logic [BAYER_WB_STA_PIXEL_WIDTH-1:0]        	by_wb_threshold_value_max       ;
  logic [BAYER_WB_WDECIMALS_WIDTH:0]          	by_wb_color_deviation_percentage;
  logic [15:0]                                	by_wb_roi_x                     ;
  logic [15:0]                                	by_wb_roi_x_width               ;
  logic [15:0]                                	by_wb_roi_y                     ;
  logic [15:0]                                	by_wb_roi_y_height              ;
  logic [9:0][31:0]                         	by_wb_sum_r                     ;
  logic [9:0][31:0]                         	by_wb_sum_g                     ;
  logic [9:0][31:0]                         	by_wb_sum_b                     ;
  logic [9:0][31:0]                         	by_wb_num_valid                 ;
  logic [9:0][31:0]                         	by_wb_num_color_deviation       ;
  logic [9:0][31:0]                         	by_wb_num_too_dark              ;
  logic [9:0][31:0]                         	by_wb_num_too_bright            ;
  logic                                       	by_wb_transform_en              ;
  logic                                       	by_wb_balance_ratio_update_en =0;
	
	
  //EN_BAYER_CCM 	
  logic                                       	by_ccm_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] 	by_ccm_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	by_ccm_tuser ;
  logic                                       	by_ccm_tready;
	
  logic                                       	by_ccm_en = 0;  
  logic [8:0][BAYER_CCM_DECIMAIL_WIDTH+BAYER_CCM_INTEGER_WIDTH:0]   by_ccm_ratio ;
  
  initial begin 
      by_ccm_ratio[0] = 6106 ; 	 	 	 	 	 	 	 	 
      by_ccm_ratio[1] = 67219;
      by_ccm_ratio[2] = 65863;
      by_ccm_ratio[3] = 66393;
      by_ccm_ratio[4] = 5280 ;
      by_ccm_ratio[5] = 65863;
      by_ccm_ratio[6] = 66393;
      by_ccm_ratio[7] = 67219;
      by_ccm_ratio[8] = 6638 ;
  end
  
  //EN_BAYER_ROI 
  logic                                       by_roi_tready;
  logic                                       by_roi_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_roi_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_roi_tuser ;
  
  logic [15:0] by_roi_width    =PIXEL_LINE_WIDTH_MAX  ;
  logic [15:0] by_roi_height   =PIXEL_LINE_HEIGHT_MAX ;  
  logic [15:0] by_roi_x_offset =0;  
  logic [15:0] by_roi_y_offset =0;  
  
  //EN_BAYER_BN_DCM
  logic                                       by_bn_dcm_tready;
  logic                                       by_bn_dcm_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_bn_dcm_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_bn_dcm_tuser ;
  
  logic       by_bin_or_dec_sel  =0;
  logic [1:0] by_bin_or_dec_mode =0;  
  logic [2:0] by_binning_r_shift =0; 
 
  //EN_BAYER_RVSX 
  logic                                       by_rvsx_tready;
  logic                                       by_rvsx_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_rvsx_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_rvsx_tuser ;
  logic 									  by_reverse_x_en=0;
  //EN_BAYER_GMC
  logic                                       by_gmc_tready;
  logic                                       by_gmc_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_gmc_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_gmc_tuser ;
  
  logic                                       by_gamma_en          =0;
  logic                                       by_gmc_lut_wr_en     =0;
  logic [31 :0]                               by_gmc_lut_wr_addr   =0;
  logic [31 :0]                               by_gmc_lut_wr_din    =0;
  logic                                       by_gmc_lut_rd_en     =0;
  logic [31 :0]                               by_gmc_lut_rd_addr   =0;
  logic [31 :0]                               by_gmc_lut_rd_dout     ;
  logic                                       by_gmc_lut_rd_valid    ;
 
 //EN_BAYER_BC
  logic                                       by_bc_tready;
  logic                                       by_bc_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_bc_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_bc_tuser ;
  
  
  logic [BC_WIDTH - 1 : 0]                    by_brightness = {1'b1,{BC_DECIMAL_WIDTH{1'b0}}};
  logic [BC_WIDTH - 1 : 0]                    by_contrast   = {1'b1,{BC_DECIMAL_WIDTH{1'b0}}};
 
  
  //EN_BAYER_LUT 
  logic                                       by_lut_tready;
  logic                                       by_lut_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] by_lut_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           by_lut_tuser ;
  
  logic                                       by_lut_en         =0;
  logic                                       by_lut_wr_en      =0;
  logic [31 :0]                    			  by_lut_wr_addr    =0;
  logic [31 :0]                    			  by_lut_wr_din     =0;
  logic                                       by_lut_rd_en      =0;
  logic [31 :0]                               by_lut_rd_addr    =0;
  logic [31 :0]                               by_lut_rd_dout      ;
  logic                                       by_lut_rd_valid     ;

  //EN_RGB_DMS
  logic                                            by_dms_en   =0;//0:disable 1:enable, also test pattern format 0: Mono8 1: RGB8
  logic                                            by_rgb_type =0;//0:RGB8 1:BGR8
  logic                                            rgb_dms_tready;
  logic                                            rgb_dms_tvalid;
  logic [PIXEL_TAP_NUM-1:0][3*DMS_PIXEL_WIDTH-1:0] rgb_dms_tdata ;//by_dms_en=1:{B,G,R} (DMS_PIXEL_WIDTH each); by_dms_en=0:PIXEL_WIDTH in low bits
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                rgb_dms_tuser ;
  logic [1:0]                                      dms_bayer_format;//Bayer format at the demosaic input
  localparam CCM_3X3 = (EN_BAYER_CCM_3X3 != 0) && (EN_BAYER_CCM != 0) && (EN_RGB_DMS != 0);
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  by_ccm_3x3_tdata;//CCM_3X3: corrected 3x3 window, 4 = by_ccm_tdata

  //EN_RGB_CCM 
  logic                                       	   rgb_ccm_tready;
  logic                                            rgb_ccm_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] rgb_ccm_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                rgb_ccm_tuser ;

  //EN_RGB_LUT 
  logic                                       	   rgb_lut_tready;
  logic                                            rgb_lut_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] rgb_lut_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                rgb_lut_tuser ;

  //EN_YUV_R2Y 
  logic                                       	   yuv_r2y_tready;
  logic                                            yuv_r2y_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_r2y_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_r2y_tuser ;

  //EN_YUV_NR 
  logic                                            yuv_nr_tready;
  logic                                            yuv_nr_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_nr_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_nr_tuser ;

  //EN_YUV_EE 
  logic                                            yuv_ee_tready;
  logic                                            yuv_ee_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_ee_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_ee_tuser ;

  //EN_YUV_BC 
  logic                                            yuv_bc_tready;
  logic                                            yuv_bc_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_bc_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_bc_tuser ;

  //EN_YUV_Y_LUT 
  logic                                            yuv_ylut_tready;
  logic                                            yuv_ylut_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_ylut_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_ylut_tuser ;

  //EN_YUV_HS 
  logic                                            yuv_hs_tready;
  logic                                            yuv_hs_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] yuv_hs_tdata ;//0:r,1:g 2:b
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                yuv_hs_tuser ;

  //EN_OUT_SELE
  logic                                            out_sele_tready;
  logic                                            out_sele_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] out_sele_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                out_sele_tuser ;

  //EN_OUT_CSC
  logic                                            out_csc_tready;
  logic                                            out_csc_tvalid;
  logic [2:0][PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] out_csc_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                out_csc_tuser ;
  
  //parameter sequence: DG gain / WB ratio / frame count tables in param_seq_lut_isp, group advanced at the SOF into DG
  localparam SEQ_IDX_WIDTH = (SEQ_MAX_NUM > 1) ? $clog2(SEQ_MAX_NUM) : 1;

  logic                                       seq_sof                  ;//SOF handshake at the DG input (by_nr = by_dg when DG is off)
  logic                                       seq_restart          = 1 ;//next frame starts again from group 0
  logic [SEQ_IDX_WIDTH-1:0]                   seq_idx              = 0 ;//group of the current frame
  logic [15:0]                                seq_frame_cnt        = 0 ;//frames of seq_idx started, the current one included
  logic [SEQ_IDX_WIDTH-1:0]                   seq_idx_nxt              ;//group of the next frame
  logic [15:0]                                seq_frame_cnt_nxt        ;
  logic [15:0]                                seq_frame_num            ;//frame count of seq_idx, from the frame table
  logic [SEQ_IDX_WIDTH-1:0]                   dg_seq_idx               ;
  logic [SEQ_IDX_WIDTH-1:0]                   wb_seq_idx               ;

  logic                                       dg_tab_wr_hit            ;
  logic                                       wb_tab_wr_hit            ;
  logic                                       frm_tab_wr_hit           ;
  logic                                       dg_tab_rd_hit            ;
  logic                                       wb_tab_rd_hit            ;
  logic                                       frm_tab_rd_hit           ;
  logic                                       seq_tab_rd_hit           ;//read answered by a table, rvalid later

  logic                                       dg_gain_lut_wr_en     =0 ;
  logic [31:0]                                dg_gain_lut_wr_addr   =0 ;
  logic [31:0]                                dg_gain_lut_wr_din    =0 ;
  logic                                       dg_gain_lut_rd_en     =0 ;
  logic [31:0]                                dg_gain_lut_rd_addr   =0 ;
  logic [31:0]                                dg_gain_lut_rd_dout      ;
  logic                                       dg_gain_lut_rd_valid     ;

  logic                                       wb_ratio_lut_wr_en    =0 ;
  logic [31:0]                                wb_ratio_lut_wr_addr  =0 ;
  logic [31:0]                                wb_ratio_lut_wr_din   =0 ;
  logic                                       wb_ratio_lut_rd_en    =0 ;
  logic [31:0]                                wb_ratio_lut_rd_addr  =0 ;
  logic [31:0]                                wb_ratio_lut_rd_dout     ;
  logic                                       wb_ratio_lut_rd_valid    ;

  logic                                       seq_frame_lut_wr_en   =0 ;
  logic [31:0]                                seq_frame_lut_wr_addr =0 ;
  logic [31:0]                                seq_frame_lut_wr_din  =0 ;
  logic                                       seq_frame_lut_rd_en   =0 ;
  logic [31:0]                                seq_frame_lut_rd_addr =0 ;
  logic [31:0]                                seq_frame_lut_rd_dout    ;
  logic                                       seq_frame_lut_rd_valid   ;

  //table address ranges: DG coe0 + i*4, WB ratio_r + i*0x10 (r / g / b / unused), frame num coe0 + i*4
  assign dg_tab_wr_hit  = EN_BAYER_DG && (i_s_axilite_awaddr >= ISP_REGA_by_dig_coe0) &&
                          (i_s_axilite_awaddr < ISP_REGA_by_dig_coe0 + SEQ_MAX_NUM*4);
  assign wb_tab_wr_hit  = EN_BAYER_WB && (i_s_axilite_awaddr >= ISP_REGA_by_wb_balance_ratio_r) &&
                          (i_s_axilite_awaddr < ISP_REGA_by_wb_balance_ratio_r + SEQ_MAX_NUM*'h10);
  assign frm_tab_wr_hit = (EN_BAYER_DG || EN_BAYER_WB) && (i_s_axilite_awaddr >= ISP_REGA_by_seq_frame_num_coe0) &&
                          (i_s_axilite_awaddr < ISP_REGA_by_seq_frame_num_coe0 + SEQ_MAX_NUM*4);
  assign dg_tab_rd_hit  = EN_BAYER_DG && (i_s_axilite_araddr >= ISP_REGA_by_dig_coe0) &&
                          (i_s_axilite_araddr < ISP_REGA_by_dig_coe0 + SEQ_MAX_NUM*4);
  assign wb_tab_rd_hit  = EN_BAYER_WB && (i_s_axilite_araddr >= ISP_REGA_by_wb_balance_ratio_r) &&
                          (i_s_axilite_araddr < ISP_REGA_by_wb_balance_ratio_r + SEQ_MAX_NUM*'h10);
  assign frm_tab_rd_hit = (EN_BAYER_DG || EN_BAYER_WB) && (i_s_axilite_araddr >= ISP_REGA_by_seq_frame_num_coe0) &&
                          (i_s_axilite_araddr < ISP_REGA_by_seq_frame_num_coe0 + SEQ_MAX_NUM*4);
  assign seq_tab_rd_hit = dg_tab_rd_hit | wb_tab_rd_hit | frm_tab_rd_hit;

  assign seq_sof = by_nr_tvalid & by_nr_tready & by_nr_tuser[`SOF];

  //restart from group 0 after reset, i_seq_rst or the end of i_first_frame_flag
  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n | seq_rst | first_frame_flag_neg)
             seq_restart <= 1'b1;
    else if(seq_sof)
             seq_restart <= 1'b0;
  end

  always_comb begin
         if(seq_restart) begin
             seq_idx_nxt       = '0;
             seq_frame_cnt_nxt = 16'd1;
         end
    else if(seq_frame_cnt < seq_frame_num) begin
             seq_idx_nxt       = seq_idx;
             seq_frame_cnt_nxt = seq_frame_cnt + 16'd1;
         end
    else begin
             seq_idx_nxt       = (seq_idx + 1 >= seq_num) ? '0 : seq_idx + 1'b1;
             seq_frame_cnt_nxt = 16'd1;
         end
  end

  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n) begin
             seq_idx       <= '0;
             seq_frame_cnt <= 16'd0;
         end
    else if(seq_sof) begin
             seq_idx       <= seq_idx_nxt;
             seq_frame_cnt <= seq_frame_cnt_nxt;
         end
  end

  //DG takes its gain at seq_sof: read the next group ahead; WB takes its ratios later, at its own SOF
  assign dg_seq_idx = seq_idx_nxt;
  assign wb_seq_idx = (EN_BAYER_DG && !seq_sof) ? seq_idx : seq_idx_nxt;
 
 
generate
if(EN_STREAM_TO_BE_CONTINUE) begin: MD_STREAM_TO_BE_CONTINUE
stream_to_be_continue #(
     .PIXEL_WIDTH           (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),  
     .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
     .PIXEL_LINE_WIDTH_MAX  (PIXEL_LINE_WIDTH_MAX  )     
)
u_stream_to_be_continue
(
     .i_pixel_clk	  		(i_pixel_clk     ),//    
     .i_pixel_rst_n   		(i_pixel_rst_n   ),// 
     .i_s_axis_tvalid 		(i_s_axis_tvalid ),//
     .o_s_axis_tready 		(o_s_axis_tready ),//
     .i_s_axis_tdata  		(i_s_axis_tdata  ),//
     .i_s_axis_tuser  		(in_tuser        ),//
     .o_m_axis_tvalid 		(by_stc_tvalid   ),//
     .i_m_axis_tready 		(by_stc_tready   ),//	
     .o_m_axis_tdata  		(by_stc_tdata  	 ),//
     .o_m_axis_tuser  		(by_stc_tuser  	 )//
);
end else begin 
    assign o_s_axis_tready = by_stc_tready;
    assign by_stc_tdata    = i_s_axis_tdata ;
    assign by_stc_tuser    = in_tuser       ;
    assign by_stc_tvalid   = i_s_axis_tvalid;
end

if(EN_BAYER_CBG) begin : MD_BAYER_CBG
	
dig_gain #(
    .DEVICE_VENDOR          (DEVICE_VENDOR			), 
    .DEVICE_SERIES          (DEVICE_SERIES			), 
    .PIXEL_WIDTH            (PIXEL_WIDTH            ),  
    .PIXEL_TAP_NUM          (PIXEL_TAP_NUM          ),  
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH  ),  
    .DECIMALS_WIDTH         (BAYER_DG_DECIMAL_WIDTH	),
	.GAIN_ARRY_NUM			(1						),
    .EN_GAIN_LUT            (0                      ) 
)
u_dig_gain_cbg
(
    .i_pixel_clk			(i_pixel_clk			),
    .i_pixel_rst_n			(i_pixel_rst_n			),
    .i_enable				(by_cbg_gain_en			),        
    .i_dig_gain             (by_cbg_gain            ),
    .i_seq_idx              (1'b0                   ),//one gain, no sequence
    .i_lut_wr_en            (1'b0                   ),
    .i_lut_wr_addr          (32'd0                  ),
    .i_lut_wr_din           (32'd0                  ),
    .i_lut_rd_en            (1'b0                   ),
    .i_lut_rd_addr          (32'd0                  ),
    .o_lut_rd_dout          (                       ),
    .o_lut_rd_valid         (                       ),
    .i_s_axis_tvalid		(by_stc_tvalid			),
    .o_s_axis_tready		(by_stc_tready			),
    .i_s_axis_tdata			(by_stc_tdata			),
    .i_s_axis_tuser			(by_stc_tuser			), 
    .o_m_axis_tvalid		(by_cbg_tvalid			),
    .i_m_axis_tready		(by_cbg_tready			),
    .o_m_axis_tdata			(by_cbg_tdata			),
    .o_m_axis_tuser	        (by_cbg_tuser			)
);


end else begin 
  assign by_cbg_tvalid =by_stc_tvalid;
  assign by_cbg_tdata  =by_stc_tdata ;	 
  assign by_cbg_tuser  =by_stc_tuser ;	 
  assign by_stc_tready =by_cbg_tready;  
 end     
 
if(EN_BAYER_DPC)  begin : MD_BAYER_DPC_BAYER

defect_pixels_correction_bayer #(
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),  
     .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX  ),
     .PIXEL_LINE_HEIGHT_MAX  (PIXEL_LINE_HEIGHT_MAX ),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
     .EN_DPC_STA             (EN_DPC_STA           ),
     .EN_DPC_DYN             (EN_DPC_DYN           ),
     .SDP_NUM                (SDP_NUM              )
)
u_defect_pixels_correction
(
     .i_pixel_clk	          (i_pixel_clk         ),//    
     .i_pixel_rst_n           (i_pixel_rst_n       ),//
	 .i_width                 (i_width             ),
	 .i_x_start               (i_x_start           ),
	 .i_height                (i_height            ),
	 .i_y_start               (i_y_start           ),
     .i_dpc_dyn_threshold     (by_dpc_dyn_threshold),//dynamic defect pixels threshold value
	 .i_bayer_format_en	      (by_bayer_format_en  ),
     .i_dpc_en                (by_dpc_en           ),//
	 .i_dpc_tabe_clc_en		  (by_dpc_tabe_clc_en  ),
	 .o_dpc_tabe_clc_done     (by_dpc_tabe_clc_done),
     .i_lut_wr_en             (by_dpc_lut_wr_en    ),// 
     .i_lut_wr_addr           (by_dpc_lut_wr_addr  ),//
	 .i_lut_wr_din            (by_dpc_lut_wr_din   ),//
     .i_lut_rd_en             (by_dpc_lut_rd_en    ),//	
     .i_lut_rd_addr           (by_dpc_lut_rd_addr  ),//	
     .o_lut_rd_dout           (by_dpc_lut_rd_dout  ),//
     .o_lut_rd_valid          (by_dpc_lut_rd_valid ),//
     .i_s_axis_tvalid         (by_cbg_tvalid       ),//
     .o_s_axis_tready         (by_cbg_tready	   ),//
     .i_s_axis_tdata          (by_cbg_tdata        ),//
     .i_s_axis_tuser          (by_cbg_tuser        ),//
     .o_m_axis_tvalid         (by_dpc_tvalid       ),//
     .i_m_axis_tready         (by_dpc_tready       ),//	
     .o_m_axis_tdata          (by_dpc_tdata        ),//
     .o_m_axis_tuser          (by_dpc_tuser        ) //
);

end else begin 
  assign by_dpc_tvalid = by_cbg_tvalid;
  assign by_dpc_tdata  = by_cbg_tdata ;	 
  assign by_dpc_tuser  = by_cbg_tuser ; 
  assign by_cbg_tready = by_dpc_tready;   
  
  always @ (posedge i_pixel_clk) begin by_dpc_lut_rd_valid <= by_dpc_lut_rd_en;end
 	   
end  

if(EN_BAYER_FFC) begin : MD_BAYER_FFC 
FFC_TOP#(
     .DEVICE_VENDOR          	            (DEVICE_VENDOR          ),
     .DEVICE_SERIES          	            (DEVICE_SERIES          ),
     .PIXEL_WIDTH            	            (PIXEL_WIDTH            ),
     .PIXEL_TAP_NUM          	            (PIXEL_TAP_NUM          ),
     .PIXEL_LINE_WIDTH_MAX   	            (PIXEL_LINE_WIDTH_MAX   ),
     .PIXEL_LINE_HEIGHT_MAX   	            (PIXEL_LINE_HEIGHT_MAX  ),
     .PIXEL_AXIS_USER_WIDTH  	            (PIXEL_AXIS_USER_WIDTH  ),
     .DSNU_START_ADDR        	            (FFC_DSNU_START_ADDR	),
     .PRNU_START_ADDR        	            (FFC_PRNU_START_ADDR	),
     .FFC_STA_START_ADDR		            (FFC_STA_START_ADDR	    ),
	 .AXI_ADDR_WIDTH                        (ADDR_WIDTH_AXI         ),
     .EN_PFFC                               (EN_PFFC                ),
	 .EN_CFFC                               (EN_CFFC                ),
     .EN_LFFC                               (EN_LFFC                ),
     .EN_LFFC_ON_CARD                       (EN_LFFC_ON_CARD        ),
	 .EN_STATISTIC                          (EN_STATISTIC           ),
	 .EN_LFFFC_AXIF_IF			            (EN_LFFFC_AXIF_IF		),
	 .ACT_BLOCK_SIZE 			            (ACT_BLOCK_SIZE 		),
	 .MAX_SEQUENCE_NUM 			            (MAX_SEQUENCE_NUM 		),
	 .AXI_DATA_WIDTH			            (AXI_DATA_WIDTH		    ) 
)
u_FFC_TOP    
(
     .i_pixel_clk	   						(i_pixel_clk				),//    
     .i_pixel_rst_n    						(i_pixel_rst_n  			),//
     .i_width          						(i_width        			),//
     .i_x_start        						(i_x_start      			),
     .i_height         						(i_height       			),//
     .i_y_start        						(i_y_start      			),
	 .i_y_sensor_flip						(i_y_sensor_flip			),
	 .i_first_frame_flag_neg				(first_frame_flag_neg		),
	 .i_pffc_sta_start						(by_pffc_sta_start			),
	 .o_pffc_sta_done						(by_pffc_sta_done			),
	 .i_pffc_sta_fra_num					(by_pffc_sta_fra_num		),
	 .i_pffc_dsnu_en	                    (by_pffc_dsnu_en			),
	 .i_pffc_prnu_en	                    (by_pffc_prnu_en			),
	 .i_dsnu_en        						(by_dsnu_en                	),
     .i_dsnu_sta_once  						(by_dsnu_sta_once          	),//once one frame statistic
     .o_dsnu_sta_done  						(by_dsnu_sta_done          	),//once statistic done 
	 .i_prnu_en        						(by_prnu_en                	),   
     .i_prnu_sta_once  						(by_prnu_sta_once          	),//once one frame statistic
     .o_prnu_sta_done  						(by_prnu_sta_done          	),//once statistic done  
	 .i_dsnu_lut_wr_en						(by_cffc_dsnu_lut_wr_en    	),
	 .i_dsnu_lut_wr_addr					(by_cffc_dsnu_lut_wr_addr  	),
	 .i_dsnu_lut_wr_din						(by_cffc_dsnu_lut_wr_din   	),	
	 .i_dsnu_lut_rd_en						(by_cffc_dsnu_lut_rd_en	   	),
	 .i_dsnu_lut_rd_addr					(by_cffc_dsnu_lut_rd_addr  	),
	 .o_dsnu_lut_rd_dout					(by_cffc_dsnu_lut_rd_dout  	),
	 .o_dsnu_lut_rd_valid					(by_cffc_dsnu_lut_rd_valid 	),	
	 .i_prnu_lut_wr_en						(by_cffc_prnu_lut_wr_en	   	),
	 .i_prnu_lut_wr_addr					(by_cffc_prnu_lut_wr_addr  	),
	 .i_prnu_lut_wr_din						(by_cffc_prnu_lut_wr_din   	),
	 .i_prnu_lut_rd_en						(by_cffc_prnu_lut_rd_en	   	),
	 .i_prnu_lut_rd_addr					(by_cffc_prnu_lut_rd_addr  	),
	 .o_prnu_lut_rd_dout					(by_cffc_prnu_lut_rd_dout  	),
	 .o_prnu_lut_rd_valid					(by_cffc_prnu_lut_rd_valid 	),	  
     .i_lf_ffc_en        					(by_lf_ffc_en              	), 
     .i_lf_ffc_sta_once      				(by_lf_ffc_sta_once        	),
     .o_lf_ffc_sta_done      				(by_lf_ffc_sta_done        	),
	 .i_seq_max_num	  						(by_lf_ffc_seq_max_num	 	), 
	 .o_x_block_num_act      				(by_lf_ffc_x_block_num_act	),                                   
	 .o_y_block_num_act      				(by_lf_ffc_y_block_num_act	), 
	 .o_x_block_num_max      				(by_lf_ffc_x_block_num_max	),                                   
	 .o_y_block_num_max      				(by_lf_ffc_y_block_num_max	), 
	 .i_lf_ffc_lut_wr_en     				(by_lffc_lut_wr_en         	),
	 .i_lf_ffc_lut_wr_addr   				(by_lffc_lut_wr_addr       	),
	 .i_lf_ffc_lut_wr_din    				(by_lffc_lut_wr_din        	),
	 .i_lf_ffc_lut_rd_en	    			(by_lffc_lut_rd_en	       	),
	 .i_lf_ffc_lut_rd_addr   				(by_lffc_lut_rd_addr       	),
	 .o_lf_ffc_lut_rd_dout   				(by_lffc_lut_rd_dout       	),
	 .o_lf_ffc_lut_rd_valid 				(by_lffc_lut_rd_valid      	), 
     .i_s_axis_tvalid 						(by_dpc_tvalid             	),//
     .o_s_axis_tready 						(by_dpc_tready				),//
     .i_s_axis_tdata  						(by_dpc_tdata              	),//
     .i_s_axis_tuser  						(by_dpc_tuser              	),//
     .o_m_axis_tvalid 						(by_ffc_tvalid             	),//
     .i_m_axis_tready 						(by_ffc_tready           	),//	
     .o_m_axis_tdata  						(by_ffc_tdata              	),//
     .o_m_axis_tuser  						(by_ffc_tuser              	),// 
	 .i_axi_clk	      						(i_axi_clk	      			),
	 .i_axi_rst_n 	  						(i_axi_rst_n 	  			),
	 .o_m_ffc_sta_axi_araddr 		 		(o_m_ffc_sta_axi_araddr 	),
	 .o_m_ffc_sta_axi_arlen  		        (o_m_ffc_sta_axi_arlen  	),
	 .o_m_ffc_sta_axi_arsize 		        (o_m_ffc_sta_axi_arsize 	),
	 .o_m_ffc_sta_axi_arburst		        (o_m_ffc_sta_axi_arburst	),
	 .o_m_ffc_sta_axi_arlock 		        (o_m_ffc_sta_axi_arlock 	),
	 .o_m_ffc_sta_axi_arcache		        (o_m_ffc_sta_axi_arcache	),
	 .o_m_ffc_sta_axi_arprot 		        (o_m_ffc_sta_axi_arprot 	),
	 .o_m_ffc_sta_axi_arqos  		        (o_m_ffc_sta_axi_arqos  	),
	 .o_m_ffc_sta_axi_arvalid		        (o_m_ffc_sta_axi_arvalid	),
	 .i_m_ffc_sta_axi_arready		        (i_m_ffc_sta_axi_arready	),
	 .i_m_ffc_sta_axi_rdata  		        (i_m_ffc_sta_axi_rdata  	),
	 .i_m_ffc_sta_axi_rresp  		        (i_m_ffc_sta_axi_rresp  	),
	 .i_m_ffc_sta_axi_rlast  		        (i_m_ffc_sta_axi_rlast  	),
	 .i_m_ffc_sta_axi_rvalid 		        (i_m_ffc_sta_axi_rvalid 	),
	 .o_m_ffc_sta_axi_rready 		        (o_m_ffc_sta_axi_rready 	),
	 .o_m_lfffc_dsnu_axi_araddr 	        (o_m_lfffc_dsnu_axi_araddr 	),
	 .o_m_lfffc_dsnu_axi_arlen  	        (o_m_lfffc_dsnu_axi_arlen  	),
	 .o_m_lfffc_dsnu_axi_arsize 	        (o_m_lfffc_dsnu_axi_arsize 	),
	 .o_m_lfffc_dsnu_axi_arburst	        (o_m_lfffc_dsnu_axi_arburst	),
	 .o_m_lfffc_dsnu_axi_arlock 	        (o_m_lfffc_dsnu_axi_arlock 	),
	 .o_m_lfffc_dsnu_axi_arcache	        (o_m_lfffc_dsnu_axi_arcache	),
	 .o_m_lfffc_dsnu_axi_arprot 	        (o_m_lfffc_dsnu_axi_arprot 	),
	 .o_m_lfffc_dsnu_axi_arqos  	        (o_m_lfffc_dsnu_axi_arqos  	),
	 .o_m_lfffc_dsnu_axi_arvalid	        (o_m_lfffc_dsnu_axi_arvalid	),
	 .i_m_lfffc_dsnu_axi_arready	        (i_m_lfffc_dsnu_axi_arready	),
	 .i_m_lfffc_dsnu_axi_rdata  	        (i_m_lfffc_dsnu_axi_rdata  	),
	 .i_m_lfffc_dsnu_axi_rresp  	        (i_m_lfffc_dsnu_axi_rresp  	),
	 .i_m_lfffc_dsnu_axi_rlast  	        (i_m_lfffc_dsnu_axi_rlast  	),
	 .i_m_lfffc_dsnu_axi_rvalid 	        (i_m_lfffc_dsnu_axi_rvalid 	),
	 .o_m_lfffc_dsnu_axi_rready 	        (o_m_lfffc_dsnu_axi_rready 	),
	 .o_m_ffc_prnu_axi_araddr 	            (o_m_ffc_prnu_axi_araddr 	),
	 .o_m_ffc_prnu_axi_arlen  	            (o_m_ffc_prnu_axi_arlen  	),
	 .o_m_ffc_prnu_axi_arsize 	            (o_m_ffc_prnu_axi_arsize 	),
	 .o_m_ffc_prnu_axi_arburst	            (o_m_ffc_prnu_axi_arburst	),
	 .o_m_ffc_prnu_axi_arlock 	            (o_m_ffc_prnu_axi_arlock 	),
	 .o_m_ffc_prnu_axi_arcache	            (o_m_ffc_prnu_axi_arcache	),
	 .o_m_ffc_prnu_axi_arprot 	            (o_m_ffc_prnu_axi_arprot 	),
	 .o_m_ffc_prnu_axi_arqos  	            (o_m_ffc_prnu_axi_arqos  	),
	 .o_m_ffc_prnu_axi_arvalid	            (o_m_ffc_prnu_axi_arvalid	),
	 .i_m_ffc_prnu_axi_arready	            (i_m_ffc_prnu_axi_arready	),
	 .i_m_ffc_prnu_axi_rdata  	            (i_m_ffc_prnu_axi_rdata  	),
	 .i_m_ffc_prnu_axi_rresp  	            (i_m_ffc_prnu_axi_rresp  	),
	 .i_m_ffc_prnu_axi_rlast  	            (i_m_ffc_prnu_axi_rlast  	),
	 .i_m_ffc_prnu_axi_rvalid 	            (i_m_ffc_prnu_axi_rvalid 	),
	 .o_m_ffc_prnu_axi_rready 	            (o_m_ffc_prnu_axi_rready 	),
	 .o_m_ffc_sta_axi_awaddr		        (o_m_ffc_sta_axi_awaddr		),
	 .o_m_ffc_sta_axi_awlen 		        (o_m_ffc_sta_axi_awlen 		),
	 .o_m_ffc_sta_axi_awsize		        (o_m_ffc_sta_axi_awsize		),
	 .o_m_ffc_sta_axi_awburst		        (o_m_ffc_sta_axi_awburst	),
	 .o_m_ffc_sta_axi_awlock		        (o_m_ffc_sta_axi_awlock		),
	 .o_m_ffc_sta_axi_awcache		        (o_m_ffc_sta_axi_awcache	),
	 .o_m_ffc_sta_axi_awprot		        (o_m_ffc_sta_axi_awprot		),
	 .o_m_ffc_sta_axi_awqos		            (o_m_ffc_sta_axi_awqos		),
	 .o_m_ffc_sta_axi_awvalid		        (o_m_ffc_sta_axi_awvalid	),
	 .i_m_ffc_sta_axi_awready		        (i_m_ffc_sta_axi_awready	),
	 .o_m_ffc_sta_axi_wdata		            (o_m_ffc_sta_axi_wdata		),
	 .o_m_ffc_sta_axi_wstrb		            (o_m_ffc_sta_axi_wstrb		),
	 .o_m_ffc_sta_axi_wlast		            (o_m_ffc_sta_axi_wlast		),
	 .o_m_ffc_sta_axi_wvalid		        (o_m_ffc_sta_axi_wvalid		),
	 .i_m_ffc_sta_axi_wready		        (i_m_ffc_sta_axi_wready		),
	 .i_m_ffc_sta_axi_bresp		            (i_m_ffc_sta_axi_bresp		),
	 .i_m_ffc_sta_axi_bvalid		        (i_m_ffc_sta_axi_bvalid		),
	 .o_m_ffc_sta_axi_bready 	            (o_m_ffc_sta_axi_bready 	),

	 .o_m1_ffc_sta_axi_awaddr		        (o_m1_ffc_sta_axi_awaddr	),
	 .o_m1_ffc_sta_axi_awlen 		        (o_m1_ffc_sta_axi_awlen 	),
	 .o_m1_ffc_sta_axi_awsize		        (o_m1_ffc_sta_axi_awsize	),
	 .o_m1_ffc_sta_axi_awburst		        (o_m1_ffc_sta_axi_awburst	),
	 .o_m1_ffc_sta_axi_awlock		        (o_m1_ffc_sta_axi_awlock	),
	 .o_m1_ffc_sta_axi_awcache		        (o_m1_ffc_sta_axi_awcache	),
	 .o_m1_ffc_sta_axi_awprot		        (o_m1_ffc_sta_axi_awprot	),
	 .o_m1_ffc_sta_axi_awqos				(o_m1_ffc_sta_axi_awqos		),
	 .o_m1_ffc_sta_axi_awvalid		        (o_m1_ffc_sta_axi_awvalid	),
	 .i_m1_ffc_sta_axi_awready		        (i_m1_ffc_sta_axi_awready	),
	 .o_m1_ffc_sta_axi_wdata		      	(o_m1_ffc_sta_axi_wdata		),
	 .o_m1_ffc_sta_axi_wstrb		      	(o_m1_ffc_sta_axi_wstrb		),
	 .o_m1_ffc_sta_axi_wlast		      	(o_m1_ffc_sta_axi_wlast		),
	 .o_m1_ffc_sta_axi_wvalid		        (o_m1_ffc_sta_axi_wvalid	),
	 .i_m1_ffc_sta_axi_wready		        (i_m1_ffc_sta_axi_wready	),
	 .i_m1_ffc_sta_axi_bresp				(i_m1_ffc_sta_axi_bresp		),
	 .i_m1_ffc_sta_axi_bvalid		        (i_m1_ffc_sta_axi_bvalid	),
	 .o_m1_ffc_sta_axi_bready 	            (o_m1_ffc_sta_axi_bready 	) 	  
);
end else begin 
  assign by_ffc_tvalid = by_dpc_tvalid ;	 
  assign by_ffc_tdata  = by_dpc_tdata  ;	 
  assign by_ffc_tuser  = by_dpc_tuser  ;
  assign by_dpc_tready = by_ffc_tready ;
  
  always @ (posedge i_pixel_clk) begin 
         by_cffc_dsnu_lut_rd_valid <= by_cffc_dsnu_lut_rd_en;
         by_cffc_prnu_lut_rd_valid <= by_cffc_prnu_lut_rd_en;
         by_lffc_lut_rd_valid      <= by_lffc_lut_rd_en  ;
  end 
  
end  
                                                   
if(EN_BAYER_NR /* && PIXEL_TYPE == "MONO" */) begin : MD_BAYER_NR_MONO
 
	NR_TOP#(
	 .DEVICE_VENDOR         (DEVICE_VENDOR         ),
	 .DEVICE_SERIES         (DEVICE_SERIES         ),
     .PIXEL_WIDTH           (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM         (PIXEL_TAP_NUM         ),  
     .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH ),
     .PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX   ),
	 .EN_MEDF               (EN_MEDF  			   ),
     .EN_GF                 (EN_GF    			   ),
	 .EN_BF                 (EN_BF    			   ),
     .EN_SP                 (EN_SP                 )	 
    )   
	u_NR_TOP 
   (    
     .i_pixel_clk	        (i_pixel_clk	       ),
     .i_pixel_rst_n		    (i_pixel_rst_n         ),  
     .i_filter_sel 		    (by_filter_sel 	       ),
     .i_medf_mode 		    (by_medf_mode  	       ),
	 .i_sp_weight           (by_sp_weight          ),  
     .i_x_width             (i_width   	           ),
     .i_y_height            (i_height 	           ),
     .i_s_axis_tvalid       (by_ffc_tvalid         ),
     .o_s_axis_tready       (by_ffc_tready			),
     .i_s_axis_tdata        (by_ffc_tdata          ),
     .i_s_axis_tuser        (by_ffc_tuser          ),
     .o_m_axis_tvalid       (by_nr_tvalid          ),
     .i_m_axis_tready       (by_nr_tready			),
     .o_m_axis_tdata        (by_nr_tdata           ),
     .o_m_axis_tuser        (by_nr_tuser           ), 
     .i_bf_lut_wr_en	    (by_bf_lut_wr_en       ),	
     .i_bf_lut_wr_addr	    (by_bf_lut_wr_addr     ),	 
     .i_bf_lut_wr_din	    (by_bf_lut_wr_din      ),	 
     .i_bf_lut_rd_en	    (by_bf_lut_rd_en       ),		 
     .i_bf_lut_rd_addr	    (by_bf_lut_rd_addr     ),	 
     .o_bf_lut_rd_dout	    (by_bf_lut_rd_dout     ),	 
     .o_bf_lut_rd_valid	    (by_bf_lut_rd_valid    )	 
    );
  	
end else begin 
  assign by_nr_tvalid = by_ffc_tvalid;
  assign by_nr_tdata  = by_ffc_tdata ;	 
  assign by_nr_tuser  = by_ffc_tuser ;
  assign by_ffc_tready = by_nr_tready ;
  
  always @ (posedge i_pixel_clk) begin 
         by_bf_lut_rd_valid <= by_bf_lut_rd_en; 
  end


end  	

//frame count table: frame section of param_seq_lut_isp (default 1), host offset + SEQ_MAX_NUM*4
if(EN_BAYER_DG || EN_BAYER_WB) begin : MD_SEQ_FRAME_LUT
param_seq_lut_isp #(
    .SEQ_MAX                (SEQ_MAX_NUM            ),
    .DATA_WIDTH             (16                     ),
    .EN_FRAME_LUT           (1                      )
)
u_seq_frame_lut
(
    .i_sys_clk              (i_pixel_clk            ),
    .i_sys_rst_n            (i_pixel_rst_n          ),
    .i_lut_wr_en            (seq_frame_lut_wr_en    ),
    .i_lut_wr_addr          (seq_frame_lut_wr_addr  ),
    .i_lut_wr_din           (seq_frame_lut_wr_din   ),
    .i_lut_rd_en_a          (seq_frame_lut_rd_en    ),
    .i_lut_rd_addr_a        (seq_frame_lut_rd_addr  ),
    .o_lut_rd_dout_a        (seq_frame_lut_rd_dout  ),
    .o_lut_rd_valid_a       (seq_frame_lut_rd_valid ),
    .i_lut_rd_en_b          (1'b1                   ),
    .i_lut_rd_addr_b        (32'(SEQ_MAX_NUM*4) + 32'({seq_idx, 2'b00})),
    .o_lut_rd_dout_b        (seq_frame_num          ),
    .o_lut_rd_valid_b       (                       )
);
end else begin
  assign seq_frame_num          = 16'd1;
  assign seq_frame_lut_rd_dout  = '0;
  assign seq_frame_lut_rd_valid = 1'b0;
end
if(EN_BAYER_DG) begin : MD_BAYER_DG

dig_gain #(
    .DEVICE_VENDOR          (DEVICE_VENDOR			), 
    .DEVICE_SERIES          (DEVICE_SERIES			), 
    .PIXEL_WIDTH            (PIXEL_WIDTH            ),  
    .PIXEL_TAP_NUM          (PIXEL_TAP_NUM          ),  
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH  ),  
    .DECIMALS_WIDTH         (BAYER_DG_DECIMAL_WIDTH	),
	.GAIN_ARRY_NUM			(SEQ_MAX_NUM			),
    .EN_GAIN_LUT            (1                      ) 
)
u_dig_gain
(
    .i_pixel_clk			(i_pixel_clk			),
    .i_pixel_rst_n			(i_pixel_rst_n			),
    .i_enable				(by_dg_gain_en			),        
    .i_dig_gain             (16'd0                  ),//gains from the table
    .i_seq_idx              (dg_seq_idx             ),
    .i_lut_wr_en            (dg_gain_lut_wr_en      ),
    .i_lut_wr_addr          (dg_gain_lut_wr_addr    ),
    .i_lut_wr_din           (dg_gain_lut_wr_din     ),
    .i_lut_rd_en            (dg_gain_lut_rd_en      ),
    .i_lut_rd_addr          (dg_gain_lut_rd_addr    ),
    .o_lut_rd_dout          (dg_gain_lut_rd_dout    ),
    .o_lut_rd_valid         (dg_gain_lut_rd_valid   ),
    .i_s_axis_tvalid		(by_nr_tvalid			),
    .o_s_axis_tready		(by_nr_tready			),
    .i_s_axis_tdata			(by_nr_tdata			),
    .i_s_axis_tuser			(by_nr_tuser			), 
    .o_m_axis_tvalid		(by_dg_tvalid			),
    .i_m_axis_tready		(by_dg_tready			),
    .o_m_axis_tdata			(by_dg_tdata			),
    .o_m_axis_tuser	        (by_dg_tuser			)
);


end else begin 
  assign dg_gain_lut_rd_dout  = '0;
  assign dg_gain_lut_rd_valid = 1'b0;
  assign by_dg_tvalid 	= by_nr_tvalid;
  assign by_dg_tdata  	= by_nr_tdata ;	 
  assign by_dg_tuser  	= by_nr_tuser ;
  assign by_nr_tready 	= by_dg_tready;
end 


 
if(EN_BAYER_WB) begin : MD_BAYER_WB   

bayer_white_balance_top
#(
     .DEVICE_VENDOR               (DEVICE_VENDOR           ),//Anlu,Altera,Xilinx
     .DEVICE_SERIES               (DEVICE_SERIES           ),//artixuplus
     .PIXEL_WIDTH                 (PIXEL_WIDTH             ),
     .BAYER_WB_STA_PIXEL_WIDTH    (BAYER_WB_STA_PIXEL_WIDTH), 
     .PIXEL_TAP_NUM               (PIXEL_TAP_NUM           ),   
     .PIXEL_LINE_WIDTH_MAX        (PIXEL_LINE_WIDTH_MAX     ), 
	 .PIXEL_AXIS_USER_WIDTH       (PIXEL_AXIS_USER_WIDTH   ),
     .DECIMALS_WIDTH              (BAYER_WB_WDECIMALS_WIDTH),
	 .EN_BAYER_WB_STA             (EN_BAYER_WB_STA         ),
	 .SEQ_MAX_NUM				  (SEQ_MAX_NUM				)
)
u_bayer_white_balance_top
(  
     .i_pixel_clk	               (i_pixel_clk	                     ),//    
     .i_pixel_rst_n                (i_pixel_rst_n                    ),//
     .i_seq_idx                    (wb_seq_idx                       ),
     .i_wb_update_out              (by_wb_wb_update_out              ),	 
	 .i_bayer_mode                 (by_wb_bayer_mode                 ),//0: rggb 1: grbg 2: bggr 3: gbrg
	 .i_threshold_value_min        (by_wb_threshold_value_min        ),// 
	 .i_threshold_value_max        (by_wb_threshold_value_max        ),//  
	 .i_color_deviation_percentage (by_wb_color_deviation_percentage ),//DECIMALS_WIDTH = 10
     .i_roi_x                      (by_wb_roi_x                      ),//region of interest Start x_coordinate 
     .i_roi_x_width                (by_wb_roi_x_width                ),//  
     .i_roi_y                      (by_wb_roi_y                      ),   
     .i_roi_y_height               (by_wb_roi_y_height               ),   
	 .i_x_max                      (i_width                          ),
     .i_y_max                      (i_height                         ),                        					   
	 .o_sum_r                      (by_wb_sum_r                      ),//0:8 : from left to right,top to bottom  [9]:roi
     .o_sum_g                      (by_wb_sum_g                      ),
     .o_sum_b                      (by_wb_sum_b                      ),	                                      
     .o_num_color_deviation        (by_wb_num_color_deviation        ),
     .o_num_too_dark               (by_wb_num_too_dark               ),
     .o_num_too_bright             (by_wb_num_too_bright             ),
	 .o_num_valid                  (by_wb_num_valid                  ),	  
	 .i_transform_en               (by_wb_transform_en               ),
     .i_ratio_update               (by_wb_balance_ratio_update_en    ),
     .i_lut_wr_en                  (wb_ratio_lut_wr_en               ),
     .i_lut_wr_addr                (wb_ratio_lut_wr_addr             ),
     .i_lut_wr_din                 (wb_ratio_lut_wr_din              ),
     .i_lut_rd_en                  (wb_ratio_lut_rd_en               ),
     .i_lut_rd_addr                (wb_ratio_lut_rd_addr             ),
     .o_lut_rd_dout                (wb_ratio_lut_rd_dout             ),
     .o_lut_rd_valid               (wb_ratio_lut_rd_valid            ),
     .i_s_axis_tvalid  	           (by_dg_tvalid  	                 ), 
     .o_s_axis_tready  	           (by_dg_tready					 ), 
     .i_s_axis_tdata   	           (by_dg_tdata   	                 ), 
     .i_s_axis_tuser   	           (by_dg_tuser   	                 ), 
     .o_m_axis_tvalid              (by_wb_tvalid                     ), 
     .i_m_axis_tready              (by_wb_tready					 ), 
     .o_m_axis_tdata               (by_wb_tdata                      ), 
     .o_m_axis_tuser               (by_wb_tuser                      )
);
 
end else begin 
  assign wb_ratio_lut_rd_dout  = '0;
  assign wb_ratio_lut_rd_valid = 1'b0;
  assign by_wb_tvalid = by_dg_tvalid;
  assign by_wb_tdata  = by_dg_tdata ;	 
  assign by_wb_tuser  = by_dg_tuser ;
  assign by_dg_tready = by_wb_tready ;
end 

if(EN_BAYER_ROI) begin : MD_BAYER_ROI   

  roi #(
     .PIXEL_WIDTH           (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),  
     .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH)
  )
  u_roi
  (
     .i_pixel_clk	        (i_pixel_clk    ),//    
     .i_pixel_rst_n         (i_pixel_rst_n  ),//
     .i_roi_width           (by_roi_width   ),//
     .i_roi_height          (by_roi_height  ),//
     .i_x_offset            (by_roi_x_offset),
     .i_y_offset            (by_roi_y_offset),
     .i_s_axis_tvalid       (by_wb_tvalid   ),//
     .o_s_axis_tready       (by_wb_tready   ),//
     .i_s_axis_tdata        (by_wb_tdata    ),//
     .i_s_axis_tuser        (by_wb_tuser    ),//
     .o_m_axis_tvalid       (by_roi_tvalid  ),//
     .i_m_axis_tready       (by_roi_tready  ),//	
     .o_m_axis_tdata        (by_roi_tdata   ),//
	 .o_m_axis_tuser        (by_roi_tuser   )
  );    
 
end else begin 
  assign by_roi_tvalid = by_wb_tvalid;
  assign by_roi_tdata  = by_wb_tdata ;	 
  assign by_roi_tuser  = by_wb_tuser ;
  assign by_wb_tready  = by_roi_tready ;
end 

if(EN_BAYER_BN_DCM) begin : MD_BAYER_BN_DCM
binning_decimation #(
  .PIXEL_WIDTH            (PIXEL_WIDTH          ),
  .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),
  .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
  .PIXEL_LINE_WIDTH_MAX	  (PIXEL_LINE_WIDTH_MAX  ),
  .BIN_OR_DEC_MAX_MODE    (BIN_OR_DEC_MAX_MODE  ),
  .EN_BN                  (EN_BN                )
)
u_binning_decimation
(
  .i_pixel_clk	          (i_pixel_clk	     ),//    
  .i_pixel_rst_n          (i_pixel_rst_n     ),//
  .i_bin_or_dec_sel       (by_bin_or_dec_sel ),//0:binning 1:decimation 
  .i_bin_or_dec_mode      (by_bin_or_dec_mode),//0:1x1 1:2x2 3:4x4
  .i_binning_r_shift      (by_binning_r_shift),//result right shift 
  .i_bayer_format_en	  (by_bayer_format_en),
  .i_x_width              (by_roi_width      ),
  .i_y_height             (by_roi_height     ),
  .i_s_axis_tvalid        (by_roi_tvalid     ),//
  .o_s_axis_tready        (by_roi_tready	 ),//
  .i_s_axis_tdata         (by_roi_tdata      ),//
  .i_s_axis_tuser         (by_roi_tuser      ),//
  .o_m_axis_tvalid        (by_bn_dcm_tvalid  ),//
  .i_m_axis_tready  	  (by_bn_dcm_tready	 ),//	
  .o_m_axis_tdata         (by_bn_dcm_tdata   ),//
  .o_m_axis_tuser         (by_bn_dcm_tuser   ) //
);	
end else begin 
  assign by_bn_dcm_tvalid  = by_roi_tvalid    ;	 
  assign by_bn_dcm_tdata   = by_roi_tdata     ;	 
  assign by_bn_dcm_tuser   = by_roi_tuser     ;
  assign by_roi_tready     = by_bn_dcm_tready ;
end

if(EN_BAYER_RVSX) begin : MD_BAYER_RVSX  

reverse_x #(
     .PIXEL_WIDTH            (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
     .PIXEL_LINE_WIDTH_MAX	 (PIXEL_LINE_WIDTH_MAX 	) 
) 
u_reverse_x   
(    
     .i_pixel_clk	  		(i_pixel_clk		),//    
     .i_pixel_rst_n			(i_pixel_rst_n		), 
     .i_reverse_x_en		(by_reverse_x_en	),
	 .i_y_height			(o_height			), 
	 .i_x_width				(o_width			),
     .i_s_axis_tvalid  		(by_bn_dcm_tvalid	),//
     .o_s_axis_tready  		(by_bn_dcm_tready	),//
     .i_s_axis_tdata   		(by_bn_dcm_tdata	),//
     .i_s_axis_tuser   		(by_bn_dcm_tuser	),//
     .o_m_axis_tvalid   	(by_rvsx_tvalid		),//
     .i_m_axis_tready   	(by_rvsx_tready		), //	
     .o_m_axis_tdata    	(by_rvsx_tdata 		),//
     .o_m_axis_tuser    	(by_rvsx_tuser 		) //
); 

end else begin 

  assign by_rvsx_tvalid    = by_bn_dcm_tvalid ;
  assign by_rvsx_tdata     = by_bn_dcm_tdata  ;	 
  assign by_rvsx_tuser     = by_bn_dcm_tuser  ;
  assign by_bn_dcm_tready  = by_rvsx_tready	  ;
  
end
 
                                                                                 
if(EN_BAYER_GMC) begin : MD_BAYER_GMC       

  lut_correction #(
     .PIXEL_WIDTH            (PIXEL_WIDTH          	),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        	),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH	),
	 .DEVICE_VENDOR			 (DEVICE_VENDOR		   	),
	 .DEVICE_SERIES			 (DEVICE_SERIES		   	) 
  )
  u_gamma_correction
  (
     .i_pixel_clk	         (i_pixel_clk	     	),  
     .i_pixel_rst_n          (i_pixel_rst_n      	),
     .i_lut_en               (by_gamma_en        	),
     .i_lut_wr_en            (by_gmc_lut_wr_en   	),
     .i_lut_wr_addr          (by_gmc_lut_wr_addr 	),
	 .i_lut_wr_din           (by_gmc_lut_wr_din  	),
     .i_lut_rd_en            (by_gmc_lut_rd_en   	),
     .i_lut_rd_addr          (by_gmc_lut_rd_addr 	),
     .o_lut_rd_dout          (by_gmc_lut_rd_dout 	),
     .o_lut_rd_valid         (by_gmc_lut_rd_valid	),
     .i_s_axis_tvalid        (by_rvsx_tvalid      	),
     .o_s_axis_tready        (by_rvsx_tready	  	),
     .i_s_axis_tdata         (by_rvsx_tdata       	),
     .i_s_axis_tuser         (by_rvsx_tuser       	),
     .o_m_axis_tvalid        (by_gmc_tvalid      	),
     .i_m_axis_tready        (by_gmc_tready    	 	),//
     .o_m_axis_tdata         (by_gmc_tdata       	),
     .o_m_axis_tuser         (by_gmc_tuser       	) 
  );

end else begin 

  assign by_gmc_tvalid  = by_rvsx_tvalid;
  assign by_gmc_tdata   = by_rvsx_tdata ;	 
  assign by_gmc_tuser   = by_rvsx_tuser ;
  assign by_rvsx_tready  = by_gmc_tready ;
  always @ (posedge i_pixel_clk) begin by_gmc_lut_rd_valid <= by_gmc_lut_rd_en;end
  
end


if(EN_BAYER_BC) begin : MD_BAYER_BC   

  brightness_contrast #(
     .DEVICE_VENDOR          (DEVICE_VENDOR        ),
     .DEVICE_SERIES          (DEVICE_SERIES        ),
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
  	 .BC_WIDTH               (BC_WIDTH             ),
  	 .BC_DECIMAL_WIDTH       (BC_DECIMAL_WIDTH     )
  )
  u_brightness_contrast
  (
     .i_pixel_clk	         (i_pixel_clk	  ),  
     .i_pixel_rst_n          (i_pixel_rst_n   ), 
     .i_brightness           (by_brightness   ), 
     .i_contrast             (by_contrast     ), 
     .i_s_axis_tvalid        (by_gmc_tvalid   ), 
     .o_s_axis_tready        (by_gmc_tready	  ), 
     .i_s_axis_tdata         (by_gmc_tdata    ), 
     .i_s_axis_tuser         (by_gmc_tuser    ), 
     .o_m_axis_tvalid        (by_bc_tvalid    ), 
     .i_m_axis_tready        (by_bc_tready	  ), 
     .o_m_axis_tdata         (by_bc_tdata     ), 
     .o_m_axis_tuser         (by_bc_tuser     )  
  );
	

end else begin 

  assign by_bc_tvalid  = by_gmc_tvalid;
  assign by_bc_tdata   = by_gmc_tdata ;	 
  assign by_bc_tuser   = by_gmc_tuser ;
  assign by_gmc_tready = by_bc_tready ;
end


if(EN_BAYER_LUT) begin : MD_BAYER_LUT
lut_correction #(
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
	 .DEVICE_VENDOR			 (DEVICE_VENDOR		   ),
	 .DEVICE_SERIES			 (DEVICE_SERIES		   )
)
u_lut_correction
(
     .i_pixel_clk	         (i_pixel_clk	    ),//    
     .i_pixel_rst_n          (i_pixel_rst_n   ),//
     .i_lut_en               (by_lut_en       ),//
     .i_lut_wr_en            (by_lut_wr_en    ),// 
     .i_lut_wr_addr          (by_lut_wr_addr  ),//
	 .i_lut_wr_din           (by_lut_wr_din   ),//
     .i_lut_rd_en            (by_lut_rd_en    ),//	
     .i_lut_rd_addr          (by_lut_rd_addr  ),//	
     .o_lut_rd_dout          (by_lut_rd_dout  ),//
     .o_lut_rd_valid         (by_lut_rd_valid ),//
     .i_s_axis_tvalid        (by_bc_tvalid    ),//
     .o_s_axis_tready        (by_bc_tready	  ),//
     .i_s_axis_tdata         (by_bc_tdata     ),//
     .i_s_axis_tuser         (by_bc_tuser     ),//
     .o_m_axis_tvalid        (by_lut_tvalid   ),//
     .i_m_axis_tready        (by_lut_tready	  ),//	
     .o_m_axis_tdata         (by_lut_tdata    ),//
     .o_m_axis_tuser         (by_lut_tuser    ) //
);
end else begin 

  assign by_lut_tvalid  = by_bc_tvalid ; 
  assign by_lut_tdata   = by_bc_tdata  ;	 
  assign by_lut_tuser   = by_bc_tuser  ;
  assign by_bc_tready   = by_lut_tready ;
  always @ (posedge i_pixel_clk) begin by_lut_rd_valid <= by_lut_rd_en;end
  
end
 
//horizontal flip (even line width): the column phase flips, RGGB <-> GRBG, BGGR <-> GBRG
assign dms_bayer_format = by_wb_bayer_mode ^ {1'b0, by_reverse_x_en};

//CCM: behind the LUT, in front of the demosaic
if(EN_BAYER_CCM) begin : MD_BAYER_CCM

  bayer_ccm #(
    .DEVICE_VENDOR          (DEVICE_VENDOR           ),
    .DEVICE_SERIES          (DEVICE_SERIES           ),
    .PIXEL_WIDTH            (PIXEL_WIDTH             ),
    .PIXEL_TAP_NUM          (PIXEL_TAP_NUM           ),
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH   ),
    .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX    ),
    .DECIMAIL_WIDTH         (BAYER_CCM_DECIMAIL_WIDTH),
    .INTEGER_WIDTH          (BAYER_CCM_INTEGER_WIDTH ),
    .EN_MATRIX_OUTPUT       (CCM_3X3                 )
  )
  u_bayer_ccm
  (
    .i_pixel_clk            (i_pixel_clk             ),
    .i_pixel_rst_n          (i_pixel_rst_n           ),
    .i_ccm_en               (by_ccm_en               ),
    .i_ccm_ratio            (by_ccm_ratio            ),// [C11,C12,C13,C21,C22,C23,C31,C32,C33]
    .i_bayer_format         (dms_bayer_format        ),
    .i_x_width              (o_width                 ),
    .i_y_height             (o_height                ),
    .i_s_axis_tvalid        (by_lut_tvalid           ),
    .o_s_axis_tready        (by_lut_tready           ),
    .i_s_axis_tdata         (by_lut_tdata            ),
    .i_s_axis_tuser         (by_lut_tuser            ),
    .i_m_axis_tready        (by_ccm_tready           ),
    .o_m_axis_tuser         (by_ccm_tuser            ),
    .o_m_axis_tvalid        (by_ccm_tvalid           ),
    .o_m_axis_tdata         (by_ccm_tdata            ),
    .o_m_axis_3x3_tdata     (by_ccm_3x3_tdata        )
  );

end else begin
  assign by_ccm_tvalid    = by_lut_tvalid ;
  assign by_ccm_tdata     = by_lut_tdata  ;
  assign by_ccm_tuser     = by_lut_tuser  ;
  assign by_lut_tready    = by_ccm_tready ;
  assign by_ccm_3x3_tdata = '0;
end

if(EN_RGB_DMS) begin : MD_RGB_DMS
demosaic_bilinear_interpolation #(
     .PIXEL_WIDTH            (PIXEL_WIDTH          ),
     .DMS_PIXEL_WIDTH        (DMS_PIXEL_WIDTH      ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM        ),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH),
     .PIXEL_LINE_WIDTH_MAX   (PIXEL_LINE_WIDTH_MAX ),
     .EN_MATRIX_INPUT        (CCM_3X3              )
)
u_demosaic_bilinear_interpolation
(
     .i_pixel_clk            (i_pixel_clk          ),
     .i_pixel_rst_n          (i_pixel_rst_n        ),
     .i_demosaic_en          (by_dms_en            ),
     .i_bayer_format         (dms_bayer_format     ),
     .i_x_width              (o_width              ),
     .i_y_height             (o_height             ),
     .i_s_axis_tvalid        (by_ccm_tvalid        ),
     .o_s_axis_tready        (by_ccm_tready        ),
     .i_s_axis_tuser         (by_ccm_tuser         ),
     .i_s_axis_tdata         (by_ccm_tdata         ),
     .i_s_axis_3x3_tdata     (by_ccm_3x3_tdata     ),
     .o_m_axis_tvalid        (rgb_dms_tvalid       ),
     .i_m_axis_tready        (rgb_dms_tready       ),
     .o_m_axis_tdata         (rgb_dms_tdata        ),
     .o_m_axis_tuser         (rgb_dms_tuser        )
);
end else begin
  assign rgb_dms_tvalid  = by_ccm_tvalid ;
  assign rgb_dms_tuser   = by_ccm_tuser  ;
  assign by_ccm_tready   = rgb_dms_tready;
  always_comb begin
      for(int i=0;i<PIXEL_TAP_NUM;i++) begin
          rgb_dms_tdata[i] = (3*DMS_PIXEL_WIDTH)'(by_ccm_tdata[i]);
      end
  end
end

/* 
if(EN_RGB_CCM) begin : MD_RGB_CCM
 
  assign rgb_ccm_tvalid  = rgb_dms_tvalid; 
  assign rgb_ccm_tdata   = rgb_dms_tdata ;	 
  assign rgb_ccm_tuser   = rgb_dms_tuser ;
 
end else begin 

  assign rgb_ccm_tvalid  = rgb_dms_tvalid; 
  assign rgb_ccm_tdata   = rgb_dms_tdata ;	 
  assign rgb_ccm_tuser   = rgb_dms_tuser ;
  
end

if(EN_RGB_LUT) begin : MD_RGB_LUT
 
  assign rgb_lut_tvalid  = rgb_ccm_tvalid; 
  assign rgb_lut_tdata   = rgb_ccm_tdata ;	 
  assign rgb_lut_tuser   = rgb_ccm_tuser ;
 
end else begin 

  assign rgb_lut_tvalid  = rgb_ccm_tvalid; 
  assign rgb_lut_tdata   = rgb_ccm_tdata ;	 
  assign rgb_lut_tuser   = rgb_ccm_tuser ;
  
end


if(EN_YUV_R2Y) begin : MD_YUV_R2Y
 
  assign yuv_r2y_tvalid  = rgb_lut_tvalid; 
  assign yuv_r2y_tdata   = rgb_lut_tdata ;	 
  assign yuv_r2y_tuser   = rgb_lut_tuser ;
 
end else begin 

  assign yuv_r2y_tvalid  = rgb_lut_tvalid; 
  assign yuv_r2y_tdata   = rgb_lut_tdata ;	 
  assign yuv_r2y_tuser   = rgb_lut_tuser ;
  
end


if(EN_YUV_NR) begin : MD_YUV_NR
 
  assign yuv_nr_tvalid  = yuv_r2y_tvalid; 
  assign yuv_nr_tdata   = yuv_r2y_tdata ;	 
  assign yuv_nr_tuser   = yuv_r2y_tuser ;
 
end else begin 

  assign yuv_nr_tvalid  = yuv_r2y_tvalid; 
  assign yuv_nr_tdata   = yuv_r2y_tdata ;	 
  assign yuv_nr_tuser   = yuv_r2y_tuser ;
  
end


if(EN_YUV_EE) begin : MD_YUV_EE
 
  assign yuv_ee_tvalid  = yuv_nr_tvalid   ; 
  assign yuv_ee_tdata   = yuv_nr_tdata [0];	 
  assign yuv_ee_tuser   = yuv_nr_tuser    ;
 
end else begin 

  assign yuv_ee_tvalid  = yuv_nr_tvalid   ; 
  assign yuv_ee_tdata   = yuv_nr_tdata [0];	 
  assign yuv_ee_tuser   = yuv_nr_tuser    ;
  
end

if(EN_YUV_BC) begin : MD_YUV_BC
 
  assign yuv_bc_tvalid  = yuv_ee_tvalid; 
  assign yuv_bc_tdata   = yuv_ee_tdata ;	 
  assign yuv_bc_tuser   = yuv_ee_tuser ;
 
end else begin 

  assign yuv_bc_tvalid  = yuv_ee_tvalid; 
  assign yuv_bc_tdata   = yuv_ee_tdata ;	 
  assign yuv_bc_tuser   = yuv_ee_tuser ;
  
end

if(EN_YUV_HS) begin : MD_YUV_HS
 
  assign yuv_hs_tvalid  = yuv_nr_tvalid ; 
  assign yuv_hs_tdata   = yuv_nr_tdata [2:1];	 
  assign yuv_hs_tuser   = yuv_nr_tuser  ;
 
end else begin 

  assign yuv_hs_tvalid  = yuv_nr_tvalid ; 
  assign yuv_hs_tdata   = yuv_nr_tdata [2:1];	 
  assign yuv_hs_tuser   = yuv_nr_tuser  ;
  
end */

 

endgenerate 

//test pattern: selected after the ISP, settings change only while the stream is stopped, output registered with i_m_axis_tready
  logic                                           tsp_sel         =0;//1: test pattern on the output
  logic                                           tsp_fmt         =0;//0: Mono8 1: RGB8, from by_dms_en
  logic                                           rgb_type        =0;//0: RGB8 1: BGR8, from by_rgb_type
  logic                                           tsp_rst_n         ;
  logic                                           tsp_tvalid        ;
  logic                                           tsp_tready        ;
  logic [PIXEL_TAP_NUM-1:0] [23:0]                tsp_tdata         ;//RGB888 {R,G,B}, Mono8 in the low byte
  logic [3:0]                                     tsp_tuser         ;
  logic [PIXEL_TAP_NUM-1:0] [OUT_PIXEL_WIDTH-1:0] isp_tdata         ;
  logic [PIXEL_TAP_NUM-1:0] [OUT_PIXEL_WIDTH-1:0] tsp_out_tdata     ;
  logic                                           m_axis_tvalid     ;
  logic [PIXEL_TAP_NUM-1:0] [OUT_PIXEL_WIDTH-1:0] m_axis_tdata      ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]               m_axis_tuser      ;

  assign tsp_rst_n  = i_pixel_rst_n & tsp_sel;
  assign tsp_tready = tsp_sel ? i_m_axis_tready : 1'b1;

generate
if(EN_TEST_PATTERN) begin : MD_TEST_PATTERN
  axis_test_partten #(
     .PIXEL_WIDTH            (24                    ),
     .MONO_WIDTH             (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
     .PIXEL_AXIS_USER_WIDTH  (4                     )
  )
  u_axis_test_partten
  (
     .i_pixel_clk            (i_pixel_clk           ),
     .i_pixel_rst_n          (tsp_rst_n             ),
     .i_trigger_mode         (i_tsp_trigger_mode    ),
     .i_trigger_pulse        (i_tsp_trigger_pulse   ),
     .i_pixelformat          (tsp_fmt               ),
     .i_x_width              (i_tsp_x_width         ),
     .i_y_height             (i_tsp_y_height        ),
     .i_line_blank           (i_tsp_line_blank      ),
     .i_frame_blank          (i_tsp_frame_blank     ),
     .o_m_axis_tvalid        (tsp_tvalid            ),
     .i_m_axis_tready        (tsp_tready            ),
     .o_m_axis_tdata         (tsp_tdata             ),
     .o_m_axis_tuser         (tsp_tuser             )
  );
end else begin
  assign tsp_tvalid = 1'b0;
  assign tsp_tdata  = '0  ;
  assign tsp_tuser  = '0  ;
end
endgenerate

  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n) begin
             tsp_sel     <= 1'b0;
             tsp_fmt     <= 1'b0;
             rgb_type    <= 1'b0;
         end
    else begin
             tsp_sel     <= i_tsp_en & (EN_TEST_PATTERN != 0);
             tsp_fmt     <= by_dms_en;
             rgb_type    <= by_rgb_type;
         end
  end

  //mono (ISP output, mono test pattern): the PIXEL_WIDTH-bit value in the low bits; RGB8 = {B,G,R} (R in [7:0], PFNC), BGR8 = {R,G,B}
  //demosaic and test pattern give {B,G,R}: as is for RGB8, reversed for BGR8
  always_comb begin
      for(int i=0;i<PIXEL_TAP_NUM;i++) begin
          isp_tdata[i]     = !(EN_RGB_DMS && tsp_fmt) ? OUT_PIXEL_WIDTH'(rgb_dms_tdata[i]) :
                             rgb_type                 ? OUT_PIXEL_WIDTH'({rgb_dms_tdata[i][DMS_PIXEL_WIDTH-1:0], rgb_dms_tdata[i][2*DMS_PIXEL_WIDTH-1:DMS_PIXEL_WIDTH], rgb_dms_tdata[i][3*DMS_PIXEL_WIDTH-1:2*DMS_PIXEL_WIDTH]}) :
                                                        OUT_PIXEL_WIDTH'(rgb_dms_tdata[i]);
          tsp_out_tdata[i] = !tsp_fmt ? OUT_PIXEL_WIDTH'(tsp_tdata[i][PIXEL_WIDTH-1:0]) :
                             rgb_type ? OUT_PIXEL_WIDTH'({tsp_tdata[i][7:0],tsp_tdata[i][15:8],tsp_tdata[i][23:16]}) :
                                        OUT_PIXEL_WIDTH'(tsp_tdata[i]);
      end
  end

  //the output holds the mono value and RGB888
  if(OUT_PIXEL_WIDTH < PIXEL_WIDTH || OUT_PIXEL_WIDTH < 3*DMS_PIXEL_WIDTH || OUT_PIXEL_WIDTH < 24 || PIXEL_WIDTH > 24) begin : CHK_OUT_PIXEL_WIDTH
      $error("OUT_PIXEL_WIDTH = %0d, PIXEL_WIDTH = %0d, DMS_PIXEL_WIDTH = %0d: need PIXEL_WIDTH <= 24 and OUT_PIXEL_WIDTH >= 24, >= PIXEL_WIDTH, >= 3*DMS_PIXEL_WIDTH",
             OUT_PIXEL_WIDTH, PIXEL_WIDTH, DMS_PIXEL_WIDTH);
  end

  assign rgb_dms_tready = tsp_sel ? 1'b1 : i_m_axis_tready;//test pattern: ISP output drained

  assign m_axis_tvalid = tsp_sel ? tsp_tvalid : rgb_dms_tvalid;
  assign m_axis_tdata  = tsp_sel ? tsp_out_tdata : isp_tdata;
  assign m_axis_tuser  = tsp_sel ? {{(PIXEL_AXIS_USER_WIDTH-4){1'b0}},tsp_tuser} : rgb_dms_tuser;

  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n)
             o_m_axis_tvalid <= 1'b0;
    else if(i_m_axis_tready)
             o_m_axis_tvalid <= m_axis_tvalid;
  end

  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready) begin
             o_m_axis_tdata  <= m_axis_tdata;
             o_m_axis_tuser  <= m_axis_tuser;
         end
  end
  
  always @ (posedge i_pixel_clk) begin   
         o_width <=  by_roi_width >> by_bin_or_dec_mode;
         o_height<=  by_roi_height>> by_bin_or_dec_mode;		 
  end
	
  
//axilite wr data
  always @ (posedge i_pixel_clk)  begin 
         if(i_s_axilite_awvalid & o_s_axilite_awready & i_s_axilite_wvalid & o_s_axilite_wready) begin
  			case(i_s_axilite_awaddr)
//EN_BAYER_CBG
				 ISP_REGA_by_cbg_gain_en			      : if(EN_BAYER_CBG) 	by_cbg_gain_en					 <= i_s_axilite_wdata;
				 ISP_REGA_by_cbg_gain					  : if(EN_BAYER_CBG) 	by_cbg_gain						 <= i_s_axilite_wdata;
//EN_BAYER_BN_DCM			 
                 ISP_REGA_by_bin_or_dec_sel               : if(EN_BAYER_BN_DCM) by_bin_or_dec_sel                <= i_s_axilite_wdata;
                 ISP_REGA_by_bin_or_dec_mode              : if(EN_BAYER_BN_DCM) by_bin_or_dec_mode               <= i_s_axilite_wdata;
                 ISP_REGA_by_binning_r_shift              : if(EN_BAYER_BN_DCM) by_binning_r_shift               <= i_s_axilite_wdata;
//EN_BAYER_GMC                                                                                                   
				 ISP_REGA_by_gamma_en                     : if(EN_BAYER_GMC)    by_gamma_en                      <= i_s_axilite_wdata; 
//EN_BAYER_LUT                                                                                                   
				 ISP_REGA_by_lut_en                       : if(EN_BAYER_LUT)    by_lut_en                        <= i_s_axilite_wdata; 
//EN_BAYER_NR                                                                                                    
				 ISP_REGA_by_filter_sel                   : if(EN_BAYER_NR)     by_filter_sel                    <= i_s_axilite_wdata; 
				 ISP_REGA_by_medf_mode                    : if(EN_BAYER_NR)     by_medf_mode                     <= i_s_axilite_wdata; 
				 ISP_REGA_by_sp_weight                    : if(EN_BAYER_NR)     by_sp_weight                     <= i_s_axilite_wdata; 	
//EN_BAYER_FFC     
                 ISP_REGA_by_pffc_sta_fra_num             : if(EN_BAYER_FFC)    by_pffc_sta_fra_num				 <= i_s_axilite_wdata; 	
                 ISP_REGA_by_pffc_dsnu_en	              : if(EN_BAYER_FFC)    by_pffc_dsnu_en					 <= i_s_axilite_wdata; 	
                 ISP_REGA_by_pffc_prnu_en	              : if(EN_BAYER_FFC)    by_pffc_prnu_en					 <= i_s_axilite_wdata; 	
 
                 ISP_REGA_by_dsnu_en                      : if(EN_BAYER_FFC)    by_dsnu_en                       <= i_s_axilite_wdata;
                 ISP_REGA_by_dsnu_sta_once                : if(EN_BAYER_FFC)    by_dsnu_sta_once                 <= i_s_axilite_wdata;
                 ISP_REGA_by_prnu_en                      : if(EN_BAYER_FFC)    by_prnu_en                       <= i_s_axilite_wdata;
                 ISP_REGA_by_prnu_sta_once                : if(EN_BAYER_FFC)    by_prnu_sta_once                 <= i_s_axilite_wdata;		 
				 ISP_REGA_by_lf_ffc_en                    : if(EN_BAYER_FFC)    by_lf_ffc_en                     <= i_s_axilite_wdata;
                 ISP_REGA_by_lf_ffc_sta_once              : if(EN_BAYER_FFC)    by_lf_ffc_sta_once               <= i_s_axilite_wdata; 
				 ISP_REGA_by_lf_ffc_seq_max_num			  : if(EN_BAYER_FFC)    by_lf_ffc_seq_max_num	 		 <= i_s_axilite_wdata; 
//EN_BAYER_DPC 		                                                                                             
                 ISP_REGA_by_dpc_dyn_threshold            : if(EN_BAYER_DPC)    by_dpc_dyn_threshold             <= i_s_axilite_wdata;	
                 ISP_REGA_by_dpc_en                       :  				    begin 
																				by_dpc_en                        <= i_s_axilite_wdata[0];
																				by_bayer_format_en				 <= i_s_axilite_wdata[1];
																				by_dpc_tabe_clc_en				 <= i_s_axilite_wdata[2];
																				end 			
//EN_BAYER_BC                                                                                                    
                 ISP_REGA_by_brightness                   : if(EN_BAYER_BC)     by_brightness                    <= i_s_axilite_wdata;	
                 ISP_REGA_by_contrast                     : if(EN_BAYER_BC)     by_contrast                      <= i_s_axilite_wdata;	

//EN_BAYER_DG                                                                                                    
				 ISP_REGA_by_dig_en                 	  : if(EN_BAYER_DG)		by_dg_gain_en 					 <= i_s_axilite_wdata; 	

//EN_BAYER_WB                                                                   
                 ISP_REGA_by_wb_wb_update_out             : if(EN_BAYER_WB)     by_wb_wb_update_out              <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_bayer_mode                :                     by_wb_bayer_mode                 <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_threshold_value_min       : if(EN_BAYER_WB)     by_wb_threshold_value_min        <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_threshold_value_max       : if(EN_BAYER_WB)     by_wb_threshold_value_max        <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_color_deviation_percentage: if(EN_BAYER_WB)     by_wb_color_deviation_percentage <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_roi_x                     : if(EN_BAYER_WB)     by_wb_roi_x                      <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_roi_x_width               : if(EN_BAYER_WB)     by_wb_roi_x_width                <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_roi_y                     : if(EN_BAYER_WB)     by_wb_roi_y                      <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_roi_y_height              : if(EN_BAYER_WB)     by_wb_roi_y_height               <= i_s_axilite_wdata;
                 ISP_REGA_by_wb_transform_en              : if(EN_BAYER_WB)     begin 
																				by_wb_transform_en               <= i_s_axilite_wdata[0];
																				by_wb_balance_ratio_update_en    <= i_s_axilite_wdata[1];
																				end		 
//EN_BAYER_CCM
				 ISP_REGA_by_ccm_en                       	: if(EN_BAYER_CCM)	  by_ccm_en                        <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc1                	: if(EN_BAYER_CCM)    by_ccm_ratio[0]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc2                	: if(EN_BAYER_CCM)    by_ccm_ratio[1]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc3                	: if(EN_BAYER_CCM)    by_ccm_ratio[2]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc4                	: if(EN_BAYER_CCM)    by_ccm_ratio[3]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc5                	: if(EN_BAYER_CCM)    by_ccm_ratio[4]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc6                	: if(EN_BAYER_CCM)    by_ccm_ratio[5]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc7                	: if(EN_BAYER_CCM)    by_ccm_ratio[6]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc8                	: if(EN_BAYER_CCM)    by_ccm_ratio[7]                  <= i_s_axilite_wdata;
				 ISP_REGA_by_ccm_ratio_cc9                	: if(EN_BAYER_CCM)    by_ccm_ratio[8]                  <= i_s_axilite_wdata;
//EN_BAYER_RVSX		
				 ISP_REGA_by_reverse_x_en				  	: if(EN_BAYER_RVSX)	  by_reverse_x_en 				 	<= i_s_axilite_wdata;
				 
//DMS	 
				 ISP_REGA_by_dms_en							:					by_dms_en	<= i_s_axilite_wdata;
				 ISP_REGA_by_rgb_type						:					by_rgb_type	<= i_s_axilite_wdata;			 
				 
				 
                 default : ;                                           
  			endcase
			
         end
			 
			
        else if(~o_s_axilite_bvalid)begin 
		     by_dsnu_sta_once   			<= ~by_dsnu_sta_done;
			 by_prnu_sta_once   			<= ~by_prnu_sta_done;
			 by_lf_ffc_sta_once 			<= ~by_lf_ffc_sta_done;
			 by_wb_balance_ratio_update_en	<= 0;
			 by_dpc_tabe_clc_en				<= ~by_dpc_tabe_clc_done; 
		end
  end			


  always @ (posedge i_pixel_clk)  begin 
         if(i_s_axilite_awvalid & o_s_axilite_awready & i_s_axilite_wvalid & o_s_axilite_wready)
  			case(i_s_axilite_awaddr) 
//EN_BAYER_FFC    
				 ISP_REGA_by_pffc_sta_start	: if(EN_BAYER_FFC)    by_pffc_sta_start	<= i_s_axilite_wdata; 	 
                 default : ;                                           
  			endcase
        else if(by_pffc_sta_done)begin 
		     by_pffc_sta_start	<= 0; 
		end
  end 

			
  always @ (posedge i_pixel_clk) begin
         if(EN_BAYER_ROI) begin 
	        if(i_s_axilite_awvalid & o_s_axilite_awready & i_s_axilite_wvalid & o_s_axilite_wready)
				case(i_s_axilite_awaddr)
                 ISP_REGA_by_roi_width     : if(EN_BAYER_ROI_X) by_roi_width     <= i_s_axilite_wdata; 
                 ISP_REGA_by_roi_height    : if(EN_BAYER_ROI_Y) by_roi_height    <= i_s_axilite_wdata; 
                 ISP_REGA_by_roi_x_offset  : if(EN_BAYER_ROI_X) by_roi_x_offset  <= i_s_axilite_wdata; 
                 ISP_REGA_by_roi_y_offset  : if(EN_BAYER_ROI_Y) by_roi_y_offset  <= i_s_axilite_wdata; 	 
				endcase		
			else begin 
				 if(EN_BAYER_ROI_X == 0) by_roi_width    <= i_width ;
  				 if(EN_BAYER_ROI_Y == 0) by_roi_height   <= i_height;
				 if(EN_BAYER_ROI_X == 0) by_roi_x_offset <= 0;
				 if(EN_BAYER_ROI_Y == 0) by_roi_y_offset <= 0;  
			end 
	end 
  	else if(EN_BAYER_ROI == 0) begin 
		       by_roi_width    <= i_width ;
		       by_roi_height   <= i_height;
			   by_roi_x_offset <= 0;
			   by_roi_y_offset <= 0;
		 end	 
  end	
  
//roi						
//axilite rd data
  reg [31:0] s_axilite_araddr=0; 
  always @ (posedge i_pixel_clk) begin 
         if(i_s_axilite_arvalid) s_axilite_araddr <= i_s_axilite_araddr;
  end

  always @ (posedge i_pixel_clk) begin 
         if(by_gmc_lut_rd_valid)
             o_s_axilite_rdata <= by_gmc_lut_rd_dout;
    else if(by_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_lut_rd_dout;
    else if(by_bf_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_bf_lut_rd_dout;
    else if(by_cffc_dsnu_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_cffc_dsnu_lut_rd_dout;
    else if(by_cffc_prnu_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_cffc_prnu_lut_rd_dout;
    else if(by_lffc_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_lffc_lut_rd_dout;
    else if(by_dpc_lut_rd_valid)    		
	         o_s_axilite_rdata <= by_dpc_lut_rd_dout; 
    else if(dg_gain_lut_rd_valid)
             o_s_axilite_rdata <= dg_gain_lut_rd_dout;
    else if(wb_ratio_lut_rd_valid)
             o_s_axilite_rdata <= wb_ratio_lut_rd_dout;
    else if(seq_frame_lut_rd_valid)
             o_s_axilite_rdata <= seq_frame_lut_rd_dout;
    else if(o_s_axilite_arready && i_s_axilite_arvalid && s_axilite_araddr < ISP_REGA_by_gmc_LUT_START_ADDR)
    case(s_axilite_araddr)
//EN_BAYER_CBG
		 ISP_REGA_by_cbg_gain_en			      	:if(EN_BAYER_CBG) 		o_s_axilite_rdata <= by_cbg_gain_en	;
		 ISP_REGA_by_cbg_gain					  	:if(EN_BAYER_CBG) 		o_s_axilite_rdata <= by_cbg_gain	; 
//EN_BAYER_ROI 
         ISP_REGA_by_roi_width                    	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= by_roi_width   ; 
         ISP_REGA_by_roi_height                   	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= by_roi_height  ; 
         ISP_REGA_by_roi_x_offset                 	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= by_roi_x_offset; 
         ISP_REGA_by_roi_y_offset                 	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= by_roi_y_offset;
         ISP_REGA_RO_by_roi_xstep                 	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= PIXEL_TAP_NUM < 4 ? 4 : PIXEL_TAP_NUM;
         ISP_REGA_RO_by_roi_ystep                 	:if(EN_BAYER_ROI)       o_s_axilite_rdata <= 4;												    
//EN_BAYER_BN_DCM	                              	            
         ISP_REGA_by_bin_or_dec_sel               	:if(EN_BAYER_BN_DCM)    o_s_axilite_rdata <= by_bin_or_dec_sel ;
         ISP_REGA_by_bin_or_dec_mode              	:if(EN_BAYER_BN_DCM)    o_s_axilite_rdata <= by_bin_or_dec_mode;
		 ISP_REGA_by_binning_r_shift              	:if(EN_BAYER_BN_DCM)    o_s_axilite_rdata <= by_binning_r_shift;
		 ISP_REGA_by_bd_support                   	:if(EN_BAYER_BN_DCM) begin 
																			o_s_axilite_rdata[0]    <= BIN_OR_DEC_MAX_MODE == "4x4" && EN_BAYER_BN_DCM;
																			o_s_axilite_rdata[1]    <= EN_BN && EN_BAYER_BN_DCM;
																			o_s_axilite_rdata[31:2] <= 0;
														end								     			   
//EN_BAYER_GMC                                    	            
		 ISP_REGA_by_gamma_en                     	: if(EN_BAYER_GMC)      o_s_axilite_rdata <= by_gamma_en; 
//EN_BAYER_LUT                                    	                         
		 ISP_REGA_by_lut_en                       	: if(EN_BAYER_LUT)      o_s_axilite_rdata <= by_lut_en; 
//EN_BAYER_NR                                     	                        
		 ISP_REGA_by_filter_sel                   	: if(EN_BAYER_NR)       o_s_axilite_rdata <= by_filter_sel; 
		 ISP_REGA_by_medf_mode                    	: if(EN_BAYER_NR)       o_s_axilite_rdata <= by_medf_mode ; 
		 ISP_REGA_by_sp_weight                    	: if(EN_BAYER_NR)       o_s_axilite_rdata <= by_sp_weight; 		
//EN_BAYER_FFC                           	
		 ISP_REGA_by_pffc_sta_start	              	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_pffc_sta_start	; 	
		 ISP_REGA_by_pffc_sta_fra_num             	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_pffc_sta_fra_num	; 	
		 ISP_REGA_by_pffc_dsnu_en	              	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_pffc_dsnu_en		; 	
		 ISP_REGA_by_pffc_prnu_en	              	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_pffc_prnu_en		;
	
         ISP_REGA_by_dsnu_en                      	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_dsnu_en  ;
         ISP_REGA_by_dsnu_sta_once                	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_dsnu_sta_once;
         ISP_REGA_by_prnu_en                      	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_prnu_en  ; 
         ISP_REGA_by_prnu_sta_once                	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_prnu_sta_once;
         ISP_REGA_by_lf_ffc_en                    	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_en;
         ISP_REGA_by_lf_ffc_sta_once              	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_sta_once;  
		 ISP_REGA_by_lf_ffc_block_size			  	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= ACT_BLOCK_SIZE; 	
		 ISP_REGA_by_lf_ffc_seq_max_num			  	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_seq_max_num; 	
	
		 ISP_REGA_by_lf_ffc_x_block_num_act       	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_x_block_num_act;
		 ISP_REGA_by_lf_ffc_y_block_num_act       	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_y_block_num_act;
		 ISP_REGA_by_lf_ffc_x_block_num_max       	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_x_block_num_max;
		 ISP_REGA_by_lf_ffc_y_block_num_max       	: if(EN_BAYER_FFC)      o_s_axilite_rdata <= by_lf_ffc_y_block_num_max;
			
//EN_BAYER_DPC                                    	
		 ISP_REGA_RO_by_dpc_sta_num_max           	: if(EN_BAYER_DPC)      o_s_axilite_rdata <= SDP_NUM             ;
		 ISP_REGA_by_dpc_en                       	:  				        o_s_axilite_rdata <= {by_dpc_tabe_clc_en,by_bayer_format_en,by_dpc_en};
		 ISP_REGA_by_dpc_dyn_threshold            	: if(EN_BAYER_DPC)      o_s_axilite_rdata <= by_dpc_dyn_threshold;	 
//EN_BAYER_BC                                     	
         ISP_REGA_by_brightness                   	: if(EN_BAYER_BC)       o_s_axilite_rdata <= by_brightness       ;	
         ISP_REGA_by_contrast                     	: if(EN_BAYER_BC)       o_s_axilite_rdata <= by_contrast         ;	
	
//EN_BAYER_DG                                     
         ISP_REGA_by_dig_en                    	  	: if(EN_BAYER_DG)       o_s_axilite_rdata <= by_dg_gain_en       ;	

//EN_BAYER_WB                                                                   
         ISP_REGA_by_wb_wb_update_out             	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_wb_update_out              	;
         ISP_REGA_by_wb_bayer_mode                	:                       o_s_axilite_rdata <= by_wb_bayer_mode                 	;
         ISP_REGA_by_wb_threshold_value_min       	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_threshold_value_min        	;
         ISP_REGA_by_wb_threshold_value_max       	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_threshold_value_max        	;
         ISP_REGA_by_wb_color_deviation_percentage	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_color_deviation_percentage 	;
         ISP_REGA_by_wb_roi_x                     	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_roi_x                      	;
         ISP_REGA_by_wb_roi_x_width               	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_roi_x_width                	;
         ISP_REGA_by_wb_roi_y                     	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_roi_y                      	;
         ISP_REGA_by_wb_roi_y_height              	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_roi_y_height               	;
         ISP_REGA_by_wb_sum_r_roi                 	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_sum_r	[9]					;
         ISP_REGA_by_wb_sum_g_roi                 	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_sum_g	[9]					;
         ISP_REGA_by_wb_sum_b_roi                 	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_sum_b    [9]					;
         ISP_REGA_by_wb_num_valid_roi             	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_num_valid[9]					;
         ISP_REGA_by_wb_transform_en              	: if(EN_BAYER_WB)       o_s_axilite_rdata <= by_wb_transform_en               	;
//EN_BAYER_CCM	
		 ISP_REGA_by_ccm_en                       	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_en                		;
		 ISP_REGA_by_ccm_ratio_cc1                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[0]          		;
		 ISP_REGA_by_ccm_ratio_cc2                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[1]          		;
		 ISP_REGA_by_ccm_ratio_cc3                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[2]          		;
		 ISP_REGA_by_ccm_ratio_cc4                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[3]          		;
		 ISP_REGA_by_ccm_ratio_cc5                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[4]          		;
		 ISP_REGA_by_ccm_ratio_cc6                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[5]          		;
		 ISP_REGA_by_ccm_ratio_cc7                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[6]          		;
		 ISP_REGA_by_ccm_ratio_cc8                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[7]          		;
		 ISP_REGA_by_ccm_ratio_cc9                	: if(EN_BAYER_CCM)      o_s_axilite_rdata <= by_ccm_ratio[8]          	    ;
//EN_BAYER_RVSX	
		 ISP_REGA_by_reverse_x_en					: if(EN_BAYER_RVSX)		o_s_axilite_rdata <= by_reverse_x_en				; 
//DMS
		 ISP_REGA_by_dms_en							:						o_s_axilite_rdata <= by_dms_en					;
		 ISP_REGA_by_rgb_type						:						o_s_axilite_rdata <= by_rgb_type				;		 
  	endcase
	
	 
	  
  end		

  always @ (posedge i_pixel_clk) begin 	
		if(i_s_axilite_wvalid && o_s_axilite_wready && dg_tab_wr_hit)
		begin
			dg_gain_lut_wr_en   <= 1'b1;
			dg_gain_lut_wr_addr <= i_s_axilite_awaddr - ISP_REGA_by_dig_coe0;
			dg_gain_lut_wr_din  <= i_s_axilite_wdata;
		end else begin
			dg_gain_lut_wr_en   <= 1'b0;
		end

		if(i_s_axilite_wvalid && o_s_axilite_wready && wb_tab_wr_hit)
		begin
			wb_ratio_lut_wr_en   <= 1'b1;
			wb_ratio_lut_wr_addr <= i_s_axilite_awaddr - ISP_REGA_by_wb_balance_ratio_r;
			wb_ratio_lut_wr_din  <= i_s_axilite_wdata;
		end else begin
			wb_ratio_lut_wr_en   <= 1'b0;
		end

		if(i_s_axilite_wvalid && o_s_axilite_wready && frm_tab_wr_hit)
		begin
			seq_frame_lut_wr_en   <= 1'b1;
			seq_frame_lut_wr_addr <= i_s_axilite_awaddr - ISP_REGA_by_seq_frame_num_coe0 + SEQ_MAX_NUM*4;
			seq_frame_lut_wr_din  <= i_s_axilite_wdata;
		end else begin
			seq_frame_lut_wr_en   <= 1'b0;
		end
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_GMC &&
			i_s_axilite_awaddr >= ISP_REGA_by_gmc_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_lut_LUT_START_ADDR)
		begin 
			by_gmc_lut_wr_en   <= 1'b1;
			by_gmc_lut_wr_addr <= i_s_axilite_awaddr-ISP_REGA_by_gmc_LUT_START_ADDR;
			by_gmc_lut_wr_din  <= i_s_axilite_wdata;
		end else begin 
			by_gmc_lut_wr_en   <= 1'b0; 
		end
		 	
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_LUT &&
			i_s_axilite_awaddr >= ISP_REGA_by_lut_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_bf_LUT_START_ADDR)
		begin 
			by_lut_wr_en    <= 1'b1;
			by_lut_wr_addr  <= i_s_axilite_awaddr-ISP_REGA_by_lut_LUT_START_ADDR;
			by_lut_wr_din   <= i_s_axilite_wdata;
		end else begin 
			by_lut_wr_en   	<= 1'b0; 
		end
		
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_NR && PIXEL_TYPE == "MONO" &&
			i_s_axilite_awaddr >= ISP_REGA_by_bf_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_cffc_dsnu_LUT_START_ADDR)
		begin 
			by_bf_lut_wr_en    <= 1'b1;
			by_bf_lut_wr_addr  <= i_s_axilite_awaddr-ISP_REGA_by_bf_LUT_START_ADDR;
			by_bf_lut_wr_din   <= i_s_axilite_wdata;
		end else begin 
			by_bf_lut_wr_en    <= 1'b0; 
		end
		
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_FFC &&
			i_s_axilite_awaddr >= ISP_REGA_by_cffc_dsnu_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_cffc_prnu_LUT_START_ADDR)
		begin 
			by_cffc_dsnu_lut_wr_en   <= 1'b1;
			by_cffc_dsnu_lut_wr_addr <= i_s_axilite_awaddr-ISP_REGA_by_cffc_dsnu_LUT_START_ADDR;
			by_cffc_dsnu_lut_wr_din  <= i_s_axilite_wdata;
		end else begin 
			by_cffc_dsnu_lut_wr_en   <= 1'b0; 
		end
		
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_FFC &&
			i_s_axilite_awaddr >= ISP_REGA_by_cffc_prnu_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_lffc_LUT_START_ADDR)
		begin 
			by_cffc_prnu_lut_wr_en   <= 1'b1;
			by_cffc_prnu_lut_wr_addr <= i_s_axilite_awaddr-ISP_REGA_by_cffc_prnu_LUT_START_ADDR;
			by_cffc_prnu_lut_wr_din  <= i_s_axilite_wdata;
		end else begin 
			by_cffc_prnu_lut_wr_en   <= 1'b0; 
		end
		
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_FFC &&
			i_s_axilite_awaddr >= ISP_REGA_by_lffc_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_by_dpc_LUT_START_ADDR)
		begin 
			by_lffc_lut_wr_en   <= 1'b1;
			by_lffc_lut_wr_addr <= i_s_axilite_awaddr-ISP_REGA_by_lffc_LUT_START_ADDR;
			by_lffc_lut_wr_din  <= i_s_axilite_wdata;
		end else begin 
			by_lffc_lut_wr_en   <= 1'b0; 
		end
			
		if(i_s_axilite_wvalid && o_s_axilite_wready && EN_BAYER_DPC &&
			i_s_axilite_awaddr >= ISP_REGA_by_dpc_LUT_START_ADDR &&
			i_s_axilite_awaddr  < ISP_REGA_END_ADDR)
		begin 
			by_dpc_lut_wr_en    <= 1'b1;
			by_dpc_lut_wr_addr  <= i_s_axilite_awaddr-ISP_REGA_by_dpc_LUT_START_ADDR;
			by_dpc_lut_wr_din   <= i_s_axilite_wdata;
		end else begin 
			by_dpc_lut_wr_en    <= 1'b0; 
		end 
  end	
 
			
  always @ (posedge i_pixel_clk) begin  	
		if(o_s_axilite_arready && i_s_axilite_arvalid && dg_tab_rd_hit)
		begin
			dg_gain_lut_rd_en    <= 1'b1;
			dg_gain_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_dig_coe0;
		end else begin
			dg_gain_lut_rd_en    <= 0;
			dg_gain_lut_rd_addr  <= 0;
		end

		if(o_s_axilite_arready && i_s_axilite_arvalid && wb_tab_rd_hit)
		begin
			wb_ratio_lut_rd_en   <= 1'b1;
			wb_ratio_lut_rd_addr <= i_s_axilite_araddr - ISP_REGA_by_wb_balance_ratio_r;
		end else begin
			wb_ratio_lut_rd_en   <= 0;
			wb_ratio_lut_rd_addr <= 0;
		end

		if(o_s_axilite_arready && i_s_axilite_arvalid && frm_tab_rd_hit)
		begin
			seq_frame_lut_rd_en   <= 1'b1;
			seq_frame_lut_rd_addr <= i_s_axilite_araddr - ISP_REGA_by_seq_frame_num_coe0 + SEQ_MAX_NUM*4;
		end else begin
			seq_frame_lut_rd_en   <= 0;
			seq_frame_lut_rd_addr <= 0;
		end
    	if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	   i_s_axilite_araddr >= ISP_REGA_by_gmc_LUT_START_ADDR &&
           i_s_axilite_araddr  < ISP_REGA_by_lut_LUT_START_ADDR)
    	begin 
    	     by_gmc_lut_rd_en   <= 1'b1;
    		 by_gmc_lut_rd_addr <= i_s_axilite_araddr - ISP_REGA_by_gmc_LUT_START_ADDR;
    	end else begin 
    	     by_gmc_lut_rd_en   <= 0;
    		 by_gmc_lut_rd_addr <= 0;
		end 
    
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_lut_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_by_bf_LUT_START_ADDR)
    	begin 
    	     by_lut_rd_en   <= 1'b1;
    		 by_lut_rd_addr <= i_s_axilite_araddr - ISP_REGA_by_lut_LUT_START_ADDR;
    	end else begin 
    	     by_lut_rd_en   <= 0;
    		 by_lut_rd_addr <= 0;
		end 
    
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_bf_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_by_cffc_dsnu_LUT_START_ADDR)
    	begin 
    	     by_bf_lut_rd_en    <= 1'b1;
    		 by_bf_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_bf_LUT_START_ADDR;
    	end else begin 
    	     by_bf_lut_rd_en   <= 0;
    		 by_bf_lut_rd_addr <= 0;
		end 
    	
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_cffc_dsnu_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_by_cffc_prnu_LUT_START_ADDR)
    	begin 
    	     by_cffc_dsnu_lut_rd_en    <= 1'b1;
    		 by_cffc_dsnu_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_cffc_dsnu_LUT_START_ADDR;
    	end else begin 
    	     by_cffc_dsnu_lut_rd_en   <= 0;
    		 by_cffc_dsnu_lut_rd_addr <= 0;
		end 
    	
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_cffc_prnu_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_by_lffc_LUT_START_ADDR)
    	begin 
    	     by_cffc_prnu_lut_rd_en    <= 1'b1;
    		 by_cffc_prnu_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_cffc_prnu_LUT_START_ADDR;
    	end else begin 
    	     by_cffc_prnu_lut_rd_en   <= 0;
    		 by_cffc_prnu_lut_rd_addr <= 0;
		end 
    	
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_lffc_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_by_dpc_LUT_START_ADDR)
    	begin 
    	     by_lffc_lut_rd_en    <= 1'b1;
    		 by_lffc_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_lffc_LUT_START_ADDR;
    	end else begin 
    	     by_lffc_lut_rd_en    <= 0;
    		 by_lffc_lut_rd_addr  <= 0;
		end 
    	
		if(o_s_axilite_arready&& i_s_axilite_arvalid &&
    	    i_s_axilite_araddr >= ISP_REGA_by_dpc_LUT_START_ADDR &&
            i_s_axilite_araddr  < ISP_REGA_END_ADDR)
    	begin 
    	     by_dpc_lut_rd_en    <= 1'b1;
    		 by_dpc_lut_rd_addr  <= i_s_axilite_araddr - ISP_REGA_by_dpc_LUT_START_ADDR;
    	end else begin 
    	     by_dpc_lut_rd_en   <= 0;
    		 by_dpc_lut_rd_addr <= 0;
		end 
    end	
			
//axilite wr 		
  always @ (posedge i_pixel_clk) begin
         if(i_s_axilite_wvalid & o_s_axilite_wready)
            begin 		 
		     o_s_axilite_awready <= 1'b0;
			 o_s_axilite_wready  <= 1'b0;
            end
    else if(i_s_axilite_wvalid & (~o_s_axilite_wready))
            begin 		 
		     o_s_axilite_awready <= 1'b1;
			 o_s_axilite_wready  <= 1'b1;
            end
  end
  
  assign o_s_axilite_bresp = 2'b00;

  always @ (posedge i_pixel_clk) begin
         if(i_s_axilite_wvalid & o_s_axilite_wready)
		     o_s_axilite_bvalid <= 1'b1;	 
    else if(i_s_axilite_bready & o_s_axilite_bvalid)	 
		     o_s_axilite_bvalid <= 1'b0;
  end	
  
//axilite rd 
  always @ (posedge i_pixel_clk) begin
         if(i_s_axilite_arvalid & o_s_axilite_arready)
		     o_s_axilite_arready <= 1'b0;	 
    else if(i_s_axilite_arvalid)	 
		     o_s_axilite_arready <= 1'b1;
  end

  always @ (posedge i_pixel_clk) begin
         if(i_s_axilite_rready & o_s_axilite_rvalid)
		     o_s_axilite_rvalid <= 1'b0;
    else if(by_gmc_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_bf_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_cffc_dsnu_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_cffc_prnu_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_lffc_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(by_dpc_lut_rd_valid)
	         o_s_axilite_rvalid <= 1'b1;
    else if(dg_gain_lut_rd_valid | wb_ratio_lut_rd_valid | seq_frame_lut_rd_valid)
             o_s_axilite_rvalid <= 1'b1;
    else if(i_s_axilite_arvalid && o_s_axilite_arready && i_s_axilite_araddr < ISP_REGA_by_gmc_LUT_START_ADDR && !seq_tab_rd_hit)
	         o_s_axilite_rvalid <= 1'b1;	
    else if(i_s_axilite_arvalid && o_s_axilite_arready && i_s_axilite_araddr >= ISP_REGA_END_ADDR)
	         o_s_axilite_rvalid <= 1'b1;			 
  end
  
  assign o_s_axilite_rresp = 2'b00;
		 
  always @ (posedge i_pixel_clk) begin 
		 if(i_m_axis_tready & o_m_axis_tvalid & o_m_axis_tuser[`SOF])
			 o_isp_en_info <= {by_dg_gain_en,|by_filter_sel,by_prnu_en,by_dsnu_en,by_dpc_en,by_gamma_en,by_ccm_en,by_wb_transform_en}; 
  end

endmodule 
