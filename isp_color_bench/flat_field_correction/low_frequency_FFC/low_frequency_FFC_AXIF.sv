////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/1/15 
// Module Name           :       low_frequency_FFC
// Tool Versions         :       modelsim 10.4
// Description           :       low_frequency_FFC     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/12             v1.0     :   File Created                       zhouyang

module low_frequency_FFC_AXIF #(
     parameter    DEVICE_VENDOR          = "Xlinx"	,
     parameter    DEVICE_SERIES          = "artixuplus" 	,
     parameter    PIXEL_WIDTH            = 10   	,
     parameter    PIXEL_TAP_NUM          = 1    	,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 5120 	,
     parameter    PIXEL_LINE_HEIGHT_MAX  = 4096 	,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4  	    ,
     parameter    DECIMAL                = 12   	,
	 parameter    EN_STATISTIC           = 0        , 
	 parameter	  EN_LFFFC_AXIF_IF		 = 1        ,
	 parameter	  ACT_BLOCK_SIZE 		 = 32		,
	 parameter	  MAX_SEQUENCE_NUM 		 = 2000		,
	 parameter	  AXI_DATA_WIDTH		 = 256
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width          ,//
     input  logic [15:0]								 i_x_start        ,
     input  logic [15:0]                                 i_height         ,//
     input  logic [15:0]                                 i_y_start        ,
	 input  logic  										 i_y_sensor_flip  ,
	 input  logic  										 i_first_frame_flag_neg,
     input  logic                                        i_lffc_en    	  , 
     input  logic                                        i_statistic_once ,//once one frame statistic
     output logic                                        o_statistic_done=1 ,//once statistic done
	 output logic [15:0]                                 o_x_block_num    ,                                       
	 output logic [15:0]         						 o_y_block_num    ,	
	 input  logic [15:0]								 i_seq_max_num	  ,
	 input  logic        	                             i_lut_wr_en	  ,
	 input  logic [31:0]	                             i_lut_wr_addr	  ,
	 input  logic [31:0]	                             i_lut_wr_din	  ,
	 input  logic 	    	                             i_lut_rd_en	  ,
	 input  logic [31:0]	                             i_lut_rd_addr	  ,
	 output logic [31:0]	                             o_lut_rd_dout	  ,
	 output logic 			                             o_lut_rd_valid   ,	
	 
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//
     output logic                                        o_m_axis_tvalid ,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  ,// 
	 input  logic										 i_axi_clk			,	
	 input  logic										 i_axi_rst_n	 	,
	 output logic  										 o_axif_rd_start 	,	
	 output logic [31:0]								 o_axif_rd_adrs		,
	 output logic [ 7:0] 								 o_axif_rd_len		,
	 output logic  										 o_axif_rd_dfull	,	
	 input  logic  										 i_axif_rd_dvalid   , 
	 input  logic [AXI_DATA_WIDTH-1:0]					 i_axif_rd_data     , 
	 input  logic  										 i_axif_rd_done    
);

  `include "./../../define_isp.sv"   
  `include "./../../isp_color_register.sv"

  localparam RAM_RD_LATENCY = 2;
  localparam MULT_LATENCY   = 4;
  
//LF_FFC coe data width 
  localparam TRUE_COE_WIDTH  = 16  ; 
 
//RAM DATA WIDTH  
  localparam COE_WIDTH = TRUE_COE_WIDTH*2;								  
									  
//total block num
  localparam X_BLOCK_NUM      = (PIXEL_LINE_WIDTH_MAX +ACT_BLOCK_SIZE-1)/ACT_BLOCK_SIZE;
  localparam Y_BLOCK_NUM      = (PIXEL_LINE_HEIGHT_MAX+ACT_BLOCK_SIZE-1)/ACT_BLOCK_SIZE;
  localparam BLOCK_NUM        = X_BLOCK_NUM * Y_BLOCK_NUM;
  localparam LUT_LINE_NUM_MAX = X_BLOCK_NUM;
  localparam RAM_DEEPTH 	  = LUT_LINE_NUM_MAX*(Y_BLOCK_NUM+1);
  
  localparam Y_LAST_BLOCK_SIZE= PIXEL_LINE_HEIGHT_MAX%ACT_BLOCK_SIZE == 0 ? ACT_BLOCK_SIZE : PIXEL_LINE_HEIGHT_MAX%ACT_BLOCK_SIZE;
  
//weight width of decimal  
  localparam DECIMAL_PIXEL_WEIGHT_WIDTH = $clog2(ACT_BLOCK_SIZE); 
//COE BYTE LENTH
  localparam COE_BYTE_LENTH  		= (Y_BLOCK_NUM+1)*X_BLOCK_NUM*(COE_WIDTH/8);	
  localparam AXI_MAX_BURST_LEN  	= AXI_DATA_WIDTH/8 * 256 > 4096 ? 4096/(AXI_DATA_WIDTH/8) : 256;
  localparam ONE_MAX_BURST_BYTE 	= AXI_MAX_BURST_LEN * AXI_DATA_WIDTH/8 ; 
  localparam AXI_BURST_TIMES    	= (COE_BYTE_LENTH+ONE_MAX_BURST_BYTE-1)/ONE_MAX_BURST_BYTE;
  localparam END_AXI_RD_BYTE_NUM	= COE_BYTE_LENTH%ONE_MAX_BURST_BYTE > 0 ? COE_BYTE_LENTH%ONE_MAX_BURST_BYTE : ONE_MAX_BURST_BYTE;
  localparam END_AXI_BURST_LEN		= (END_AXI_RD_BYTE_NUM+(AXI_DATA_WIDTH/8)-1)/(AXI_DATA_WIDTH/8);
   
  localparam FIFO_DEPTH =  4*AXI_MAX_BURST_LEN;
 
  localparam S_RD_IDLE = 2'b01;
  localparam S_RD	   = 2'b10; 
 
  logic [15:0] cnt_x   =0;
  logic [15:0] r_cnt_x   ;
  logic [15:0] cnt_y   =0;
  logic [15:0] r_cnt_y   ;
  logic [15:0] s_cnt_y   ;
  
  
  logic r_lut_rd_en=0;

  logic                                        lut_wr_en    =0; 
  logic [31:0]					               lut_wr_addr  =0;  
  logic [COE_WIDTH -1:0]                       lut_wr_din   =0;  
  logic                                        lut_rd_en    =0; 
  logic [31:0]					               lut_rd_addr0 =0; 
  logic [31:0]					               lut_rd_addr1 =0; 
  logic [COE_WIDTH -1:0]                       lut_rd_out0    ;   
  logic [COE_WIDTH -1:0]                       lut_rd_out1    ;  
  logic [RAM_RD_LATENCY-1:0]                   lut_rd_oce   =0; 
  logic                                        lut_rd_valid   ;
  logic                                        lut_rd_en_seq_valid;
  
  logic [($clog2(RAM_DEEPTH))-1:0]             y_base_rd_addr ;//cnt_y/ACT_BLOCK_SIZE  
  
  logic                                        pixel_rd_en =0;  
  logic [PIXEL_TAP_NUM-1:0][TRUE_COE_WIDTH+PIXEL_WIDTH-1:0]   m_axis_tdata  ;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   s_axis_tdata     ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r0_s_axis_tdata  ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r_s_axis_tuser ;
  logic                                        r_s_axis_tvalid;
  logic [15:0][3:0]                            increase_data;//because max PIXEL_TAP_NUM = 16
  
  logic [TRUE_COE_WIDTH -1:0] line0_fro_coe,line0_beh_coe;//front and behind coe of above pixel  
  logic [TRUE_COE_WIDTH -1:0] line1_fro_coe,line1_beh_coe;//front and behind coe of under pixel  

//an interger bit
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH:0] fro_wei,beh_wei=0;//front and behind weight
  logic                    [DECIMAL_PIXEL_WEIGHT_WIDTH:0] abo_wei,und_wei  ;//above and under weight  
  logic                    [DECIMAL_PIXEL_WEIGHT_WIDTH:0] r_abo_wei,r_und_wei;//above and under weight  
//first interpolation resualt  
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_fro_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_beh_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_fro_add_beh_res;
  logic [PIXEL_TAP_NUM-1:0][                           TRUE_COE_WIDTH-1:0] line0_fro_add_beh_res_int;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_fro_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_beh_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_fro_add_beh_res;
  logic [PIXEL_TAP_NUM-1:0][                           TRUE_COE_WIDTH-1:0] line1_fro_add_beh_res_int;
//second interpolation resualt 
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] abo_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] und_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] abo_add_und_res;
  logic [PIXEL_TAP_NUM-1:0][                           TRUE_COE_WIDTH-1:0] abo_add_und_res_int;
 
  logic [$clog2(ACT_BLOCK_SIZE/PIXEL_TAP_NUM)- 1:0]  block_cnt_x=0; 
  logic [$clog2(ACT_BLOCK_SIZE/PIXEL_TAP_NUM)- 1:0]  r0_block_cnt_x; 
  logic                                              r0_pixel_rd_en;
  
//statistic signals
  logic                                        sta_wr_en   = 0;
  logic [COE_WIDTH-1:0]                        sta_wr_data = 0;
  logic [($clog2(RAM_DEEPTH))-1:0]             sta_wr_addr = 0;
  
  logic [COE_WIDTH-1:0]                        statistic_tdata =0;
  logic [COE_WIDTH-1:0]                        statistic_tdata0=0;
  logic [COE_WIDTH-1:0]                        statistic_tdata1=0;
  logic [COE_WIDTH-1:0]                        statistic_tdata2=0;
  logic [COE_WIDTH-1:0]                        statistic_tdata3=0;
  
  logic                                        statistic_en   =0; 
//seq_rd_en; 
  logic 	   						   	seq_rd_en       =0; 
  logic [$clog2(MAX_SEQUENCE_NUM)-1:0] 	seq_rd_addr     =0;
  logic								   	lut_wr_en_seq	=0;
  logic [31:0] 						   	lut_wr_din_seq  =0;  
  logic [$clog2(MAX_SEQUENCE_NUM)-1:0] 	lut_rd_addr_seq =0;
  logic [$clog2(MAX_SEQUENCE_NUM)-1:0] 	lut_wr_addr_seq =0; 
  logic		  							r_i_pixel_rst_n	=0;
  logic 	  							lut_rd_en_seq	=0;
  logic [31:0]							lut_rd_out_seq    ; 
  logic [ 7:0]							y_block_sel		=0;
  
  
  logic 								axif_burst_flag =0; 
  logic  								axif_rd_start	=0;
  logic [31:0]							axif_rd_adrs	=0; 
  logic [ 7:0]							axif_rd_len	    =0;
  logic 								axif_rd_done      ;
  
  logic 								r_seq_rd_en_axic=0;
  logic 								seq_rd_en_axic    ;
  logic [31:0]							lut_rd_out_seq_axic;
  
  logic [7:0]    						line_burst_cnt 	=0;
  logic	[1:0]    						c_state	    	=0;
  logic	[1:0]    						n_state           ;
  logic		     						fifo_full		  ;
  logic		     						fifo_wr_en        ;
  logic	[AXI_DATA_WIDTH-1:0]			fifo_wr_data      ;
  logic	[$clog2(FIFO_DEPTH):0]			fifo_wr_count 	  ; 
  logic          						fifo_rd_en	      ;
  logic [AXI_DATA_WIDTH-1:0]			fifo_rd_data	  ;		
  logic          						fifo_emtpty	      ;
  logic 		 						dwc_axis_tready   ;
  logic 		 						coe_ram_wr_en     ;
  logic [31:0]	 						coe_ram_wr_data   ;
  logic [31:0]	 						coe_ram_wr_addr=0 ;
   
  logic 		 						coe_clc_wr_en=0 ;  
   
   
  assign o_s_axis_tready   = i_m_axis_tready; 
  assign o_x_block_num     = X_BLOCK_NUM    ;
  assign o_y_block_num     = Y_BLOCK_NUM    ; 
  
//lut rd wr  
  always @ (posedge i_pixel_clk) begin
		lut_wr_en        <=  coe_clc_wr_en|
							(coe_ram_wr_en && coe_ram_wr_addr < (LUT_LINE_NUM_MAX*(Y_BLOCK_NUM+1)))|sta_wr_en
						   |((i_lut_wr_addr  < ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]) && i_lut_wr_en); 
		 
		if((i_lut_wr_addr< ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]) && i_lut_wr_en)
		     lut_wr_addr <= i_lut_wr_addr[31:2];
		else if(sta_wr_en)  
		     lut_wr_addr <= sta_wr_addr;
		else if(coe_ram_wr_en|coe_clc_wr_en)  
		     lut_wr_addr <= coe_ram_wr_addr;
 
		if(i_lut_wr_en)   
		     lut_wr_din <= i_lut_wr_din;
		else if(coe_clc_wr_en)
			 lut_wr_din <= 0; 
        else if(sta_wr_en)
		     lut_wr_din <= sta_wr_data;
		else if(coe_ram_wr_en)  
		     lut_wr_din <= coe_ram_wr_data; 

		lut_rd_en       <= i_lut_rd_en && (i_lut_rd_addr  < ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]); 
//lut out enable 
        lut_rd_oce      <= {lut_rd_oce[RAM_RD_LATENCY-2:0],i_lut_rd_en};	
  end	
	
//stream delay =  1
  always @ (posedge i_pixel_clk) begin 
		if(i_m_axis_tready)
		     pixel_rd_en <= i_s_axis_tvalid;
  end

syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (RAM_RD_LATENCY)
)
u_sync_rd_valid
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         ({lut_rd_en}),
	 .i_condition  (1'b1                ),
	 .o_out        ({lut_rd_valid})
);	
  
syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (2)
)
u1_sync_rd_valid
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         ({(i_lut_rd_en && (i_lut_rd_addr  >=ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]))}),
	 .i_condition  (1'b1                ),
	 .o_out        ({lut_rd_en_seq_valid})
);	
  
logic r_statistic_once;
  
syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (1 )
)
u_sync_statistic_once
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         (i_statistic_once    ),
	 .i_condition  (1'b1                ),
	 .o_out        (r_statistic_once    )
);	
  
//statistic over
  always @ (posedge i_pixel_clk) begin 
         if(!i_pixel_rst_n)
		    o_statistic_done <= 1'b1;
    else if(~r_statistic_once & i_statistic_once) 
		    o_statistic_done <= 1'b0;
	else if(statistic_en & i_m_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOF])		 
            o_statistic_done <= 1'b1;
  end
//statistic now
  always @ (posedge i_pixel_clk) begin 
         if(!i_pixel_rst_n)
		    coe_clc_wr_en <= 1'b0;
	else if(coe_clc_wr_en && coe_ram_wr_addr == (LUT_LINE_NUM_MAX*(Y_BLOCK_NUM+1)-1))		
		    coe_clc_wr_en <= 1'b0;	
    else if(~r_statistic_once & i_statistic_once)  
		    coe_clc_wr_en <= 1'b1;  
  end 


  always @ (posedge i_pixel_clk) begin 
         if(!i_pixel_rst_n)
		    statistic_en <= 1'b0;
    else if(o_statistic_done == 0 && `i_pixel_valid && `i_sof && (~coe_clc_wr_en)) 
		    statistic_en <= 1'b1;
	else if(statistic_en & i_m_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOF])		 
            statistic_en <= 1'b0;
  end 
  
  always @ (posedge i_pixel_clk) begin 
		  if(cnt_y[$clog2(ACT_BLOCK_SIZE)-1:0] >= Y_LAST_BLOCK_SIZE && i_y_sensor_flip)    	  
		     y_block_sel <= cnt_y[15:$clog2(ACT_BLOCK_SIZE)] + 1'b1;  
     else    
			 y_block_sel <= cnt_y[15:$clog2(ACT_BLOCK_SIZE)];   	
  end
  
  
//each line star addr of block  
	multiplier_top_isp #(
		.DEVICE_VENDOR (DEVICE_VENDOR),
		.DEVICE_SERIES (DEVICE_SERIES),
		.WIDTH_IN_A    (8			 ),
		.WIDTH_IN_B    (8			 ),
		.LATENCY       (3			 )
	)
	u_y_base_rd_addr
	(
		.i_clk         (i_pixel_clk      ),
		.i_clk_en      (1				 ),
		.i_data_a      (y_block_sel		 ),
		.i_data_b      (X_BLOCK_NUM    	 ),
		.o_data_r      (y_base_rd_addr 	 )	 
	);
  
//sel lut addr
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en) begin  	  
		     lut_rd_addr0 <= i_lut_rd_addr[31:2]; 
		  end	 
     else if(i_m_axis_tready)   
	         lut_rd_addr0 <= cnt_x[15:$clog2(ACT_BLOCK_SIZE)] + y_base_rd_addr;   	
  end
  
//sel lut addr
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en)  
		     lut_rd_addr1 <= i_lut_rd_addr[31:2]; 
     else if(i_m_axis_tready)   
	         lut_rd_addr1 <= cnt_x[15:$clog2(ACT_BLOCK_SIZE)] + y_base_rd_addr + LUT_LINE_NUM_MAX;   		 
  end
  
  
//sel lut_rd out  
  always @ (posedge i_pixel_clk) begin 
         o_lut_rd_valid <= lut_rd_valid|lut_rd_en_seq_valid;
		 o_lut_rd_dout  <= lut_rd_valid ? lut_rd_out0 : lut_rd_out_seq;
  end  
//counter x
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_eol)  
		     cnt_x <= i_x_start;
    else if(`i_pixel_valid)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM;
  end
  
  //counter x
  always @ (posedge i_pixel_clk) begin
		 if(!i_pixel_rst_n)
			 block_cnt_x <= 0;
	else if(`i_pixel_valid & `i_sol)  
		     block_cnt_x <= i_x_start;
	else if(pixel_rd_en && block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1 )
	         block_cnt_x <= 0;
    else if(pixel_rd_en)
		     block_cnt_x <= block_cnt_x + 1;
  end
  
//counter y
  always @ (posedge i_pixel_clk) begin
		 if(!i_pixel_rst_n)
			 cnt_y <= 0;
	else if(`i_pixel_valid & `i_eof)  
		     cnt_y <= i_y_start;
    else if(`i_pixel_valid & `i_eol)
		     cnt_y <= cnt_y + 1'b1;
  end

//delay 1+RAM_RD_LATENCY
two_port_ram_isp 
#(
    .DATA_WIDTH      (COE_WIDTH     ),  // Data Width
    .DATA_DEEPTH     (LUT_LINE_NUM_MAX*(Y_BLOCK_NUM+1)),  // Data Depth   
	.DATA_RD_LATENCY (RAM_RD_LATENCY) // Greater than 0
) 
u_coe_line0
(
    .i_clk_wr   (i_pixel_clk           ),
    .i_wr_en    (lut_wr_en             ), 
    .i_wr_addr  (lut_wr_addr           ),
    .i_din      (lut_wr_din            ),
    .i_clk_rd   (i_pixel_clk           ),	
    .i_rd_en    (pixel_rd_en|lut_rd_en ),
	.i_rd_oce   (i_m_axis_tready|(|lut_rd_oce)),
    .i_rd_addr  (lut_rd_addr0          ),	
    .o_dout     (lut_rd_out0           )
);



//delay 1+RAM_RD_LATENCY
two_port_ram_isp 
#(
    .DATA_WIDTH      (COE_WIDTH     ),  // Data Width
    .DATA_DEEPTH     (LUT_LINE_NUM_MAX*(Y_BLOCK_NUM+1)),  // Data Depth   
	.DATA_RD_LATENCY (RAM_RD_LATENCY) // Greater than 0
) 
u_coe_line1
(
    .i_clk_wr   (i_pixel_clk           ),
    .i_wr_en    (lut_wr_en             ), 
    .i_wr_addr  (lut_wr_addr           ),
    .i_din      (lut_wr_din            ),
    .i_clk_rd   (i_pixel_clk           ),	
    .i_rd_en    (pixel_rd_en|lut_rd_en ),
	.i_rd_oce   (i_m_axis_tready|(|lut_rd_oce)),
    .i_rd_addr  (lut_rd_addr1          ),	
    .o_dout     (lut_rd_out1           )
);

//stream delay =  1 + RAM_RD_LATENCY  
  assign line0_beh_coe = lut_rd_out0[15: 0];
  assign line1_beh_coe = lut_rd_out1[15: 0];
//get front coe 

  assign line0_fro_coe = lut_rd_out0[31:16];
  assign line1_fro_coe = lut_rd_out1[31:16];
  
//delay counter to align coe

syncroniser_isp #(
     .WIDTH        (16+16            ),
	 .SYNC_LATENCY (RAM_RD_LATENCY   )
)
u_counter_3_cycle_delay
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         ({cnt_x,cnt_y}    ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({r_cnt_x,r_cnt_y})
);
 
//counter y
  assign s_cnt_y = i_y_sensor_flip ? (r_cnt_y < Y_LAST_BLOCK_SIZE ? r_cnt_y + (ACT_BLOCK_SIZE-Y_LAST_BLOCK_SIZE) : r_cnt_y - Y_LAST_BLOCK_SIZE) : 
				   r_cnt_y;
  
//interpolation weight
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready)begin 
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         fro_wei[i] <= ACT_BLOCK_SIZE - r_cnt_x[$clog2(ACT_BLOCK_SIZE)-1:0] - increase_data[i]; 
         beh_wei[i] <= r_cnt_x[$clog2(ACT_BLOCK_SIZE)-1:0] + increase_data[i]; 
 
         abo_wei    <= ACT_BLOCK_SIZE - s_cnt_y[$clog2(ACT_BLOCK_SIZE)-1:0]; 
         und_wei    <= s_cnt_y[$clog2(ACT_BLOCK_SIZE)-1:0];   
	 end
    end
  end
  
  
//stream delay =  1 + RAM_RD_LATENCY + MULT_LATENCY  
//first interpolation
genvar j;
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : FIR_WEIGHT_MULT_COE
	
//line0 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_fro_wei_mult_line0_fro_coe
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (fro_wei[j]       ),
        	 .i_data_b      (line0_fro_coe    ),
        	 .o_data_r      (line0_fro_mult_res[j])	 
        );
		
		
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1  ),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_beh_wei_mult_line0_beh_coe
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (beh_wei[j]       ),
        	 .i_data_b      (line0_beh_coe    ),
        	 .o_data_r      (line0_beh_mult_res[j])	 
        );
		
//line1 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1  ),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_fro_wei_mult_line1_fro_coe
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (fro_wei[j]       ),
        	 .i_data_b      (line1_fro_coe    ),
        	 .o_data_r      (line1_fro_mult_res[j])	 
        );
		
		
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1  ),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_beh_wei_mult_line1_beh_coe
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (beh_wei[j]       ),
        	 .i_data_b      (line1_beh_coe    ),
        	 .o_data_r      (line1_beh_mult_res[j])	 
        );

    end 
endgenerate
//stream delay =  2 + RAM_RD_LATENCY + MULT_LATENCY  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready)begin 
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         line0_fro_add_beh_res[i] <= line0_fro_mult_res[i] + line0_beh_mult_res[i] ; 
         line1_fro_add_beh_res[i] <= line1_fro_mult_res[i] + line1_beh_mult_res[i] ; 
	 end
    end
  end
 
  always @ (*) begin
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         line0_fro_add_beh_res_int[i] = line0_fro_add_beh_res[i][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_PIXEL_WEIGHT_WIDTH];
         line1_fro_add_beh_res_int[i] = line1_fro_add_beh_res[i][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_PIXEL_WEIGHT_WIDTH];
    end
  end
 
 
//delay stream to align coe
syncroniser_isp #(
     .WIDTH        ((DECIMAL_PIXEL_WEIGHT_WIDTH+1)*2),
	 .SYNC_LATENCY (1+ MULT_LATENCY                 )
)
u_abo_und_wei_delay
(	 .i_clk        (i_pixel_clk          ),
	 .i_in         ({abo_wei,und_wei}    ),
	 .i_condition  (i_m_axis_tready      ),
	 .o_out        ({r_abo_wei,r_und_wei})
);
 
 
//stream delay =  2 + RAM_RD_LATENCY + MULT_LATENCY * 2  
//second interpolation
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : SEC_WEIGHT_MULT_COE
	
//line0 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_abo_coe_mult_weight
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (r_abo_wei        ),
        	 .i_data_b      (line0_fro_add_beh_res_int[j]),
        	 .o_data_r      (abo_mult_res[j]  )	 
        );
		
		
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_PIXEL_WEIGHT_WIDTH+1),
             .WIDTH_IN_B    (TRUE_COE_WIDTH    ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_beh_coe_mult_weight
        (
        	 .i_clk         (i_pixel_clk      ),
			 .i_clk_en      (i_m_axis_tready  ),
        	 .i_data_a      (r_und_wei        ),
        	 .i_data_b      (line1_fro_add_beh_res_int[j]),
        	 .o_data_r      (und_mult_res[j] )	 
        );
    end 
endgenerate

//stream delay =  3 + RAM_RD_LATENCY + MULT_LATENCY * 2  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready)begin 
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         abo_add_und_res[i] <= abo_mult_res[i] + und_mult_res[i] ;  
	 end                               
    end
  end

  always @ (*) begin
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         abo_add_und_res_int[i] = abo_add_und_res[i][DECIMAL_PIXEL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_PIXEL_WEIGHT_WIDTH];
    end                                                                                        
  end


//delay stream to align coe

syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM * PIXEL_WIDTH),
	 .SYNC_LATENCY (1)
)
u_stream_delay_0
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         (i_s_axis_tdata   ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        (s_axis_tdata     )
);


syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM * PIXEL_WIDTH),
	 .SYNC_LATENCY (2 + RAM_RD_LATENCY + MULT_LATENCY * 2)
)
u_stream_delay_1
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         (s_axis_tdata     ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        (r0_s_axis_tdata  )
);


//stream delay =  3 + RAM_RD_LATENCY + MULT_LATENCY * 3  
//get resualt
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : RESUALT
	
//line0 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (TRUE_COE_WIDTH    ),
             .WIDTH_IN_B    (PIXEL_WIDTH  ),
        	 .LATENCY       (MULT_LATENCY )
        )
        u_coe_mult_pixel_data
        (
        	 .i_clk         (i_pixel_clk           ),
			 .i_clk_en      (i_m_axis_tready       ),
        	 .i_data_a      (abo_add_und_res_int[j]),
        	 .i_data_b      (r0_s_axis_tdata[j]    ),
        	 .o_data_r      (m_axis_tdata[j]       )	 
        );
		
    end 
endgenerate

syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH),
	 .SYNC_LATENCY (3 + RAM_RD_LATENCY + MULT_LATENCY * 3)
)
u_tuser_delay
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         ({i_s_axis_tvalid,i_s_axis_tuser}),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({r_s_axis_tvalid,r_s_axis_tuser}  )
);

//statistic pixel sum of each block
generate if(PIXEL_TAP_NUM == 1) begin

  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready & statistic_en) begin
		    if(pixel_rd_en) begin 
		         statistic_tdata0 <= s_axis_tdata[0];
			end	
			
            if(r0_pixel_rd_en && r0_block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1)begin      
			     statistic_tdata <= 0   ;
                 sta_wr_en       <= 1'b1; 
				 sta_wr_data     <= sta_wr_data + statistic_tdata + statistic_tdata0;
			end else begin 
			     if(r0_pixel_rd_en)
				 statistic_tdata <= statistic_tdata + statistic_tdata0;
				 
                 sta_wr_en       <= 1'b0       ; 
				 sta_wr_data     <= lut_rd_out0;
				 
				 
			     if(`i_pixel_valid & `i_sol)
		            sta_wr_addr     <= y_base_rd_addr;
			     else if (sta_wr_en) 
				    sta_wr_addr     <= sta_wr_addr+1;
			end
         end 
  end

end else if(PIXEL_TAP_NUM == 2) begin

  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready & statistic_en) begin
		    if(pixel_rd_en) begin 
		         statistic_tdata0 <= s_axis_tdata[0] + s_axis_tdata[1];
			end	
			
            if(r0_pixel_rd_en && r0_block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1)begin      
			     statistic_tdata <= 0   ;
                 sta_wr_en       <= 1'b1; 
				 sta_wr_data     <= sta_wr_data + statistic_tdata + statistic_tdata0;
			end else begin 
			     if(r0_pixel_rd_en)
				 statistic_tdata <= statistic_tdata + statistic_tdata0;
				 
                 sta_wr_en       <= 1'b0       ; 
				 sta_wr_data     <= lut_rd_out0;
				 
				 
			     if(`i_pixel_valid & `i_sol)
		            sta_wr_addr     <= y_base_rd_addr;
			     else if (sta_wr_en) 
				    sta_wr_addr     <= sta_wr_addr+1;
			end
         end 
  end

end else if(PIXEL_TAP_NUM == 4) begin

  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready & statistic_en) begin
		    if(pixel_rd_en) begin 
		         statistic_tdata0 <= s_axis_tdata[0] + s_axis_tdata[1] + s_axis_tdata[2] + s_axis_tdata[3] ;
			end	
			
            if(r0_pixel_rd_en && r0_block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1)begin      
			     statistic_tdata <= 0   ;
                 sta_wr_en       <= 1'b1; 
				 sta_wr_data     <= sta_wr_data + statistic_tdata + statistic_tdata0;
			end else begin 
			     if(r0_pixel_rd_en)
				 statistic_tdata <= statistic_tdata + statistic_tdata0;
				 
                 sta_wr_en       <= 1'b0       ; 
				 sta_wr_data     <= lut_rd_out0;
				 
				 
			     if(`i_pixel_valid & `i_sol)
		            sta_wr_addr     <= y_base_rd_addr;
			     else if (sta_wr_en) 
				    sta_wr_addr     <= sta_wr_addr+1;
			end
         end 
  end
  
end else if(PIXEL_TAP_NUM == 8) begin

  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready & statistic_en) begin
		    if(pixel_rd_en) begin 
		         statistic_tdata0 <= s_axis_tdata[0] + s_axis_tdata[1] + s_axis_tdata[2] + s_axis_tdata[3];
		         statistic_tdata1 <= s_axis_tdata[4] + s_axis_tdata[5] + s_axis_tdata[6] + s_axis_tdata[7];	
			end	
			
            if(r0_pixel_rd_en && r0_block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1)begin      
			     statistic_tdata <= 0   ;
                 sta_wr_en       <= 1'b1; 
				 sta_wr_data     <= sta_wr_data + statistic_tdata + statistic_tdata0 + statistic_tdata1;
			end else begin 
			     if(r0_pixel_rd_en)
				 statistic_tdata <= statistic_tdata + statistic_tdata0 + statistic_tdata1;
				 
                 sta_wr_en       <= 1'b0       ; 
				 sta_wr_data     <= lut_rd_out0;
				 
				 
			     if(`i_pixel_valid & `i_sol)
		            sta_wr_addr     <= y_base_rd_addr;
			     else if (sta_wr_en) 
				    sta_wr_addr     <= sta_wr_addr+1;
			end
         end 
  end

end else if(PIXEL_TAP_NUM == 16) begin


  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready & statistic_en) begin
		    if(pixel_rd_en) begin 
		         statistic_tdata0 <= s_axis_tdata[ 0] + s_axis_tdata[ 1] + s_axis_tdata[ 2] + s_axis_tdata[ 3];
		         statistic_tdata1 <= s_axis_tdata[ 4] + s_axis_tdata[ 5] + s_axis_tdata[ 6] + s_axis_tdata[ 7];	
		         statistic_tdata2 <= s_axis_tdata[ 8] + s_axis_tdata[ 9] + s_axis_tdata[10] + s_axis_tdata[11];
		         statistic_tdata3 <= s_axis_tdata[12] + s_axis_tdata[13] + s_axis_tdata[14] + s_axis_tdata[15];					 
			end	
			
            if(r0_pixel_rd_en && r0_block_cnt_x == (ACT_BLOCK_SIZE/PIXEL_TAP_NUM) - 1)begin      
			     statistic_tdata <= 0   ;
                 sta_wr_en       <= 1'b1; 
				 sta_wr_data     <= lut_rd_out0 + statistic_tdata + statistic_tdata0 + statistic_tdata1 + statistic_tdata2 + statistic_tdata3;
			end else begin 
			     if(r0_pixel_rd_en)
				 statistic_tdata <= statistic_tdata + statistic_tdata0 + statistic_tdata1 + statistic_tdata2 + statistic_tdata3;
                 sta_wr_en       <= 1'b0       ; 

			     if(`i_pixel_valid & `i_sol)
		            sta_wr_addr     <= y_base_rd_addr;
			     else if (sta_wr_en) 
				    sta_wr_addr     <= sta_wr_addr+1;
			end
         end 
  end


end
endgenerate

  logic toggle_en;
  
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk			),//    
     .i_pixel_rst_n     (i_pixel_rst_n			),//
     .i_toggle_signal   (i_lffc_en				),//
     .i_axis_valid_bac  (r_s_axis_tvalid		),//
     .i_axis_tuser_bac  (r_s_axis_tuser 		),//
     .i_axis_valid_fro  (i_s_axis_tvalid		),//
     .i_axis_tuser_fro  (i_s_axis_tuser 		),//
     .i_axis_ready      (i_m_axis_tready		),   	 
     .o_toggle_signal   (toggle_en      		) 
);
   
  always @ (posedge i_pixel_clk) begin 
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready) begin
			if(toggle_en) begin 
  				o_m_axis_tvalid <= r_s_axis_tvalid;
				o_m_axis_tuser  <= r_s_axis_tuser ;				
				
				if(|(m_axis_tdata[i][PIXEL_WIDTH+TRUE_COE_WIDTH -1 -:4]))
				  o_m_axis_tdata[i]  <= {PIXEL_WIDTH{1'b1}} ;
                else 
				  o_m_axis_tdata[i]  <= m_axis_tdata[i][PIXEL_WIDTH+DECIMAL -1 -:PIXEL_WIDTH];

		    end else begin  
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser ;	
		    end 	                
        end
  end

assign increase_data[ 0] =  0;
assign increase_data[ 1] =  1;
assign increase_data[ 2] =  2;
assign increase_data[ 3] =  3;
assign increase_data[ 4] =  4;
assign increase_data[ 5] =  5;
assign increase_data[ 6] =  6;
assign increase_data[ 7] =  7;
assign increase_data[ 8] =  8;
assign increase_data[ 9] =  9;
assign increase_data[10] = 10;
assign increase_data[11] = 11;
assign increase_data[12] = 12;
assign increase_data[13] = 13;
assign increase_data[14] = 14;
assign increase_data[15] = 15;


syncroniser_isp #(
     .WIDTH        (1+$clog2(ACT_BLOCK_SIZE/PIXEL_TAP_NUM)),
	 .SYNC_LATENCY (1)
)
u_r0_block_cnt_x
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         ({pixel_rd_en,block_cnt_x}),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({r0_pixel_rd_en,r0_block_cnt_x})
);
 
 
generate if(EN_LFFFC_AXIF_IF) begin 
  
  always @ (posedge i_pixel_clk) begin 
		 if(i_first_frame_flag_neg || (seq_rd_en && seq_rd_addr == i_seq_max_num-1 && i_seq_max_num > 0))
		     seq_rd_addr <= 0;
	else if(seq_rd_en) 
			 seq_rd_addr <= seq_rd_addr + 1'b1;
  end 
  
  always @ (posedge i_pixel_clk) begin 
		 r_i_pixel_rst_n <= i_pixel_rst_n; 
		 if(i_pixel_rst_n & (!r_i_pixel_rst_n) & i_lffc_en)
		     seq_rd_en <= 1'b1;
	else if(o_m_axis_tvalid & o_m_axis_tuser[`EOF] & i_m_axis_tready & i_lffc_en) 
			 seq_rd_en <= 1'b1;
	else 
			 seq_rd_en <= 1'b0;		 
  end 
  
//sel seq addr
  always @ (posedge i_pixel_clk) begin 
		 if(i_lut_rd_en && i_lut_rd_addr >= ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2])    	  
		     lut_rd_addr_seq <= i_lut_rd_addr[31:2]; 
    else if(seq_rd_en)  
			 lut_rd_addr_seq <= seq_rd_addr;  
 
		 if((i_lut_wr_addr >= ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]) && i_lut_wr_en) 
		     lut_wr_addr_seq <= i_lut_wr_addr[31:2]; 
	
	if((i_lut_wr_addr >= ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]) && i_lut_wr_en) 
			 lut_wr_din_seq <= i_lut_wr_din;
	
    lut_rd_en_seq  <= (i_lut_rd_en && (i_lut_rd_addr  >=ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]))|seq_rd_en; 
    lut_wr_en_seq  <= ((i_lut_wr_addr >= ISP_REGA_by_lffc_LUT_SEQ_ADDR[31:2]-ISP_REGA_by_lffc_LUT_START_ADDR[31:2]) && i_lut_wr_en);
			  
  end

 
//delay 1+RAM_RD_LATENCY
two_port_ram_isp 
#(
    .DATA_WIDTH      (32				),// Data Width
    .DATA_DEEPTH     (MAX_SEQUENCE_NUM	),// Data Depth   
	.DATA_RD_LATENCY (1					) // Greater than 0
) 
u_coe_line_seq
(
    .i_clk_wr   (i_pixel_clk           ),
    .i_wr_en    (lut_wr_en_seq         ), 
    .i_wr_addr  (lut_wr_addr_seq       ),
    .i_din      (lut_wr_din_seq		   ),
    .i_clk_rd   (i_pixel_clk           ),	
    .i_rd_en    (lut_rd_en_seq		   ),
	.i_rd_oce   (1					   ),
    .i_rd_addr  (lut_rd_addr_seq	   ),	
    .o_dout     (lut_rd_out_seq		   )
);

  syncroniser_isp #(
     .WIDTH        (32),
	 .SYNC_LATENCY (2)
  )
  u_sync_lut_rd_out_seq
  (	 .i_clk        (i_axi_clk		),
  	 .i_in         ({lut_rd_out_seq}),
  	 .i_condition  (1				),
  	 .o_out        ({lut_rd_out_seq_axic})
  );
  
  syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (16)
  )
  u_sync_seq_rd_en
  (	 .i_clk        (i_axi_clk		),
  	 .i_in         ({seq_rd_en}		),
  	 .i_condition  (1				),
  	 .o_out        ({seq_rd_en_axic})
  );
 
  always @ (posedge i_axi_clk) begin  
		 r_seq_rd_en_axic <= seq_rd_en_axic;  
  end
  
//stage 1: c_state  <= n_state;   
  always @ (posedge i_axi_clk) 
		 if(~i_axi_rst_n) 
  			c_state <= S_RD_IDLE;
  else		c_state <= n_state;   
//stage 2: n_state change
 always @ (*) 
         case(c_state)
                S_RD_IDLE  :      if(axif_burst_flag)        
				                                     n_state = S_RD;
				            else                     n_state = S_RD_IDLE;										   
                S_RD  :           if(axif_rd_done)   n_state = S_RD_IDLE;	
                            else                     n_state = S_RD;						 									 
         default : n_state = S_RD_IDLE;
  endcase
//stage 3:;
  always @ (posedge i_axi_clk) begin 
         case(n_state)
             S_RD_IDLE  :
					 begin 
//Set the burst length to AXI_MAX_BURST_LEN
							if(~r_seq_rd_en_axic & seq_rd_en_axic)
								axif_burst_flag <= 1'b1;
							else if(line_burst_cnt == AXI_BURST_TIMES)	
								axif_burst_flag <= 1'b0;
 
							if(~axif_burst_flag)   
								axif_rd_adrs <= lut_rd_out_seq_axic;
							else if(c_state == S_RD)    
								axif_rd_adrs <= axif_rd_adrs + ONE_MAX_BURST_BYTE; 
							
							if(line_burst_cnt == AXI_BURST_TIMES)  
								line_burst_cnt	<= 0;   
					 end	 
             S_RD  : begin 
			            if(c_state == S_RD_IDLE)
			                 axif_rd_start <= 1'b1;		
                        else 
						     axif_rd_start <= 1'b0; 
							 
			            if(c_state == S_RD_IDLE && line_burst_cnt == AXI_BURST_TIMES - 1)
							 axif_rd_len <= END_AXI_BURST_LEN-1;
						else if(c_state == S_RD_IDLE) 
							 axif_rd_len <= AXI_MAX_BURST_LEN-1;
							 
                        if(c_state == S_RD_IDLE) 
						     line_burst_cnt <= line_burst_cnt + 1'b1;
  
					end							 
             default : ;						  
         endcase 
  end 
  
  assign o_axif_rd_start 	= axif_rd_start	    ;
  assign o_axif_rd_adrs		= axif_rd_adrs		;
  assign o_axif_rd_len		= axif_rd_len	    ;
  assign o_axif_rd_dfull	= fifo_full         ;
  assign fifo_wr_en   		= i_axif_rd_dvalid  ;
  assign fifo_wr_data   	= i_axif_rd_data    ;
  assign axif_rd_done   	= i_axif_rd_done    ; 

isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         	) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (AXI_DATA_WIDTH	  	) ,
     .FIFO_DEPTH     (FIFO_DEPTH			)
)   
u_coe_cdc
(
     .Reset          ((~i_axi_rst_n) 		), //System Reset
     .WrClk          (i_axi_clk		    	), //(I)Wirte Clock
     .WrEn           (fifo_wr_en			), //(I)Write Enable
     .WrData         (fifo_wr_data			), //(I)Write Data
     .WrDNum         (fifo_wr_count			), //(O)Write Data Number In Fifo
     .WrFull         (fifo_full				), //(O)Write Full
     .RdClk          (i_pixel_clk       	), //(I)Read Clock
     .RdEn           (fifo_rd_en			), //(I)Read Enable
     .RdData         (fifo_rd_data			), //(O)Read Data
     .DataVal        (                  	), //(O)Data Valid
     .RdDNum         (						), //(O)Radd Data Number In Fifo
     .RdEmpty        (fifo_emtpty			)  //(O)Read FifoEmpty
);	

  assign fifo_rd_en = ~fifo_emtpty & (dwc_axis_tready);

  isp_stream_width_converter_downsizer#(
     .PIXEL_AXIS_USER_WIDTH (4					),
  	 .S_STREAM_WIDTH	    (AXI_DATA_WIDTH		),	//8/16/32/64/128/256
  	 .M_STREAM_WIDTH        (32					)
  )
  u_cdc_down_sizer
  (
      .i_pixel_clk	       		(i_pixel_clk				),//    
      .i_pixel_rst_n       		(i_pixel_rst_n				),//
	  .i_line_axi_end_beat_Bnum	(32/8						),
      .i_s_axis_tvalid     		(~fifo_emtpty				), 
      .o_s_axis_tready     		(dwc_axis_tready			), 
      .i_s_axis_tdata      		(fifo_rd_data				), 
      .i_s_axis_tuser      		(0							), 
  	  .o_m_axis_tvalid     		(coe_ram_wr_en				), 
      .i_m_axis_tready     		(1							), 
      .o_m_axis_tdata      		(coe_ram_wr_data			), 
      .o_m_axis_tuser      		( 							) 
  );

  always @ (posedge i_pixel_clk) begin 
		 if(!i_pixel_rst_n)
		     coe_ram_wr_addr <= 0;
	else if(seq_rd_en)
		     coe_ram_wr_addr <= 0;
	else if((~r_statistic_once & i_statistic_once))
		     coe_ram_wr_addr <= 0;
	else if(coe_ram_wr_en) 
			 coe_ram_wr_addr <= coe_ram_wr_addr + 1'b1;
	else if(coe_clc_wr_en)
			 coe_ram_wr_addr <= coe_ram_wr_addr + 1'b1;  
  end 


 

end 
endgenerate



 


endmodule
