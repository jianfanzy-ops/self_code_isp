////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/5/20 
// Module Name           :       gauss_filter
// Tool Versions         :       modelsim 10.4d
// Description           :       gauss_filter   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/20            v1.0     :     File Created                     zhouyang  

module gauss_filter#(
     parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 8	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048 
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		,
     input  logic                                            i_filter_en 		,    
     input  logic [15:0] 									 i_x_width          ,
     input  logic [15:0] 									 i_y_height         , 
     input  logic                                            i_s_axis_tvalid  	,//
     output logic                                            o_s_axis_tready  	,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      i_s_axis_tdata   	,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser   	,//
     output logic                                            o_m_axis_tvalid  =0,//
     input  logic                                            i_m_axis_tready    , //	
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  	 o_m_axis_tdata     ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser   =0 //
);  

  `include "./../define_isp.sv"
  
  parameter GS_COE0 = 4;
  parameter GS_COE1 = 2;
  parameter GS_COE2 = 1;
//core
//1 2 1   
//2 4 2 
//1 2 1 
  parameter GS_COE_ALL = GS_COE0 + GS_COE1 * 4 + GS_COE2 * 4;
     
  logic [2:0]                                      r_matrix_3x3_tvalid=0;
  logic [2:0][PIXEL_AXIS_USER_WIDTH-1:0]           r_matrix_3x3_tuser =0;
  
  logic                                            matrix_3x3_tvalid;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  matrix_3x3_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                matrix_3x3_tuser ;
  
  logic [PIXEL_TAP_NUM-1:0][8:0][($clog2(GS_COE0)+PIXEL_WIDTH) - 1:0]  pre_matrix_3x3_tdata =0;//pretreat
  
  logic [PIXEL_TAP_NUM-1:0][($clog2(GS_COE0)+PIXEL_WIDTH + 3) - 1 :0] con_p0to2;
  logic [PIXEL_TAP_NUM-1:0][($clog2(GS_COE0)+PIXEL_WIDTH + 3) - 1 :0] con_p3to5;  
  logic [PIXEL_TAP_NUM-1:0][($clog2(GS_COE0)+PIXEL_WIDTH + 3) - 1 :0] con_p6to8; 
  logic [PIXEL_TAP_NUM-1:0][($clog2(GS_COE0)+PIXEL_WIDTH + 4)     :0] con_p;  
  
  logic [15:0] cnt_y=0; 
 
  logic filter_en; 
  logic                                            r_s_axis_tvalid; 
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      r_s_axis_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                r_s_axis_tuser ; 
  
  assign o_s_axis_tready   = i_m_axis_tready;
//line counter
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
         if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid)	
             cnt_y <= 0;	 
	else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)
		     cnt_y <= cnt_y + 1'b1;
    end 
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
	.o_s_axis_tready  (              	),//
	.i_s_axis_tdata   (i_s_axis_tdata 	),//
	.i_s_axis_tuser   (i_s_axis_tuser 	),//
	.o_m_axis_tvalid  (matrix_3x3_tvalid),//
	.i_m_axis_tready  (i_m_axis_tready  ), //	
	.o_m_axis_tdata   (matrix_3x3_tdata ),//
	.o_m_axis_tuser   (matrix_3x3_tuser ) //
);
  
  
  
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
//get con_p
  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) begin
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
             con_p0to2[i] <= (pre_matrix_3x3_tdata[i][0] << $clog2(GS_COE2)) + (pre_matrix_3x3_tdata[i][1] << $clog2(GS_COE1))
			               + (pre_matrix_3x3_tdata[i][2] << $clog2(GS_COE2)); 
             con_p3to5[i] <= (pre_matrix_3x3_tdata[i][3] << $clog2(GS_COE1)) + (pre_matrix_3x3_tdata[i][4] << $clog2(GS_COE0))
			               + (pre_matrix_3x3_tdata[i][5] << $clog2(GS_COE1)); 
             con_p6to8[i] <= (pre_matrix_3x3_tdata[i][6] << $clog2(GS_COE2)) + (pre_matrix_3x3_tdata[i][7] << $clog2(GS_COE1))
			               + (pre_matrix_3x3_tdata[i][8] << $clog2(GS_COE2)); 					   			   
			 con_p[i]	  <= con_p0to2[i] + con_p3to5[i] + con_p6to8[i];  		   
         end
         end  
  end  
  
  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) begin
		 for(int i=1;i<3;i++) begin 
			 r_matrix_3x3_tvalid[0] <= matrix_3x3_tvalid;
			 r_matrix_3x3_tuser [0] <= matrix_3x3_tuser ; 
	         r_matrix_3x3_tvalid[i] <= r_matrix_3x3_tvalid[i-1];
			 r_matrix_3x3_tuser [i] <= r_matrix_3x3_tuser [i-1];
		 
         end
         end
  end  
  
  
  
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   (i_filter_en              ),//
     .i_axis_valid_bac  (r_matrix_3x3_tvalid[2]   ),//
     .i_axis_tuser_bac  (r_matrix_3x3_tuser[2]    ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (filter_en                ) 
);
  
 
//output 
  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) begin
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
			if(i_filter_en) begin 
				o_m_axis_tvalid <= r_matrix_3x3_tvalid[2];
				
				if(con_p[i][($clog2(GS_COE0)+PIXEL_WIDTH + 4) -:$clog2(GS_COE0)] > 0)
				     o_m_axis_tdata[i]  <= {PIXEL_WIDTH{1'b1}};  
				else 
				     o_m_axis_tdata[i] <= con_p[i] >> $clog2(GS_COE_ALL);
				
				o_m_axis_tuser  <= r_matrix_3x3_tuser[2];	
		    end 
	    else
            begin
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser ;	
		    end 	                
        end
        end
  end  
  
endmodule
