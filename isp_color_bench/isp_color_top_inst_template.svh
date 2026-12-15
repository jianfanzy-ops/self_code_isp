//isp_color_top instance template: copy it, keep the parameters you need, connect the ports.
//Every switch (EN_*) defaults to 0 in isp_color_top: set to 1 only the stages you use.
//The values below are the defaults of isp_color_top.
//Not a source file: tb_run.do compiles *.sv / *.v only.

isp_color_top #(
    .DEVICE_VENDOR                ("Xilinx"                                ),//Anlu,Altera,Xilinx
    .DEVICE_SERIES                ("UltraScale"                            ),//Xilinx: UltraScale, UltraScale+
    .PIXEL_WIDTH                  (10                                      ),
    .PIXEL_TAP_NUM                (4                                       ),
    .PIXEL_CLK_FREQUENCE          (100_000_000                             ),//not used
    .PIXEL_AXIS_USER_WIDTH        (7                                       ),//>= `ISP_USER_WIDTH_MIN (define_isp.sv): [3:0] SOF SOL EOL EOF, ISP flags, higher bits passed to the output
    .AXI4_LITE_ADDR_WIDTH         (32                                      ),
    .AXI4_LITE_DATA_WIDTH         (32                                      ),
    .ADDR_WIDTH_AXI               (32                                      ),
    .AXI_DATA_WIDTH               (256                                     ),
    //settings that may differ between ISPs
    .PIXEL_LINE_WIDTH_MAX         (640                                     ),//unit: pixels
    .PIXEL_LINE_HEIGHT_MAX        (480                                     ),//unit: lines
    .PIXEL_TYPE                   ("BAYER"                                 ),//"MONO","BAYER"
    //module switches
    .EN_BAYER_CBG                 (0                                       ),//0;
    .EN_BAYER_DPC                 (0                                       ),//1;
    .EN_BAYER_FFC                 (0                                       ),//1;
    .EN_BAYER_NR                  (0                                       ),//0;
    .EN_BAYER_DG                  (0                                       ),//1;
    .EN_BAYER_WB                  (0                                       ),//1;
    .EN_BAYER_CCM                 (0                                       ),//1;
    .EN_BAYER_ROI                 (0                                       ),//1;
    .EN_BAYER_BN_DCM              (0                                       ),//1;
    .EN_BAYER_RVSX                (0                                       ),//1;
    .EN_BAYER_GMC                 (0                                       ),//1;
    .EN_BAYER_BC                  (0                                       ),//1;
    .EN_BAYER_LUT                 (0                                       ),//1;
    //EN_STREAM_TO_BE_CONTINUE
    .EN_STREAM_TO_BE_CONTINUE     (0                                       ),
    //EN_BAYER_DPC
    .EN_DPC_STA                   (0                                       ),
    .EN_DPC_DYN                   (0                                       ),
    .SDP_NUM                      (1024                                    ),
    //EN_BAYER_FFC
    .EN_PFFC                      (0                                       ),
    .EN_CFFC                      (0                                       ),
    .EN_LFFC                      (0                                       ),
    .EN_LFFC_ON_CARD              (0                                       ),
    .EN_STATISTIC                 (0                                       ),
    .EN_LFFFC_AXIF_IF             (0                                       ),
    .ACT_BLOCK_SIZE               (128                                     ),
    .MAX_SEQUENCE_NUM             (2000                                    ),
    .FFC_DSNU_START_ADDR          (32'h1800_0000                           ),//DDR byte address of the pixel based DSNU table
    .FFC_PRNU_START_ADDR          (32'h2000_0000                           ),//DDR byte address of the pixel based PRNU table
    .FFC_STA_START_ADDR           (32'h3000_0000                           ),//DDR byte address of the pixel based statistic
    //EN_BAYER_NR
    .EN_MEDF                      (0                                       ),
    .EN_GF                        (0                                       ),
    .EN_BF                        (0                                       ),
    .EN_SP                        (0                                       ),
    //EN_BAYER_DG
    .BAYER_DG_DECIMAL_WIDTH       (12                                      ),
    //EN_BAYER_ROI
    .EN_BAYER_ROI_X               (0                                       ),
    .EN_BAYER_ROI_Y               (0                                       ),
    //EN_BAYER_BN_DCM
    .EN_BN                        (0                                       ),
    .BIN_OR_DEC_MAX_MODE          ("4x4"                                   ),
    //EN_BAYER_WB
    .EN_BAYER_WB_STA              (0                                       ),
    .BAYER_WB_STA_PIXEL_WIDTH     (8                                       ),//<= PIXEL_WIDTH
    .BAYER_WB_WDECIMALS_WIDTH     (12                                      ),//<  12
    //EN_BAYER_CCM
    .BAYER_CCM_DECIMAIL_WIDTH     (12                                      ),
    .BAYER_CCM_INTEGER_WIDTH      (4                                       ),
    //EN_BAYER_BC
    .BC_WIDTH                     (7                                       ),
    .BC_DECIMAL_WIDTH             (5                                       ),
    //EN_RGB_DMS
    .EN_RGB_DMS                   (0                                       ),
    .DMS_PIXEL_WIDTH              (8                                       ),//bits per channel for demosaic interpolation
    .EN_BAYER_CCM_3X3             (0                                       ),//1 (with EN_BAYER_CCM, EN_RGB_DMS): the demosaic takes the corrected 3x3 window of the CCM
    //RGB / YUV / output stages, not used yet
    .EN_RGB_CCM                   (0                                       ),
    .EN_RGB_LUT                   (0                                       ),
    .EN_YUV_R2Y                   (0                                       ),
    .EN_YUV_NR                    (0                                       ),
    .EN_YUV_EE                    (0                                       ),
    .EN_YUV_BC                    (0                                       ),
    .EN_YUV_Y_LUT                 (0                                       ),
    .EN_YUV_HS                    (0                                       ),
    .EN_OUT_SELE                  (0                                       ),
    .EN_OUT_CSC                   (0                                       ),
    //global
    .SEQ_MAX_NUM                  (32                                      ),
    //test pattern and output
    .EN_TEST_PATTERN              (0                                       ),//1: test pattern can replace the ISP output
    .OUT_PIXEL_WIDTH              (24                                      ) //bits per output pixel, >= PIXEL_WIDTH and 24: mono in the low PIXEL_WIDTH bits, RGB8: R in [7:0] (PFNC), BGR8: B in [7:0]
) u_isp_color_top (
    .i_pixel_clk                  (i_pixel_clk                             ),
    .i_pixel_rst_n                (i_pixel_rst_n                           ),
    .i_width                      (i_width                                 ),
    .i_x_start                    (i_x_start                               ),
    .i_height                     (i_height                                ),
    .i_y_start                    (i_y_start                               ),
    .i_y_sensor_flip              (i_y_sensor_flip                         ),
    .i_first_frame_flag           (i_first_frame_flag                      ),
    .i_seq_rst                    (i_seq_rst                               ),
    .i_seq_num                    (i_seq_num                               ),//1 to SEQ_MAX_NUM, 0 taken as 1
    .o_width                      (o_width                                 ),
    .o_height                     (o_height                                ),
    .o_isp_en_info                (o_isp_en_info                           ),
    .i_tsp_en                     (i_tsp_en                                ),//1: test pattern out, ISP output dropped
    .i_tsp_trigger_mode           (i_tsp_trigger_mode                      ),//1: trigger mode 0: continuous mode
    .i_tsp_trigger_pulse          (i_tsp_trigger_pulse                     ),//rising edge outputs one frame in trigger mode
    .i_tsp_x_width                (i_tsp_x_width                           ),
    .i_tsp_y_height               (i_tsp_y_height                          ),
    .i_tsp_line_blank             (i_tsp_line_blank                        ),//unit: i_pixel_clk
    .i_tsp_frame_blank            (i_tsp_frame_blank                       ),//unit: i_pixel_clk
    .i_s_axis_tvalid              (i_s_axis_tvalid                         ),
    .o_s_axis_tready              (o_s_axis_tready                         ),
    .i_s_axis_tdata               (i_s_axis_tdata                          ),
    .i_s_axis_tuser               (i_s_axis_tuser                          ),
    .o_m_axis_tvalid              (o_m_axis_tvalid                         ),
    .i_m_axis_tready              (i_m_axis_tready                         ),
    .o_m_axis_tdata               (o_m_axis_tdata                          ),
    .o_m_axis_tuser               (o_m_axis_tuser                          ),
    .i_s_axilite_awaddr           (i_s_axilite_awaddr                      ),
    .i_s_axilite_awvalid          (i_s_axilite_awvalid                     ),
    .o_s_axilite_awready          (o_s_axilite_awready                     ),
    .i_s_axilite_wdata            (i_s_axilite_wdata                       ),
    .i_s_axilite_wvalid           (i_s_axilite_wvalid                      ),
    .o_s_axilite_wready           (o_s_axilite_wready                      ),
    .o_s_axilite_bresp            (o_s_axilite_bresp                       ),
    .o_s_axilite_bvalid           (o_s_axilite_bvalid                      ),
    .i_s_axilite_bready           (i_s_axilite_bready                      ),
    .i_s_axilite_araddr           (i_s_axilite_araddr                      ),
    .i_s_axilite_arvalid          (i_s_axilite_arvalid                     ),
    .o_s_axilite_arready          (o_s_axilite_arready                     ),
    .o_s_axilite_rdata            (o_s_axilite_rdata                       ),
    .o_s_axilite_rresp            (o_s_axilite_rresp                       ),
    .o_s_axilite_rvalid           (o_s_axilite_rvalid                      ),
    .i_s_axilite_rready           (i_s_axilite_rready                      ),
    .i_axi_clk                    (i_axi_clk                               ),
    .i_axi_rst_n                  (i_axi_rst_n                             ),
    .o_m_ffc_sta_axi_araddr       (o_m_ffc_sta_axi_araddr                  ),
    .o_m_ffc_sta_axi_arlen        (o_m_ffc_sta_axi_arlen                   ),
    .o_m_ffc_sta_axi_arsize       (o_m_ffc_sta_axi_arsize                  ),
    .o_m_ffc_sta_axi_arburst      (o_m_ffc_sta_axi_arburst                 ),
    .o_m_ffc_sta_axi_arlock       (o_m_ffc_sta_axi_arlock                  ),
    .o_m_ffc_sta_axi_arcache      (o_m_ffc_sta_axi_arcache                 ),
    .o_m_ffc_sta_axi_arprot       (o_m_ffc_sta_axi_arprot                  ),
    .o_m_ffc_sta_axi_arqos        (o_m_ffc_sta_axi_arqos                   ),
    .o_m_ffc_sta_axi_arvalid      (o_m_ffc_sta_axi_arvalid                 ),
    .i_m_ffc_sta_axi_arready      (i_m_ffc_sta_axi_arready                 ),
    .i_m_ffc_sta_axi_rdata        (i_m_ffc_sta_axi_rdata                   ),
    .i_m_ffc_sta_axi_rresp        (i_m_ffc_sta_axi_rresp                   ),
    .i_m_ffc_sta_axi_rlast        (i_m_ffc_sta_axi_rlast                   ),
    .i_m_ffc_sta_axi_rvalid       (i_m_ffc_sta_axi_rvalid                  ),
    .o_m_ffc_sta_axi_rready       (o_m_ffc_sta_axi_rready                  ),
    .o_m_lfffc_dsnu_axi_araddr    (o_m_lfffc_dsnu_axi_araddr               ),
    .o_m_lfffc_dsnu_axi_arlen     (o_m_lfffc_dsnu_axi_arlen                ),
    .o_m_lfffc_dsnu_axi_arsize    (o_m_lfffc_dsnu_axi_arsize               ),
    .o_m_lfffc_dsnu_axi_arburst   (o_m_lfffc_dsnu_axi_arburst              ),
    .o_m_lfffc_dsnu_axi_arlock    (o_m_lfffc_dsnu_axi_arlock               ),
    .o_m_lfffc_dsnu_axi_arcache   (o_m_lfffc_dsnu_axi_arcache              ),
    .o_m_lfffc_dsnu_axi_arprot    (o_m_lfffc_dsnu_axi_arprot               ),
    .o_m_lfffc_dsnu_axi_arqos     (o_m_lfffc_dsnu_axi_arqos                ),
    .o_m_lfffc_dsnu_axi_arvalid   (o_m_lfffc_dsnu_axi_arvalid              ),
    .i_m_lfffc_dsnu_axi_arready   (i_m_lfffc_dsnu_axi_arready              ),
    .i_m_lfffc_dsnu_axi_rdata     (i_m_lfffc_dsnu_axi_rdata                ),
    .i_m_lfffc_dsnu_axi_rresp     (i_m_lfffc_dsnu_axi_rresp                ),
    .i_m_lfffc_dsnu_axi_rlast     (i_m_lfffc_dsnu_axi_rlast                ),
    .i_m_lfffc_dsnu_axi_rvalid    (i_m_lfffc_dsnu_axi_rvalid               ),
    .o_m_lfffc_dsnu_axi_rready    (o_m_lfffc_dsnu_axi_rready               ),
    .o_m_ffc_prnu_axi_araddr      (o_m_ffc_prnu_axi_araddr                 ),
    .o_m_ffc_prnu_axi_arlen       (o_m_ffc_prnu_axi_arlen                  ),
    .o_m_ffc_prnu_axi_arsize      (o_m_ffc_prnu_axi_arsize                 ),
    .o_m_ffc_prnu_axi_arburst     (o_m_ffc_prnu_axi_arburst                ),
    .o_m_ffc_prnu_axi_arlock      (o_m_ffc_prnu_axi_arlock                 ),
    .o_m_ffc_prnu_axi_arcache     (o_m_ffc_prnu_axi_arcache                ),
    .o_m_ffc_prnu_axi_arprot      (o_m_ffc_prnu_axi_arprot                 ),
    .o_m_ffc_prnu_axi_arqos       (o_m_ffc_prnu_axi_arqos                  ),
    .o_m_ffc_prnu_axi_arvalid     (o_m_ffc_prnu_axi_arvalid                ),
    .i_m_ffc_prnu_axi_arready     (i_m_ffc_prnu_axi_arready                ),
    .i_m_ffc_prnu_axi_rdata       (i_m_ffc_prnu_axi_rdata                  ),
    .i_m_ffc_prnu_axi_rresp       (i_m_ffc_prnu_axi_rresp                  ),
    .i_m_ffc_prnu_axi_rlast       (i_m_ffc_prnu_axi_rlast                  ),
    .i_m_ffc_prnu_axi_rvalid      (i_m_ffc_prnu_axi_rvalid                 ),
    .o_m_ffc_prnu_axi_rready      (o_m_ffc_prnu_axi_rready                 ),
    .o_m_ffc_sta_axi_awaddr       (o_m_ffc_sta_axi_awaddr                  ),
    .o_m_ffc_sta_axi_awlen        (o_m_ffc_sta_axi_awlen                   ),
    .o_m_ffc_sta_axi_awsize       (o_m_ffc_sta_axi_awsize                  ),
    .o_m_ffc_sta_axi_awburst      (o_m_ffc_sta_axi_awburst                 ),
    .o_m_ffc_sta_axi_awlock       (o_m_ffc_sta_axi_awlock                  ),
    .o_m_ffc_sta_axi_awcache      (o_m_ffc_sta_axi_awcache                 ),
    .o_m_ffc_sta_axi_awprot       (o_m_ffc_sta_axi_awprot                  ),
    .o_m_ffc_sta_axi_awqos        (o_m_ffc_sta_axi_awqos                   ),
    .o_m_ffc_sta_axi_awvalid      (o_m_ffc_sta_axi_awvalid                 ),
    .i_m_ffc_sta_axi_awready      (i_m_ffc_sta_axi_awready                 ),
    .o_m_ffc_sta_axi_wdata        (o_m_ffc_sta_axi_wdata                   ),
    .o_m_ffc_sta_axi_wstrb        (o_m_ffc_sta_axi_wstrb                   ),
    .o_m_ffc_sta_axi_wlast        (o_m_ffc_sta_axi_wlast                   ),
    .o_m_ffc_sta_axi_wvalid       (o_m_ffc_sta_axi_wvalid                  ),
    .i_m_ffc_sta_axi_wready       (i_m_ffc_sta_axi_wready                  ),
    .i_m_ffc_sta_axi_bresp        (i_m_ffc_sta_axi_bresp                   ),
    .i_m_ffc_sta_axi_bvalid       (i_m_ffc_sta_axi_bvalid                  ),
    .o_m_ffc_sta_axi_bready       (o_m_ffc_sta_axi_bready                  ),
    .o_m1_ffc_sta_axi_awaddr      (o_m1_ffc_sta_axi_awaddr                 ),
    .o_m1_ffc_sta_axi_awlen       (o_m1_ffc_sta_axi_awlen                  ),
    .o_m1_ffc_sta_axi_awsize      (o_m1_ffc_sta_axi_awsize                 ),
    .o_m1_ffc_sta_axi_awburst     (o_m1_ffc_sta_axi_awburst                ),
    .o_m1_ffc_sta_axi_awlock      (o_m1_ffc_sta_axi_awlock                 ),
    .o_m1_ffc_sta_axi_awcache     (o_m1_ffc_sta_axi_awcache                ),
    .o_m1_ffc_sta_axi_awprot      (o_m1_ffc_sta_axi_awprot                 ),
    .o_m1_ffc_sta_axi_awqos       (o_m1_ffc_sta_axi_awqos                  ),
    .o_m1_ffc_sta_axi_awvalid     (o_m1_ffc_sta_axi_awvalid                ),
    .i_m1_ffc_sta_axi_awready     (i_m1_ffc_sta_axi_awready                ),
    .o_m1_ffc_sta_axi_wdata       (o_m1_ffc_sta_axi_wdata                  ),
    .o_m1_ffc_sta_axi_wstrb       (o_m1_ffc_sta_axi_wstrb                  ),
    .o_m1_ffc_sta_axi_wlast       (o_m1_ffc_sta_axi_wlast                  ),
    .o_m1_ffc_sta_axi_wvalid      (o_m1_ffc_sta_axi_wvalid                 ),
    .i_m1_ffc_sta_axi_wready      (i_m1_ffc_sta_axi_wready                 ),
    .i_m1_ffc_sta_axi_bresp       (i_m1_ffc_sta_axi_bresp                  ),
    .i_m1_ffc_sta_axi_bvalid      (i_m1_ffc_sta_axi_bvalid                 ),
    .o_m1_ffc_sta_axi_bready      (o_m1_ffc_sta_axi_bready                 )
);
