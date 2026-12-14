`define SOF 0                                            //don't change
`define SOL 1                                            //don't change
`define EOL 2                                            //don't change
`define EOF 3                                            //don't change

`define WB_FLAG  4                                       //don't change
`define CCM_FLAG 5                                       //don't change
`define FIR_FRAME 6                                       //don't change
`define ISP_USER_WIDTH_MIN (`FIR_FRAME+1)                //tuser bits the ISP needs: highest flag above + 1, update with a new flag


														 
`define i_sof i_s_axis_tuser[`SOF] 	//don't change
`define i_sol i_s_axis_tuser[`SOL] 	//don't change
`define i_eol i_s_axis_tuser[`EOL] 	//don't change
`define i_eof i_s_axis_tuser[`EOF] 	//don't change
`define i_pixel_valid (i_s_axis_tvalid & o_s_axis_tready)					//don't change
																			//don't change										 
`define o_sof o_m_axis_tuser[`SOF]	//don't change
`define o_sol o_m_axis_tuser[`SOL]	//don't change
`define o_eol o_m_axis_tuser[`EOL]	//don't change
`define o_eof o_m_axis_tuser[`EOF]	//don't change
`define o_pixel_valid (o_m_axis_tvalid & i_m_axis_tready)					//don't change

`define  RGGB                    0 
`define  GRBG                    1 
`define  BGGR                    2 
`define  GBRG                    3 
  
`define  M3X3_TL                    0  // Top-Left
`define  M3X3_TC                    1  // Top-Center
`define  M3X3_TR                    2  // Top-Right
`define  M3X3_ML                    3  // Mid-Left
`define  M3X3_MC                    4  // Mid-Center
`define  M3X3_MR                    5  // Mid-Right
`define  M3X3_BL                    6  // Bottom-Left
`define  M3X3_BC                    7  // Bottom-Center
`define  M3X3_BR                    8  // Bottom-Right
