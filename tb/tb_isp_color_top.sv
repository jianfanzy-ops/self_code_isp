`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :
// Engineer              :
// Function              :       image testbench of isp_color_top, made from tb_img_sim in the template style.
//                               The registers are written over AXI4-Lite, the DDR is axi_slave_sim_model.
//                               One BMP file is sent FRAME_NUM times; the ISP output and every enabled stage
//                               inside the ISP are saved as BMP files in ../pic/out/, the simulation stops by
//                               itself when every axis_img_save has saved its frames.
//                               Frames 0 .. CONT_FRAME-1: tvalid and tready continuous, later frames: both random.
//                               Pixel width and pixels per beat are the parameters CHANNEL_WIDTH and
//                               PIXEL_TAP_NUM, the stages are the EN_* parameters.
//                               TB_CASE chooses one case of ../tb/tb_case/ (tb_case_<name>.sv), "" runs no case;
//                               tb_run.do runs the cases listed in TB_CASES one after the other.
//                               All paths are relative to the scripts folder (../pic = <project>/pic).
// Creat Date            :       2026/11/27
// Module Name           :       tb_isp_color_top
// Tool Versions         :       questa 2024.1
// Description           :       image testbench of isp_color_top
// Vresion 1.0           :       File Created

//-------------------- Modification History -----------------------------------
//2026/11/27           v1.0     :     File Created, from tb_img_sim
//2026/12/15           v1.1     :     output saved with the RGB8 / BGR8 byte order of TSP_RGB_TYPE (axis_img_save R_LOW)
//2026/12/15           v1.2     :     BAYER_FMT (Bayer format of the image), EN_BAYER_CCM_3X3, case CCM_DMS

module tb_isp_color_top #(
    parameter string TB_CASE           = ""     ,//case of ../tb/tb_case/, "": no case
    parameter IMG_FILE                 = "../pic/denoise/noise_mono.bmp",//input image, path from the scripts folder
    parameter BAYER_FMT                = 0      ,//Bayer format of the image: 0: RGGB 1: GRBG 2: BGGR 3: GBRG
    parameter PIXEL_AXIS_USER_WIDTH    = 4      ,//tuser of the source: 0:SOF 1:SOL 2:EOL 3:EOF
    parameter SRC_SEL                  = 0      ,//0: image pixels, 1: counter, pixel x in the line
    parameter FRAME_NUM                = 5      ,//frames saved by every axis_img_save
    parameter TSP_EN                   = 0      ,//1: test pattern on the output instead of the ISP, whole run
    parameter TSP_FMT                  = 0      ,//by_dms_en 0: Mono8 1: RGB8
    parameter TSP_RGB_TYPE             = 0      ,//by_rgb_type 0: RGB8 1: BGR8
    parameter CONT_FRAME               = 0      ,//frames before it: tvalid / tready continuous, from it on: random
    parameter LINE_GAP                 = 16     ,//unit: clocks between two lines
    parameter FRAME_GAP                = 64     ,//unit: clocks after the last line of a frame
    //isp_color_top settings, passed to the DUT, -G overrides them
    parameter PIXEL_TAP_NUM            = 2      ,//pixels per beat
    parameter CHANNEL_WIDTH            = 8      ,//8-bit image values are shifted up to this width
    parameter AXI_ADDR_WIDTH           = 32     ,
    parameter PIXEL_LINE_WIDTH_MAX     = 640    ,//unit: pixels
    parameter PIXEL_LINE_HEIGHT_MAX    = 480    ,//unit: lines
    parameter PIXEL_TYPE               = "BAYER",//"MONO","BAYER"
    //module switches
    parameter EN_BAYER_CBG             = 0      ,//0;
    parameter EN_BAYER_DPC             = 0      ,//1;
    parameter EN_BAYER_FFC             = 0      ,//1;
    parameter EN_BAYER_NR              = 0      ,//0;
    parameter EN_BAYER_DG              = 0      ,//1;
    parameter EN_BAYER_WB              = 0      ,//1;
    parameter EN_BAYER_CCM             = 0      ,//1;
    parameter EN_BAYER_ROI             = 0      ,//1;
    parameter EN_BAYER_BN_DCM          = 0      ,//1;
    parameter EN_BAYER_RVSX            = 0      ,//1;
    parameter EN_BAYER_GMC             = 0      ,//1;
    parameter EN_BAYER_BC              = 0      ,//1;
    parameter EN_BAYER_LUT             = 0      ,//1;
    //EN_STREAM_TO_BE_CONTINUE
    parameter EN_STREAM_TO_BE_CONTINUE = 0      ,
    //EN_BAYER_DPC
    parameter EN_DPC_STA               = 1      ,
    parameter EN_DPC_DYN               = 0      ,
    parameter SDP_NUM                  = 1024   ,
    //EN_BAYER_FFC
    parameter EN_PFFC                  = 1      ,
    parameter EN_CFFC                  = 0      ,
    parameter EN_LFFC                  = 1      ,
    parameter EN_LFFC_ON_CARD          = 0      ,
    parameter EN_STATISTIC             = 1      ,
    parameter EN_LFFFC_AXIF_IF         = 1      ,
    parameter ACT_BLOCK_SIZE           = 128    ,
    parameter MAX_SEQUENCE_NUM         = 2000   ,
    //EN_BAYER_NR
    parameter EN_MEDF                  = 1      ,
    parameter EN_GF                    = 0      ,
    parameter EN_BF                    = 0      ,
    parameter EN_SP                    = 0      ,
    //EN_BAYER_ROI
    parameter EN_BAYER_ROI_X           = 1      ,
    parameter EN_BAYER_ROI_Y           = 0      ,
    //EN_BAYER_BN_DCM
    parameter EN_BN                    = 1      ,
    parameter BIN_OR_DEC_MAX_MODE      = "4x4"  ,
    //EN_BAYER_WB
    parameter EN_BAYER_WB_STA          = 0      ,
    //EN_RGB_DMS
    parameter EN_RGB_DMS               = 0      ,
    parameter DMS_PIXEL_WIDTH          = 8      ,
    parameter EN_BAYER_CCM_3X3         = 0      ,//1: the demosaic takes the corrected 3x3 window of the CCM
    //global
    parameter SEQ_MAX_NUM              = 32
);
    //other images:
    //  ../pic/denoise/noise.bmp          ../pic/minecraft.bmp                   ../pic/ccm/ball_RGGB.bmp
    //  ../pic/dpc/dp_ball_RGGB.bmp       ../pic/dpc/dp_2048x2048_test.bmp
    //  ../pic/FFC/pixel/dark_image.bmp   ../pic/FFC/pixel/bright_image.bmp      ../pic/FFC/lf_ffc/lens_shading.bmp

    import bmp_pkg::*;

    `include "isp_color_register.sv"
    `include "define_isp.sv"

    localparam CHANNEL_NUM   = 1;                            //isp_color_top takes one channel (gray / Bayer)
    localparam PIXEL_WIDTH   = CHANNEL_NUM*CHANNEL_WIDTH;
    localparam OUT_PIXEL_WIDTH = (PIXEL_WIDTH > 24) ? PIXEL_WIDTH : 24;//isp_color_top output: mono in the low PIXEL_WIDTH bits, RGB8 R in [7:0], BGR8 B in [7:0]
    localparam OUT_RGB         = (TSP_EN || EN_RGB_DMS) && TSP_FMT;//RGB output (test pattern or demosaic), else mono
    localparam OUT_CHANNEL_NUM = OUT_RGB ? 3  : 1;
    localparam SAVE_PIX_WIDTH  = OUT_RGB ? 24 : PIXEL_WIDTH; //bits of a saved output pixel

    // clock and reset
    logic                                            pixel_clk       = 0  ;
    logic                                            pixel_rst_n     = 0  ;
    logic                                            axi_clk         = 0  ;

    // image and configuration
    string                                           img_file        = IMG_FILE;
    string                                           out_dir         = "../pic/out";
    bmp_image                                        img             = new();
    logic [15:0]                                     img_width       = 0  ;//unit: pixels
    logic [15:0]                                     img_height      = 0  ;//unit: lines
    bit                                              test_complete   = 0  ;

    // source -> DUT
    logic                                            src_axis_tvalid      ;
    logic                                            src_axis_tready      ;
    logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       src_axis_tdata       ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0]                src_axis_tuser       ;

    always #5 pixel_clk = ~pixel_clk;                            //100 MHz
    always #2 axi_clk   = ~axi_clk;                              //250 MHz

    //--------------------------------------------------------------------------
    // source
    //--------------------------------------------------------------------------
    axis_img_source #(
        .PIXEL_WIDTH           (PIXEL_WIDTH          ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH),
        .CHANNEL_NUM           (CHANNEL_NUM          ),
        .SRC_SEL               (SRC_SEL              ) //0: image pixels, 1: counter
    ) u_img_source (
        .i_pixel_clk           (pixel_clk            ),
        .o_m_axis_tvalid       (src_axis_tvalid      ),
        .i_m_axis_tready       (src_axis_tready      ),
        .o_m_axis_tdata        (src_axis_tdata       ),
        .o_m_axis_tuser        (src_axis_tuser       )
    );

    //--------------------------------------------------------------------------
    // glbl of the Xilinx unisims (../tb/tb_rtl/glbl.v): DSP48E2 finds glbl.GSR here
    //--------------------------------------------------------------------------
    glbl glbl ();

    //--------------------------------------------------------------------------
    // DUT: change this block for another module
    //--------------------------------------------------------------------------
    // DUT parameters
    localparam DEVICE_VENDOR          = "Xilinx"     ;//Anlu, Altera,Xilinx
    localparam DEVICE_SERIES          = "UltraScale" ;//"Ph1"
    localparam PIXEL_CLK_FREQUENCE    = 100_000_000  ;
    localparam DUT_USER_WIDTH         = 7            ;//tuser of isp_color_top, the source fills the high bits with 0
    localparam AXI4_LITE_ADDR_WIDTH   = 32           ;
    localparam AXI4_LITE_DATA_WIDTH   = 32           ;
    localparam AXI_DATA_WIDTH         = 128          ;
    localparam AXI_AW                 = 32           ;

    // register values of this test
    localparam ROI_WIDTH              = 0            ;//unit: pixels, 0: whole image
    localparam ROI_HEIGHT             = 0            ;//unit: lines,  0: whole image
    localparam BIN_OR_DEC_SEL         = 0            ;//0: decimation 1: binning
    localparam BIN_OR_DEC_MODE        = 0            ;//0: 1x1 1: 2x2 2: 4x4

    // tables and DDR model
    localparam TABLE_PIXEL_WIDTH      = 8            ;//pixel width the table files are made for
    localparam COLUMN_NUM_MAX         = 8192         ;//unit: pixels, size of the column tables
    localparam COE_NUM                = 320          ;
    localparam DDR_IMG_WIDTH          = 640          ;//unit: pixels, image size the DDR model is made for
    localparam DDR_IMG_HEIGHT         = 480          ;
    localparam AXI_SLAVE_SIM_BYTE_NUM     = (DDR_IMG_WIDTH*2+4096-1)/4096 * 4096 * DDR_IMG_HEIGHT*4;
    localparam AXI_SLAVE_SIM_INITIAL_DATA = "../pic/FFC/pixel/pixel_based_dsnu&prnu_data&lfffc.txt";
    localparam AXI_SLAVE_SIM_INITIAL_ZERO = 0;

    // tables loaded from ../pic/
    logic [31:0]                                     dp_list          [0:SDP_NUM-1];
    logic [31:0]                                     column_dsnu_data [0:COLUMN_NUM_MAX-1];
    logic [31:0]                                     column_prnu_data [0:COLUMN_NUM_MAX-1];
    logic [31:0]                                     lf_ffc_data      [0:COE_NUM-1];
    logic [8:0]                                      GsGr_mem         [0:(3*(2**TABLE_PIXEL_WIDTH))-1];
    logic [TABLE_PIXEL_WIDTH-1:0]                    lut_value        [0:(2**TABLE_PIXEL_WIDTH)-1];
    logic [9:0]                                      lut_value_10     [0:(2**10)-1];
    logic [31:0]                                     lf_ffc_x_block_num_max;
    logic [31:0]                                     lf_ffc_y_block_num_max;
    logic [31:0]                                     lf_ffc_x_block_num_act;
    logic [31:0]                                     lf_ffc_y_block_num_act;

    // test pattern, replaces the ISP output
    logic                                            tsp_en            = TSP_EN;//1: test pattern out
    logic                                            tsp_trigger_mode  = 0  ;//1: trigger mode 0: continuous mode
    logic                                            tsp_trigger_pulse = 0  ;//rising edge: one frame in trigger mode
    logic [31:0]                                     tsp_line_blank    = 16 ;//unit: pixel clocks
    logic [31:0]                                     tsp_frame_blank   = 64 ;//unit: pixel clocks

    // case interface: the case module (../tb/tb_case/) reaches these by tb_isp_color_top.<name>
    string                                           tb_case_name      = TB_CASE;//case of this run, ASCII in the waveform
    event                                            case_cfg_start         ;//TB -> case: common registers written, write the case registers
    bit                                              case_cfg_done     = 0  ;//case -> TB: case registers written
    bit                                              case_checked      = 0  ;//case: its check runs
    int                                              case_err          = 0  ;//case: errors found
    longint                                          case_beats        = 0  ;//case: beats checked
    int                                              case_frames       = 0  ;//case: frames checked
    bit                                              case_pass         = 0  ;//set at the end: the case passed
    logic                                            first_frame_flag  = 0  ;//falling edge: the next input frame is the first frame
    logic [$clog2(SEQ_MAX_NUM):0]                    seq_num           = 1  ;//groups of the per-frame sequences

    // register access
    logic                                            wr_en           = 0  ;
    logic [AXI4_LITE_ADDR_WIDTH-1:0]                 wr_addr         = 0  ;
    logic [AXI4_LITE_DATA_WIDTH-1:0]                 wr_data         = 0  ;
    logic                                            wr_busy              ;
    logic                                            rd_en           = 0  ;
    logic [AXI4_LITE_ADDR_WIDTH-1:0]                 rd_addr         = 0  ;
    logic [AXI4_LITE_DATA_WIDTH-1:0]                 rd_data              ;
    logic                                            rd_valid             ;
    logic                                            rd_busy              ;
    logic                                            deploy_done     = 0  ;//registers written, the ISP and the source start

    // AXI4-Lite
    logic [AXI4_LITE_ADDR_WIDTH-1:0]                 axilite_awaddr       ;
    logic [2:0]                                      axilite_awprot       ;
    logic                                            axilite_awvalid      ;
    logic                                            axilite_awready      ;
    logic [AXI4_LITE_DATA_WIDTH-1:0]                 axilite_wdata        ;
    logic [3:0]                                      axilite_wstrb        ;
    logic                                            axilite_wvalid       ;
    logic                                            axilite_wready       ;
    logic [1:0]                                      axilite_bresp        ;
    logic                                            axilite_bvalid       ;
    logic                                            axilite_bready       ;
    logic [AXI4_LITE_ADDR_WIDTH-1:0]                 axilite_araddr       ;
    logic [2:0]                                      axilite_arprot       ;
    logic                                            axilite_arvalid      ;
    logic                                            axilite_arready      ;
    logic [AXI4_LITE_DATA_WIDTH-1:0]                 axilite_rdata        ;
    logic [1:0]                                      axilite_rresp        ;
    logic                                            axilite_rvalid       ;
    logic                                            axilite_rready       ;

    // AXI4 masters of the ISP -> 5 to 1 mux
    logic [4:0][31:0]                                mux_axi_araddr       ;
    logic [4:0][7:0]                                 mux_axi_arlen        ;
    logic [4:0][2:0]                                 mux_axi_arsize       ;
    logic [4:0][1:0]                                 mux_axi_arburst      ;
    logic [4:0][1:0]                                 mux_axi_arlock       ;
    logic [4:0][3:0]                                 mux_axi_arcache      ;
    logic [4:0][2:0]                                 mux_axi_arprot       ;
    logic [4:0][3:0]                                 mux_axi_arqos        ;
    logic [4:0]                                      mux_axi_arvalid      ;
    logic [4:0]                                      mux_axi_arready      ;
    logic [4:0][AXI_DATA_WIDTH-1:0]                  mux_axi_rdata        ;
    logic [4:0][1:0]                                 mux_axi_rresp        ;
    logic [4:0]                                      mux_axi_rlast        ;
    logic [4:0]                                      mux_axi_rvalid       ;
    logic [4:0]                                      mux_axi_rready       ;
    logic [4:0][31:0]                                mux_axi_awaddr       ;
    logic [4:0][7:0]                                 mux_axi_awlen        ;
    logic [4:0][2:0]                                 mux_axi_awsize       ;
    logic [4:0][1:0]                                 mux_axi_awburst      ;
    logic [4:0]                                      mux_axi_awlock       ;
    logic [4:0][3:0]                                 mux_axi_awcache      ;
    logic [4:0][2:0]                                 mux_axi_awprot       ;
    logic [4:0][3:0]                                 mux_axi_awqos        ;
    logic [4:0]                                      mux_axi_awvalid      ;
    logic [4:0]                                      mux_axi_awready      ;
    logic [4:0][AXI_DATA_WIDTH-1:0]                  mux_axi_wdata        ;
    logic [4:0][AXI_DATA_WIDTH/8-1:0]                mux_axi_wstrb        ;
    logic [4:0]                                      mux_axi_wlast        ;
    logic [4:0]                                      mux_axi_wvalid       ;
    logic [4:0]                                      mux_axi_wready       ;
    logic [4:0][1:0]                                 mux_axi_bresp        ;
    logic [4:0]                                      mux_axi_bvalid       ;
    logic [4:0]                                      mux_axi_bready       ;

    // mux -> DDR model
    logic [7:0]                                      ram_axi_awid         ;
    logic [AXI_AW-1:0]                               ram_axi_awaddr       ;
    logic [7:0]                                      ram_axi_awlen        ;
    logic [2:0]                                      ram_axi_awsize       ;
    logic [1:0]                                      ram_axi_awburst      ;
    logic                                            ram_axi_awlock       ;
    logic [3:0]                                      ram_axi_awcache      ;
    logic [2:0]                                      ram_axi_awprot       ;
    logic                                            ram_axi_awvalid      ;
    logic                                            ram_axi_awready      ;
    logic [AXI_DATA_WIDTH-1:0]                       ram_axi_wdata        ;
    logic [AXI_DATA_WIDTH/8-1:0]                     ram_axi_wstrb        ;
    logic                                            ram_axi_wlast        ;
    logic                                            ram_axi_wvalid       ;
    logic                                            ram_axi_wready       ;
    logic [7:0]                                      ram_axi_bid          ;
    logic [1:0]                                      ram_axi_bresp        ;
    logic                                            ram_axi_bvalid       ;
    logic                                            ram_axi_bready       ;
    logic [7:0]                                      ram_axi_arid         ;
    logic [AXI_AW-1:0]                               ram_axi_araddr       ;
    logic [7:0]                                      ram_axi_arlen        ;
    logic [2:0]                                      ram_axi_arsize       ;
    logic [1:0]                                      ram_axi_arburst      ;
    logic                                            ram_axi_arlock       ;
    logic [3:0]                                      ram_axi_arcache      ;
    logic [2:0]                                      ram_axi_arprot       ;
    logic                                            ram_axi_arvalid      ;
    logic                                            ram_axi_arready      ;
    logic [7:0]                                      ram_axi_rid          ;
    logic [AXI_DATA_WIDTH-1:0]                       ram_axi_rdata        ;
    logic [1:0]                                      ram_axi_rresp        ;
    logic                                            ram_axi_rlast        ;
    logic                                            ram_axi_rvalid       ;
    logic                                            ram_axi_rready       ;

    // DUT output -> axis_img_save
    logic [15:0]                                     isp_o_width          ;
    logic [15:0]                                     isp_o_height         ;
    logic                                            dut_axis_tvalid      ;
    logic                                            dut_axis_tready = 0  ;
    logic [PIXEL_TAP_NUM-1:0][OUT_PIXEL_WIDTH-1:0]   dut_axis_tdata       ;
    logic [PIXEL_TAP_NUM-1:0][SAVE_PIX_WIDTH-1:0]    save_axis_tdata      ;//pixels that are saved: low bits of the output
    logic [DUT_USER_WIDTH-1:0]                       dut_axis_tuser       ;

    initial begin
        foreach(dp_list[i]) dp_list[i] = 0;
        for(int i=0;i<2**10;i++) lut_value_10[i] = i;
        $readmemh("../pic/dpc/dp_ball_RGGB_list.txt"                , dp_list         );
        $readmemh("../pic/FFC/column/column_based_dsnu_data.txt"    , column_dsnu_data);
        $readmemh("../pic/FFC/column/column_based_prnu_data.txt"    , column_prnu_data);
        $readmemh("../pic/FFC/lf_ffc/lens_shading_coe_axil.txt"     , lf_ffc_data     );
        $readmemh("../pic/denoise/s=10,r=50,DECIMAL_BIT_NUM = 8,PIXEL_BIT_NUM = 16,Gs_mult_Gr.txt", GsGr_mem);
        $readmemh("../pic/lut/gamma_lut_8bit.txt"                   , lut_value       );
    end

    axi_lite_master #(
        .AXI4_LITE_ADDR_WIDTH  (AXI4_LITE_ADDR_WIDTH ),
        .AXI4_LITE_DATA_WIDTH  (AXI4_LITE_DATA_WIDTH )
    ) u_axi_lite_master (
        .i_axilite_clk         (pixel_clk            ),
        .i_axilite_rst_n       (pixel_rst_n          ),
        .i_wr_en               (wr_en                ),
        .i_wr_addr             (wr_addr              ),
        .i_wr_data             (wr_data              ),
        .o_wr_busy             (wr_busy              ),
        .i_rd_en               (rd_en                ),
        .i_rd_addr             (rd_addr              ),
        .o_rd_data             (rd_data              ),
        .o_rd_valid            (rd_valid             ),
        .o_rd_busy             (rd_busy              ),
        .o_m_axilite_awaddr    (axilite_awaddr       ),
        .o_m_axilite_awprot    (axilite_awprot       ),
        .o_m_axilite_awvalid   (axilite_awvalid      ),
        .i_m_axilite_awready   (axilite_awready      ),
        .o_m_axilite_wdata     (axilite_wdata        ),
        .o_m_axilite_wstrb     (axilite_wstrb        ),
        .o_m_axilite_wvalid    (axilite_wvalid       ),
        .i_m_axilite_wready    (axilite_wready       ),
        .i_m_axilite_bresp     (axilite_bresp        ),
        .i_m_axilite_bvalid    (axilite_bvalid       ),
        .o_m_axilite_bready    (axilite_bready       ),
        .o_m_axilite_araddr    (axilite_araddr       ),
        .o_m_axilite_arprot    (axilite_arprot       ),
        .o_m_axilite_arvalid   (axilite_arvalid      ),
        .i_m_axilite_arready   (axilite_arready      ),
        .i_m_axilite_rdata     (axilite_rdata        ),
        .i_m_axilite_rresp     (axilite_rresp        ),
        .i_m_axilite_rvalid    (axilite_rvalid       ),
        .o_m_axilite_rready    (axilite_rready       )
    );

    isp_color_top #(
        .DEVICE_VENDOR             (DEVICE_VENDOR        ),
        .DEVICE_SERIES             (DEVICE_SERIES        ),
        .PIXEL_WIDTH               (PIXEL_WIDTH          ),
        .PIXEL_TAP_NUM             (PIXEL_TAP_NUM        ),
        .PIXEL_CLK_FREQUENCE       (PIXEL_CLK_FREQUENCE  ),
        .PIXEL_AXIS_USER_WIDTH     (DUT_USER_WIDTH       ),
        .AXI4_LITE_ADDR_WIDTH      (AXI4_LITE_ADDR_WIDTH ),
        .AXI4_LITE_DATA_WIDTH      (AXI4_LITE_DATA_WIDTH ),
        .ADDR_WIDTH_AXI            (AXI_ADDR_WIDTH       ),
        .AXI_DATA_WIDTH            (AXI_DATA_WIDTH       ),
        .PIXEL_LINE_WIDTH_MAX      (PIXEL_LINE_WIDTH_MAX    ),
        .PIXEL_LINE_HEIGHT_MAX     (PIXEL_LINE_HEIGHT_MAX   ),
        .PIXEL_TYPE                (PIXEL_TYPE              ),
        .EN_BAYER_CBG              (EN_BAYER_CBG            ),
        .EN_BAYER_DPC              (EN_BAYER_DPC            ),
        .EN_BAYER_FFC              (EN_BAYER_FFC            ),
        .EN_BAYER_NR               (EN_BAYER_NR             ),
        .EN_BAYER_DG               (EN_BAYER_DG             ),
        .EN_BAYER_WB               (EN_BAYER_WB             ),
        .EN_BAYER_CCM              (EN_BAYER_CCM            ),
        .EN_BAYER_ROI              (EN_BAYER_ROI            ),
        .EN_BAYER_BN_DCM           (EN_BAYER_BN_DCM         ),
        .EN_BAYER_RVSX             (EN_BAYER_RVSX           ),
        .EN_BAYER_GMC              (EN_BAYER_GMC            ),
        .EN_BAYER_BC               (EN_BAYER_BC             ),
        .EN_BAYER_LUT              (EN_BAYER_LUT            ),
        .EN_STREAM_TO_BE_CONTINUE  (EN_STREAM_TO_BE_CONTINUE),
        .EN_DPC_STA                (EN_DPC_STA              ),
        .EN_DPC_DYN                (EN_DPC_DYN              ),
        .SDP_NUM                   (SDP_NUM                 ),
        .EN_PFFC                   (EN_PFFC                 ),
        .EN_CFFC                   (EN_CFFC                 ),
        .EN_LFFC                   (EN_LFFC                 ),
        .EN_LFFC_ON_CARD           (EN_LFFC_ON_CARD         ),
        .EN_STATISTIC              (EN_STATISTIC            ),
        .EN_LFFFC_AXIF_IF          (EN_LFFFC_AXIF_IF        ),
        .ACT_BLOCK_SIZE            (ACT_BLOCK_SIZE          ),
        .MAX_SEQUENCE_NUM          (MAX_SEQUENCE_NUM        ),
        .FFC_DSNU_START_ADDR       (0                       ),//addresses of the DDR model and its data file
        .FFC_PRNU_START_ADDR       (32'h1E_0000             ),
        .FFC_STA_START_ADDR        (32'h5A_0000             ),
        .EN_MEDF                   (EN_MEDF                 ),
        .EN_GF                     (EN_GF                   ),
        .EN_BF                     (EN_BF                   ),
        .EN_SP                     (EN_SP                   ),
        .EN_BAYER_ROI_X            (EN_BAYER_ROI_X          ),
        .EN_BAYER_ROI_Y            (EN_BAYER_ROI_Y          ),
        .EN_BN                     (EN_BN                   ),
        .BIN_OR_DEC_MAX_MODE       (BIN_OR_DEC_MAX_MODE     ),
        .EN_BAYER_WB_STA           (EN_BAYER_WB_STA         ),
        .EN_RGB_DMS                (EN_RGB_DMS              ),
        .DMS_PIXEL_WIDTH           (DMS_PIXEL_WIDTH         ),
        .EN_BAYER_CCM_3X3          (EN_BAYER_CCM_3X3        ),
        .SEQ_MAX_NUM               (SEQ_MAX_NUM             ),
        .EN_TEST_PATTERN           (1                       ),//test pattern out when TSP_EN = 1
        .OUT_PIXEL_WIDTH           (OUT_PIXEL_WIDTH      )
    ) u_isp_color_top (
        .i_pixel_clk               (pixel_clk            ),
        .i_pixel_rst_n             (deploy_done          ),
        .i_width                   (img_width            ),
        .i_x_start                 (0                    ),
        .i_height                  (img_height           ),
        .i_y_start                 (0                    ),
        .i_y_sensor_flip           (0                    ),
        .i_first_frame_flag        (first_frame_flag     ),
        .i_seq_num                 (seq_num              ),
        .i_seq_rst                 (1'b0                 ),
        .o_width                   (isp_o_width          ),
        .o_height                  (isp_o_height         ),
        .o_isp_en_info             (                     ),
        .i_tsp_en                  (tsp_en               ),
        .i_tsp_trigger_mode        (tsp_trigger_mode     ),
        .i_tsp_trigger_pulse       (tsp_trigger_pulse    ),
        .i_tsp_x_width             (img_width            ),
        .i_tsp_y_height            (img_height           ),
        .i_tsp_line_blank          (tsp_line_blank       ),
        .i_tsp_frame_blank         (tsp_frame_blank      ),
        .i_s_axis_tvalid           (src_axis_tvalid      ),
        .o_s_axis_tready           (src_axis_tready      ),
        .i_s_axis_tdata            (src_axis_tdata       ),
        .i_s_axis_tuser            ({{(DUT_USER_WIDTH-PIXEL_AXIS_USER_WIDTH){1'b0}}, src_axis_tuser}),
        .o_m_axis_tvalid           (dut_axis_tvalid      ),
        .i_m_axis_tready           (dut_axis_tready      ),
        .o_m_axis_tdata            (dut_axis_tdata       ),
        .o_m_axis_tuser            (dut_axis_tuser       ),
        .i_s_axilite_awaddr        ({12'b0, axilite_awaddr[19:0]}),
        .i_s_axilite_awvalid       (axilite_awvalid      ),
        .o_s_axilite_awready       (axilite_awready      ),
        .i_s_axilite_wdata         (axilite_wdata        ),
        .i_s_axilite_wvalid        (axilite_wvalid       ),
        .o_s_axilite_wready        (axilite_wready       ),
        .o_s_axilite_bresp         (axilite_bresp        ),
        .o_s_axilite_bvalid        (axilite_bvalid       ),
        .i_s_axilite_bready        (axilite_bready       ),
        .i_s_axilite_araddr        ({12'b0, axilite_araddr[19:0]}),
        .i_s_axilite_arvalid       (axilite_arvalid      ),
        .o_s_axilite_arready       (axilite_arready      ),
        .o_s_axilite_rdata         (axilite_rdata        ),
        .o_s_axilite_rresp         (axilite_rresp        ),
        .o_s_axilite_rvalid        (axilite_rvalid       ),
        .i_s_axilite_rready        (axilite_rready       ),
        .i_axi_clk                 (axi_clk              ),
        .i_axi_rst_n               (pixel_rst_n          ),
        .o_m_ffc_sta_axi_araddr    (mux_axi_araddr [0]   ),
        .o_m_ffc_sta_axi_arlen     (mux_axi_arlen  [0]   ),
        .o_m_ffc_sta_axi_arsize    (mux_axi_arsize [0]   ),
        .o_m_ffc_sta_axi_arburst   (mux_axi_arburst[0]   ),
        .o_m_ffc_sta_axi_arlock    (mux_axi_arlock [0]   ),
        .o_m_ffc_sta_axi_arcache   (mux_axi_arcache[0]   ),
        .o_m_ffc_sta_axi_arprot    (mux_axi_arprot [0]   ),
        .o_m_ffc_sta_axi_arqos     (mux_axi_arqos  [0]   ),
        .o_m_ffc_sta_axi_arvalid   (mux_axi_arvalid[0]   ),
        .i_m_ffc_sta_axi_arready   (mux_axi_arready[0]   ),
        .i_m_ffc_sta_axi_rdata     (mux_axi_rdata  [0]   ),
        .i_m_ffc_sta_axi_rresp     (mux_axi_rresp  [0]   ),
        .i_m_ffc_sta_axi_rlast     (mux_axi_rlast  [0]   ),
        .i_m_ffc_sta_axi_rvalid    (mux_axi_rvalid [0]   ),
        .o_m_ffc_sta_axi_rready    (mux_axi_rready [0]   ),
        .o_m_lfffc_dsnu_axi_araddr (mux_axi_araddr [1]   ),
        .o_m_lfffc_dsnu_axi_arlen  (mux_axi_arlen  [1]   ),
        .o_m_lfffc_dsnu_axi_arsize (mux_axi_arsize [1]   ),
        .o_m_lfffc_dsnu_axi_arburst(mux_axi_arburst[1]   ),
        .o_m_lfffc_dsnu_axi_arlock (mux_axi_arlock [1]   ),
        .o_m_lfffc_dsnu_axi_arcache(mux_axi_arcache[1]   ),
        .o_m_lfffc_dsnu_axi_arprot (mux_axi_arprot [1]   ),
        .o_m_lfffc_dsnu_axi_arqos  (mux_axi_arqos  [1]   ),
        .o_m_lfffc_dsnu_axi_arvalid(mux_axi_arvalid[1]   ),
        .i_m_lfffc_dsnu_axi_arready(mux_axi_arready[1]   ),
        .i_m_lfffc_dsnu_axi_rdata  (mux_axi_rdata  [1]   ),
        .i_m_lfffc_dsnu_axi_rresp  (mux_axi_rresp  [1]   ),
        .i_m_lfffc_dsnu_axi_rlast  (mux_axi_rlast  [1]   ),
        .i_m_lfffc_dsnu_axi_rvalid (mux_axi_rvalid [1]   ),
        .o_m_lfffc_dsnu_axi_rready (mux_axi_rready [1]   ),
        .o_m_ffc_prnu_axi_araddr   (mux_axi_araddr [2]   ),
        .o_m_ffc_prnu_axi_arlen    (mux_axi_arlen  [2]   ),
        .o_m_ffc_prnu_axi_arsize   (mux_axi_arsize [2]   ),
        .o_m_ffc_prnu_axi_arburst  (mux_axi_arburst[2]   ),
        .o_m_ffc_prnu_axi_arlock   (mux_axi_arlock [2]   ),
        .o_m_ffc_prnu_axi_arcache  (mux_axi_arcache[2]   ),
        .o_m_ffc_prnu_axi_arprot   (mux_axi_arprot [2]   ),
        .o_m_ffc_prnu_axi_arqos    (mux_axi_arqos  [2]   ),
        .o_m_ffc_prnu_axi_arvalid  (mux_axi_arvalid[2]   ),
        .i_m_ffc_prnu_axi_arready  (mux_axi_arready[2]   ),
        .i_m_ffc_prnu_axi_rdata    (mux_axi_rdata  [2]   ),
        .i_m_ffc_prnu_axi_rresp    (mux_axi_rresp  [2]   ),
        .i_m_ffc_prnu_axi_rlast    (mux_axi_rlast  [2]   ),
        .i_m_ffc_prnu_axi_rvalid   (mux_axi_rvalid [2]   ),
        .o_m_ffc_prnu_axi_rready   (mux_axi_rready [2]   ),
        .o_m_ffc_sta_axi_awaddr    (mux_axi_awaddr [0]   ),
        .o_m_ffc_sta_axi_awlen     (mux_axi_awlen  [0]   ),
        .o_m_ffc_sta_axi_awsize    (mux_axi_awsize [0]   ),
        .o_m_ffc_sta_axi_awburst   (mux_axi_awburst[0]   ),
        .o_m_ffc_sta_axi_awlock    (mux_axi_awlock [0]   ),
        .o_m_ffc_sta_axi_awcache   (mux_axi_awcache[0]   ),
        .o_m_ffc_sta_axi_awprot    (mux_axi_awprot [0]   ),
        .o_m_ffc_sta_axi_awqos     (mux_axi_awqos  [0]   ),
        .o_m_ffc_sta_axi_awvalid   (mux_axi_awvalid[0]   ),
        .i_m_ffc_sta_axi_awready   (mux_axi_awready[0]   ),
        .o_m_ffc_sta_axi_wdata     (mux_axi_wdata  [0]   ),
        .o_m_ffc_sta_axi_wstrb     (mux_axi_wstrb  [0]   ),
        .o_m_ffc_sta_axi_wlast     (mux_axi_wlast  [0]   ),
        .o_m_ffc_sta_axi_wvalid    (mux_axi_wvalid [0]   ),
        .i_m_ffc_sta_axi_wready    (mux_axi_wready [0]   ),
        .i_m_ffc_sta_axi_bresp     (mux_axi_bresp  [0]   ),
        .i_m_ffc_sta_axi_bvalid    (mux_axi_bvalid [0]   ),
        .o_m_ffc_sta_axi_bready    (mux_axi_bready [0]   ),
        .o_m1_ffc_sta_axi_awaddr   (mux_axi_awaddr [1]   ),
        .o_m1_ffc_sta_axi_awlen    (mux_axi_awlen  [1]   ),
        .o_m1_ffc_sta_axi_awsize   (mux_axi_awsize [1]   ),
        .o_m1_ffc_sta_axi_awburst  (mux_axi_awburst[1]   ),
        .o_m1_ffc_sta_axi_awlock   (mux_axi_awlock [1]   ),
        .o_m1_ffc_sta_axi_awcache  (mux_axi_awcache[1]   ),
        .o_m1_ffc_sta_axi_awprot   (mux_axi_awprot [1]   ),
        .o_m1_ffc_sta_axi_awqos    (mux_axi_awqos  [1]   ),
        .o_m1_ffc_sta_axi_awvalid  (mux_axi_awvalid[1]   ),
        .i_m1_ffc_sta_axi_awready  (mux_axi_awready[1]   ),
        .o_m1_ffc_sta_axi_wdata    (mux_axi_wdata  [1]   ),
        .o_m1_ffc_sta_axi_wstrb    (mux_axi_wstrb  [1]   ),
        .o_m1_ffc_sta_axi_wlast    (mux_axi_wlast  [1]   ),
        .o_m1_ffc_sta_axi_wvalid   (mux_axi_wvalid [1]   ),
        .i_m1_ffc_sta_axi_wready   (mux_axi_wready [1]   ),
        .i_m1_ffc_sta_axi_bresp    (mux_axi_bresp  [1]   ),
        .i_m1_ffc_sta_axi_bvalid   (mux_axi_bvalid [1]   ),
        .o_m1_ffc_sta_axi_bready   (mux_axi_bready [1]   )
    );

    //mux_axi_*id / *user and ram_axi_*qos / *user are not declared: implicit nets, as in tb_img_sim
    axi4_full_5mux1 #(
        .AXI_ADDR_WIDTH    (32                   ),
        .AXI_DATA_WIDTH    (AXI_DATA_WIDTH       ),
        .AXI_ID_WIDTH      (1                    ),
        .AXI_USER_WIDTH    (1                    )
    ) u_axi4_full_5mux1 (
        .i_axi_clk         (axi_clk              ),
        .i_axi_rst_n       (pixel_rst_n          ),
        .i_s_axi_awid      (mux_axi_awid         ),
        .i_s_axi_awaddr    (mux_axi_awaddr       ),
        .i_s_axi_awlen     (mux_axi_awlen        ),
        .i_s_axi_awsize    (mux_axi_awsize       ),
        .i_s_axi_awburst   (mux_axi_awburst      ),
        .i_s_axi_awlock    (mux_axi_awlock       ),
        .i_s_axi_awcache   (mux_axi_awcache      ),
        .i_s_axi_awprot    (mux_axi_awprot       ),
        .i_s_axi_awqos     (mux_axi_awqos        ),
        .i_s_axi_awuser    (mux_axi_awuser       ),
        .i_s_axi_awvalid   (mux_axi_awvalid      ),
        .o_s_axi_awready   (mux_axi_awready      ),
        .i_s_axi_wdata     (mux_axi_wdata        ),
        .i_s_axi_wstrb     (mux_axi_wstrb        ),
        .i_s_axi_wlast     (mux_axi_wlast        ),
        .i_s_axi_wuser     (mux_axi_wuser        ),
        .i_s_axi_wvalid    (mux_axi_wvalid       ),
        .o_s_axi_wready    (mux_axi_wready       ),
        .o_s_axi_bid       (mux_axi_bid          ),
        .o_s_axi_bresp     (mux_axi_bresp        ),
        .o_s_axi_buser     (mux_axi_buser        ),
        .o_s_axi_bvalid    (mux_axi_bvalid       ),
        .i_s_axi_bready    (mux_axi_bready       ),
        .i_s_axi_arid      (mux_axi_arid         ),
        .i_s_axi_araddr    (mux_axi_araddr       ),
        .i_s_axi_arlen     (mux_axi_arlen        ),
        .i_s_axi_arsize    (mux_axi_arsize       ),
        .i_s_axi_arburst   (mux_axi_arburst      ),
        .i_s_axi_arlock    (mux_axi_arlock       ),
        .i_s_axi_arcache   (mux_axi_arcache      ),
        .i_s_axi_arprot    (mux_axi_arprot       ),
        .i_s_axi_arqos     (mux_axi_arqos        ),
        .i_s_axi_aruser    (mux_axi_aruser       ),
        .i_s_axi_arvalid   (mux_axi_arvalid      ),
        .o_s_axi_arready   (mux_axi_arready      ),
        .o_s_axi_rid       (mux_axi_rid          ),
        .o_s_axi_rdata     (mux_axi_rdata        ),
        .o_s_axi_rresp     (mux_axi_rresp        ),
        .o_s_axi_rlast     (mux_axi_rlast        ),
        .o_s_axi_ruser     (mux_axi_ruser        ),
        .o_s_axi_rvalid    (mux_axi_rvalid       ),
        .i_s_axi_rready    (mux_axi_rready       ),
        .o_m_axi_awid      (ram_axi_awid         ),
        .o_m_axi_awaddr    (ram_axi_awaddr       ),
        .o_m_axi_awlen     (ram_axi_awlen        ),
        .o_m_axi_awsize    (ram_axi_awsize       ),
        .o_m_axi_awburst   (ram_axi_awburst      ),
        .o_m_axi_awlock    (ram_axi_awlock       ),
        .o_m_axi_awcache   (ram_axi_awcache      ),
        .o_m_axi_awprot    (ram_axi_awprot       ),
        .o_m_axi_awqos     (ram_axi_awqos        ),
        .o_m_axi_awuser    (ram_axi_awuser       ),
        .o_m_axi_awvalid   (ram_axi_awvalid      ),
        .i_m_axi_awready   (ram_axi_awready      ),
        .o_m_axi_wdata     (ram_axi_wdata        ),
        .o_m_axi_wstrb     (ram_axi_wstrb        ),
        .o_m_axi_wlast     (ram_axi_wlast        ),
        .o_m_axi_wuser     (ram_axi_wuser        ),
        .o_m_axi_wvalid    (ram_axi_wvalid       ),
        .i_m_axi_wready    (ram_axi_wready       ),
        .i_m_axi_bid       (ram_axi_bid          ),
        .i_m_axi_bresp     (ram_axi_bresp        ),
        .i_m_axi_buser     (ram_axi_buser        ),
        .i_m_axi_bvalid    (ram_axi_bvalid       ),
        .o_m_axi_bready    (ram_axi_bready       ),
        .o_m_axi_arid      (ram_axi_arid         ),
        .o_m_axi_araddr    (ram_axi_araddr       ),
        .o_m_axi_arlen     (ram_axi_arlen        ),
        .o_m_axi_arsize    (ram_axi_arsize       ),
        .o_m_axi_arburst   (ram_axi_arburst      ),
        .o_m_axi_arlock    (ram_axi_arlock       ),
        .o_m_axi_arcache   (ram_axi_arcache      ),
        .o_m_axi_arprot    (ram_axi_arprot       ),
        .o_m_axi_arqos     (ram_axi_arqos        ),
        .o_m_axi_aruser    (ram_axi_aruser       ),
        .o_m_axi_arvalid   (ram_axi_arvalid      ),
        .i_m_axi_arready   (ram_axi_arready      ),
        .i_m_axi_rid       (ram_axi_rid          ),
        .i_m_axi_rdata     (ram_axi_rdata        ),
        .i_m_axi_rresp     (ram_axi_rresp        ),
        .i_m_axi_rlast     (ram_axi_rlast        ),
        .i_m_axi_ruser     (ram_axi_ruser        ),
        .i_m_axi_rvalid    (ram_axi_rvalid       ),
        .o_m_axi_rready    (ram_axi_rready       )
    );

    axi_slave_sim_model #(
        .AXI_DATA_BYTE_NUM (AXI_SLAVE_SIM_BYTE_NUM    ),
        .AXI_DATA_WIDTH    (AXI_DATA_WIDTH            ),
        .AXI_ADDR_WIDTH    (AXI_AW                    ),
        .AXI_USER_WIDTH    (1                         ),
        .RAM_INITIAL_DATA  (AXI_SLAVE_SIM_INITIAL_DATA),
        .RAM_INITIAL_ZERO  (AXI_SLAVE_SIM_INITIAL_ZERO)
    ) u_axi_ram (
        .s_axi_aclk        (axi_clk              ),
        .s_axi_aresetn     (pixel_rst_n          ),
        .s_axi_awaddr      (ram_axi_awaddr       ),
        .s_axi_awlen       (ram_axi_awlen        ),
        .s_axi_awsize      (ram_axi_awsize       ),
        .s_axi_awburst     (ram_axi_awburst      ),
        .s_axi_awlock      (ram_axi_awlock       ),
        .s_axi_awcache     (ram_axi_awcache      ),
        .s_axi_awprot      (ram_axi_awprot       ),
        .s_axi_awvalid     (ram_axi_awvalid      ),
        .s_axi_awready     (ram_axi_awready      ),
        .s_axi_wdata       (ram_axi_wdata        ),
        .s_axi_wstrb       (ram_axi_wstrb        ),
        .s_axi_wlast       (ram_axi_wlast        ),
        .s_axi_wvalid      (ram_axi_wvalid       ),
        .s_axi_wready      (ram_axi_wready       ),
        .s_axi_bresp       (ram_axi_bresp        ),
        .s_axi_bvalid      (ram_axi_bvalid       ),
        .s_axi_bready      (ram_axi_bready       ),
        .s_axi_araddr      (ram_axi_araddr       ),
        .s_axi_arlen       (ram_axi_arlen        ),
        .s_axi_arsize      (ram_axi_arsize       ),
        .s_axi_arburst     (ram_axi_arburst      ),
        .s_axi_arlock      (ram_axi_arlock       ),
        .s_axi_arcache     (ram_axi_arcache      ),
        .s_axi_arprot      (ram_axi_arprot       ),
        .s_axi_arvalid     (ram_axi_arvalid      ),
        .s_axi_arready     (ram_axi_arready      ),
        .s_axi_rdata       (ram_axi_rdata        ),
        .s_axi_rresp       (ram_axi_rresp        ),
        .s_axi_rlast       (ram_axi_rlast        ),
        .s_axi_rvalid      (ram_axi_rvalid       ),
        .s_axi_rready      (ram_axi_rready       )
    );

    //--------------------------------------------------------------------------
    // register access over AXI4-Lite, everything driven on the rising edge
    //--------------------------------------------------------------------------
    task automatic REGISTER_WR(input logic [AXI4_LITE_ADDR_WIDTH-1:0] addr, input logic [AXI4_LITE_DATA_WIDTH-1:0] data);
        @ (posedge pixel_clk) wr_en <= 1'b0;
        @ (posedge pixel_clk) begin
            wr_en   <= 1'b1;
            wr_addr <= addr;
            wr_data <= data;
        end
        @ (posedge pixel_clk) wr_en <= 1'b0;
        repeat(2) @ (posedge pixel_clk);
        while(wr_busy) @ (posedge pixel_clk);
    endtask

    task automatic REGISTER_RD(input logic [AXI4_LITE_ADDR_WIDTH-1:0] addr);
        @ (posedge pixel_clk) rd_en <= 1'b0;
        @ (posedge pixel_clk) begin
            rd_en   <= 1'b1;
            rd_addr <= addr;
        end
        @ (posedge pixel_clk) rd_en <= 1'b0;
        repeat(2) @ (posedge pixel_clk);
        while(rd_busy) @ (posedge pixel_clk);
    endtask

    //register values of this test, then deploy_done starts the ISP and the source
    initial begin
        wait(pixel_rst_n);
        REGISTER_WR(ISP_REGA_by_roi_width , (ROI_WIDTH  == 0) ? img_width  : ROI_WIDTH );
        REGISTER_RD(ISP_REGA_by_roi_width );
        REGISTER_WR(ISP_REGA_by_roi_height, (ROI_HEIGHT == 0) ? img_height : ROI_HEIGHT);
        if(EN_BAYER_BN_DCM) begin
            REGISTER_WR(ISP_REGA_by_bin_or_dec_sel , BIN_OR_DEC_SEL );
            REGISTER_WR(ISP_REGA_by_bin_or_dec_mode, BIN_OR_DEC_MODE);
            REGISTER_WR(ISP_REGA_by_binning_r_shift, (BIN_OR_DEC_MODE > 0 && BIN_OR_DEC_SEL > 0) ? 2**BIN_OR_DEC_MODE : 0);
        end
        if(EN_BAYER_NR & EN_BF) begin
            for(int i=0;i<(2**CHANNEL_WIDTH)*3;i++)
                REGISTER_WR(ISP_REGA_by_bf_LUT_START_ADDR+(i*4), GsGr_mem[i]);
            REGISTER_RD(ISP_REGA_by_bf_LUT_START_ADDR+(4*4));
            REGISTER_WR(ISP_REGA_by_filter_sel, 3);
        end
        if(EN_BAYER_NR & EN_MEDF)
            REGISTER_WR(ISP_REGA_by_filter_sel, 1);
        if(EN_BAYER_NR & EN_GF)
            REGISTER_WR(ISP_REGA_by_filter_sel, 2);
        if(EN_BAYER_NR & EN_SP)
            REGISTER_WR(ISP_REGA_by_sp_weight, 3);
        if(EN_BAYER_FFC & (EN_CFFC | EN_PFFC)) begin
            REGISTER_WR(ISP_REGA_by_pffc_sta_fra_num, FRAME_NUM);
            REGISTER_WR(ISP_REGA_by_pffc_sta_start  , 0);
            if(EN_CFFC) begin
                for(int i=0;i<img_width;i++)
                    REGISTER_WR(ISP_REGA_by_cffc_dsnu_LUT_START_ADDR+(i*4), column_dsnu_data[i]);
                REGISTER_RD(ISP_REGA_by_cffc_dsnu_LUT_START_ADDR+(4*4));
                for(int i=0;i<img_width;i++)
                    REGISTER_WR(ISP_REGA_by_cffc_prnu_LUT_START_ADDR+(i*4), column_prnu_data[i]);
                REGISTER_RD(ISP_REGA_by_cffc_prnu_LUT_START_ADDR+(4*4));
            end
        end
        if(EN_BAYER_FFC & EN_LFFC_ON_CARD) begin
            REGISTER_RD(ISP_REGA_by_lf_ffc_x_block_num_max); lf_ffc_x_block_num_max = rd_data;
            REGISTER_RD(ISP_REGA_by_lf_ffc_y_block_num_max); lf_ffc_y_block_num_max = rd_data;
            REGISTER_RD(ISP_REGA_by_lf_ffc_x_block_num_act); lf_ffc_x_block_num_act = rd_data;
            REGISTER_RD(ISP_REGA_by_lf_ffc_y_block_num_act); lf_ffc_y_block_num_act = rd_data;
        end
        REGISTER_WR(ISP_REGA_by_lffc_LUT_SEQ_ADDR   , 32'h00_0000);
        REGISTER_WR(ISP_REGA_by_lf_ffc_seq_max_num  , 1);
        REGISTER_RD(ISP_REGA_by_lf_ffc_seq_max_num  );
        REGISTER_RD(ISP_REGA_by_lffc_LUT_SEQ_ADDR   );
        REGISTER_WR(ISP_REGA_by_lf_ffc_sta_once     , 1);
        if(EN_BAYER_DPC & EN_DPC_STA) begin
            REGISTER_WR(ISP_REGA_by_dpc_en, 3'b100);
            while(u_isp_color_top.by_dpc_tabe_clc_en != 0) @ (posedge pixel_clk);
            repeat(2) begin
                repeat(100) @ (posedge pixel_clk);
                for(int j=0;j<SDP_NUM;j++)
                    REGISTER_WR(ISP_REGA_by_dpc_LUT_START_ADDR+(j*4), dp_list[j]);
                REGISTER_RD(ISP_REGA_by_dpc_LUT_START_ADDR);
            end
        end
        if(EN_BAYER_DPC & EN_DPC_DYN)
            REGISTER_WR(ISP_REGA_by_dpc_dyn_threshold, 35);
        if(EN_BAYER_WB) begin
            REGISTER_WR(ISP_REGA_by_wb_transform_en               , 0   );
            for(int g=0;g<SEQ_MAX_NUM;g++) begin
                REGISTER_WR(ISP_REGA_by_wb_balance_ratio_r+g*'h10 , 4096);
                REGISTER_WR(ISP_REGA_by_wb_balance_ratio_g+g*'h10 , 4096);
                REGISTER_WR(ISP_REGA_by_wb_balance_ratio_b+g*'h10 , 4096);
                REGISTER_WR(ISP_REGA_by_wb_transform_en           , 2'b10);//commit group g
            end
            REGISTER_WR(ISP_REGA_by_wb_bayer_mode                 , BAYER_FMT);//0: rggb 1: grbg 2: bggr 3: gbrg
            REGISTER_WR(ISP_REGA_by_wb_threshold_value_min        , 0   );
            REGISTER_WR(ISP_REGA_by_wb_threshold_value_max        , 255 );
            REGISTER_WR(ISP_REGA_by_wb_color_deviation_percentage , 256 );
            REGISTER_WR(ISP_REGA_by_wb_roi_x                      , 0   );
            REGISTER_WR(ISP_REGA_by_wb_roi_x_width                , img_width );
            REGISTER_WR(ISP_REGA_by_wb_roi_y                      , 0   );
            REGISTER_WR(ISP_REGA_by_wb_roi_y_height               , img_height);
            REGISTER_WR(ISP_REGA_by_wb_wb_update_out              , 1   );
        end
        if(EN_BAYER_CCM) begin
            REGISTER_WR(ISP_REGA_by_wb_bayer_mode  , BAYER_FMT);
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc1  , 4096 );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc2  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc3  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc4  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc5  , 4096 );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc6  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc7  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc8  , 0    );
            REGISTER_WR(ISP_REGA_by_ccm_ratio_cc9  , 4096 );
        end
        if(EN_BAYER_GMC && CHANNEL_WIDTH <= 10) begin
            for(int i=0;i<2**CHANNEL_WIDTH;i++)
                REGISTER_WR(ISP_REGA_by_lut_LUT_START_ADDR+(i*4), lut_value[i]);
            REGISTER_RD(ISP_REGA_by_lut_LUT_START_ADDR+(200*4));
        end
        for(int i=0;i<2**10-1;i++)
            REGISTER_WR(ISP_REGA_by_lut_LUT_START_ADDR+(i*4), lut_value_10[i+1]*(2**16)+lut_value_10[i]);
        REGISTER_WR(ISP_REGA_by_lut_LUT_START_ADDR+(4*1024-4), lut_value_10[1023]*(2**16)+lut_value_10[1023]);
        REGISTER_RD(ISP_REGA_by_lut_LUT_START_ADDR+(200*4));
        REGISTER_WR(ISP_REGA_by_dig_coe0       , 4096  );
        REGISTER_WR(ISP_REGA_by_dig_coe1       , 8192  );
        REGISTER_WR(ISP_REGA_by_dig_coe2       , 2048  );
        REGISTER_WR(ISP_REGA_by_dig_coe3       , 4096  );
        REGISTER_WR(ISP_REGA_by_dig_en         , 1     );
        REGISTER_WR(ISP_REGA_by_reverse_x_en   , 1     );
        REGISTER_WR(ISP_REGA_by_gamma_en       , 1     );
        REGISTER_WR(ISP_REGA_by_ccm_en         , 1     );
        REGISTER_WR(ISP_REGA_by_wb_transform_en, 2'b11 );
        REGISTER_WR(ISP_REGA_by_dpc_en         , 3'b011);
        REGISTER_WR(ISP_REGA_by_lf_ffc_en      , 0     );
        REGISTER_WR(ISP_REGA_by_pffc_dsnu_en   , 0     );
        REGISTER_WR(ISP_REGA_by_pffc_prnu_en   , 0     );
        REGISTER_WR(ISP_REGA_by_dsnu_en        , 0     );
        REGISTER_WR(ISP_REGA_by_prnu_en        , 0     );
        REGISTER_WR(ISP_REGA_by_lut_en         , 1'b1  );
        REGISTER_WR(ISP_REGA_by_cbg_gain_en    , 1'b1  );
        REGISTER_WR(ISP_REGA_by_cbg_gain       , 8192  );
        REGISTER_WR(ISP_REGA_by_dms_en         , TSP_FMT     );//demosaic / test pattern format, fixed for the run
        REGISTER_WR(ISP_REGA_by_rgb_type       , TSP_RGB_TYPE);
        if(EN_RGB_DMS)
            REGISTER_WR(ISP_REGA_by_wb_bayer_mode, BAYER_FMT );
        if(TB_CASE != "") begin                                  //case registers
            -> case_cfg_start;
            wait(case_cfg_done);
        end
        repeat(100) @ (posedge pixel_clk);
        deploy_done <= 1'b1;
        REGISTER_RD(ISP_REGA_by_lut_en);
        //from the last frame on: pixel based DSNU on
        while(u_img_save.frames < FRAME_NUM-1) @ (posedge pixel_clk);
        repeat(100) @ (posedge pixel_clk);
        REGISTER_WR(ISP_REGA_by_pffc_dsnu_en, 1);
    end

    //--------------------------------------------------------------------------
    // tready of the DUT output: continuous for the first CONT_FRAME frames, then random
    //--------------------------------------------------------------------------
    always @ (posedge pixel_clk) begin
        dut_axis_tready <= (u_img_save.frames < CONT_FRAME) ? 1'b1 : 1'($urandom);
    end

    //--------------------------------------------------------------------------
    // case chosen by TB_CASE, one file per case in ../tb/tb_case/; a new case adds one line here
    //--------------------------------------------------------------------------
    generate
        if(TB_CASE == "DG_SEQ") begin : GEN_CASE
            tb_case_dg_seq #(.PIXEL_WIDTH(PIXEL_WIDTH), .PIXEL_TAP_NUM(PIXEL_TAP_NUM), .DUT_USER_WIDTH(DUT_USER_WIDTH), .EN_BAYER_DG(EN_BAYER_DG)) u_case ();
        end
        else if(TB_CASE == "CCM_DMS") begin : GEN_CASE
            tb_case_ccm_dms #(.PIXEL_WIDTH(PIXEL_WIDTH), .PIXEL_TAP_NUM(PIXEL_TAP_NUM), .DMS_PIXEL_WIDTH(DMS_PIXEL_WIDTH), .BAYER_FMT(BAYER_FMT),
                              .EN_BAYER_CCM(EN_BAYER_CCM), .EN_RGB_DMS(EN_RGB_DMS), .EN_BAYER_CCM_3X3(EN_BAYER_CCM_3X3)) u_case ();
        end
        else if(TB_CASE != "") begin : GEN_CASE
            initial $fatal(1, "unknown TB_CASE \"%s\", cases: DG_SEQ, CCM_DMS", TB_CASE);
        end
    endgenerate

    //--------------------------------------------------------------------------
    // output images: the ISP output, and every enabled stage inside the ISP
    //--------------------------------------------------------------------------
    always_comb begin
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            save_axis_tdata[i] = dut_axis_tdata[i][SAVE_PIX_WIDTH-1:0];
        end
    end

    axis_img_save #(
        .PIXEL_WIDTH           (SAVE_PIX_WIDTH       ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (DUT_USER_WIDTH       ),
        .CHANNEL_NUM           (OUT_CHANNEL_NUM      ),
        .R_LOW                 (TSP_RGB_TYPE == 0    ),//RGB8: R in the low bits
        .FRAME_NUM             (FRAME_NUM            )
    ) u_img_save (
        .i_pixel_clk           (pixel_clk            ),
        .i_pixel_rst_n         (pixel_rst_n          ),
        .i_s_axis_tvalid       (dut_axis_tvalid      ),
        .i_s_axis_tready       (dut_axis_tready      ),
        .i_s_axis_tdata        (save_axis_tdata      ),
        .i_s_axis_tuser        (dut_axis_tuser       )
    );

    //one stage inside the ISP: generate condition, file name (../pic/out/<NAME>_f<n>.bmp), valid / ready / data / user;
    //a stage that is enabled must deliver FRAME_NUM frames, else the simulation does not stop
    `define TB_SAVE_STAGE(EN, NAME, VALID, READY, DATA, USER)                     \
    if(EN) begin : GEN_SAVE_``NAME                                                \
        axis_img_save #(                                                          \
            .PIXEL_WIDTH           (PIXEL_WIDTH          ),                       \
            .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),                       \
            .PIXEL_AXIS_USER_WIDTH (DUT_USER_WIDTH       ),                       \
            .CHANNEL_NUM           (CHANNEL_NUM          ),                       \
            .FRAME_NUM             (FRAME_NUM            )                        \
        ) u_img_save (                                                            \
            .i_pixel_clk           (pixel_clk            ),                       \
            .i_pixel_rst_n         (pixel_rst_n          ),                       \
            .i_s_axis_tvalid       (VALID                ),                       \
            .i_s_axis_tready       (READY                ),                       \
            .i_s_axis_tdata        (DATA                 ),                       \
            .i_s_axis_tuser        (USER                 )                        \
        );                                                                        \
        initial begin                                                             \
            wait(pixel_rst_n);                                                    \
            u_img_save.save_prefix = {out_dir, "/", `"NAME`"};                    \
        end                                                                       \
    end

    generate
        `TB_SAVE_STAGE(1, roi,
            u_isp_color_top.by_roi_tvalid, u_isp_color_top.by_roi_tready, u_isp_color_top.by_roi_tdata, u_isp_color_top.by_roi_tuser)
        `TB_SAVE_STAGE(EN_BAYER_BN_DCM, bn_dcm,
            u_isp_color_top.by_bn_dcm_tvalid, u_isp_color_top.by_bn_dcm_tready, u_isp_color_top.by_bn_dcm_tdata, u_isp_color_top.by_bn_dcm_tuser)
        `TB_SAVE_STAGE(EN_BAYER_BC, bc,
            u_isp_color_top.by_bc_tvalid, u_isp_color_top.by_bc_tready, u_isp_color_top.by_bc_tdata, u_isp_color_top.by_bc_tuser)
        `TB_SAVE_STAGE(EN_BAYER_LUT, lut,
            u_isp_color_top.by_lut_tvalid, u_isp_color_top.by_lut_tready, u_isp_color_top.by_lut_tdata, u_isp_color_top.by_lut_tuser)
        `TB_SAVE_STAGE(EN_BAYER_NR & (EN_MEDF | EN_GF | EN_BF), nr_filter,
            u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.bf_axis_tvalid, u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.o_s_axis_tready,
            u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.bf_axis_tdata,  u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.bf_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_NR & EN_SP, nr_sharpness,
            u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.sp_axis_tvalid, u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.o_s_axis_tready,
            u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.sp_axis_tdata,  u_isp_color_top.MD_BAYER_NR_MONO.u_NR_TOP.sp_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & EN_PFFC, pffc_dsnu,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_dsnu.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_dsnu.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_dsnu.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_dsnu.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & EN_PFFC, pffc_prnu,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_prnu.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_prnu.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_prnu.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.PFFC_MODULE.u_pixel_based_FFC.u_pixel_based_prnu.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & EN_CFFC & (EN_PFFC == 0), cffc_dsnu,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_dsnu.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_dsnu.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_dsnu.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_dsnu.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & EN_CFFC & (EN_PFFC == 0), cffc_prnu,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_prnu.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_prnu.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_prnu.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.CFFC_MODULE.u_column_based_FFC.u_column_based_prnu.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & EN_LFFC, lffc,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_MODULE.u_low_frequency_FFC.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_MODULE.u_low_frequency_FFC.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_MODULE.u_low_frequency_FFC.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_MODULE.u_low_frequency_FFC.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_FFC & ~EN_LFFC & EN_LFFC_ON_CARD, lffc_on_card,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_ON_CARD_MODULE.u_low_frequency_FFC.o_m_axis_tvalid,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_ON_CARD_MODULE.u_low_frequency_FFC.i_m_axis_tready,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_ON_CARD_MODULE.u_low_frequency_FFC.o_m_axis_tdata,
            u_isp_color_top.MD_BAYER_FFC.u_FFC_TOP.LF_ON_CARD_MODULE.u_low_frequency_FFC.o_m_axis_tuser)
        `TB_SAVE_STAGE(EN_BAYER_DPC & (EN_DPC_STA | EN_DPC_DYN), dpc,
            u_isp_color_top.by_dpc_tvalid, u_isp_color_top.by_dpc_tready, u_isp_color_top.by_dpc_tdata, u_isp_color_top.by_dpc_tuser)
        `TB_SAVE_STAGE(EN_BAYER_WB, wb,
            u_isp_color_top.by_wb_tvalid, u_isp_color_top.by_wb_tready, u_isp_color_top.by_wb_tdata, u_isp_color_top.by_wb_tuser)
        `TB_SAVE_STAGE(EN_BAYER_DG, dg,
            u_isp_color_top.by_dg_tvalid, u_isp_color_top.by_dg_tready, u_isp_color_top.by_dg_tdata, u_isp_color_top.by_dg_tuser)
        `TB_SAVE_STAGE(EN_BAYER_CCM, ccm,
            u_isp_color_top.by_ccm_tvalid, u_isp_color_top.by_ccm_tready, u_isp_color_top.by_ccm_tdata, u_isp_color_top.by_ccm_tuser)
    endgenerate

    //--------------------------------------------------------------------------
    // read the image, write the registers, send FRAME_NUM frames, stop when every axis_img_save is done
    //--------------------------------------------------------------------------
    initial begin
        void'($value$plusargs("IMG=%s"    , img_file));
        void'($value$plusargs("OUT_DIR=%s", out_dir ));
        if(img.read(img_file) != 0)
            $fatal(1, "cannot read %s", img_file);
        if(img.width % PIXEL_TAP_NUM != 0)
            $fatal(1, "image width %0d is not a multiple of PIXEL_TAP_NUM %0d", img.width, PIXEL_TAP_NUM);
        if(img.width > COLUMN_NUM_MAX)
            $fatal(1, "image width %0d is larger than COLUMN_NUM_MAX %0d", img.width, COLUMN_NUM_MAX);
        u_img_save.save_prefix = {out_dir, "/isp_out"};
        repeat(10) @ (posedge pixel_clk);
        img_width   <= img.width;
        img_height  <= img.height;
        pixel_rst_n <= 1'b1;
        while(!deploy_done) @ (posedge pixel_clk);             //registers written
        repeat(10) @ (posedge pixel_clk);
        fork begin                                                //frames go on until every axis_img_save is done
            automatic int f = 0;
            forever begin
                u_img_source.send_frame(img, f >= CONT_FRAME, LINE_GAP, FRAME_GAP);
                f++;
            end
        end join_none
        wait(save_done == save_num);                              //every axis_img_save has saved its frames
        repeat(100) @ (posedge pixel_clk);
        $display("> Simulate Done: %0d frames, %0d saved streams, output in %s", FRAME_NUM, save_num, out_dir);
        if(TB_CASE != "") begin
            case_pass = case_checked && case_err == 0 && case_beats > 0;
            $display("> CASE %s: %0d frames, %0d beats, %0d errors, %s",
                     TB_CASE, case_frames, case_beats, case_err, case_pass ? "PASS" : "FAIL");
        end
        test_complete = 1;
        $stop;
    end

    //////////////debug///////////////////

endmodule
