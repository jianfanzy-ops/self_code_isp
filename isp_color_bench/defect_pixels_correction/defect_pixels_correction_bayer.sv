////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/4/11 
// Module Name           :       defect_pixels_correction_bayer
// Tool Versions         :       modelsim 10.4
// Description           :       defect_pixels_correction_bayer     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/4/11            v1.0     :     File Created                     zhouyang  
//2026/7/06            v1.0     :     add One tap                      zhouyang  
module defect_pixels_correction_bayer #(
     parameter    PIXEL_WIDTH            = 10   	,
     parameter    PIXEL_TAP_NUM          = 1    	,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 5120 	,
     parameter    PIXEL_LINE_HEIGHT_MAX  = 4096 	,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4  	    ,
     parameter    EN_DPC_STA             = 1        ,
     parameter    EN_DPC_DYN             = 1        ,
     parameter    SDP_NUM                = PIXEL_LINE_WIDTH_MAX * PIXEL_LINE_HEIGHT_MAX / (20_000 * 2) //the estimated number of bad units is twice the industry standard of fifty parts per million
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width          ,//
     input  logic [15:0]								 i_x_start        ,
     input  logic [15:0]                                 i_height         ,//
     input  logic [15:0]                                 i_y_start        ,
     input  logic [15 : 0]                               i_dpc_dyn_threshold,//dynamic defect pixels threshold value
     input  logic   						             i_dpc_en         ,//defect pixels correction en
     input  logic   						             i_bayer_format_en,
     input  logic   						             i_dpc_tabe_clc_en,
	 output logic  										 o_dpc_tabe_clc_done,
     input  logic                                        i_lut_wr_en      ,// 
     input  logic [31 : 0]                               i_lut_wr_addr    ,//
	 input  logic [31 : 0]                               i_lut_wr_din     ,//
     input  logic                                        i_lut_rd_en      ,//	
     input  logic [31 : 0]                               i_lut_rd_addr    ,//	
     output logic [31 : 0]                               o_lut_rd_dout  =0,//
     output logic                                        o_lut_rd_valid =0,//
     input  logic                                        i_s_axis_tvalid  ,//
     output logic                                        o_s_axis_tready  ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata   ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser   ,//
     output logic                                        o_m_axis_tvalid  ,//
     input  logic                                        i_m_axis_tready  ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata   ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser    //
);

  `include "./../define_isp.sv" 
  localparam RAM_WIDTH = 32; 

  localparam SDP_RAM_DEEPTH = SDP_NUM;
  localparam MATRIX_ELE_NUM = 5;  
  //absolute_value
  function logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH:0] function_abs (input [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] a , b);
        for(int i=0;i<PIXEL_TAP_NUM;i++)
		  if(a[i] < b[i])
            return {1'b1,b[i] - a[i]}; //sign bit ,  1: negetive number
          else 
            return {1'b0,a[i] - b[i]};		  
  endfunction  

  logic 				   					lut_wr_en   =0  ;
  logic 				   [15:0]			lut_wr_addr =0  ;  
  logic [PIXEL_TAP_NUM+RAM_WIDTH -1:0]		lut_wr_din  =0  ;  
  logic 									lut_rd_en   	;  
  logic 				   [15:0]			lut_rd_addr =0  ;  
  logic [PIXEL_TAP_NUM+RAM_WIDTH -1:0]		lut_rd_out      ;  
  
  logic 				   					lut_clc_en   =0  ;
  logic 				   [15:0]			lut_clc_addr =0  ;   
  
  logic										r_i_dpc_tabe_clc_en=0;
  
  logic						r0_lut_wr_en   =0;
  logic  [15:0]				r0_lut_wr_addr =0;  
  logic  [RAM_WIDTH -1:0]	r0_lut_wr_din  =0;
  
  logic						r1_lut_wr_en   =0;
  logic  [15:0]				r1_lut_wr_addr =0;  
  logic  [RAM_WIDTH -1:0]	r1_lut_wr_din  =0; 
   
  logic [15:0]          	cnt_x = 0;
  logic [15:0]          	cnt_y = 0;
  
  logic [15:0]          	debug_o_m_cnt_x = 0;
  logic [15:0]          	debug_o_m_cnt_y = 0; 
  
  logic [15:0][ 3:0]    	increase_data   ;
  logic 					sdp_rd_en=0;
	
  logic [15:0]          	temp_rd_coo_x ;
  logic [15:0]          	temp_rd_coo_y ;  
     
  logic [PIXEL_TAP_NUM-1:0] ram_dp_flag ; 
  
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   m_axis_tdata    ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r0_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r1_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r2_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r3_s_axis_tdata =0; 
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r4_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r5_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r6_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r7_s_axis_tdata =0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r8_s_axis_tdata =0; 
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   r9_s_axis_tdata =0;
  
  logic [PIXEL_TAP_NUM+8-1:0][PIXEL_WIDTH :0]  matrix_1d=0; 
  logic [15:0]          					   matrix_1d_cnt_x = 0;
  logic [15:0]          					   matrix_1d_cnt_y = 0; 
   
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r_s_axis_tuser  ;
  logic                                        r_s_axis_tvalid ;
   
  logic [PIXEL_TAP_NUM-1:0]					      replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r1_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r2_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r3_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r4_replace_flag=0; 
  logic [PIXEL_TAP_NUM-1:0]					   r5_replace_flag=0; 
  logic [PIXEL_TAP_NUM-1:0]					   r6_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r7_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0]					   r8_replace_flag=0; 
  logic [PIXEL_TAP_NUM-1:0]					   r9_replace_flag=0; 
  
  logic [PIXEL_TAP_NUM+8-1:0]				   matrix_1d_rep_flag=0; 

  logic [PIXEL_WIDTH  :0]                      pixel_sum0;
  logic [PIXEL_WIDTH  :0]                      pixel_sum1;
  logic [PIXEL_WIDTH  :0]                      pixel_sum2;
  logic [PIXEL_WIDTH  :0]                      pixel_sum3;
  logic [PIXEL_WIDTH  :0]                      pixel_sum4; 
								
/////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////DPC_DYN//////////////////////////////////////////////////////////////////////////
  logic [PIXEL_TAP_NUM*3-1:0][PIXEL_WIDTH-1:0] line_matrix; 		
  logic [PIXEL_TAP_NUM-1:0][MATRIX_ELE_NUM-1:0][PIXEL_WIDTH-1:0] matrix_sift; 
  logic [PIXEL_TAP_NUM-1:0][MATRIX_ELE_NUM-1:0][PIXEL_WIDTH-1:0] r_matrix_sift; 
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH  :0] abs_pixle=0;
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH-1:0] abs_value  ;//absolute_value of matrix_sift[5] with matrix_sift[1],[3],[5],[7]
  logic [PIXEL_TAP_NUM-1:0][1:0]                  abs_sign   ;//absolute value sign: 1,negetive number;
  
  //
  logic [PIXEL_TAP_NUM-1:0]                       dyn_replace_flag=0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1+2 :0]   dyn_pixel_sum   ;
  
  logic [PIXEL_AXIS_USER_WIDTH-1:0]               r0_s_axis_tuser =0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]               r1_s_axis_tuser =0;
  logic                                           r0_s_axis_tvalid=0; 
  logic                                           r1_s_axis_tvalid=0;
  logic                                           r2_s_axis_tvalid=0;
  logic                                           r3_s_axis_tvalid=0;
  logic                                           r4_s_axis_tvalid=0;
  logic                                           r5_s_axis_tvalid=0;
  logic                                           r6_s_axis_tvalid=0;
  logic                                           r7_s_axis_tvalid=0;
  logic                                           r8_s_axis_tvalid=0;
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////EN_DPC_STA//////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////////////////////////////////////////////////////// 

  assign o_s_axis_tready = i_m_axis_tready; 

generate 
if(EN_DPC_STA & (~EN_DPC_DYN)) begin : SDP_PROC
//lut wr  delay 2 cylce for next step
  always @ (posedge i_pixel_clk) begin 
     r0_lut_wr_en   <= i_lut_wr_en ;
     r1_lut_wr_en   <= r0_lut_wr_en; 

     if(i_lut_wr_en && i_lut_wr_addr == 0) begin 
	  r0_lut_wr_din  <= i_lut_wr_din;
      r0_lut_wr_addr <= 0; 	 
     end else if(i_lut_wr_en) begin 
	  r0_lut_wr_din  <= i_lut_wr_din;
      r0_lut_wr_addr <= i_lut_wr_addr[31:2]; 
	 end 
	 
     if(i_lut_wr_en && i_lut_wr_addr == 0) begin 
	  r1_lut_wr_din  <= i_lut_wr_din;
      r1_lut_wr_addr <= 0; 	 
     end else begin
      r1_lut_wr_din  <= r0_lut_wr_din ; 
      r1_lut_wr_addr <= r0_lut_wr_addr;  
	 end
  end
//combine coordinates

  
if(PIXEL_TAP_NUM > 1) begin 

  always @ (posedge i_pixel_clk) begin  
    if(lut_clc_en)
	    lut_wr_din <= 0;
	else begin		 
			if(r0_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)])//Determine whether the current coordinate and the previous coordinate are in the same cycle.
				lut_wr_din <= 0;//if not,to clear lut_wr_din
		else if(r1_lut_wr_en && r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != 0 )//or else,combine the coordinates and write them to the same address.
				lut_wr_din[r1_lut_wr_din[$clog2(PIXEL_TAP_NUM)-1:0]+32] <= 1'b1;  
			if(r1_lut_wr_en)
				lut_wr_din[31:0] <= r1_lut_wr_din; 
	end			
  end
  
end else begin 

  always @ (posedge i_pixel_clk) begin  
    if(lut_clc_en)
	    lut_wr_din <= 0;
	else begin		 
			if(r0_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)])//Determine whether the current coordinate and the previous coordinate are in the same cycle.
				lut_wr_din <= 0;//if not,to clear lut_wr_din
		else if(r1_lut_wr_en && r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != 0 )//or else,combine the coordinates and write them to the same address.
				lut_wr_din[32] <= 1'b1;  
			if(r1_lut_wr_en)
				lut_wr_din[31:0] <= r1_lut_wr_din; 
	end			
  end

end 

 

  always @ (posedge i_pixel_clk) begin 
		lut_wr_en   <= r1_lut_wr_en|lut_clc_en; 
		
		 if(i_lut_wr_en && i_lut_wr_addr == 0)
			 lut_wr_addr <= 0;
    else if((r0_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] && r1_lut_wr_din[31:$clog2(PIXEL_TAP_NUM)] != 0 ))//Determine whether the current coordinate and the previous coordinate are in the same cycle.
			 lut_wr_addr <= lut_wr_addr + 1;//if not,to clear lut_wr_din
	else if(lut_clc_en)
			 lut_wr_addr <= lut_clc_addr;
  end
  
  always @ (posedge i_pixel_clk) begin 
	r_i_dpc_tabe_clc_en <= i_dpc_tabe_clc_en; 
  
		 if(~r_i_dpc_tabe_clc_en & i_dpc_tabe_clc_en) 
			 lut_clc_en <= 1'b1;
	else if(lut_clc_en && lut_clc_addr == SDP_NUM - 1)
			 lut_clc_en <= 1'b0; 
  end  
  
 
  assign o_dpc_tabe_clc_done = ~lut_clc_en;
 
  
  always @ (posedge i_pixel_clk) begin 
		 if(lut_clc_en && lut_clc_addr == SDP_NUM - 1)
			 lut_clc_addr <= 0; 
	else if(lut_clc_en) 
			 lut_clc_addr <= lut_clc_addr + 1'b1;  
  end  
   
//not support the upper computer reading
  always @ (posedge i_pixel_clk) begin 
         o_lut_rd_valid <= i_lut_rd_en;
		 o_lut_rd_dout  <= 32'hFEFEFEFE;//Do not support the upper computer reading the bad point table from the FPGA.  
  end  
  
  assign lut_rd_en = (((temp_rd_coo_y == cnt_y && temp_rd_coo_x[15:$clog2(PIXEL_TAP_NUM)] == cnt_x[15:$clog2(PIXEL_TAP_NUM)])
					  || (cnt_y == 0 && cnt_x == 0)) && r0_s_axis_tvalid & i_m_axis_tready); 
two_port_ram_isp 
#(
    .DATA_WIDTH      (RAM_WIDTH+PIXEL_TAP_NUM),  // Data Width
    .DATA_DEEPTH     (SDP_RAM_DEEPTH),  // Data Depth   
	.DATA_RD_LATENCY (1				) // Greater than 0
) 
u_sdp_ram
(
    .i_clk_wr   (i_pixel_clk       	),
    .i_wr_en    (lut_wr_en         	), 
    .i_wr_addr  (lut_wr_addr       	),
    .i_din      (lut_wr_din        	),
    .i_clk_rd   (i_pixel_clk       	),	
    .i_rd_en    (lut_rd_en			),
	.i_rd_oce   (i_m_axis_tready	),
    .i_rd_addr  (lut_rd_addr       	),	
    .o_dout     (lut_rd_out        	)
);

//counter x
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready & r0_s_axis_tuser[`SOL] & r0_s_axis_tvalid)
		     cnt_x <= PIXEL_TAP_NUM; 
    else if(i_m_axis_tready & r0_s_axis_tvalid)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM; 
    else if(i_m_axis_tready & r1_s_axis_tuser[`EOL] & r1_s_axis_tvalid)
		     cnt_x <= 0; 
  end

//counter y
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_sof)  
		     cnt_y <= 0;// 
    else if(i_m_axis_tready & r0_s_axis_tuser[`EOL] & r0_s_axis_tvalid)
		     cnt_y <= cnt_y + 1'b1;
  end
 
//lut_rd_addr 
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_sof)  
		     lut_rd_addr <= 0;// 
    else if(lut_rd_en)
		     lut_rd_addr <= lut_rd_addr + 1'b1;
  end
 

//bayer:max continuous 6 bad ponits; mono: max continuous 3 bad ponits
//so needs 5 cycles pixel data at PIXEL_TAP_NUM == 2
  always @ (posedge i_pixel_clk) begin
  
		 if(i_m_axis_tready) begin 
			 r0_s_axis_tuser  <=  i_s_axis_tuser ;
			 r1_s_axis_tuser  <= r0_s_axis_tuser ;
			 r0_s_axis_tvalid <= i_s_axis_tvalid ;
			 r1_s_axis_tvalid <= r0_s_axis_tvalid;
			 r2_s_axis_tvalid <= r1_s_axis_tvalid;
			 r3_s_axis_tvalid <= r2_s_axis_tvalid;
			 r4_s_axis_tvalid <= r3_s_axis_tvalid;
			 r5_s_axis_tvalid <= r4_s_axis_tvalid;
			 r6_s_axis_tvalid <= r5_s_axis_tvalid;
			 r7_s_axis_tvalid <= r6_s_axis_tvalid;
			 r8_s_axis_tvalid <= r7_s_axis_tvalid; 			 
		 end  
    if(`i_pixel_valid & `i_sol) begin
		     r0_s_axis_tdata <= i_s_axis_tdata;	 
             r1_s_axis_tdata <= i_s_axis_tdata;
			 r2_s_axis_tdata <= i_s_axis_tdata;	 
			 r3_s_axis_tdata <= i_s_axis_tdata; 
			 r4_s_axis_tdata <= i_s_axis_tdata; 		
			 r5_s_axis_tdata <= i_s_axis_tdata; 
			 r6_s_axis_tdata <= i_s_axis_tdata; 
			 r7_s_axis_tdata <=	i_s_axis_tdata; 		 
			 r8_s_axis_tdata <=	i_s_axis_tdata; 		 
			 r9_s_axis_tdata <=	i_s_axis_tdata; 		 
    end	
    else begin 
		     if(i_m_axis_tready & i_s_axis_tvalid )	 r0_s_axis_tdata <=  i_s_axis_tdata;  
             if(i_m_axis_tready & r0_s_axis_tvalid)	 r1_s_axis_tdata <= r0_s_axis_tdata; 
             if(i_m_axis_tready & r1_s_axis_tvalid)  r2_s_axis_tdata <= r1_s_axis_tdata;
             if(i_m_axis_tready & r2_s_axis_tvalid)  r3_s_axis_tdata <= r2_s_axis_tdata; 
			 if(i_m_axis_tready & r3_s_axis_tvalid)  r4_s_axis_tdata <= r3_s_axis_tdata; 
			 if(i_m_axis_tready & r4_s_axis_tvalid)  r5_s_axis_tdata <= r4_s_axis_tdata; 
             if(i_m_axis_tready & r5_s_axis_tvalid)  r6_s_axis_tdata <= r5_s_axis_tdata;  
             if(i_m_axis_tready & r6_s_axis_tvalid)  r7_s_axis_tdata <= r6_s_axis_tdata; 		 
             if(i_m_axis_tready & r7_s_axis_tvalid)  r8_s_axis_tdata <= r7_s_axis_tdata; 		 
             if(i_m_axis_tready & r8_s_axis_tvalid)  r9_s_axis_tdata <= r8_s_axis_tdata; 
			 
         end 	
  end
  
  always @ (posedge i_pixel_clk) begin
          if(`i_pixel_valid & `i_sol) begin 
			 r2_replace_flag <= 0; 
			 r3_replace_flag <= 0; 			 
			 r4_replace_flag <= 0;
			 r5_replace_flag <= 0;	
			 r6_replace_flag <= 0;	
			 r7_replace_flag <= 0;				 
			 r8_replace_flag <= 0;				 
			 r9_replace_flag <= 0;		 
         end	
    else begin
		     if(i_m_axis_tready & r1_s_axis_tvalid) r2_replace_flag <=    replace_flag;
             if(i_m_axis_tready & r2_s_axis_tvalid) r3_replace_flag <= r2_replace_flag;
             if(i_m_axis_tready & r3_s_axis_tvalid) r4_replace_flag <= r3_replace_flag;
             if(i_m_axis_tready & r4_s_axis_tvalid) r5_replace_flag <= r4_replace_flag; 
             if(i_m_axis_tready & r5_s_axis_tvalid) r6_replace_flag <= r5_replace_flag;  
             if(i_m_axis_tready & r6_s_axis_tvalid) r7_replace_flag <= r6_replace_flag; 		 
             if(i_m_axis_tready & r7_s_axis_tvalid) r8_replace_flag <= r7_replace_flag; 		 
             if(i_m_axis_tready & r8_s_axis_tvalid) r9_replace_flag <= r8_replace_flag;  		 
         end 	
  end
 
  assign temp_rd_coo_y = lut_rd_out[31:16];
  assign temp_rd_coo_x = lut_rd_out[15: 0]; 
  
  assign ram_dp_flag   = lut_rd_out[32+PIXEL_TAP_NUM-1-:PIXEL_TAP_NUM]; 
  
  
if(PIXEL_TAP_NUM == 1) begin  
   
  always @ (*) begin  
	 matrix_1d[0] = r9_s_axis_tdata;				 
	 matrix_1d[1] = r8_s_axis_tdata;              
	 matrix_1d[2] = r7_s_axis_tdata; 
	 matrix_1d[3] = r6_s_axis_tdata;
	 matrix_1d[4] = r5_s_axis_tdata;//center
	 matrix_1d[5] = r4_s_axis_tdata; 
	 matrix_1d[6] = r3_s_axis_tdata;  
	 matrix_1d[7] = r2_s_axis_tdata;  
	 matrix_1d[8] = r1_s_axis_tdata;
  end 
  
  always @ (*) begin  
	 matrix_1d_rep_flag[0] = r9_replace_flag;
	 matrix_1d_rep_flag[1] = r8_replace_flag;
	 matrix_1d_rep_flag[2] = r7_replace_flag;
	 matrix_1d_rep_flag[3] = r6_replace_flag;
	 matrix_1d_rep_flag[4] = r5_replace_flag;//center   
	 matrix_1d_rep_flag[5] = r4_replace_flag;
	 matrix_1d_rep_flag[6] = r3_replace_flag;
	 matrix_1d_rep_flag[7] = r2_replace_flag;
	 matrix_1d_rep_flag[8] = 	replace_flag;
  end  
  
	syncroniser_isp #(
		.WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
		.SYNC_LATENCY  (7)
	)
	u_syn_matrix_axis
	(	.i_clk       (i_pixel_clk),		// Input clock
		.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition (i_m_axis_tready),//
		.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
	);
   
end else if(PIXEL_TAP_NUM == 2) begin 
 
  
  always @ (*) begin  
	 matrix_1d[0] = r5_s_axis_tdata[0];				//01 23 45 67 89 
	 matrix_1d[1] = r5_s_axis_tdata[1];             //5 maybe use 9  
	 matrix_1d[2] = r4_s_axis_tdata[0];
	 matrix_1d[3] = r4_s_axis_tdata[1];
	 matrix_1d[4] = r3_s_axis_tdata[0];//center 
	 matrix_1d[5] = r3_s_axis_tdata[1];//center 
	 matrix_1d[6] = r2_s_axis_tdata[0];
	 matrix_1d[7] = r2_s_axis_tdata[1];
	 matrix_1d[8] = r1_s_axis_tdata[0];
	 matrix_1d[9] = r1_s_axis_tdata[1];
  end 
 
  always @ (*) begin  
	 matrix_1d_rep_flag[0] = r5_replace_flag[0];
	 matrix_1d_rep_flag[1] = r5_replace_flag[1];
	 matrix_1d_rep_flag[2] = r4_replace_flag[0];
	 matrix_1d_rep_flag[3] = r4_replace_flag[1];
	 matrix_1d_rep_flag[4] = r3_replace_flag[0];//center 
	 matrix_1d_rep_flag[5] = r3_replace_flag[1];//center 
	 matrix_1d_rep_flag[6] = r2_replace_flag[0];
	 matrix_1d_rep_flag[7] = r2_replace_flag[1];
	 matrix_1d_rep_flag[8] = replace_flag   [0];
	 matrix_1d_rep_flag[9] = replace_flag   [1];
  end 
     
	syncroniser_isp #(
		.WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
		.SYNC_LATENCY  (5)
	)
	u_syn_matrix_axis
	(	.i_clk       (i_pixel_clk),		// Input clock
		.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition (i_m_axis_tready),//
		.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
	);
	 
end else if(PIXEL_TAP_NUM == 4) begin
    
  always @ (*) begin  
	 matrix_1d[ 0] = r3_s_axis_tdata[0];			//0123 4567 89ab
	 matrix_1d[ 1] = r3_s_axis_tdata[1];			//9 maybe use b
	 matrix_1d[ 2] = r3_s_axis_tdata[2];
	 matrix_1d[ 3] = r3_s_axis_tdata[3];
	 matrix_1d[ 4] = r2_s_axis_tdata[0];//center 
	 matrix_1d[ 5] = r2_s_axis_tdata[1];//center 
	 matrix_1d[ 6] = r2_s_axis_tdata[2];//center 
	 matrix_1d[ 7] = r2_s_axis_tdata[3];//center 
	 matrix_1d[ 8] = r1_s_axis_tdata[0];
	 matrix_1d[ 9] = r1_s_axis_tdata[1];
	 matrix_1d[10] = r1_s_axis_tdata[2];
	 matrix_1d[11] = r1_s_axis_tdata[3];
  end 
 
  always @ (*) begin  
	 matrix_1d_rep_flag[ 0] = r3_replace_flag[0];
	 matrix_1d_rep_flag[ 1] = r3_replace_flag[1];
	 matrix_1d_rep_flag[ 2] = r3_replace_flag[2];
	 matrix_1d_rep_flag[ 3] = r3_replace_flag[3];
	 matrix_1d_rep_flag[ 4] = r2_replace_flag[0];//center 
	 matrix_1d_rep_flag[ 5] = r2_replace_flag[1];//center 
	 matrix_1d_rep_flag[ 6] = r2_replace_flag[2];//center 
	 matrix_1d_rep_flag[ 7] = r2_replace_flag[3];//center 
	 matrix_1d_rep_flag[ 8] = replace_flag   [0];
	 matrix_1d_rep_flag[ 9] = replace_flag   [1];
	 matrix_1d_rep_flag[10] = replace_flag   [2];
	 matrix_1d_rep_flag[11] = replace_flag   [3];
  end 
    	 
	syncroniser_isp #(
		.WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
		.SYNC_LATENCY  (4)
	)
	u_syn_matrix_axis
	(	.i_clk       (i_pixel_clk),		// Input clock
		.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition (i_m_axis_tready),//
		.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
	);
		
end else if(PIXEL_TAP_NUM == 8) begin
     
  always @ (*) begin  
	 matrix_1d[ 0] = r3_s_axis_tdata[4] ;			 
	 matrix_1d[ 1] = r3_s_axis_tdata[5] ;			 
	 matrix_1d[ 2] = r3_s_axis_tdata[6] ;
	 matrix_1d[ 3] = r3_s_axis_tdata[7] ;
	 matrix_1d[ 4] = r2_s_axis_tdata[0] ;//center
	 matrix_1d[ 5] = r2_s_axis_tdata[1] ;//center
	 matrix_1d[ 6] = r2_s_axis_tdata[2] ;//center
	 matrix_1d[ 7] = r2_s_axis_tdata[3] ;//center
	 matrix_1d[ 8] = r2_s_axis_tdata[4] ;//center
	 matrix_1d[ 9] = r2_s_axis_tdata[5] ;//center
	 matrix_1d[10] = r2_s_axis_tdata[6] ;//center
	 matrix_1d[11] = r2_s_axis_tdata[7] ;//center
	 matrix_1d[12] = r1_s_axis_tdata[0] ; 
	 matrix_1d[13] = r1_s_axis_tdata[1] ; 
	 matrix_1d[14] = r1_s_axis_tdata[2] ; 
	 matrix_1d[15] = r1_s_axis_tdata[3] ;   
  end 
 
  always @ (*) begin  
	 matrix_1d_rep_flag[ 0] = r3_replace_flag[4];
	 matrix_1d_rep_flag[ 1] = r3_replace_flag[5];
	 matrix_1d_rep_flag[ 2] = r3_replace_flag[6];
	 matrix_1d_rep_flag[ 3] = r3_replace_flag[7];
	 matrix_1d_rep_flag[ 4] = r2_replace_flag[0];//center 
	 matrix_1d_rep_flag[ 5] = r2_replace_flag[1];//center 
	 matrix_1d_rep_flag[ 6] = r2_replace_flag[2];//center 
	 matrix_1d_rep_flag[ 7] = r2_replace_flag[3];//center 
	 matrix_1d_rep_flag[ 8] = r2_replace_flag[4];//center 
	 matrix_1d_rep_flag[ 9] = r2_replace_flag[5];//center 
	 matrix_1d_rep_flag[10] = r2_replace_flag[6];//center 
	 matrix_1d_rep_flag[11] = r2_replace_flag[7];//center 
	 matrix_1d_rep_flag[12] = replace_flag   [0]; 
	 matrix_1d_rep_flag[13] = replace_flag   [1];
	 matrix_1d_rep_flag[14] = replace_flag   [2];
	 matrix_1d_rep_flag[15] = replace_flag   [3]; 
  end 
	 
	syncroniser_isp #(
		.WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
		.SYNC_LATENCY  (4)
	)
	u_syn_matrix_axis
	(	.i_clk       (i_pixel_clk),		// Input clock
		.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition (i_m_axis_tready),//
		.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
	);
    
end else if(PIXEL_TAP_NUM == 16) begin
    
  always @ (*) begin  
	 matrix_1d[ 0] = r3_s_axis_tdata[12] ;			 
	 matrix_1d[ 1] = r3_s_axis_tdata[13] ;			 
	 matrix_1d[ 2] = r3_s_axis_tdata[14] ;
	 matrix_1d[ 3] = r3_s_axis_tdata[15] ;
	 matrix_1d[ 4] = r2_s_axis_tdata[ 0] ;//center
	 matrix_1d[ 5] = r2_s_axis_tdata[ 1] ;//center
	 matrix_1d[ 6] = r2_s_axis_tdata[ 2] ;//center
	 matrix_1d[ 7] = r2_s_axis_tdata[ 3] ;//center
	 matrix_1d[ 8] = r2_s_axis_tdata[ 4] ;//center
	 matrix_1d[ 9] = r2_s_axis_tdata[ 5] ;//center
	 matrix_1d[10] = r2_s_axis_tdata[ 6] ;//center
	 matrix_1d[11] = r2_s_axis_tdata[ 7] ;//center
	 matrix_1d[12] = r2_s_axis_tdata[ 8] ;//center 
	 matrix_1d[13] = r2_s_axis_tdata[ 9] ;//center 
	 matrix_1d[14] = r2_s_axis_tdata[10] ;//center 
	 matrix_1d[15] = r2_s_axis_tdata[11] ;//center  
	 matrix_1d[16] = r2_s_axis_tdata[12] ;//center
	 matrix_1d[17] = r2_s_axis_tdata[13] ;//center
	 matrix_1d[18] = r2_s_axis_tdata[14] ;//center
	 matrix_1d[19] = r2_s_axis_tdata[15] ;//center
	 matrix_1d[20] = r1_s_axis_tdata[ 0] ; 
	 matrix_1d[21] = r1_s_axis_tdata[ 1] ;
	 matrix_1d[22] = r1_s_axis_tdata[ 2] ;
	 matrix_1d[23] = r1_s_axis_tdata[ 3] ; 
	             
  end            
                 
  always @ (*) begin   
	 matrix_1d_rep_flag[ 0] = r3_replace_flag[12];			 
	 matrix_1d_rep_flag[ 1] = r3_replace_flag[13];			 
	 matrix_1d_rep_flag[ 2] = r3_replace_flag[14];
	 matrix_1d_rep_flag[ 3] = r3_replace_flag[15];
	 matrix_1d_rep_flag[ 4] = r2_replace_flag[ 0];//center
	 matrix_1d_rep_flag[ 5] = r2_replace_flag[ 1];//center
	 matrix_1d_rep_flag[ 6] = r2_replace_flag[ 2];//center
	 matrix_1d_rep_flag[ 7] = r2_replace_flag[ 3];//center
	 matrix_1d_rep_flag[ 8] = r2_replace_flag[ 4];//center
	 matrix_1d_rep_flag[ 9] = r2_replace_flag[ 5];//center
	 matrix_1d_rep_flag[10] = r2_replace_flag[ 6];//center
	 matrix_1d_rep_flag[11] = r2_replace_flag[ 7];//center
	 matrix_1d_rep_flag[12] = r2_replace_flag[ 8];//center 
	 matrix_1d_rep_flag[13] = r2_replace_flag[ 9];//center 
	 matrix_1d_rep_flag[14] = r2_replace_flag[10];//center 
	 matrix_1d_rep_flag[15] = r2_replace_flag[11];//center  
	 matrix_1d_rep_flag[16] = r2_replace_flag[12];//center
	 matrix_1d_rep_flag[17] = r2_replace_flag[13];//center
	 matrix_1d_rep_flag[18] = r2_replace_flag[14];//center
	 matrix_1d_rep_flag[19] = r2_replace_flag[15];//center
	 matrix_1d_rep_flag[20] = replace_flag	 [ 0]; 
	 matrix_1d_rep_flag[21] = replace_flag	 [ 1];
	 matrix_1d_rep_flag[22] = replace_flag	 [ 2];
	 matrix_1d_rep_flag[23] = replace_flag	 [ 3]; 
  end 
	 
	syncroniser_isp #(
		.WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
		.SYNC_LATENCY  (4)
	)
	u_syn_matrix_axis
	(	.i_clk       (i_pixel_clk),		// Input clock
		.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition (i_m_axis_tready),//
		.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
	);
    
	
end 
 
//align at r0_s_axis_tdata
	always @ (posedge i_pixel_clk) begin 
		for(int i=0;i<PIXEL_TAP_NUM;i++) begin  
		if(i_m_axis_tready)begin 
			if(cnt_y == temp_rd_coo_y && cnt_x[15:$clog2(PIXEL_TAP_NUM)] == temp_rd_coo_x[15:$clog2(PIXEL_TAP_NUM)] && ram_dp_flag[i])  
				replace_flag[i] <= 1'b1;                                    
			else   
				replace_flag[i] <= 0; 
		end	
		end
	end  
   
 	always @ (posedge i_pixel_clk) begin 
		for(int i=0;i<PIXEL_TAP_NUM;i++) begin  
		if(~i_bayer_format_en & i_m_axis_tready) begin 
		
				 if(matrix_1d_rep_flag[i+3] & matrix_1d_rep_flag[i+4] & matrix_1d_rep_flag[i+5])
					 m_axis_tdata[i] <= {matrix_1d[i+2] + matrix_1d[i+6]} >> 1;
			else if(matrix_1d_rep_flag[i+3] & matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= matrix_1d[i+5];
			else if(matrix_1d_rep_flag[i+5] & matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= matrix_1d[i+3];
			else if(matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= {matrix_1d[i+3] + matrix_1d[i+5]} >> 1;
			else 	 m_axis_tdata[i] <= matrix_1d[i+4];

		end 
		
		else if(i_bayer_format_en & i_m_axis_tready) begin	

				 if(matrix_1d_rep_flag[i+2] & matrix_1d_rep_flag[i+4] & matrix_1d_rep_flag[i+6])
					 m_axis_tdata[i] <= {matrix_1d[i+0] + matrix_1d[i+8]} >> 1;
			else if(matrix_1d_rep_flag[i+2] & matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= matrix_1d[i+6];
			else if(matrix_1d_rep_flag[i+6] & matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= matrix_1d[i+2];
			else if(matrix_1d_rep_flag[i+4])
					 m_axis_tdata[i] <= {matrix_1d[i+2] + matrix_1d[i+6]} >> 1;
			else 	 m_axis_tdata[i] <= matrix_1d[i+4]; 
		
		end	
	    end
    end	
 
end 

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//////////////////////////////END EN_DPC_STA/////////////////////////////////////////////////////////// 
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

else if(EN_DPC_DYN) begin : DPC_PROC_1D

  always @ (posedge i_pixel_clk) begin
          if(`i_pixel_valid & `i_sol) begin
		     r0_s_axis_tdata <= i_s_axis_tdata;	 
             r1_s_axis_tdata <= i_s_axis_tdata;
			 r2_s_axis_tdata <= i_s_axis_tdata;	 
			 r3_s_axis_tdata <= i_s_axis_tdata;
         end	
    else if(`i_pixel_valid) begin
		     r0_s_axis_tdata <= i_s_axis_tdata;	 
             r1_s_axis_tdata <= r0_s_axis_tdata;
             r2_s_axis_tdata <= r1_s_axis_tdata;
             r3_s_axis_tdata <= r2_s_axis_tdata;
         end	
  end
	
	if(PIXEL_TAP_NUM == 1) begin 
         assign matrix_sift[0][0] = r3_s_axis_tdata;        
         assign matrix_sift[0][1] = r2_s_axis_tdata;
         assign matrix_sift[0][2] = r1_s_axis_tdata;
         assign matrix_sift[0][3] = r0_s_axis_tdata;
         assign matrix_sift[0][4] =  i_s_axis_tdata;
 
	end	 
	else if(PIXEL_TAP_NUM == 2) begin 
         assign matrix_sift[0][0] = r1_s_axis_tdata[0];       //r1    r0     i
         assign matrix_sift[0][1] = r1_s_axis_tdata[1];       //5 4   7 6    9 8
         assign matrix_sift[0][2] = r0_s_axis_tdata[0];
         assign matrix_sift[0][3] = r0_s_axis_tdata[1];
         assign matrix_sift[0][4] =  i_s_axis_tdata[0];
		                       
         assign matrix_sift[1][0] = r1_s_axis_tdata[1];
         assign matrix_sift[1][1] = r0_s_axis_tdata[0];
         assign matrix_sift[1][2] = r0_s_axis_tdata[1];
         assign matrix_sift[1][3] =  i_s_axis_tdata[0];
         assign matrix_sift[1][4] =  i_s_axis_tdata[1];
		 
	end	 
	else begin              
		 assign line_matrix[  PIXEL_TAP_NUM-1:PIXEL_TAP_NUM*0] = r1_s_axis_tdata; //r1          r0            i
		 assign line_matrix[2*PIXEL_TAP_NUM-1:PIXEL_TAP_NUM*1] = r0_s_axis_tdata; //3 2 1 0     7 6 5 4       11 10 9 8 	 
		 assign line_matrix[3*PIXEL_TAP_NUM-1:PIXEL_TAP_NUM*2] =  i_s_axis_tdata; 
         
		 always @ (*) begin 
	     for(int i=0;i<PIXEL_TAP_NUM;i++)begin                                                      
             matrix_sift[i][0] = line_matrix[i+PIXEL_TAP_NUM-2];       
             matrix_sift[i][1] = line_matrix[i+PIXEL_TAP_NUM-1];
             matrix_sift[i][2] = line_matrix[i+PIXEL_TAP_NUM  ];
             matrix_sift[i][3] = line_matrix[i+PIXEL_TAP_NUM+1];
             matrix_sift[i][4] = line_matrix[i+PIXEL_TAP_NUM+2];
         end
		 end 	 
  
    end	 

  //delay 1
  always @ (posedge i_pixel_clk) begin 
  for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
    if(i_m_axis_tready) begin 
         abs_pixle[i][0] <= function_abs(matrix_sift[i][2],matrix_sift[i][0]);  
         abs_pixle[i][1] <= function_abs(matrix_sift[i][2],matrix_sift[i][4]);  
    end
  end
  end 
 
  always @ (*) begin 
  for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
     for(int j=0;j<MATRIX_ELE_NUM-1;j++) begin 
         abs_value[i][j] = abs_pixle[i][j][PIXEL_WIDTH-1:0];
		 abs_sign [i][j] = abs_pixle[i][j][PIXEL_WIDTH];
	 end	 
  end
  end
  //delay 2
  always @ (posedge i_pixel_clk) begin 
  if(i_m_axis_tready) begin
  for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
         if(abs_sign[i] == 0 || abs_sign[i] == 2'b11) begin //
		     if(abs_value[i][0] > i_dpc_dyn_threshold && 
			    abs_value[i][1] > i_dpc_dyn_threshold )
			     dyn_replace_flag[i] <= 1'b1;
             else 
                 dyn_replace_flag[i] <= 1'b0;          				 
	 	 end else begin
             dyn_replace_flag[i] <= 1'b0;		 
		 end
  end
  end
  end
  
 
//syn pre_matrix_sift with dyn_replace_flag
  syncroniser_isp #(
    .WIDTH         (PIXEL_TAP_NUM*PIXEL_WIDTH*MATRIX_ELE_NUM),
  	.SYNC_LATENCY  (2)
  )
  u_syn_matrix_sift
  (	.i_clk       (i_pixel_clk       ),		// Input clock
  	.i_in        (matrix_sift       ), 		// Input
  	.i_condition (i_m_axis_tready   ),//
  	.o_out       (r_matrix_sift     )
  );

  always @ (*) begin 
  for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
         dyn_pixel_sum[i] = r_matrix_sift[i][0] + r_matrix_sift[i][4];
  end		 
  end
 
 
  //delay 3
  always @ (posedge i_pixel_clk) begin 
  if(i_m_axis_tready) begin
  for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
         if(dyn_replace_flag[i]) begin 
		     m_axis_tdata[i] <= dyn_pixel_sum[i][PIXEL_WIDTH -: PIXEL_WIDTH];
         end else begin 
             m_axis_tdata[i] <= r_matrix_sift[i][2];		 
		 end
  end
  end
  end
  
syncroniser_isp #(
    .WIDTH         (PIXEL_AXIS_USER_WIDTH+1),
	.SYNC_LATENCY  (4)
)
u_syn_matrix_axis
(	.i_clk       (i_pixel_clk),		// Input clock
	.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
	.i_condition (i_m_axis_tready),//
	.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
);	     



end 
endgenerate   
 
  logic toggle_en;
 
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   (i_dpc_en                 ),//
     .i_axis_valid_bac  (r_s_axis_tvalid          ),//
     .i_axis_tuser_bac  (r_s_axis_tuser           ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (toggle_en                ) 
);
   
 
  always @ (posedge i_pixel_clk) begin 
		 if(i_m_axis_tready) begin
			if(toggle_en) begin 
				o_m_axis_tvalid <= r_s_axis_tvalid;
				o_m_axis_tdata  <= m_axis_tdata ;
				o_m_axis_tuser  <= r_s_axis_tuser ;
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

//debug
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready & o_m_axis_tuser[`EOF] & o_m_axis_tvalid)  
		     debug_o_m_cnt_y <= 0;// 
    else if(i_m_axis_tready & o_m_axis_tuser[`EOL] & o_m_axis_tvalid)
		     debug_o_m_cnt_y <= debug_o_m_cnt_y + 1'b1;
  end
 
//counter x
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready & o_m_axis_tuser[`SOL] & o_m_axis_tvalid)  
		     debug_o_m_cnt_x <= PIXEL_TAP_NUM;// 
    else if(i_m_axis_tready & o_m_axis_tvalid)
		     debug_o_m_cnt_x <= debug_o_m_cnt_x + PIXEL_TAP_NUM;
  end
  
  
endmodule
