////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/6/12 
// Module Name           :       low_frequency_FFC_base_grabber_card
// Tool Versions         :       modelsim 10.4
// Description           :       low_frequency_FFC_base_grabber_card     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/12             v1.0     :   File Created                       zhouyang

module low_frequency_FFC_base_grabber_card #(
     parameter    DEVICE_VENDOR          = "Xilinx"	,
     parameter    DEVICE_SERIES          = "artixuplus" 	,
     parameter    PIXEL_WIDTH            = 10   	,
     parameter    PIXEL_TAP_NUM          = 1    	,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 5120 	,
     parameter    PIXEL_LINE_HEIGHT_MAX  = 4096 	,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4  	     
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width          ,//
     input  logic [15:0]                                 i_height         ,//
     input  logic                                        i_lffc_en    	  ,
	 output logic [15:0]                                 o_x_block_num_act,                                       
	 output logic [15:0]         						 o_y_block_num_act,  
	 output logic [15:0]                                 o_x_block_num_max,                                       
	 output logic [15:0]         						 o_y_block_num_max,  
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
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser   //
);

  `include "./../../define_isp.sv"   

//cnt_levelhigh_bit
  function logic [4:0] fun_cnt_1_bit(input [15:0] a);
         return a[0]+a[1]+a[2]+a[3]+a[4]+a[5]+a[6]+a[7]+a[8]+a[9]+a[10]+a[11]+a[12]+a[13]+a[14]+a[15];		  
  endfunction

//find highest levelhigh bit
  function logic [4:0] fun_highest_1_bit(input [15:0] a);
         if(a[15]) return 15;
    else if(a[14]) return 14;	
    else if(a[13]) return 13;
    else if(a[12]) return 12;	
    else if(a[11]) return 11;
    else if(a[10]) return 10;
    else if(a[9 ]) return 9 ;
    else if(a[8 ]) return 8 ;
    else if(a[7 ]) return 7 ;
    else if(a[6 ]) return 6 ;
    else if(a[5 ]) return 5 ;	
    else if(a[4 ]) return 4 ;	
    else if(a[3 ]) return 3 ;	
    else if(a[2 ]) return 2 ;	
    else if(a[1 ]) return 1 ;	
    else           return 0 ;	
  endfunction
 
  localparam RAM_RD_LATENCY = 2;
  localparam MULT_LATENCY   = 4;
//decimal part width 
  localparam DECIMAL        = 12;
//LF_FFC coe data width 
  localparam TRUE_COE_WIDTH  = 16;
//RAM DATA WIDTH  
  localparam COE_WIDTH = 32;								  								  
//total block num
  localparam LFFFC_EXP_BLOCK_NUM = 32;
  localparam X_BLOCK_NUM_MAX = LFFFC_EXP_BLOCK_NUM;
  localparam Y_BLOCK_NUM_MAX = LFFFC_EXP_BLOCK_NUM;
  localparam BLOCK_NUM       = X_BLOCK_NUM_MAX * Y_BLOCK_NUM_MAX;  
  localparam RAM_DEEPTH      = X_BLOCK_NUM_MAX *(Y_BLOCK_NUM_MAX+1);
//weight width of decimal  
  localparam PIXEL_LINE_MAX        = PIXEL_LINE_WIDTH_MAX > PIXEL_LINE_HEIGHT_MAX ? PIXEL_LINE_WIDTH_MAX : PIXEL_LINE_HEIGHT_MAX;
  localparam DECIMAL_WEIGHT_WIDTH  = $clog2(PIXEL_LINE_MAX/LFFFC_EXP_BLOCK_NUM);  
   
  
  logic [15:0] cnt_x     =0;
  logic [15:0] cnt_x_sub =0;//counter x pixel at block
  logic [15:0] r_cnt_x   ;
  logic [15:0] cnt_y   =0;
  logic [15:0] cnt_y_sub =0;//counter y pixel at block
  logic [15:0] r_cnt_y   ;
  
  logic [15:0] xbs_cnt_1_bit    ;
  logic [15:0] xbs_highest_1_bit;
  logic [15:0] ybs_cnt_1_bit    ;
  logic [15:0] ybs_highest_1_bit;


  logic [15:0] x_block_size_maybe;//maybe block num a line
  logic [15:0] y_block_size_maybe;//maybe block num a line
  logic [15:0] x_block_num_act  ;//actully block num a line
  logic [15:0] y_block_num_act  ;//actully block num a line
  logic [15:0] x_block_size_act ;//actully block size x
  logic [15:0] y_block_size_act ;//actully block size y
  logic [15:0] block_cnt_y      ;//counter y block 
  
  
  logic r_lut_rd_en=0;

  logic                                        lut_wr_en    =0;
  logic [($clog2(RAM_DEEPTH))-1:0]             lut_wr_addr  =0;  
  logic [COE_WIDTH -1:0]                       lut_wr_din   =0;  
  logic                                        lut_rd_en    =0;
  logic [31:0]                                 lut_rd_addr  =0;  
  logic [($clog2(RAM_DEEPTH))-1:0]             lut_rd_addr0 =0; 
  logic [($clog2(RAM_DEEPTH))-1:0]             lut_rd_addr1 =0; 
  logic [COE_WIDTH -1:0]                       lut_rd_out0    ;   
  logic [COE_WIDTH -1:0]                       lut_rd_out1    ;  
  logic [RAM_RD_LATENCY-1:0]                   lut_rd_oce   =0; 
  logic                                        lut_rd_valid   ;
    
  logic [($clog2(RAM_DEEPTH))-1:0]             y_base_rd_addr ;//cnt_y/ACT_BLOCK_SIZE  
  
  logic                                        pixel_rd_en;  
  logic [PIXEL_TAP_NUM-1:0][TRUE_COE_WIDTH+PIXEL_WIDTH-1:0]   m_axis_tdata  ;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   s_axis_tdata     ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r0_s_axis_tdata  ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r_s_axis_tuser ;
  logic                                        r_s_axis_tvalid;
  logic [15:0][3:0]                            increase_data;//because max PIXEL_TAP_NUM = 16
  logic       [DECIMAL_WEIGHT_WIDTH:0]         x_weight      ;
  logic [15:0][DECIMAL_WEIGHT_WIDTH:0]         x_weight_list ;
  logic       [DECIMAL_WEIGHT_WIDTH:0]         x_weight_cycle;//a cycle max x_weight
  logic       [DECIMAL_WEIGHT_WIDTH:0]         y_weight      ;
  logic [15:0][DECIMAL_WEIGHT_WIDTH:0]         y_weight_list ;
  
  
  
  
  logic [TRUE_COE_WIDTH -1:0] line0_fro_coe,line0_beh_coe;//front and behind coe of above pixel  
  logic [TRUE_COE_WIDTH -1:0] line1_fro_coe,line1_beh_coe;//front and behind coe of under pixel  

//an interger bit
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH:0] fro_wei,beh_wei=0;//front and behind weight
  logic                    [DECIMAL_WEIGHT_WIDTH:0] abo_wei,und_wei  ;//above and under weight  
  logic                    [DECIMAL_WEIGHT_WIDTH:0] r_abo_wei,r_und_wei;//above and under weight  
//first interpolation resualt  
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_fro_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_beh_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line0_fro_add_beh_res;
  logic [PIXEL_TAP_NUM-1:0][                       TRUE_COE_WIDTH-1:0] line0_fro_add_beh_res_int;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_fro_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_beh_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] line1_fro_add_beh_res;
  logic [PIXEL_TAP_NUM-1:0][                       TRUE_COE_WIDTH-1:0] line1_fro_add_beh_res_int;
//second interpolation resualt 
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] abo_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] und_mult_res;
  logic [PIXEL_TAP_NUM-1:0][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH:0] abo_add_und_res;
  logic [PIXEL_TAP_NUM-1:0][                       TRUE_COE_WIDTH-1:0] abo_add_und_res_int;
 
  
  assign o_s_axis_tready   = i_m_axis_tready; 
  assign o_x_block_num_max = LFFFC_EXP_BLOCK_NUM;
  assign o_y_block_num_max = LFFFC_EXP_BLOCK_NUM;
  assign o_x_block_num_act     = x_block_num_act;
  assign o_y_block_num_act     = y_block_num_act;
//-----------------------Block preprocessing--------------------------------------
//actully BLOCK_SIZE

//1.Divide, round up  
  always @ (posedge i_pixel_clk) begin 
         if(|i_width[$clog2(LFFFC_EXP_BLOCK_NUM) -1:0])
             x_block_size_maybe <= i_width[15:$clog2(LFFFC_EXP_BLOCK_NUM)] + 1'b1;
    else     x_block_size_maybe <= i_width[15:$clog2(LFFFC_EXP_BLOCK_NUM)];    
  end 
  
  always @ (posedge i_pixel_clk) begin 
         if(|i_height[$clog2(LFFFC_EXP_BLOCK_NUM) -1:0])
             y_block_size_maybe <= i_height[15:$clog2(LFFFC_EXP_BLOCK_NUM)] + 1'b1;
    else     y_block_size_maybe <= i_height[15:$clog2(LFFFC_EXP_BLOCK_NUM)];   
  end
//2. Take the nearest 2^n

  always @ (posedge i_pixel_clk) begin
         xbs_cnt_1_bit     <= fun_cnt_1_bit(x_block_size_maybe);
         xbs_highest_1_bit <= fun_highest_1_bit(x_block_size_maybe);
  end  

  always @ (posedge i_pixel_clk) begin
         ybs_cnt_1_bit     <= fun_cnt_1_bit(y_block_size_maybe);
         ybs_highest_1_bit <= fun_highest_1_bit(y_block_size_maybe);
  end

  always @ (posedge i_pixel_clk) begin 
         if(xbs_cnt_1_bit > 1) begin 
             case(xbs_highest_1_bit)
                 15 : begin x_block_size_act <= 2**16; x_block_num_act <= i_width[15   ];end
				 14 : begin x_block_size_act <= 2**15; x_block_num_act <= i_width[15   ];end
				 13 : begin x_block_size_act <= 2**14; x_block_num_act <= i_width[15:14];end
				 12 : begin x_block_size_act <= 2**13; x_block_num_act <= i_width[15:13];end
				 11 : begin x_block_size_act <= 2**12; x_block_num_act <= i_width[15:12];end
				 10 : begin x_block_size_act <= 2**11; x_block_num_act <= i_width[15:11];end
				 9  : begin x_block_size_act <= 2**10; x_block_num_act <= i_width[15:10];end
				 8  : begin x_block_size_act <= 2**9 ; x_block_num_act <= i_width[15:9 ];end
				 7  : begin x_block_size_act <= 2**8 ; x_block_num_act <= i_width[15:8 ];end
				 6  : begin x_block_size_act <= 2**7 ; x_block_num_act <= i_width[15:7 ];end
                 5  : begin x_block_size_act <= 2**6 ; x_block_num_act <= i_width[15:6 ];end
                 4  : begin x_block_size_act <= 2**5 ; x_block_num_act <= i_width[15:5 ];end
                 3  : begin x_block_size_act <= 2**4 ; x_block_num_act <= i_width[15:4 ];end
                 2  : begin x_block_size_act <= 2**3 ; x_block_num_act <= i_width[15:3 ];end
                 1  : begin x_block_size_act <= 2**2 ; x_block_num_act <= i_width[15:2 ];end
                 0  : begin x_block_size_act <= 2**1 ; x_block_num_act <= i_width[15:1 ];end
             default: begin x_block_size_act <= 2**16; x_block_num_act <= i_width[15:0 ];end
             endcase                                                                 
	end else begin                                                                   
             case(xbs_highest_1_bit)                              
                 15 : begin x_block_size_act <= 2**15; x_block_num_act <= i_width[15:15];end
				 14 : begin x_block_size_act <= 2**14; x_block_num_act <= i_width[15:14];end
				 13 : begin x_block_size_act <= 2**13; x_block_num_act <= i_width[15:13];end
				 12 : begin x_block_size_act <= 2**12; x_block_num_act <= i_width[15:12];end
				 11 : begin x_block_size_act <= 2**11; x_block_num_act <= i_width[15:11];end
				 10 : begin x_block_size_act <= 2**10; x_block_num_act <= i_width[15:10];end
				 9  : begin x_block_size_act <= 2**9 ; x_block_num_act <= i_width[15:9 ];end
				 8  : begin x_block_size_act <= 2**8 ; x_block_num_act <= i_width[15:8 ];end
				 7  : begin x_block_size_act <= 2**7 ; x_block_num_act <= i_width[15:7 ];end
				 6  : begin x_block_size_act <= 2**6 ; x_block_num_act <= i_width[15:6 ];end
                 5  : begin x_block_size_act <= 2**5 ; x_block_num_act <= i_width[15:5 ];end
                 4  : begin x_block_size_act <= 2**4 ; x_block_num_act <= i_width[15:4 ];end
                 3  : begin x_block_size_act <= 2**3 ; x_block_num_act <= i_width[15:3 ];end
                 2  : begin x_block_size_act <= 2**2 ; x_block_num_act <= i_width[15:2 ];end
                 1  : begin x_block_size_act <= 2**1 ; x_block_num_act <= i_width[15:1 ];end
                 0  : begin x_block_size_act <= 2**0 ; x_block_num_act <= i_width[15:0 ];end
             default: begin x_block_size_act <= 2**15; x_block_num_act <= i_width[15:0 ];end
             endcase
    
	end
  end
//y
  always @ (posedge i_pixel_clk) begin 
         if(ybs_cnt_1_bit) begin 
             case(ybs_highest_1_bit)
                 15 : begin y_block_size_act <= 2**16; y_block_num_act <= i_height[15   ];end
				 14 : begin y_block_size_act <= 2**15; y_block_num_act <= i_height[15   ];end
				 13 : begin y_block_size_act <= 2**14; y_block_num_act <= i_height[15:14];end
				 12 : begin y_block_size_act <= 2**13; y_block_num_act <= i_height[15:13];end
				 11 : begin y_block_size_act <= 2**12; y_block_num_act <= i_height[15:12];end
				 10 : begin y_block_size_act <= 2**11; y_block_num_act <= i_height[15:11];end
				 9  : begin y_block_size_act <= 2**10; y_block_num_act <= i_height[15:10];end
				 8  : begin y_block_size_act <= 2**9 ; y_block_num_act <= i_height[15:9 ];end
				 7  : begin y_block_size_act <= 2**8 ; y_block_num_act <= i_height[15:8 ];end
				 6  : begin y_block_size_act <= 2**7 ; y_block_num_act <= i_height[15:7 ];end
                 5  : begin y_block_size_act <= 2**6 ; y_block_num_act <= i_height[15:6 ];end
                 4  : begin y_block_size_act <= 2**5 ; y_block_num_act <= i_height[15:5 ];end
                 3  : begin y_block_size_act <= 2**4 ; y_block_num_act <= i_height[15:4 ];end
                 2  : begin y_block_size_act <= 2**3 ; y_block_num_act <= i_height[15:3 ];end
                 1  : begin y_block_size_act <= 2**2 ; y_block_num_act <= i_height[15:2 ];end
                 0  : begin y_block_size_act <= 2**1 ; y_block_num_act <= i_height[15:1 ];end
             default: begin y_block_size_act <= 2**16; y_block_num_act <= i_height[15:0 ];end
             endcase 
	end else begin 
             case(ybs_highest_1_bit)
                 15 : begin y_block_size_act <= 2**15; y_block_num_act <= i_height[15:15];end
				 14 : begin y_block_size_act <= 2**14; y_block_num_act <= i_height[15:14];end
				 13 : begin y_block_size_act <= 2**13; y_block_num_act <= i_height[15:13];end
				 12 : begin y_block_size_act <= 2**12; y_block_num_act <= i_height[15:12];end
				 11 : begin y_block_size_act <= 2**11; y_block_num_act <= i_height[15:11];end
				 10 : begin y_block_size_act <= 2**10; y_block_num_act <= i_height[15:10];end
				 9  : begin y_block_size_act <= 2**9 ; y_block_num_act <= i_height[15:9 ];end
				 8  : begin y_block_size_act <= 2**8 ; y_block_num_act <= i_height[15:8 ];end
				 7  : begin y_block_size_act <= 2**7 ; y_block_num_act <= i_height[15:7 ];end
				 6  : begin y_block_size_act <= 2**6 ; y_block_num_act <= i_height[15:6 ];end
                 5  : begin y_block_size_act <= 2**5 ; y_block_num_act <= i_height[15:5 ];end
                 4  : begin y_block_size_act <= 2**4 ; y_block_num_act <= i_height[15:4 ];end
                 3  : begin y_block_size_act <= 2**3 ; y_block_num_act <= i_height[15:3 ];end
                 2  : begin y_block_size_act <= 2**2 ; y_block_num_act <= i_height[15:2 ];end
                 1  : begin y_block_size_act <= 2**1 ; y_block_num_act <= i_height[15:1 ];end
                 0  : begin y_block_size_act <= 2**0 ; y_block_num_act <= i_height[15:0 ];end
             default: begin y_block_size_act <= 2**16; y_block_num_act <= i_height[15:0 ];end
             endcase
	end
  end	 
//-----------------------End Block preprocessing-------------------------------------- 
  

//lut rd wr  
  always @ (posedge i_pixel_clk) begin
		lut_wr_en        <= i_lut_wr_en;
		
		if(i_lut_wr_en)
		     lut_wr_addr <= i_lut_wr_addr[31:2];

		if(i_lut_wr_en)   
		     lut_wr_din <= i_lut_wr_din;

		lut_rd_en       <= i_lut_rd_en;
//lut out enable 
        lut_rd_oce      <= {lut_rd_oce[RAM_RD_LATENCY-2:0],i_lut_rd_en};;	
  end	
	
 //stream delay =  1
syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (1)
)
u_sync_pixel_rd_en
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         (i_s_axis_tvalid     ),
	 .i_condition  (i_m_axis_tready     ),
	 .o_out        (pixel_rd_en         )
);	
  

syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (2)
)
u_sync_rd_valid
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         (lut_rd_en           ),
	 .i_condition  (1'b1                ),
	 .o_out        (lut_rd_valid        )
);	
  
//each line star addr of block
 // assign y_base_rd_addr = cnt_y/y_block_num_act * LFFFC_EXP_BLOCK_NUM;  
  always @ (*) begin 
     case(y_block_size_act) //block_cnt_y = cnt_y/y_block_size_act
	    2**15 : block_cnt_y = cnt_y[15:15];
		2**14 : block_cnt_y = cnt_y[15:14];
		2**13 : block_cnt_y = cnt_y[15:13];
		2**12 : block_cnt_y = cnt_y[15:12];
		2**11 : block_cnt_y = cnt_y[15:11];
		2**10 : block_cnt_y = cnt_y[15:10];
		2**9  : block_cnt_y = cnt_y[15:9 ];
		2**8  : block_cnt_y = cnt_y[15:8 ];
		2**7  : block_cnt_y = cnt_y[15:7 ];
		2**6  : block_cnt_y = cnt_y[15:6 ];
		2**5  : block_cnt_y = cnt_y[15:5 ];
		2**4  : block_cnt_y = cnt_y[15:4 ];
		2**3  : block_cnt_y = cnt_y[15:3 ];
		2**2  : block_cnt_y = cnt_y[15:2 ];
		2**1  : block_cnt_y = cnt_y[15:1 ];
		2**0  : block_cnt_y = cnt_y[15:0 ];
	  default : block_cnt_y = cnt_y[15   ];  
	 endcase  
  end 	  

  multiplier_top_isp #(
     .DEVICE_VENDOR (DEVICE_VENDOR              ),
     .DEVICE_SERIES (DEVICE_SERIES              ),
     .WIDTH_IN_A    (16                         ),
     .WIDTH_IN_B    (1+$clog2(LFFFC_EXP_BLOCK_NUM)),
  	 .LATENCY       (MULT_LATENCY               )
  )
  u_mult_y_base_rd_addr
  (
  	 .i_clk         (i_pixel_clk                ),
  	 .i_clk_en      (i_m_axis_tready            ),
  	 .i_data_a      (block_cnt_y                ),
  	 .i_data_b      (LFFFC_EXP_BLOCK_NUM        ),
  	 .o_data_r      (y_base_rd_addr             )	 
  );	
//lut_rd_out latency = 1
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en) begin 
             lut_rd_addr  <= i_lut_rd_addr;		  
		     lut_rd_addr0 <= i_lut_rd_addr[31:2];
	end	else if(i_m_axis_tready) begin    
	         case(x_block_size_act)  
                 2**15 : lut_rd_addr0 <= cnt_x[15:15] + y_base_rd_addr;  
                 2**14 : lut_rd_addr0 <= cnt_x[15:14] + y_base_rd_addr;  
                 2**13 : lut_rd_addr0 <= cnt_x[15:13] + y_base_rd_addr;  
                 2**12 : lut_rd_addr0 <= cnt_x[15:12] + y_base_rd_addr;  
                 2**11 : lut_rd_addr0 <= cnt_x[15:11] + y_base_rd_addr;  
                 2**10 : lut_rd_addr0 <= cnt_x[15:10] + y_base_rd_addr;  
                 2**9  : lut_rd_addr0 <= cnt_x[15:9 ] + y_base_rd_addr;  
                 2**8  : lut_rd_addr0 <= cnt_x[15:8 ] + y_base_rd_addr;  
                 2**7  : lut_rd_addr0 <= cnt_x[15:7 ] + y_base_rd_addr;  
                 2**6  : lut_rd_addr0 <= cnt_x[15:6 ] + y_base_rd_addr;  
                 2**5  : lut_rd_addr0 <= cnt_x[15:5 ] + y_base_rd_addr;  
                 2**4  : lut_rd_addr0 <= cnt_x[15:4 ] + y_base_rd_addr;  
                 2**3  : lut_rd_addr0 <= cnt_x[15:3 ] + y_base_rd_addr;  
                 2**2  : lut_rd_addr0 <= cnt_x[15:2 ] + y_base_rd_addr;  
                 2**1  : lut_rd_addr0 <= cnt_x[15:1 ] + y_base_rd_addr;  
                 2**0  : lut_rd_addr0 <= cnt_x[15:0 ] + y_base_rd_addr;  
				default: lut_rd_addr0 <= cnt_x[15:0 ] + y_base_rd_addr;  
             endcase 
    end				 
  end
//lut_rd_out latency = 1
//sel next line block coe
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en)  
		     lut_rd_addr1 <= i_lut_rd_addr[31:2]; 
	else if(i_m_axis_tready) begin    
	         case(x_block_size_act)  
                 2**15 : lut_rd_addr1 <= cnt_x[15:15] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**14 : lut_rd_addr1 <= cnt_x[15:14] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**13 : lut_rd_addr1 <= cnt_x[15:13] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**12 : lut_rd_addr1 <= cnt_x[15:12] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**11 : lut_rd_addr1 <= cnt_x[15:11] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**10 : lut_rd_addr1 <= cnt_x[15:10] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**9  : lut_rd_addr1 <= cnt_x[15:9 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**8  : lut_rd_addr1 <= cnt_x[15:8 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**7  : lut_rd_addr1 <= cnt_x[15:7 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**6  : lut_rd_addr1 <= cnt_x[15:6 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**5  : lut_rd_addr1 <= cnt_x[15:5 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**4  : lut_rd_addr1 <= cnt_x[15:4 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**3  : lut_rd_addr1 <= cnt_x[15:3 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**2  : lut_rd_addr1 <= cnt_x[15:2 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**1  : lut_rd_addr1 <= cnt_x[15:1 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
                 2**0  : lut_rd_addr1 <= cnt_x[15:0 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
				default: lut_rd_addr1 <= cnt_x[15:0 ] + y_base_rd_addr + LFFFC_EXP_BLOCK_NUM;  
             endcase 
    end				  		 
  end
  
  
//sel lut_rd out  
  always @ (posedge i_pixel_clk) begin 
         o_lut_rd_valid <= lut_rd_valid;
		 o_lut_rd_dout  <= lut_rd_out0;
  end  
//counter x
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_eol)  
		     cnt_x <= 0;
    else if(`i_pixel_valid)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM;
  end
  
//counter y
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_eof)  
		     cnt_y <= 0;
    else if(`i_pixel_valid & `i_eol)
		     cnt_y <= cnt_y + 1'b1;
  end
//lut_rd_out latency = 1+RAM_RD_LATENCY
//delay MULT_LATENCY+RAM_RD_LATENCY
two_port_ram_isp 
#(
    .DATA_WIDTH      (COE_WIDTH     ),  // Data Width
    .DATA_DEEPTH     (RAM_DEEPTH    ),  // Data Depth   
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


//lut_rd_out latency = 1+RAM_RD_LATENCY
//delay MULT_LATENCY+RAM_RD_LATENCY
two_port_ram_isp 
#(
    .DATA_WIDTH      (COE_WIDTH     ),  // Data Width
    .DATA_DEEPTH     (RAM_DEEPTH    ),  // Data Depth   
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
//interpolation weight

  always @ (posedge i_pixel_clk) begin
    for(int i=0;i<16;i++)begin 
         case(x_block_size_act)                                   
             2**15  : if(DECIMAL_WEIGHT_WIDTH >=15) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 15));
			 2**14  : if(DECIMAL_WEIGHT_WIDTH >=14) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 14));
			 2**13  : if(DECIMAL_WEIGHT_WIDTH >=13) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 13));
			 2**12  : if(DECIMAL_WEIGHT_WIDTH >=12) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 12));
			 2**11  : if(DECIMAL_WEIGHT_WIDTH >=11) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 11));
			 2**10  : if(DECIMAL_WEIGHT_WIDTH >=10) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 10));
			 2**9   : if(DECIMAL_WEIGHT_WIDTH >=9 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 9 ));
			 2**8   : if(DECIMAL_WEIGHT_WIDTH >=8 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 8 ));
			 2**7   : if(DECIMAL_WEIGHT_WIDTH >=7 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 7 ));
			 2**6   : if(DECIMAL_WEIGHT_WIDTH >=6 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 6 ));
			 2**5   : if(DECIMAL_WEIGHT_WIDTH >=5 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 5 ));
             2**4   : if(DECIMAL_WEIGHT_WIDTH >=4 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 4 ));
             2**3   : if(DECIMAL_WEIGHT_WIDTH >=3 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 3 ));
             2**2   : if(DECIMAL_WEIGHT_WIDTH >=2 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 2 ));
             2**1   : if(DECIMAL_WEIGHT_WIDTH >=1 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 1 ));
             2**0   : if(DECIMAL_WEIGHT_WIDTH >=0 ) x_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 0 ));
		     default:                               x_weight_list[i] <= 0; 
         endcase 
	end	 
  end
  
  assign x_weight_cycle = x_weight_list[PIXEL_TAP_NUM];

  always @ (posedge i_pixel_clk) begin
    for(int i=0;i<16;i++)begin 
         case(y_block_size_act)                                   
             2**15  : if(DECIMAL_WEIGHT_WIDTH >=15) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 15));
			 2**14  : if(DECIMAL_WEIGHT_WIDTH >=14) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 14));
			 2**13  : if(DECIMAL_WEIGHT_WIDTH >=13) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 13));
			 2**12  : if(DECIMAL_WEIGHT_WIDTH >=12) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 12));
			 2**11  : if(DECIMAL_WEIGHT_WIDTH >=11) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 11));
			 2**10  : if(DECIMAL_WEIGHT_WIDTH >=10) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 10));
			 2**9   : if(DECIMAL_WEIGHT_WIDTH >=9 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 9 ));
			 2**8   : if(DECIMAL_WEIGHT_WIDTH >=8 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 8 ));
			 2**7   : if(DECIMAL_WEIGHT_WIDTH >=7 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 7 ));
			 2**6   : if(DECIMAL_WEIGHT_WIDTH >=6 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 6 ));
			 2**5   : if(DECIMAL_WEIGHT_WIDTH >=5 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 5 ));
             2**4   : if(DECIMAL_WEIGHT_WIDTH >=4 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 4 ));
             2**3   : if(DECIMAL_WEIGHT_WIDTH >=3 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 3 ));
             2**2   : if(DECIMAL_WEIGHT_WIDTH >=2 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 2 ));
             2**1   : if(DECIMAL_WEIGHT_WIDTH >=1 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 1 ));
             2**0   : if(DECIMAL_WEIGHT_WIDTH >=0 ) y_weight_list[i] <= increase_data[i]*(2**(DECIMAL_WEIGHT_WIDTH - 0 ));
		     default:                               y_weight_list[i] <= 0; 
         endcase 
	end	 
  end

//cnt_x_sub = cnt_x%x_block_size_act
  always @ (*) begin
         case(x_block_size_act)                                   
             2**15  : cnt_x_sub = cnt_x[15-1:0];
			 2**14  : cnt_x_sub = cnt_x[14-1:0];
			 2**13  : cnt_x_sub = cnt_x[13-1:0];
			 2**12  : cnt_x_sub = cnt_x[12-1:0];
			 2**11  : cnt_x_sub = cnt_x[11-1:0];
			 2**10  : cnt_x_sub = cnt_x[10-1:0];
			 2**9   : cnt_x_sub = cnt_x[9 -1:0];
			 2**8   : cnt_x_sub = cnt_x[8 -1:0];
			 2**7   : cnt_x_sub = cnt_x[7 -1:0];
			 2**6   : cnt_x_sub = cnt_x[6 -1:0];
			 2**5   : cnt_x_sub = cnt_x[5 -1:0];
             2**4   : cnt_x_sub = cnt_x[4 -1:0];
             2**3   : cnt_x_sub = cnt_x[3 -1:0];
             2**2   : cnt_x_sub = cnt_x[2 -1:0];
             2**1   : cnt_x_sub = cnt_x[1 -1:0];
             2**0   : cnt_x_sub = 0;
		     default: cnt_x_sub = 0; 
         endcase 
  end

//cnt_y_sub = cnt_y%y_block_size_act
  always @ (*) begin
         case(y_block_size_act)                                   
             2**15  : cnt_y_sub = cnt_y[15-1:0];
			 2**14  : cnt_y_sub = cnt_y[14-1:0];
			 2**13  : cnt_y_sub = cnt_y[13-1:0];
			 2**12  : cnt_y_sub = cnt_y[12-1:0];
			 2**11  : cnt_y_sub = cnt_y[11-1:0];
			 2**10  : cnt_y_sub = cnt_y[10-1:0];
			 2**9   : cnt_y_sub = cnt_y[9 -1:0];
			 2**8   : cnt_y_sub = cnt_y[8 -1:0];
			 2**7   : cnt_y_sub = cnt_y[7 -1:0];
			 2**6   : cnt_y_sub = cnt_y[6 -1:0];
			 2**5   : cnt_y_sub = cnt_y[5 -1:0];
             2**4   : cnt_y_sub = cnt_y[4 -1:0];
             2**3   : cnt_y_sub = cnt_y[3 -1:0];
             2**2   : cnt_y_sub = cnt_y[2 -1:0];
             2**1   : cnt_y_sub = cnt_y[1 -1:0];
             2**0   : cnt_y_sub = 0;
		     default: cnt_y_sub = 0; 
         endcase 
  end


////base weight 
//latency = MULT_LATENCY
  multiplier_top_isp #(
     .DEVICE_VENDOR (DEVICE_VENDOR ),
     .DEVICE_SERIES (DEVICE_SERIES ),
     .WIDTH_IN_A    (PIXEL_WIDTH   ),
     .WIDTH_IN_B    (DECIMAL_WEIGHT_WIDTH+1),
  	 .LATENCY       (MULT_LATENCY  )
  )
  u_multiplier_x_weight
  (
  	 .i_clk         (i_pixel_clk     ),
  	 .i_clk_en      (i_m_axis_tready ),
  	 .i_data_a      (cnt_x_sub       ),
  	 .i_data_b      (x_weight_list[1]),
  	 .o_data_r      (x_weight        )	 
  );

  multiplier_top_isp #(
     .DEVICE_VENDOR (DEVICE_VENDOR ),
     .DEVICE_SERIES (DEVICE_SERIES ),
     .WIDTH_IN_A    (PIXEL_WIDTH   ),
     .WIDTH_IN_B    (DECIMAL_WEIGHT_WIDTH+1),
  	 .LATENCY       (MULT_LATENCY  )
  )
  u_multiplier_y_weight
  (
  	 .i_clk         (i_pixel_clk     ),
  	 .i_clk_en      (i_m_axis_tready ),
  	 .i_data_a      (cnt_y_sub       ),
  	 .i_data_b      (y_weight_list[1]),
  	 .o_data_r      (y_weight        )	 
  );

//weight latency = MULT_LATENCY + 1
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready)begin 
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         fro_wei[i] <= {1'b1,{DECIMAL_WEIGHT_WIDTH{1'b0}}} - x_weight - x_weight_list[i]; 
         beh_wei[i] <= x_weight + x_weight_list[i]; 
 		 
         abo_wei    <= {1'b1,{DECIMAL_WEIGHT_WIDTH{1'b0}}} - y_weight; 
         und_wei    <= y_weight; 
 	 end
    end
  end

syncroniser_isp #(
     .WIDTH        (32              ),
	 .SYNC_LATENCY (MULT_LATENCY + 1-(RAM_RD_LATENCY+1))
)
u_line0_weight_delay_0
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         (lut_rd_out0      ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({line0_fro_coe,line0_beh_coe})
);
  
syncroniser_isp #(
     .WIDTH        (32              ),
	 .SYNC_LATENCY (MULT_LATENCY + 1-(RAM_RD_LATENCY+1))
)
u_line1_weight_delay_0
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         (lut_rd_out1      ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({line1_fro_coe,line1_beh_coe})
);
  
  
  
//stream delay = MULT_LATENCY*2 + 1 
//first interpolation
genvar j;
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : FIR_WEIGHT_MULT_COE
	
//line0 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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
//stream delay = MULT_LATENCY*2 + 2  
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
         line0_fro_add_beh_res_int[i] = line0_fro_add_beh_res[i][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_WEIGHT_WIDTH];
         line1_fro_add_beh_res_int[i] = line1_fro_add_beh_res[i][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_WEIGHT_WIDTH];
    end
  end
 
 
//delay stream to align coe
syncroniser_isp #(
     .WIDTH        ((DECIMAL_WEIGHT_WIDTH+1)*2),
	 .SYNC_LATENCY (1+ MULT_LATENCY           )
)
u_abo_und_wei_delay
(	 .i_clk        (i_pixel_clk          ),
	 .i_in         ({abo_wei,und_wei}    ),
	 .i_condition  (i_m_axis_tready      ),
	 .o_out        ({r_abo_wei,r_und_wei})
);
 
 
//stream delay = MULT_LATENCY*3 + 2 
//second interpolation
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : SEC_WEIGHT_MULT_COE
	
//line0 interpolation
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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
             .WIDTH_IN_A    (DECIMAL_WEIGHT_WIDTH+1),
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

//stream delay = MULT_LATENCY*3 + 3 
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready)begin 
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         abo_add_und_res[i] <= abo_mult_res[i] + und_mult_res[i] ;  
	 end                               
    end
  end

  always @ (*) begin
     for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
         abo_add_und_res_int[i] = abo_add_und_res[i][DECIMAL_WEIGHT_WIDTH + TRUE_COE_WIDTH : DECIMAL_WEIGHT_WIDTH];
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
	 .SYNC_LATENCY (MULT_LATENCY*3 + 3         )
)
u_stream_delay_1
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         (s_axis_tdata     ),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        (r0_s_axis_tdata  )
);


//stream delay = MULT_LATENCY*4 + 3 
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
	 .SYNC_LATENCY (MULT_LATENCY*4 + 3     )
)
u_tuser_delay
(	 .i_clk        (i_pixel_clk      ),
	 .i_in         ({i_s_axis_tvalid,i_s_axis_tuser}),
	 .i_condition  (i_m_axis_tready  ),
	 .o_out        ({r_s_axis_tvalid,r_s_axis_tuser}  )
);

  logic toggle_en; 
 

frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   (i_lffc_en                ),//
     .i_axis_valid_bac  (r_s_axis_tvalid          ),//
     .i_axis_tuser_bac  (r_s_axis_tuser           ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (toggle_en                ) 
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



endmodule
