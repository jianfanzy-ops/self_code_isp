////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/6/12 
// Module Name           :       column_based_prnu
// Tool Versions         :       modelsim 10.4
// Description           :       column_based_prnu     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/6/12             v1.0     :   File Created                       zhouyang
//2026/12/10            v1.1     :     tvalid / tuser delay line widths 1 + PIXEL_AXIS_USER_WIDTH (were 5: tvalid lost when tuser > 4 bits)

module column_based_prnu #(
     parameter    DEVICE_VENDOR          = "Anlu"	,
     parameter    DEVICE_SERIES          = "Ph1" 	,
     parameter    PIXEL_WIDTH            = 8  	    ,
     parameter    PIXEL_TAP_NUM          = 8  	    ,  
     parameter    PIXEL_LINE_WIDTH_MAX   = 640	    ,
     parameter    PIXEL_LINE_HEIGHT_MAX  = 4096     ,
     parameter    PIXEL_AXIS_USER_WIDTH  = 4  	    ,
     parameter    DECIMAL                = 12   	,
	 parameter    EN_STATISTIC           = 0        
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic [15:0]                                 i_width          ,//
     input  logic [15:0]								 i_x_start        ,
     input  logic [15:0]                                 i_height         ,//
     input  logic [15:0]                                 i_y_start        ,
     input  logic                                        i_prnu_en    	  , 
     input  logic                                        i_statistic_once ,//once one frame statistic
     output logic                                        o_statistic_done=1 ,//once statistic done
	 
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
//PRNU coe data width 
  localparam PRNU_WIDTH = 16;
  localparam RAM_WIDTH = EN_STATISTIC ? ((($clog2(PIXEL_LINE_HEIGHT_MAX*{PIXEL_WIDTH{1'b1}})) > PRNU_WIDTH) ?  
                                          ($clog2(PIXEL_LINE_HEIGHT_MAX*{PIXEL_WIDTH{1'b1}})) : PRNU_WIDTH) 
									  : PRNU_WIDTH;

  localparam RAM_RD_LATENCY = 2;
  localparam LATENCY = 3;

  logic [15:0] cnt_x =0;
  logic [15:0] r_cnt_x =0;

  logic r_lut_rd_en=0;

  logic                                        lut_wr_en   =0;
  logic [31:0]                                 lut_wr_addr =0;  
  logic [PIXEL_TAP_NUM-1:0][RAM_WIDTH -1:0]   lut_wr_din  =0;  
  logic                                        lut_rd_en   =0;  
  logic [31:0]                                 lut_rd_addr =0;  
  logic [PIXEL_TAP_NUM-1:0][RAM_WIDTH -1:0]    lut_rd_out    ;   
  logic [RAM_RD_LATENCY-1:0]                   lut_rd_oce  =0;
  logic                                        lut_rd_valid  ;
  logic [31:0]                                 r_lut_rd_addr =0;
   
  logic                                        pixel_rd_en =0;  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   s_axis_tdata  ;
  
  logic [PIXEL_TAP_NUM-1:0][RAM_WIDTH-1:0]     statistic_tdata=0;
  logic                                        statistic_en   =0;
  logic                                        first_line     =0; 
  
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r_s_axis_tuser ;
  logic                                        r_s_axis_tvalid;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]            r1_s_axis_tuser ;
  logic                                        r1_s_axis_tvalid;
  
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+PRNU_WIDTH -1:0] prnu_mult_data; 
  
  assign o_s_axis_tready = i_m_axis_tready; 
     
//lut rd wr  
//lut rd wr  
  always @ (posedge i_pixel_clk) begin
    for(int i = 0; i < PIXEL_TAP_NUM; i++)begin 
	
		lut_wr_en <= (i_m_axis_tready & r_s_axis_tvalid & statistic_en) | i_lut_wr_en;
		
		if(i_lut_wr_en)
		     lut_wr_addr <= i_lut_wr_addr[31:($clog2(PIXEL_TAP_NUM))+2];
		else if(i_m_axis_tready)
		     lut_wr_addr <= r_cnt_x;
		
		if(i_lut_wr_en)  begin 
		     if(PIXEL_TAP_NUM ==  1)  lut_wr_din     <= i_lut_wr_din;       			 
		else case(i_lut_wr_addr[(2 + $clog2(PIXEL_TAP_NUM))-1:2])	
           0: if(PIXEL_TAP_NUM >=  2) lut_wr_din     <= i_lut_wr_din;	
           1: if(PIXEL_TAP_NUM >=  2) lut_wr_din[ 1] <= i_lut_wr_din;	 
           2: if(PIXEL_TAP_NUM >=  4) lut_wr_din[ 2] <= i_lut_wr_din;	
           3: if(PIXEL_TAP_NUM >=  4) lut_wr_din[ 3] <= i_lut_wr_din;	
           4: if(PIXEL_TAP_NUM >=  8) lut_wr_din[ 4] <= i_lut_wr_din;	
           5: if(PIXEL_TAP_NUM >=  8) lut_wr_din[ 5] <= i_lut_wr_din;	
           6: if(PIXEL_TAP_NUM >=  8) lut_wr_din[ 6] <= i_lut_wr_din;	
           7: if(PIXEL_TAP_NUM >=  8) lut_wr_din[ 7] <= i_lut_wr_din;	
           8: if(PIXEL_TAP_NUM >= 16) lut_wr_din[ 8] <= i_lut_wr_din;	
           9: if(PIXEL_TAP_NUM >= 16) lut_wr_din[ 9] <= i_lut_wr_din;	
          10: if(PIXEL_TAP_NUM >= 16) lut_wr_din[10] <= i_lut_wr_din;	
          11: if(PIXEL_TAP_NUM >= 16) lut_wr_din[11] <= i_lut_wr_din;	
          12: if(PIXEL_TAP_NUM >= 16) lut_wr_din[12] <= i_lut_wr_din;		  
          13: if(PIXEL_TAP_NUM >= 16) lut_wr_din[13] <= i_lut_wr_din;		  
          14: if(PIXEL_TAP_NUM >= 16) lut_wr_din[14] <= i_lut_wr_din;	  
          15: if(PIXEL_TAP_NUM >= 16) lut_wr_din[15] <= i_lut_wr_din;	  	
		  default  :  lut_wr_din <= 0;		
		 endcase
        end else if(statistic_en) begin  
		     lut_wr_din <= statistic_tdata;
		end
		
		lut_rd_en   <= i_lut_rd_en;
//lut out enable 
        lut_rd_oce  <= {lut_rd_oce[RAM_RD_LATENCY-2:0],i_lut_rd_en};	
    end	
  end	
  
//sel lut addr
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en) 
		     lut_rd_addr <= i_lut_rd_addr[31:($clog2(PIXEL_TAP_NUM))+2];
     else if(i_m_axis_tready) 		 
	         lut_rd_addr <= cnt_x;			 
  end
  
  always @ (posedge i_pixel_clk) begin 
		  if(i_lut_rd_en) 
		     r_lut_rd_addr <= i_lut_rd_addr;   		 
  end
  
  
logic statistic_once;
  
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
  
  
  always @ (posedge i_pixel_clk) begin 
         if(!i_pixel_rst_n)
		    o_statistic_done <= 1'b1;
    else if(~r_statistic_once & i_statistic_once) 
		    o_statistic_done <= 1'b0;
	else if(statistic_en & i_m_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOF])		 
            o_statistic_done <= 1'b1;
  end
  
  always @ (posedge i_pixel_clk) begin 
         if(!i_pixel_rst_n)
		    statistic_en <= 1'b0;
    else if(o_statistic_done == 0 && `i_pixel_valid && `i_sof) 
		    statistic_en <= 1'b1;
	else if(statistic_en & i_m_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOF])		 
            statistic_en <= 1'b0;
  end
 
	
  //sel lut_rd out  
  always @ (posedge i_pixel_clk) begin 
         o_lut_rd_valid <= lut_rd_valid;
		         if(PIXEL_TAP_NUM ==  1) o_lut_rd_dout <= lut_rd_out; 
		 else case(r_lut_rd_addr[2 + $clog2(PIXEL_TAP_NUM):2])
             0 : if(PIXEL_TAP_NUM >=  2) o_lut_rd_dout <= lut_rd_out[ 0];		 
             1 : if(PIXEL_TAP_NUM >=  2) o_lut_rd_dout <= lut_rd_out[ 1];	 
             2 : if(PIXEL_TAP_NUM >=  4) o_lut_rd_dout <= lut_rd_out[ 2];	
             3 : if(PIXEL_TAP_NUM >=  4) o_lut_rd_dout <= lut_rd_out[ 3];	
             4 : if(PIXEL_TAP_NUM >=  8) o_lut_rd_dout <= lut_rd_out[ 4];	
             5 : if(PIXEL_TAP_NUM >=  8) o_lut_rd_dout <= lut_rd_out[ 5];	
             6 : if(PIXEL_TAP_NUM >=  8) o_lut_rd_dout <= lut_rd_out[ 6];	
             7 : if(PIXEL_TAP_NUM >=  8) o_lut_rd_dout <= lut_rd_out[ 7];	
             8 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[ 8];	
             9 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[ 9];	
            10 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[10];	
            11 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[11];	
            12 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[12];		  
            13 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[13];		  
            14 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[14];	  
            15 : if(PIXEL_TAP_NUM >= 16) o_lut_rd_dout <= lut_rd_out[15];	  	
		  default  :                     o_lut_rd_dout <= 0;		
		 endcase
       
  end  
       
   
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_eol)  
		     cnt_x <= i_x_start[15:$clog2(PIXEL_TAP_NUM)];
    else if(`i_pixel_valid)
		     cnt_x <= cnt_x + 1'b1;
  end
  
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready & r_s_axis_tvalid & r_s_axis_tuser[`EOL])  
		     r_cnt_x <= i_x_start[15:$clog2(PIXEL_TAP_NUM)];
    else if(i_m_axis_tready & r_s_axis_tvalid)
		     r_cnt_x <= r_cnt_x + 1'b1;
  end
//first line flag each frame
  always @ (posedge i_pixel_clk) begin
         if(`i_pixel_valid & `i_sof)  
             first_line <= 1'b1;
    else if(`i_pixel_valid & `i_sol)
             first_line <= 1'b0;
  end  
  
syncroniser_isp #(
     .WIDTH        (PIXEL_TAP_NUM),
	 .SYNC_LATENCY (2)
)
u_sync_rd_valid
(	 .i_clk        (i_pixel_clk         ),
	 .i_in         (lut_rd_en           ),
	 .i_condition  (1'b1                ),
	 .o_out        (lut_rd_valid        )
);	
  
//delay 1
  always @ (posedge i_pixel_clk) begin 
		if(i_m_axis_tready)
		     pixel_rd_en <= i_s_axis_tvalid;
  end
  
	
two_port_ram_isp 
#(
    .DATA_WIDTH      (RAM_WIDTH * PIXEL_TAP_NUM        ),  // Data Width
    .DATA_DEEPTH     (PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM),  // Data Depth   
	.DATA_RD_LATENCY (RAM_RD_LATENCY                    ) // Greater than 0
) 
u_two_port_ram 
(
    .i_clk_wr   (i_pixel_clk           ),
    .i_wr_en    (lut_wr_en             ), 
    .i_wr_addr  (lut_wr_addr           ),
    .i_din      (lut_wr_din            ),
    .i_clk_rd   (i_pixel_clk           ),	
    .i_rd_en    (pixel_rd_en|lut_rd_en ),
	.i_rd_oce   (i_m_axis_tready|(|lut_rd_oce)),
    .i_rd_addr  (lut_rd_addr           ),	
    .o_dout     (lut_rd_out            )
);





//prnu correction 
syncroniser_isp #(
    .WIDTH         (PIXEL_TAP_NUM*PIXEL_WIDTH),
	.SYNC_LATENCY  (1+RAM_RD_LATENCY)
)
u_s_axis_data
(	.i_clk       (i_pixel_clk    ),		// Input clock
	.i_in        (i_s_axis_tdata ), 		// Input
	.i_condition (i_m_axis_tready),//
	.o_out       (s_axis_tdata   )
);	

  always @ (posedge i_pixel_clk) begin
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready) begin
		     if(first_line)
		     	 statistic_tdata[i] <= s_axis_tdata[i];
			 else
                 statistic_tdata[i] <= lut_rd_out[i] + s_axis_tdata[i];
         end 
  end


syncroniser_isp #(
    .WIDTH         (1+PIXEL_AXIS_USER_WIDTH),
	.SYNC_LATENCY  (2+RAM_RD_LATENCY)
)
u_m_axis0
(	.i_clk       (i_pixel_clk),		// Input clock
	.i_in        ({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
	.i_condition (i_m_axis_tready),//
	.o_out       ({r_s_axis_tvalid,r_s_axis_tuser})
);	



genvar j;
//1+RAM_RD_LATENCY+LATENCY
generate for(j=0;j<PIXEL_TAP_NUM;j++) 
    begin : PRNU_MULT
        multiplier_top_isp #(
             .DEVICE_VENDOR (DEVICE_VENDOR),
             .DEVICE_SERIES (DEVICE_SERIES),
             .WIDTH_IN_A    (PIXEL_WIDTH  ),
             .WIDTH_IN_B    (PRNU_WIDTH   ),
        	 .LATENCY       (LATENCY      )
        )
        u_multiplier_top
        (
        	 .i_clk         (i_pixel_clk       ),
			 .i_clk_en      (i_m_axis_tready   ),
        	 .i_data_a      (s_axis_tdata[j]   ),
        	 .i_data_b      (lut_rd_out[j]     ),
        	 .o_data_r      (prnu_mult_data[j] )	 
        );
    end 
endgenerate


syncroniser_isp #(
    .WIDTH         (1+PIXEL_AXIS_USER_WIDTH        ),
	.SYNC_LATENCY  (LATENCY-1)
)
u_m_axis1
(	.i_clk       (i_pixel_clk),		// Input clock
	.i_in        ({r_s_axis_tvalid,r_s_axis_tuser}), 		// Input
	.i_condition (i_m_axis_tready),//
	.o_out       ({r1_s_axis_tvalid,r1_s_axis_tuser})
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
     .i_toggle_signal   (i_prnu_en                ),//
     .i_axis_valid_bac  (r1_s_axis_tvalid         ),//
     .i_axis_tuser_bac  (r1_s_axis_tuser          ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser           ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (toggle_en                ) 
);
  
   
  
  always @ (posedge i_pixel_clk) begin 
         for(int i=0;i<PIXEL_TAP_NUM;i++)  
		 if(i_m_axis_tready) begin
			if(toggle_en) begin 
				o_m_axis_tvalid <= r1_s_axis_tvalid;
				o_m_axis_tuser  <= r1_s_axis_tuser ;				
				
				if(|(prnu_mult_data[i][PIXEL_WIDTH+PRNU_WIDTH -1 -:4]))
				  o_m_axis_tdata[i]  <= {PIXEL_WIDTH{1'b1}} ;
                else 
				  o_m_axis_tdata[i]  <= prnu_mult_data[i][PIXEL_WIDTH+DECIMAL -1 -:PIXEL_WIDTH];

		    end else begin
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser ;	
		    end 	                
        end
  end




endmodule
