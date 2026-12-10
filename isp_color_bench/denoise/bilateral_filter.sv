////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/1/25 
// Module Name           :       bilateral_filter
// Tool Versions         :       TD5.6.2 & modelsim 10.6d
// Description           :       bilateral_filter     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/1/25            v1.0     :     File Created                       zhouyang  
//2024/4/02            v2.0     :     1:Gs*Gr at LUT                     zhouyang  
//2024/4/02            v2.0     :     2:matrix module standalone                
//2024/4/02            v2.0     :     3:add RAM_RD_LATENCY parameter  
//2024/4/02            v2.0     :     4:ram ip by self   
//2024/4/02            v2.0     :     5:star pixel and end pixel be equal to near pixel        
//2024/4/02            v2.0     :     6:line 394 r_m_lval[1+RAM_RD_LATENCY+LATENCY+3] to 1                
//2024/4/25            v2.1     :     optimal comb logic     
//2024/5/23            v3.0     :     to axi_stream interface ,delete i_lut_en 


////////////////////////////////////////////////////////////////////////////////////////////////////////
//  Wp = Gr0 * Gs0 + Gr1 * Gs1 +...+ Gr8 * Gs8
//  OUT = (Gr0*Gs0*Iq0 + Gr1*Gs1*Iq1 +...+ Gr8*Gs8*Iq8)/Wp
//2026/12/10            v3.1     :     tvalid / tuser delay line width 1 + PIXEL_AXIS_USER_WIDTH (was 5: tvalid lost when tuser > 4 bits)

module bilateral_filter#(
     parameter DEVICE_VENDOR         = "Anlu",
     parameter DEVICE_SERIES         = "Ph1" ,
	 parameter PIXEL_TAP_NUM         = 4     ,
	 parameter PIXEL_WIDTH	         = 10    ,
	 parameter PIXEL_AXIS_USER_WIDTH = 4     ,
	 parameter PIXEL_LINE_WIDTH_MAX  = 5120  ,
	 parameter DECIMAL_WIDTH         = 8     
)    
(    
	 input	logic 		 						             i_pixel_clk         ,
	 input	logic 		 						             i_pixel_rst_n       ,
	 input  logic                                            i_filter_en         , 
     input  logic [15:0] 									 i_x_width           ,
     input  logic [15:0] 									 i_y_height          ,
     input  logic                                            i_s_axis_tvalid  	 ,//
     output logic                                            o_s_axis_tready  	 ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      i_s_axis_tdata   	 ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser   	 ,//
     output logic                                            o_m_axis_tvalid =0  ,//
     input  logic                                            i_m_axis_tready     ,//	
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  	 o_m_axis_tdata      ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser  =0  ,//													
	 input	logic 			                                 i_lut_wr_en		 ,
	 input 	logic	[31:0] 	                                 i_lut_wr_addr	     ,
	 input 	logic	[31:0]	                                 i_lut_wr_din	     ,
	 input 	logic			                                 i_lut_rd_en		 ,
	 input	logic 	[31:0] 	                                 i_lut_rd_addr	     ,
	 output	logic	[31:0] 	                                 o_lut_rd_dout	     ,	
     output	logic                                            o_lut_rd_valid		
); 

  `include "./../define_isp.sv"
  
  localparam LATENCY        = DECIMAL_WIDTH + PIXEL_WIDTH +4  ;
  localparam MULT_LATENCY   = 2                ;
  localparam RAM_RD_LATENCY = 2                ;
  
//absolute_value
  function logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] function_abs (input [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] a , b);
        for(int i=0;i<PIXEL_TAP_NUM;i++)
		  if(a[i] < b[i])
            return b[i] - a[i];
          else 
            return a[i] - b[i];		  
  endfunction  
//3x3 matrix pixel
  logic [15:0]                                       cnt_y=0;   
  logic                                              matrix_3x3_tvalid;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]    matrix_3x3_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                  matrix_3x3_tuser ;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH - 1:0]  pre_matrix_3x3_tdata =0;//pretreat
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH - 1:0]  r_pre_matrix;//
  logic                                              r_matrix_3x3_tvalid;
//ram of coe   
  logic                                              Gs_Mult_Gr_ram_wr_en  =0;
  logic [31:0]                                       Gs_Mult_Gr_ram_wr_addr=0;
  logic [DECIMAL_WIDTH*1:0]                          Gs_Mult_Gr_ram_wr_data=0;
  logic                                              Gs_Mult_Gr_ram_rd_en  =0;
  logic [PIXEL_TAP_NUM-1:0][8:0][31:0]               Gs_Mult_Gr_ram_rd_addr=0;
  logic [PIXEL_TAP_NUM-1:0][8:0][DECIMAL_WIDTH*1:0]  Gs_Mult_Gr_ram_rd_data;

  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]   abs_value;

  logic [PIXEL_TAP_NUM-1:0][8:0][1*DECIMAL_WIDTH + PIXEL_WIDTH :0] Gs_mul_Gr_mul_Iq; 
  
  logic [PIXEL_TAP_NUM-1:0][3:0][DECIMAL_WIDTH+1:0] Wp1=0;
  logic [PIXEL_TAP_NUM-1:0][1:0][DECIMAL_WIDTH+2:0] Wp2=0;
  logic [PIXEL_TAP_NUM-1:0]     [DECIMAL_WIDTH+3:0] Wp =0;

  logic [PIXEL_TAP_NUM-1:0][3:0][DECIMAL_WIDTH + PIXEL_WIDTH+1:0] Wp_Iq1=0;
  logic [PIXEL_TAP_NUM-1:0][1:0][DECIMAL_WIDTH + PIXEL_WIDTH+2:0] Wp_Iq2=0;
  logic [PIXEL_TAP_NUM-1:0]     [DECIMAL_WIDTH + PIXEL_WIDTH+3:0] Wp_Iq =0;   
  
  logic [PIXEL_TAP_NUM-1:0] [DECIMAL_WIDTH+3:0] r_Wp;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] div_dout ;
  
  logic [RAM_RD_LATENCY-1:0] r_i_lut_rd_en=0;
  
  logic                                       m_axis_tvalid;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           m_axis_tuser ;

  logic filter_en; 
  logic                                            r_s_axis_tvalid; 
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      r_s_axis_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                r_s_axis_tuser ;


  assign o_s_axis_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk) begin
         r_i_lut_rd_en <= {r_i_lut_rd_en[0],i_lut_rd_en};
  end  
//get matrix
matrix_3x3_gen#(
	.PIXEL_WIDTH            (PIXEL_WIDTH           ),
	.PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
	.PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
	.PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX  )	
)
u_matrix_3x3_gen    
(    
	.i_pixel_clk	  (i_pixel_clk		),//    
	.i_pixel_rst_n	  (i_pixel_rst_n	),
	.i_x_width        (i_x_width		),
	.i_y_height       (i_y_height		),
	.i_s_axis_tvalid  (i_s_axis_tvalid	),//
	.o_s_axis_tready  (             	),//
	.i_s_axis_tdata   (i_s_axis_tdata 	),//
	.i_s_axis_tuser   (i_s_axis_tuser 	),//
	.o_m_axis_tvalid  (matrix_3x3_tvalid),//
	.i_m_axis_tready  (i_m_axis_tready  ), //	
	.o_m_axis_tdata   (matrix_3x3_tdata ),//
	.o_m_axis_tuser   (matrix_3x3_tuser ) //
); 

//line counter
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
         if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid)	
             cnt_y <= 0;	 
	else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)
		     cnt_y <= cnt_y + 1'b1;
     end 
  end 
//edge mending 1
  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) begin
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
             if(cnt_y == 0)
			 begin 
		         pre_matrix_3x3_tdata[i][0] <= matrix_3x3_tdata[i][3];
		         pre_matrix_3x3_tdata[i][1] <= matrix_3x3_tdata[i][4];
		         pre_matrix_3x3_tdata[i][2] <= matrix_3x3_tdata[i][5];
		         pre_matrix_3x3_tdata[i][3] <= matrix_3x3_tdata[i][3];
		         pre_matrix_3x3_tdata[i][4] <= matrix_3x3_tdata[i][4];
		         pre_matrix_3x3_tdata[i][5] <= matrix_3x3_tdata[i][5];
		         pre_matrix_3x3_tdata[i][6] <= matrix_3x3_tdata[i][6];
		         pre_matrix_3x3_tdata[i][7] <= matrix_3x3_tdata[i][7];
		         pre_matrix_3x3_tdata[i][8] <= matrix_3x3_tdata[i][8];
			 end			 
        else if(cnt_y == i_y_height - 1)
			 begin 
		         pre_matrix_3x3_tdata[i][0] <= matrix_3x3_tdata[i][0];
		         pre_matrix_3x3_tdata[i][1] <= matrix_3x3_tdata[i][1];				 
		         pre_matrix_3x3_tdata[i][2] <= matrix_3x3_tdata[i][2];
		         pre_matrix_3x3_tdata[i][3] <= matrix_3x3_tdata[i][3];
		         pre_matrix_3x3_tdata[i][4] <= matrix_3x3_tdata[i][4]; 
		         pre_matrix_3x3_tdata[i][5] <= matrix_3x3_tdata[i][5];
		         pre_matrix_3x3_tdata[i][6] <= matrix_3x3_tdata[i][3];
		         pre_matrix_3x3_tdata[i][7] <= matrix_3x3_tdata[i][4];				 
		         pre_matrix_3x3_tdata[i][8] <= matrix_3x3_tdata[i][5];
			 end	 
        else if(matrix_3x3_tvalid & matrix_3x3_tuser[`SOL])
			 begin 
                 pre_matrix_3x3_tdata[0][0] <= matrix_3x3_tdata[0][1];
                 pre_matrix_3x3_tdata[0][1] <= matrix_3x3_tdata[0][1];
                 pre_matrix_3x3_tdata[0][2] <= matrix_3x3_tdata[0][2];
                 pre_matrix_3x3_tdata[0][3]	<= matrix_3x3_tdata[0][4];
                 pre_matrix_3x3_tdata[0][4]	<= matrix_3x3_tdata[0][4];	 
                 pre_matrix_3x3_tdata[0][5]	<= matrix_3x3_tdata[0][5];	 
                 pre_matrix_3x3_tdata[0][6]	<= matrix_3x3_tdata[0][7];
                 pre_matrix_3x3_tdata[0][7]	<= matrix_3x3_tdata[0][7];	 
                 pre_matrix_3x3_tdata[0][8]	<= matrix_3x3_tdata[0][8];
				 for(int j=1;j<PIXEL_TAP_NUM;j++) begin 
				   for(int k=0;k<9;k++) begin 
				     pre_matrix_3x3_tdata[j][k] <= matrix_3x3_tdata[j][k];
				   end
                 end 				   
			 end
        else if(matrix_3x3_tvalid & matrix_3x3_tuser[`EOL])
			 begin 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][0] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][0];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][1] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][1];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][2] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][1];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][3] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][3];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][4] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][4];	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][5] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][4];	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][6] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][6];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][7] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][7];	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][8] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][7];
				 for(int j=0;j<PIXEL_TAP_NUM-1;j++) begin
				   for(int k=0;k<9;k++) begin 
				     pre_matrix_3x3_tdata[j][k] <= matrix_3x3_tdata[j][k];
				   end 
				 end     
			 end
		else 	
			 begin 
                 pre_matrix_3x3_tdata[i][0] <= matrix_3x3_tdata[i][0];
                 pre_matrix_3x3_tdata[i][1] <= matrix_3x3_tdata[i][1];
                 pre_matrix_3x3_tdata[i][2] <= matrix_3x3_tdata[i][2];
                 pre_matrix_3x3_tdata[i][3]	<= matrix_3x3_tdata[i][3];
                 pre_matrix_3x3_tdata[i][4]	<= matrix_3x3_tdata[i][4];	 
                 pre_matrix_3x3_tdata[i][5]	<= matrix_3x3_tdata[i][5];	 
                 pre_matrix_3x3_tdata[i][6]	<= matrix_3x3_tdata[i][6];
                 pre_matrix_3x3_tdata[i][7]	<= matrix_3x3_tdata[i][7];	 
                 pre_matrix_3x3_tdata[i][8]	<= matrix_3x3_tdata[i][8];
			 end		 
        end
  end
  end
//syncronize matrix_3x3_tvalid with Gs_Mult_Gr_ram_rd_addr
syncroniser_isp #(
     .WIDTH        (1                         ),
	 .SYNC_LATENCY (2                         )
)
u_r_matrix_3x3_tvalid
(	 .i_clk        (i_pixel_clk               ),
	 .i_in         (matrix_3x3_tvalid         ),
	 .i_condition  (i_m_axis_tready           ),
	 .o_out        (r_matrix_3x3_tvalid       )
);	
//coe ram rd/wr
  always @ (posedge i_pixel_clk) begin
		   begin
		     Gs_Mult_Gr_ram_wr_en   <= i_lut_wr_en;
		     Gs_Mult_Gr_ram_wr_addr <= i_lut_wr_addr[31:2];
		     Gs_Mult_Gr_ram_wr_data <= i_lut_wr_din;
			 
			 if(i_m_axis_tready)
             Gs_Mult_Gr_ram_rd_en <= r_matrix_3x3_tvalid;
          end
  end
  
  assign o_lut_rd_dout = Gs_Mult_Gr_ram_rd_data[0][0]; 
//syncronize o_lut_rd_valid with Gs_Mult_Gr_ram_rd_data 
syncroniser_isp #(
     .WIDTH        (1),
	 .SYNC_LATENCY (3)
)
u_sync_rd_valid
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         (i_lut_rd_en         ),
	 .i_condition  (1'b1                ),
	 .o_out        (o_lut_rd_valid      )
);	
  
//absolute values of 3x3 boundary and center points
//2
  always @ (posedge i_pixel_clk) begin
  if(i_m_axis_tready)
  begin 
         for(int i=0; i<PIXEL_TAP_NUM; i=i+1)  	
         begin 
		    abs_value[i][0] <= function_abs(pre_matrix_3x3_tdata[i][0],pre_matrix_3x3_tdata[i][4]); 
		    abs_value[i][1] <= function_abs(pre_matrix_3x3_tdata[i][1],pre_matrix_3x3_tdata[i][4]); 
		    abs_value[i][2] <= function_abs(pre_matrix_3x3_tdata[i][2],pre_matrix_3x3_tdata[i][4]); 
			abs_value[i][3] <= function_abs(pre_matrix_3x3_tdata[i][3],pre_matrix_3x3_tdata[i][4]);
			abs_value[i][4] <= function_abs(pre_matrix_3x3_tdata[i][4],pre_matrix_3x3_tdata[i][4]);
			abs_value[i][5] <= function_abs(pre_matrix_3x3_tdata[i][5],pre_matrix_3x3_tdata[i][4]);
			abs_value[i][6] <= function_abs(pre_matrix_3x3_tdata[i][6],pre_matrix_3x3_tdata[i][4]);
			abs_value[i][7] <= function_abs(pre_matrix_3x3_tdata[i][7],pre_matrix_3x3_tdata[i][4]);
			abs_value[i][8] <= function_abs(pre_matrix_3x3_tdata[i][8],pre_matrix_3x3_tdata[i][4]);
         end		 
  end 
  end

 
//gen Gs_Mult_Gr_ram_rd_addr 3
  always @ (posedge i_pixel_clk) begin 
  begin 
    for(int i = 0; i < PIXEL_TAP_NUM; i++) begin 
    for(int n = 0; n < 9; n++) begin 
         if(i_lut_rd_en)  
             Gs_Mult_Gr_ram_rd_addr[i][n] <= i_lut_rd_addr >> 2;
    else if(i_m_axis_tready) begin
	         Gs_Mult_Gr_ram_rd_addr[i][0] <= {2'd2,abs_value[i][0]};
			 Gs_Mult_Gr_ram_rd_addr[i][1] <= {2'd1,abs_value[i][1]};
			 Gs_Mult_Gr_ram_rd_addr[i][2] <= {2'd2,abs_value[i][2]};
			 Gs_Mult_Gr_ram_rd_addr[i][3] <= {2'd1,abs_value[i][3]};
             Gs_Mult_Gr_ram_rd_addr[i][4] <= {2'd0,abs_value[i][4]};
             Gs_Mult_Gr_ram_rd_addr[i][5] <= {2'd1,abs_value[i][5]};
			 Gs_Mult_Gr_ram_rd_addr[i][6] <= {2'd2,abs_value[i][6]};
			 Gs_Mult_Gr_ram_rd_addr[i][7] <= {2'd1,abs_value[i][7]};
			 Gs_Mult_Gr_ram_rd_addr[i][8] <= {2'd2,abs_value[i][8]};
        end
	end
	end
  end
  end		  
						   

//Gs_Mult_Gr_ram_rd_data 
//3+RAM_RD_LATENCY
genvar j,k;
generate 
    for(k = 0; k < PIXEL_TAP_NUM; k++) begin: PIXEL_TAP_NUM_Gs_Mult_Gr_ram
    for(j = 0; j < 9; j++) begin: Gs_Mult_Gr_ram

        two_port_ram_isp 
        #(
            .DATA_WIDTH      (DECIMAL_WIDTH+1    ),  // Data Width
            .DATA_DEEPTH     ((2**PIXEL_WIDTH)*3 ),  // Data Depth   
        	.DATA_RD_LATENCY (RAM_RD_LATENCY     )   // Greater than 0
        ) 
        u_two_port_ram_isp
        (
            .i_clk_wr     (i_pixel_clk                           ),
            .i_wr_en      (Gs_Mult_Gr_ram_wr_en                  ), 
            .i_wr_addr    (Gs_Mult_Gr_ram_wr_addr                ),
            .i_din        (Gs_Mult_Gr_ram_wr_data                ),
            .i_clk_rd     (i_pixel_clk                           ),	
            .i_rd_en      (Gs_Mult_Gr_ram_rd_en|r_i_lut_rd_en[0] ),
        	.i_rd_oce     (i_m_axis_tready |(|r_i_lut_rd_en)     ),
            .i_rd_addr    (Gs_Mult_Gr_ram_rd_addr[k][j]          ),	
            .o_dout       (Gs_Mult_Gr_ram_rd_data[k][j]          )
        );
		
 	end	
 	end
endgenerate  

//syncronize pre_matrix with Gs_Mult_Gr_ram_rd_data
syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM*9*PIXEL_WIDTH),
	 .SYNC_LATENCY (2+RAM_RD_LATENCY           )
)
u_r_matrix
(	 .i_clk        (i_pixel_clk               ),
	 .i_in         (pre_matrix_3x3_tdata      ),
	 .i_condition  (i_m_axis_tready           ),
	 .o_out        (r_pre_matrix              )
);	
//convolution begin 			
//3+RAM_RD_LATENCY + MULT_LATENCY
generate 
    for(k = 0; k < PIXEL_TAP_NUM; k++) begin: PIXEL_TAP_NUM_Gs_mult_Gr_mult_Iq
    for(j = 0; j < 9; j++) begin: Gs_mult_Gr_mult_Iq 
	
multiplier_top_isp #(
     .DEVICE_VENDOR   (DEVICE_VENDOR                   ),
     .DEVICE_SERIES   (DEVICE_SERIES                   ),
     .WIDTH_IN_A      (DECIMAL_WIDTH*1+1               ),
     .WIDTH_IN_B      (PIXEL_WIDTH                     ),
	 .LATENCY         (MULT_LATENCY                    )
)
u_multiplier_top_isp
(
	 .i_clk       (i_pixel_clk                  ),
	 .i_clk_en    (i_m_axis_tready              ),
	 .i_data_a    (Gs_Mult_Gr_ram_rd_data[k][j] ),
	 .i_data_b    (r_pre_matrix[k][j]           ),
	 .o_data_r    (Gs_mul_Gr_mul_Iq[k][j]       )	 
);

    end
	end
endgenerate	  



////3+RAM_RD_LATENCY + 3
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
	for(int i=0;i<PIXEL_TAP_NUM;i++)   
         begin
		    Wp1[i][0] <= Gs_Mult_Gr_ram_rd_data[i][0] + Gs_Mult_Gr_ram_rd_data[i][1];
			Wp1[i][1] <= Gs_Mult_Gr_ram_rd_data[i][2] + Gs_Mult_Gr_ram_rd_data[i][3];
		    Wp1[i][2] <= Gs_Mult_Gr_ram_rd_data[i][4] + Gs_Mult_Gr_ram_rd_data[i][5]; 
			Wp1[i][3] <= Gs_Mult_Gr_ram_rd_data[i][6] + Gs_Mult_Gr_ram_rd_data[i][7] + Gs_Mult_Gr_ram_rd_data[i][8];
            Wp2[i][0] <= Wp1[i][0] + Wp1[i][1];
            Wp2[i][1] <= Wp1[i][2] + Wp1[i][3];
			if(Wp2[i][0] + Wp2[i][1] != 0)
			     Wp[i] <= Wp2[i][0] + Wp2[i][1];
            else 
                 Wp[i] <= 1;			
         end					   
  end
  end
  
//3+RAM_RD_LATENCY + MULT_LATENCY+ 3
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
	for(int i=0;i<PIXEL_TAP_NUM;i++)   
         begin
		    Wp_Iq1[i][0] <= Gs_mul_Gr_mul_Iq[i][0]   + Gs_mul_Gr_mul_Iq[i][1];
			Wp_Iq1[i][1] <= Gs_mul_Gr_mul_Iq[i][2]   + Gs_mul_Gr_mul_Iq[i][3];
		    Wp_Iq1[i][2] <= Gs_mul_Gr_mul_Iq[i][4]   + Gs_mul_Gr_mul_Iq[i][5]; 
			Wp_Iq1[i][3] <= Gs_mul_Gr_mul_Iq[i][6]   + Gs_mul_Gr_mul_Iq[i][7] + Gs_mul_Gr_mul_Iq[i][8];
            Wp_Iq2[i][0] <= Wp_Iq1[i][0] + Wp_Iq1[i][1];
            Wp_Iq2[i][1] <= Wp_Iq1[i][2] + Wp_Iq1[i][3];
			Wp_Iq[i]     <= Wp_Iq2[i][0] + Wp_Iq2[i][1];
         end					   
    end 
  end
//convolution end 

//3+RAM_RD_LATENCY + MULT_LATENCY + 3
syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM*(DECIMAL_WIDTH+4)),
	 .SYNC_LATENCY (MULT_LATENCY                   )
)
u_r_Wp
(	 .i_clk        (i_pixel_clk                  ),
	 .i_in         (Wp                           ),
	 .i_condition  (i_m_axis_tready              ),
	 .o_out        (r_Wp                         )
);	

//get output 
//3+RAM_RD_LATENCY + MULT_LATENCY + 3 + LATENCY	
genvar r;	
generate 
    for(r = 0; r < PIXEL_TAP_NUM; r++) begin: DIV
        divider_top_isp #(
         .DEVICE_VENDOR   (DEVICE_VENDOR),
         .DEVICE_SERIES   (DEVICE_SERIES),
         .WIDTH_NUMER     (DECIMAL_WIDTH + PIXEL_WIDTH +4  ),
         .WIDTH_DENOM     (DECIMAL_WIDTH + 4               ),
	     .LATENCY         (LATENCY      )
        ) 
		u_divider_top_isp
        (        
	     .i_clk           (i_pixel_clk       ),
		 .i_rst_n         (i_pixel_rst_n     ),
	     .i_clk_en        (i_m_axis_tready   ),
	     .i_data_n        (Wp_Iq[r]          ),
	     .i_data_d        (r_Wp[r]           ),
	     .o_div_out       (div_dout[r]       ),
		 .o_remainder     (                  )
);	
end 
endgenerate


syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH                                             ),
	 .SYNC_LATENCY (3+RAM_RD_LATENCY + MULT_LATENCY + 3 + LATENCY )
)
u_tuser_and_tvalid
(	 .i_clk        (i_pixel_clk                         ),
	 .i_in         ({matrix_3x3_tvalid,matrix_3x3_tuser}),
	 .i_condition  (i_m_axis_tready                     ),
	 .o_out        ({m_axis_tvalid,m_axis_tuser}        )
);	


frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   (i_filter_en              ),//
     .i_axis_valid_bac  (m_axis_tvalid            ),//
     .i_axis_tuser_bac  (m_axis_tuser             ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (filter_en                ) 
);
  
 

  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) begin
			if(filter_en) begin 
				o_m_axis_tvalid <= m_axis_tvalid;
				o_m_axis_tdata  <= div_dout;
				o_m_axis_tuser  <= m_axis_tuser;	
		    end 
	    else 
            begin
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser ;	
		    end 	                
  end
  end

  
endmodule
