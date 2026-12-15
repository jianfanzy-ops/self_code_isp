//Base info  0x00_0000 >>>>  0x00_01FF
  parameter ISP_VERSION_NUMBER = 32'h0000_0023;//颜色校正移到查找表之后、去马赛克之前（尺寸用o_width/o_height，格式用dms_bayer_format）；新增EN_BAYER_CCM_3X3：去马赛克直接用颜色校正输出的3x3窗口，省掉去马赛克的行缓存
//0x0000_0022：RGB8/BGR8位序按PFNC修正：RGB8为R在[7:0]，BGR8为B在[7:0]（原来两者写反）；测试图改为{B,G,R}；仿真存图axis_img_save增加R_LOW参数
//0x0000_0021：代码规范：bayer_ccm的o_s_axis_tready去掉多余的assign（只由matrix_3x3_gen驱动）；白平衡顶层比值表写口信号移到模块开头声明，逻辑不变
//0x0000_0020：bayer_ccm增加EN_MATRIX_OUTPUT：为1时同时输出校正后的3x3窗口o_m_axis_3x3_tdata（上下两行也做校正，每tap多6个乘法），给去马赛克矩阵输入用；顶层尚未改
//0x0000_001F：param_seq_lut改名为param_seq_lut_isp（文件param_seq_lut_isp.sv），逻辑不变
//0x0000_001E：停流（复位为低）时白平衡比值写入直接生效，不用update；param_seq_lut读口A/B去掉复位，停流时三张表都能读回（原来读不回、AXI读会卡住）
//0x0000_001D：SEQ_MAX_NUM=1可用（param_seq_lut组号至少1位，数字增益用EN_GAIN_LUT参数选表）；param_seq_lut帧数表组号按帧数段内偏移取，修正SEQ_MAX非2的幂时越界
//0x0000_001C：数字增益表、白平衡比值表、帧数表改用param_seq_lut（分布式RAM，原为寄存器数组），序列计数移到顶层（数字增益输入的SOF处切换），白平衡比值每写完一组用update_en提交一次，读回表里已生效的值
//0x0000_001B：降噪寄存器移到0x1100段（filter_sel 0x1100、sp_weight 0x1104、medf_mode 0x1108），0x700~0x7CF留给白平衡比值第19~31组
//0x0000_001A：param_seq_lut的IDX_W改为模块内部localparam
//0x0000_0019：新增param_seq_lut（序列化参数表，分布式RAM）：DATA_WIDTH参数化，EN_FRAME_LUT条件编译帧数表；顶层尚未例化
//0x0000_0018：去马赛克的Bayer格式随水平翻转修正（by_reverse_x_en=1时RGGB<->GRBG、BGGR<->GBRG）
//0x0000_0017：双线性去马赛克增加DMS_PIXEL_WIDTH=8按高8位插值节省资源（i_demosaic_en=0时保持全PIXEL_WIDTH旁路）；顶层EN_RGB_DMS预留位例化并按by_rgb_type适配RGB8/BGR8输出
//0x0000_0016：增加双线性插值模块（zhangyichuan），输出数据流：{B,G,R}，{R,G,B}逻辑预留在243-251行；define_isp.sv增加3x3窗口位置宏M3X3_*
//0x0000_0015：代码规范：always_comb、for、always块补begin/end（去马赛克空壳、roi、合并抽点、水平翻转），逻辑不变
//0x0000_0014：双线性去马赛克空壳输出24位：i_demosaic_en=1时{B,G,R}每通道取像素高8位，=0时Bayer旁路放低位
//0x0000_0013：双线性去马赛克空壳去掉内部matrix_3x3_gen，输入像素或输入窗口中心复制到RGB三通道
//0x0000_0012：双线性去马赛克空壳输出改为RGB三通道同值（窗口中心）
//0x0000_0011：双线性去马赛克改为矩阵输入接口空壳（EN_MATRIX_INPUT），顶层尚未例化
//0x0000_0010：单色输出改为原位宽放低位（原来取高8位复制成RGB三份），单色测试图按PIXEL_WIDTH位产生
//0x0000_000F：顶层序列化接口输入改为两级同步，带ASYNC_REG属性（跨时钟域）
//0x0000_000E：i_seq_num位宽改为[$clog2(SEQ_MAX_NUM):0]（顶层、白平衡），SEQ_MAX_NUM为2的幂时序列数可取到最大值
//0x0000_000D：顶层序列化接口输入i_first_frame_flag/i_seq_rst/i_seq_num打一拍
//0x0000_000C：PIXEL_AXIS_USER_WIDTH小于`ISP_USER_WIDTH_MIN（define_isp.sv，目前为7）时综合/仿真报错
//0x0000_000B：tuser高位透传：ISP入口保留[W-1:7]，双边滤波/按列DSNU/PRNU延迟线位宽修正，合并抽点和水平翻转透传高位
//0x0000_000A：roi：ROI最后一行的行尾拍等到输入帧尾再发，释放拍的tuser高位（帧状态）取释放时的输入拍
//0x0000_0009：roi修复：tuser高位透传；输入比ROI窄或矮时用输入的行尾/帧尾结束行和帧
//0x0000_0008：测试图设置只在停流（ISP复位）时改变：去掉帧间切换、测试图格式变化重启、切回ISP的帧头对齐(isp_pass)
//0x0000_0007：删除顶层输入i_tsp_pixelformat，测试图格式由by_dms_en决定（1: RGB8，0: Mono8）
//0x0000_0006：顶层恢复参数PIXEL_CLK_FREQUENCE（目前未使用）
//0x0000_0005：中值滤波加十字形五点中值模式(寄存器0x0708)，FFC DDR地址改为顶层参数，测试图宽高32位，白平衡补连i_seq_rst，顶层开关默认关、默认Xilinx UltraScale，删除未使用参数

//EN_BAYER_CBG      0x00_0200 >>>>  0x00_02FF
  parameter ISP_REGA_by_cbg_gain_en	            = 32'h0000_0200;
  parameter ISP_REGA_by_cbg_gain	            = 32'h0000_0204;
		
//EN_BAYER_DPC      0x00_0300 >>>>  0x00_03FF
  parameter ISP_REGA_RO_by_dpc_sta_num_max      = 32'h0000_0300;
  parameter ISP_REGA_by_dpc_dyn_threshold       = 32'h0000_0304;
  parameter ISP_REGA_by_dpc_en                  = 32'h0000_0308;
  

//EN_BAYER_FFC      0x00_0400 >>>>  0x00_04FF 
  parameter ISP_REGA_by_pffc_sta_start	        = 32'h0000_0400;
  parameter ISP_REGA_by_pffc_sta_fra_num        = 32'h0000_0404;
  parameter ISP_REGA_by_pffc_dsnu_en            = 32'h0000_0408;
  parameter ISP_REGA_by_pffc_prnu_en            = 32'h0000_040c; 
  
  parameter ISP_REGA_by_dsnu_en                 = 32'h0000_0410;
  parameter ISP_REGA_by_dsnu_sta_once           = 32'h0000_0414;
  parameter ISP_REGA_by_prnu_en                 = 32'h0000_0418; 	 
  parameter ISP_REGA_by_prnu_sta_once           = 32'h0000_041c;
  
  parameter	ISP_REGA_by_lf_ffc_seq_max_num		= 32'h0000_0420; 
  parameter ISP_REGA_by_lf_ffc_en               = 32'h0000_0424;
  parameter ISP_REGA_by_lf_ffc_sta_once         = 32'h0000_0428;
  parameter ISP_REGA_by_lf_ffc_x_block_num_max  = 32'h0000_042C;
  parameter ISP_REGA_by_lf_ffc_y_block_num_max  = 32'h0000_0430; 
  parameter ISP_REGA_by_lf_ffc_x_block_num_act  = 32'h0000_0434;
  parameter ISP_REGA_by_lf_ffc_y_block_num_act  = 32'h0000_0438; 
  parameter ISP_REGA_by_lf_ffc_block_size	    = 32'h0000_043C; 
 
  
//EN_WB      0x00_0500 >>>>  0x00_07FF //0x700 ~ 0x7FF: balance ratio groups 19 ~ 31 (SEQ_MAX_NUM = 32)

  parameter ISP_REGA_by_wb_wb_update_out              = 32'h0000_0500;
  parameter ISP_REGA_by_wb_bayer_mode                 = 32'h0000_0504;
  parameter ISP_REGA_by_wb_threshold_value_min        = 32'h0000_0508;
  parameter ISP_REGA_by_wb_threshold_value_max        = 32'h0000_050C;
  parameter ISP_REGA_by_wb_color_deviation_percentage = 32'h0000_0510;
  parameter ISP_REGA_by_wb_roi_x                      = 32'h0000_0514;
  parameter ISP_REGA_by_wb_roi_x_width                = 32'h0000_0518;
  parameter ISP_REGA_by_wb_roi_y                      = 32'h0000_051C;
  parameter ISP_REGA_by_wb_roi_y_height               = 32'h0000_0520;
/*parameter ISP_REGAby_wb_sum_r0                     = 32'h0000_052C;   
  parameter ISP_REGAby_wb_sum_r1                     = 32'h0000_0530;
  parameter ISP_REGAby_wb_sum_r2                     = 32'h0000_0534;
  parameter ISP_REGAby_wb_sum_r3                     = 32'h0000_0538;
  parameter ISP_REGAby_wb_sum_r4                     = 32'h0000_053C;
  parameter ISP_REGAby_wb_sum_r5                     = 32'h0000_0540;
  parameter ISP_REGAby_wb_sum_r6                     = 32'h0000_0544;
  parameter ISP_REGAby_wb_sum_r7                     = 32'h0000_0548;
  parameter ISP_REGAby_wb_sum_r8                     = 32'h0000_054C;*/ 
  parameter ISP_REGA_by_wb_sum_r_roi                  = 32'h0000_0550;
/*parameter ISP_REGAby_wb_sum_g0                     = 32'h0000_0554;
  parameter ISP_REGAby_wb_sum_g1                     = 32'h0000_0558;
  parameter ISP_REGAby_wb_sum_g2                     = 32'h0000_055C;
  parameter ISP_REGAby_wb_sum_g3                     = 32'h0000_0560;
  parameter ISP_REGAby_wb_sum_g4                     = 32'h0000_0564;
  parameter ISP_REGAby_wb_sum_g5                     = 32'h0000_0568;
  parameter ISP_REGAby_wb_sum_g6                     = 32'h0000_056C;
  parameter ISP_REGAby_wb_sum_g7                     = 32'h0000_0570;
  parameter ISP_REGAby_wb_sum_g8                     = 32'h0000_0574; */
  parameter ISP_REGA_by_wb_sum_g_roi                  = 32'h0000_0578;
/*parameter ISP_REGAby_wb_sum_b0                     = 32'h0000_057C;
  parameter ISP_REGAby_wb_sum_b1                     = 32'h0000_0580;
  parameter ISP_REGAby_wb_sum_b2                     = 32'h0000_0584;
  parameter ISP_REGAby_wb_sum_b3                     = 32'h0000_0588;
  parameter ISP_REGAby_wb_sum_b4                     = 32'h0000_058C;
  parameter ISP_REGAby_wb_sum_b5                     = 32'h0000_0590;
  parameter ISP_REGAby_wb_sum_b6                     = 32'h0000_0594;
  parameter ISP_REGAby_wb_sum_b7                     = 32'h0000_0598;
  parameter ISP_REGAby_wb_sum_b8                     = 32'h0000_059C; */
  parameter ISP_REGA_by_wb_sum_b_roi                  = 32'h0000_05A0;
/*  parameter ISP_REGAby_wb_num_valid0                 = 32'h0000_05A4;
  parameter ISP_REGAby_wb_num_valid1                 = 32'h0000_05A8;
  parameter ISP_REGAby_wb_num_valid2                 = 32'h0000_05AC;
  parameter ISP_REGAby_wb_num_valid3                 = 32'h0000_05B0;
  parameter ISP_REGAby_wb_num_valid4                 = 32'h0000_05B4;
  parameter ISP_REGAby_wb_num_valid5                 = 32'h0000_05B8;
  parameter ISP_REGAby_wb_num_valid6                 = 32'h0000_05BC;
  parameter ISP_REGAby_wb_num_valid7                 = 32'h0000_05C0;
  parameter ISP_REGAby_wb_num_valid8                 = 32'h0000_05C4; */
  parameter ISP_REGA_by_wb_num_valid_roi              = 32'h0000_05C8;
  parameter ISP_REGA_by_wb_transform_en               = 32'h0000_05CC; 
  parameter ISP_REGA_by_wb_balance_ratio_r            = 32'h0000_05D0;//ISP_REGA_by_wb_balance_ratio_r+i*0x10
  parameter ISP_REGA_by_wb_balance_ratio_g            = 32'h0000_05D4;//ISP_REGA_by_wb_balance_ratio_g+i*0x10
  parameter ISP_REGA_by_wb_balance_ratio_b            = 32'h0000_05D8;//ISP_REGA_by_wb_balance_ratio_b+i*0x10
                                    
									
											             
//EN_BAYER_ROI      0x00_0800 >>>>  0x00_08FF                     
  parameter ISP_REGA_by_roi_width               = 32'h0000_0800;
  parameter ISP_REGA_by_roi_height              = 32'h0000_0804;
  parameter ISP_REGA_by_roi_x_offset            = 32'h0000_0808;
  parameter ISP_REGA_by_roi_y_offset            = 32'h0000_080C;
  parameter ISP_REGA_RO_by_roi_xstep            = 32'h0000_0810;
  parameter ISP_REGA_RO_by_roi_ystep            = 32'h0000_0814;
//EN_BAYER_BN_DCM   0x00_0900 >>>>  0x00_09FF                     
  parameter ISP_REGA_by_bin_or_dec_sel          = 32'h0000_0900;
  parameter ISP_REGA_by_bin_or_dec_mode         = 32'h0000_0904;
  parameter ISP_REGA_by_binning_r_shift         = 32'h0000_0908; 
  parameter ISP_REGA_by_bd_support              = 32'h0000_090C;
//EN_BAYER_GMC      0x00_0A00 >>>>  0x00_0AFF                    
  parameter ISP_REGA_by_gamma_en                = 32'h0000_0A00;
//EN_BAYER_LUT      0x00_0B00 >>>>  0x00_0BFF                             
  parameter ISP_REGA_by_lut_en                  = 32'h0000_0B00;
												          
//EN_BAYER_BC       0x00_0C00 >>>>  0x00_0CFF                    
  parameter ISP_REGA_by_brightness              = 32'h0000_0C00;
  parameter ISP_REGA_by_contrast	            = 32'h0000_0C04;

//EN_BAYER_RVS      0x00_0D00 >>>>  0x00_0DFF 
  parameter	ISP_REGA_by_reverse_x_en			= 32'h0000_0D00;
//EN_BAYER_CCM      0x00_0E00 >>>>  0x00_0EFF 
  parameter ISP_REGA_by_ccm_en                  = 32'h0000_0E00;
  parameter ISP_REGA_by_ccm_ratio_cc1	        = 32'h0000_0E04;
  parameter ISP_REGA_by_ccm_ratio_cc2	        = 32'h0000_0E08;
  parameter ISP_REGA_by_ccm_ratio_cc3	        = 32'h0000_0E0C;
  parameter ISP_REGA_by_ccm_ratio_cc4	        = 32'h0000_0E10;
  parameter ISP_REGA_by_ccm_ratio_cc5	        = 32'h0000_0E14;
  parameter ISP_REGA_by_ccm_ratio_cc6	        = 32'h0000_0E18;
  parameter ISP_REGA_by_ccm_ratio_cc7	        = 32'h0000_0E1C;
  parameter ISP_REGA_by_ccm_ratio_cc8	        = 32'h0000_0E20;
  parameter ISP_REGA_by_ccm_ratio_cc9	        = 32'h0000_0E24;
  
//EN_BAYER_CCM      0x00_0E00 >>>>  0x00_0EFF 
  parameter ISP_REGA_by_dig_en  				= 32'h0000_0F00;  
  parameter ISP_REGA_by_dig_coe0				= 32'h0000_0F20;//ISP_REGA_by_dig_coe0+i*4  
  parameter ISP_REGA_by_dig_coe1				= 32'h0000_0F24;  
  parameter ISP_REGA_by_dig_coe2				= 32'h0000_0F28;  
  parameter ISP_REGA_by_dig_coe3				= 32'h0000_0F2C;  
  parameter ISP_REGA_by_dig_coe4				= 32'h0000_0F30;  
  parameter ISP_REGA_by_dig_coe5				= 32'h0000_0F34;  
  parameter ISP_REGA_by_dig_coe6				= 32'h0000_0F38;  
  parameter ISP_REGA_by_dig_coe7				= 32'h0000_0F3C;  

//Demosaic	0x00_1000 >>>>  0x00_10FF 
  parameter ISP_REGA_by_dms_en					= 32'h0000_1000;//0:disable 1:Enable, test pattern 0:Mono8 1:RGB8
  parameter ISP_REGA_by_rgb_type				= 32'h0000_1004;//0:RGB8 (R in [7:0]) 1:BGR8 (B in [7:0])  

//EN_BAYER_NR  0x00_1100 >>>>  0x00_11FF //moved from 0x700 (taken by the balance ratio table)
  parameter ISP_REGA_by_filter_sel              = 32'h0000_1100;
  parameter ISP_REGA_by_sp_weight               = 32'h0000_1104;
  parameter ISP_REGA_by_medf_mode               = 32'h0000_1108;//median filter 0:3x3 1:"+"

//PARAMETER SEQ_FRAME_NUM      0x00_F000 >>>>  0x00_FFFF 
  parameter ISP_REGA_by_seq_frame_num_coe0		= 32'h0000_F000;//ISP_REGA_by_seq_frame_num_coe0+i*4    
  parameter ISP_REGA_by_seq_frame_num_coe1		= 32'h0000_F004;  
  parameter ISP_REGA_by_seq_frame_num_coe2		= 32'h0000_F008;  
  parameter ISP_REGA_by_seq_frame_num_coe3		= 32'h0000_F00C;  
  parameter ISP_REGA_by_seq_frame_num_coe4		= 32'h0000_F010;  
  parameter ISP_REGA_by_seq_frame_num_coe5		= 32'h0000_F014;  
  parameter ISP_REGA_by_seq_frame_num_coe6		= 32'h0000_F018;  
  parameter ISP_REGA_by_seq_frame_num_coe7		= 32'h0000_F01C;

   
  
//Look Up Table
  parameter ISP_REGA_by_gmc_LUT_START_ADDR        = 32'h0001_0000;
  parameter ISP_REGA_by_lut_LUT_START_ADDR        = 32'h0001_4000;
  parameter ISP_REGA_by_bf_LUT_START_ADDR         = 32'h0001_8000;
  parameter ISP_REGA_by_cffc_dsnu_LUT_START_ADDR  = 32'h0002_4000;
  parameter ISP_REGA_by_cffc_prnu_LUT_START_ADDR  = 32'h0003_4000;
  parameter ISP_REGA_by_lffc_LUT_START_ADDR       = 32'h0004_4000;
  parameter ISP_REGA_by_lffc_LUT_SEQ_ADDR		  = 32'h0005_A000;
  parameter ISP_REGA_by_dpc_LUT_START_ADDR        = 32'h0006_0000;
  parameter ISP_REGA_END_ADDR                     = 32'h0010_0000;
 
 
 

