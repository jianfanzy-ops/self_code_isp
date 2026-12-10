////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/5/17 
// Module Name           :       medium_filter
// Tool Versions         :       modelsim 10.4d
// Description           :       medium_filter   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/17            v1.0     :     File Created                     zhouyang  
//2026/12/10            v1.1     :     i_medf_mode input: 0 3x3 window, 1 "+" cross (5-point median), switched between frames

module medium_filter#(
     parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 1 	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048
  
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		,
     input  logic                                            i_filter_en 		,
     input  logic                                            i_medf_mode 		,//0:3x3 1:"+"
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
  `define MIN 0
  `define MED 1
  `define MAX 2
  parameter PIXEL_MAX = (2**PIXEL_WIDTH) - 1;
  
  function logic [2:0][PIXEL_WIDTH-1:0] sort (input [PIXEL_WIDTH-1:0] a,b,c);
//max  
         if(a >= b && a >= c)
	        sort[`MAX] = a;
	else if(b >= a && b >= c)  
	        sort[`MAX] = b;
	else	   
	        sort[`MAX] = c;
//med
         if((a >= b && a <= c) || (a >= c && a <= b))
	        sort[`MED] = a;
	else if((b >= a && b <= c) || (b >= c && b <= a))
	        sort[`MED] = b;
	else	   
	        sort[`MED] = c;
//min  
         if(a <= b && a <= c)
	        sort[`MIN] = a;
	else if(b <= a && b <= c) 
	        sort[`MIN] = b;
	else	                 
	        sort[`MIN] = c;
  endfunction
  
  
  function logic [PIXEL_WIDTH-1:0] sort_max (input [PIXEL_WIDTH-1:0] a,b,c);
//max  
         if(a >= b && a >= c)
	        sort_max = a;
	else if(b >= a && b >= c)  
	        sort_max = b;
	else	   
	        sort_max = c;
  endfunction
  
  function logic [PIXEL_WIDTH-1:0] sort_med (input [PIXEL_WIDTH-1:0] a,b,c);
//med
         if((a >= b && a <= c) || (a >= c && a <= b))
	        sort_med = a;
	else if((b >= a && b <= c) || (b >= c && b <= a))
	        sort_med = b;
	else	   
	        sort_med = c;
  endfunction
  
  function logic [PIXEL_WIDTH-1:0] sort_min (input [PIXEL_WIDTH-1:0] a,b,c);
//min  
         if(a <= b && a <= c)
	        sort_min = a;
	else if(b <= a && b <= c) 
	        sort_min = b;
	else	                 
	        sort_min = c;
  endfunction
  
  logic filter_en;
  logic medf_mode;
  
  logic                                            matrix_3x3_tvalid;
  logic                                            matrix_3x3_tready;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  matrix_3x3_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                matrix_3x3_tuser ;

  logic [3:0]                                      r_matrix_3x3_tvalid=0;
  logic [3:0][PIXEL_AXIS_USER_WIDTH-1:0]           r_matrix_3x3_tuser =0;


  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  pre_matrix_3x3_tdata =0;//pretreat
  
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]  fir_sort0_tdata =0;//first time sort
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]  fir_sort1_tdata =0;//first time sort
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]  fir_sort2_tdata =0;//first time sort
  
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]  sec_sort_tdata =0;//second time sort
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  thi_sort_tdata =0;//third time sort
  
  logic [15:0] cnt_y=0; 
  
  logic                                            r_s_axis_tvalid; 
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      r_s_axis_tdata ; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                r_s_axis_tuser ; 

  assign matrix_3x3_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready) begin 
         if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid)	
             cnt_y <= 0;	 
	else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)
		     cnt_y <= cnt_y + 1'b1;
  end	
  
  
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
	.o_s_axis_tready  (o_s_axis_tready	),//
	.i_s_axis_tdata   (i_s_axis_tdata 	),//
	.i_s_axis_tuser   (i_s_axis_tuser 	),//
	.o_m_axis_tvalid  (matrix_3x3_tvalid),//
	.i_m_axis_tready  (matrix_3x3_tready), //	
	.o_m_axis_tdata   (matrix_3x3_tdata ),//
	.o_m_axis_tuser   (matrix_3x3_tuser ) //
); 
//补边界 1
  always @ (posedge i_pixel_clk)
		 if(i_m_axis_tready) begin
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
             if(cnt_y == 0)
			 begin 
		         pre_matrix_3x3_tdata[i][0] <= 0;
		         pre_matrix_3x3_tdata[i][1] <= 0;				 
		         pre_matrix_3x3_tdata[i][2] <= PIXEL_MAX;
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
		         pre_matrix_3x3_tdata[i][6] <= 0                     ;
		         pre_matrix_3x3_tdata[i][7] <= 0                     ;				 
		         pre_matrix_3x3_tdata[i][8] <= PIXEL_MAX             ;
			 end	 
        else if(matrix_3x3_tvalid & matrix_3x3_tuser[`SOL])
			 begin 
                 pre_matrix_3x3_tdata[0][0] <= 0                     ;
                 pre_matrix_3x3_tdata[0][1] <= matrix_3x3_tdata[0][1];
                 pre_matrix_3x3_tdata[0][2] <= matrix_3x3_tdata[0][2];
                 pre_matrix_3x3_tdata[0][3]	<= 0	                 ;
                 pre_matrix_3x3_tdata[0][4]	<= matrix_3x3_tdata[0][4];	 
                 pre_matrix_3x3_tdata[0][5]	<= matrix_3x3_tdata[0][5];	 
                 pre_matrix_3x3_tdata[0][6]	<= PIXEL_MAX             ;
                 pre_matrix_3x3_tdata[0][7]	<= matrix_3x3_tdata[0][7];	 
                 pre_matrix_3x3_tdata[0][8]	<= matrix_3x3_tdata[0][8];
				 for(int j=1;j<PIXEL_TAP_NUM;j++)
				 pre_matrix_3x3_tdata[j]    <= matrix_3x3_tdata[j]   ;
			 end
        else if(matrix_3x3_tvalid & matrix_3x3_tuser[`EOL])
			 begin 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][0] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][0];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][1] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][1];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][2] <= 0                                   ;
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][3] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][3];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][4] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][4];	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][5] <= 0                                   ;	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][6] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][6];
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][7] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][7];	 
                 pre_matrix_3x3_tdata[PIXEL_TAP_NUM-1][8] <= PIXEL_MAX			                 ;
				 for(int j=0;j<PIXEL_TAP_NUM-1;j++)
				 pre_matrix_3x3_tdata[j]    <= matrix_3x3_tdata[j]   ;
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
//4
  always @ (posedge i_pixel_clk)
		 if(i_m_axis_tready) begin
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 	 
//first
             if(medf_mode) begin
             //"+": min/max of up-down and left-right, center padded by 0 / PIXEL_MAX
             fir_sort0_tdata[i] <= sort(pre_matrix_3x3_tdata[i][1],pre_matrix_3x3_tdata[i][7],pre_matrix_3x3_tdata[i][7]);
             fir_sort1_tdata[i] <= sort(pre_matrix_3x3_tdata[i][3],pre_matrix_3x3_tdata[i][5],pre_matrix_3x3_tdata[i][5]);
             fir_sort2_tdata[i] <= sort(0,pre_matrix_3x3_tdata[i][4],PIXEL_MAX);
             end else begin
             fir_sort0_tdata[i] <= sort(pre_matrix_3x3_tdata[i][0],pre_matrix_3x3_tdata[i][1],pre_matrix_3x3_tdata[i][2]); 
             fir_sort1_tdata[i] <= sort(pre_matrix_3x3_tdata[i][3],pre_matrix_3x3_tdata[i][4],pre_matrix_3x3_tdata[i][5]);	 
             fir_sort2_tdata[i] <= sort(pre_matrix_3x3_tdata[i][6],pre_matrix_3x3_tdata[i][7],pre_matrix_3x3_tdata[i][8]); 
             end
//second			 
			 sec_sort_tdata[i][`MAX]  <= sort_min(fir_sort0_tdata[i][`MAX],fir_sort1_tdata[i][`MAX],fir_sort2_tdata[i][`MAX]);
			 sec_sort_tdata[i][`MED]  <= medf_mode ? fir_sort2_tdata[i][`MED] ://"+": center
			                            sort_med(fir_sort0_tdata[i][`MED],fir_sort1_tdata[i][`MED],fir_sort2_tdata[i][`MED]);
			 sec_sort_tdata[i][`MIN]  <= sort_max(fir_sort0_tdata[i][`MIN],fir_sort1_tdata[i][`MIN],fir_sort2_tdata[i][`MIN]);	
//third, out
			 thi_sort_tdata[i] <= sort_med(sec_sort_tdata[i][`MAX],sec_sort_tdata[i][`MED],sec_sort_tdata[i][`MIN]);				 
         end 
  end 
  
  always @ (posedge i_pixel_clk)
		 if(i_m_axis_tready) begin
		 for(int i=1;i<4;i++) begin 
			 r_matrix_3x3_tvalid[0] <= matrix_3x3_tvalid;
			 r_matrix_3x3_tuser [0] <= matrix_3x3_tuser ; 
	         r_matrix_3x3_tvalid[i] <= r_matrix_3x3_tvalid[i-1];
			 r_matrix_3x3_tuser [i] <= r_matrix_3x3_tuser [i-1];
		 
         end
  end
  
  
frame_gap_toggle #(
     .TOG_WIDTH              (2),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   ({i_medf_mode,i_filter_en}),//
     .i_axis_valid_bac  (r_matrix_3x3_tvalid[3]   ),//
     .i_axis_tuser_bac  (r_matrix_3x3_tuser[3]    ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   ({medf_mode,filter_en}    ) 
);
  
 
   
  always @ (posedge i_pixel_clk)
		 if(i_m_axis_tready) begin
			if(filter_en) begin 
				o_m_axis_tvalid <= r_matrix_3x3_tvalid[3];
				o_m_axis_tdata  <= thi_sort_tdata;
				o_m_axis_tuser  <= r_matrix_3x3_tuser[3];	
		    end 
	    else 
            begin
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser ;	
		    end 	                
  end  
  
  
  
endmodule 
