////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/19 
// Module Name           :       lut_correction
// Tool Versions         :       modelsim 10.4
// Description           :       lut_correction     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/19            v1.0     :     File Created                       zhouyang  
module lut_correction #(
     parameter    PIXEL_WIDTH            = 10,
     parameter    PIXEL_TAP_NUM          = 8 ,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4 ,
	 parameter	  DEVICE_VENDOR			 = "",
	 parameter	  DEVICE_SERIES			 = "" 
	 
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic                                        i_lut_en         ,//
     input  logic                                        i_lut_wr_en      ,// 
     input  logic [31 : 0]                               i_lut_wr_addr    ,//
	 input  logic [31 : 0]                               i_lut_wr_din     ,//
     input  logic                                        i_lut_rd_en      ,//	
     input  logic [31 : 0]                               i_lut_rd_addr    ,//	
     output logic [31 : 0]                               o_lut_rd_dout    ,//
     output logic                                        o_lut_rd_valid =0,//
     input  logic                                        i_s_axis_tvalid  ,//
     output logic                                        o_s_axis_tready  ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata   ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser   ,//
     output logic										 o_m_axis_tvalid  ,//
     input  logic                                        i_m_axis_tready  ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata   ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser    //
);
  localparam MULT_LATENCY	= 3;
  localparam RAM_RD_LATENCY = 2;
  localparam MAX_PIXEL_WIDTH = 10;
  
  localparam WIGHT_WIDTH = PIXEL_WIDTH > MAX_PIXEL_WIDTH ? PIXEL_WIDTH - MAX_PIXEL_WIDTH : 0;
  
  logic [RAM_RD_LATENCY+1:0] r_s_axis_tvalid =0;
  logic [RAM_RD_LATENCY+1:0] [PIXEL_AXIS_USER_WIDTH-1:0] r_s_axis_tuser  =0; 
  logic [RAM_RD_LATENCY+1:0] [PIXEL_TAP_NUM -1:0] [PIXEL_WIDTH-1:0] r_s_axis_tdata=0;//
  
 
  logic [RAM_RD_LATENCY-1:0] r_i_lut_rd_en=0;
  assign o_s_axis_tready = i_m_axis_tready; 
  
  logic                                        lut_wr_en   =0;
  logic [PIXEL_WIDTH-1:0]                      lut_wr_addr =0;  
  logic [32-1:0]                      		   lut_wr_din  =0;  
  logic                                        lut_rd_en   =0;  
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  lut_rd_addr =0;  
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  lut_rd_out    ;    
  logic                                        lut_rd_oce  =0; 
   
  logic                                        pixel_rd_en =0;  
  logic 									   lut_en 	     ;  
  
  logic [PIXEL_TAP_NUM-1:0] [31:0]lut_rd_out1; 
  
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH:0] s_idx_weigth;//small index
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH:0] b_idx_weigth;//big index
  
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH:0] r_s_idx_weigth;//small index
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH:0] r_b_idx_weigth;//big index
  
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH+PIXEL_WIDTH  :0] s_mult_out;
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH+PIXEL_WIDTH  :0] b_mult_out;
  logic [PIXEL_TAP_NUM -1:0][WIGHT_WIDTH+PIXEL_WIDTH+1:0] add_mult_out;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m_axis_tdata=0;
  
  logic								m_axis_tvalid;
  logic [PIXEL_AXIS_USER_WIDTH-1:0] m_axis_tuser ;  
   
  always @ (posedge i_pixel_clk) begin
	for(int i=1; i<RAM_RD_LATENCY; i++)
	begin 
		r_i_lut_rd_en[0] <= i_lut_rd_en     ;
		r_i_lut_rd_en[i] <= r_i_lut_rd_en[i-1];
		o_lut_rd_valid   <= r_i_lut_rd_en[RAM_RD_LATENCY-1];
		lut_rd_oce       <= r_i_lut_rd_en[0]| i_lut_rd_en;
	end  
  end
	 
  always @ (posedge i_pixel_clk) begin 
		lut_wr_en   <= i_lut_wr_en                  ;
		lut_wr_addr <= i_lut_wr_addr[31:2]          ;
		lut_wr_din  <= i_lut_wr_din 	            ;
		lut_rd_en   <= i_lut_rd_en                  ;
		
		if(i_m_axis_tready)
		     pixel_rd_en <= i_s_axis_tvalid;	 
  end	 
//delay 1	  
  always @ (posedge i_pixel_clk)
        for(int i = 0; i < PIXEL_TAP_NUM; i++)begin 
		  if(i_lut_rd_en) 
		     lut_rd_addr[i] <= i_lut_rd_addr[31:2];
     else if(i_m_axis_tready && PIXEL_WIDTH > 10)
	         lut_rd_addr[i] <= i_s_axis_tdata[i][PIXEL_WIDTH-1:PIXEL_WIDTH-MAX_PIXEL_WIDTH];
     else if(i_m_axis_tready)   
	         lut_rd_addr[i] <= i_s_axis_tdata[i];
  end
  
    
//delay RAM_RD_LATENCY + 1
genvar j;
generate if(PIXEL_WIDTH <=10) begin : PIXEL_WIDTH_10_PROC
    for(j = 0; j < PIXEL_TAP_NUM; j++) begin : LUT_RAM
	two_port_ram_isp 
	#(
		.DATA_WIDTH      (PIXEL_WIDTH    ),  // Data Width
		.DATA_DEEPTH     (2**PIXEL_WIDTH ),  // Data Depth   
		.DATA_RD_LATENCY (RAM_RD_LATENCY ) // Greater than 0
	) 
	u_two_port_ram 
	(
		.i_clk_wr   (i_pixel_clk           ),
		.i_wr_en    (lut_wr_en             ), 
		.i_wr_addr  (lut_wr_addr           ),
		.i_din      (lut_wr_din            ),
		.i_clk_rd   (i_pixel_clk           ),	
		.i_rd_en    (pixel_rd_en|lut_rd_en ),
		.i_rd_oce   (i_m_axis_tready|lut_rd_oce),
		.i_rd_addr  (lut_rd_addr[j]        ),	
		.o_dout     (lut_rd_out[j]         )
	);
	end  
 
  always @ (posedge i_pixel_clk) begin
    for(int i=1;i<RAM_RD_LATENCY + 2;i++) begin 
        if(i_m_axis_tready)
		    begin 
	   	     r_s_axis_tvalid[0] <= i_s_axis_tvalid;	 
             r_s_axis_tvalid[i] <= r_s_axis_tvalid[i-1];
	   	     r_s_axis_tuser[0]  <= i_s_axis_tuser;	 
             r_s_axis_tuser[i]  <= r_s_axis_tuser[i-1];
			 r_s_axis_tdata[0]  <= i_s_axis_tdata   ;
             r_s_axis_tdata[i]  <= r_s_axis_tdata[i-1];	 
            end	
    end 	
  end 

//RAM_RD_LATENCY + 2
  always @ (posedge i_pixel_clk) begin
         if(lut_en & i_m_axis_tready)
             o_m_axis_tdata <= lut_rd_out;
    else if(i_m_axis_tready)
	         o_m_axis_tdata <= r_s_axis_tdata[RAM_RD_LATENCY];
  end 
  
  assign m_axis_tvalid = r_s_axis_tvalid[RAM_RD_LATENCY];
  assign m_axis_tuser  = r_s_axis_tuser [RAM_RD_LATENCY];
  
  assign o_m_axis_tvalid = r_s_axis_tvalid[RAM_RD_LATENCY+1];
  assign o_m_axis_tuser  = r_s_axis_tuser [RAM_RD_LATENCY+1];
  
  assign o_lut_rd_dout = lut_rd_out[0];
  
end else begin : PROC
////////1+RAM_RD_LATENCY//////////////////

  assign o_lut_rd_dout = lut_rd_out1[0];   
   
  for(j = 0; j < PIXEL_TAP_NUM; j++) begin : LUT_RAM
	two_port_ram_isp 
	#(
		.DATA_WIDTH      (32				),  // Data Width
		.DATA_DEEPTH     (2**MAX_PIXEL_WIDTH),  // Data Depth   
		.DATA_RD_LATENCY (RAM_RD_LATENCY 	) // Greater than 0
	) 
	u_two_port_ram
	(
		.i_clk_wr   (i_pixel_clk           ),
		.i_wr_en    (lut_wr_en             ), 
		.i_wr_addr  (lut_wr_addr           ),
		.i_din      (lut_wr_din            ),
		.i_clk_rd   (i_pixel_clk           ),	
		.i_rd_en    (pixel_rd_en|lut_rd_en ),
		.i_rd_oce   (i_m_axis_tready|lut_rd_oce),
		.i_rd_addr  (lut_rd_addr[j]        ),	
		.o_dout     (lut_rd_out1[j]		   )
	); 

//////////////////////////////////////////// 
////delay 1+RAM_RD_LATENCY
	always @ (posedge i_pixel_clk) begin
		   if(i_m_axis_tready & i_s_axis_tvalid) begin 
			     s_idx_weigth[j] <= 2**(WIGHT_WIDTH) - i_s_axis_tdata[j][WIGHT_WIDTH-1:0];  
			     b_idx_weigth[j] <= i_s_axis_tdata[j][WIGHT_WIDTH-1:0]; 			 
		   end 
	end
	
////delay 1+RAM_RD_LATENCY+MULT_LATENCY
	multiplier_top_isp #(
		.DEVICE_VENDOR   	(DEVICE_VENDOR			),
		.DEVICE_SERIES   	(DEVICE_SERIES			),
		.WIDTH_IN_A			(WIGHT_WIDTH+1			),
		.WIDTH_IN_B			(PIXEL_WIDTH  			),
		.LATENCY		 	(MULT_LATENCY 			)
	)
	u_mult_S(
		.i_clk	 			(i_pixel_clk			),
		.i_clk_en			(i_m_axis_tready		),
		.i_data_a			(r_s_idx_weigth[j]		),
		.i_data_b			(lut_rd_out1 [j][PIXEL_WIDTH-1:0]),
		.o_data_r			(s_mult_out  [j]		)
	);	
	
	multiplier_top_isp #(
		.DEVICE_VENDOR   	(DEVICE_VENDOR			),
		.DEVICE_SERIES   	(DEVICE_SERIES			),
		.WIDTH_IN_A			(WIGHT_WIDTH+1			),
		.WIDTH_IN_B			(PIXEL_WIDTH  			),
		.LATENCY		 	(MULT_LATENCY 			)
	)
	u_mult_B(
		.i_clk	 			(i_pixel_clk			),
		.i_clk_en			(i_m_axis_tready		),
		.i_data_a			(r_b_idx_weigth[j]		),
		.i_data_b			(lut_rd_out1 [j][16+PIXEL_WIDTH-1:16]),
		.o_data_r			(b_mult_out  [j]		)
	);
	
	assign add_mult_out[j] = (s_mult_out[j] + b_mult_out[j]);
////delay 2+RAM_RD_LATENCY+MULT_LATENCY
	always @ (posedge i_pixel_clk) begin
		   if(i_m_axis_tready) begin 
			 if(add_mult_out[j] > 2**(PIXEL_WIDTH+WIGHT_WIDTH))
				 m_axis_tdata[j] <= 2**PIXEL_WIDTH;
			 else 
				 m_axis_tdata[j] <= add_mult_out[j];
		   end 
	end
	  
	  
    always @ (posedge i_pixel_clk) begin 
		   if(lut_en & i_m_axis_tready) begin 
			 o_m_axis_tvalid   <= m_axis_tvalid;
		     o_m_axis_tuser    <= m_axis_tuser ;
		     o_m_axis_tdata[j] <= m_axis_tdata[j] ;
//////debug///////////////
//			 o_m_axis_tdata[j]  <= m_axis_tdata[j] >> (PIXEL_WIDTH - 8);
	end else if(i_m_axis_tready) begin 
			 o_m_axis_tvalid    <= i_s_axis_tvalid;
		     o_m_axis_tuser     <= i_s_axis_tuser ;
		     o_m_axis_tdata[j]  <= i_s_axis_tdata[j]; 
	end 	   
	end  
	  
	  
	  
  end	 
	
	syncroniser_isp #(
		.WIDTH         	(2*PIXEL_TAP_NUM*(WIGHT_WIDTH+1)	),
		.SYNC_LATENCY  	(RAM_RD_LATENCY				)
	)
	u_syncroniser_isp
	(	.i_clk			(i_pixel_clk				),		// Input clock
		.i_in 			({s_idx_weigth,b_idx_weigth}), 		// Input
		.i_condition	(i_m_axis_tready			),//
		.o_out      	({r_s_idx_weigth,r_b_idx_weigth})
	);
	
	syncroniser_isp #(
		.WIDTH         	(PIXEL_AXIS_USER_WIDTH + 1  	),
		.SYNC_LATENCY  	(2+RAM_RD_LATENCY+MULT_LATENCY	)
	)
	u_syncroniser_user
	(	.i_clk			(i_pixel_clk				),		// Input clock
		.i_in 			({i_s_axis_tvalid,i_s_axis_tuser}), 		// Input
		.i_condition	(i_m_axis_tready			),//
		.o_out      	({m_axis_tvalid,m_axis_tuser})
	); 
   
end   
endgenerate
 
  
//frame gap change en
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ),//    
     .i_pixel_rst_n     (i_pixel_rst_n            ),//
     .i_toggle_signal   (i_lut_en                 ),//
     .i_axis_valid_bac  (m_axis_tvalid			  ),//
     .i_axis_tuser_bac  (m_axis_tuser			  ),//
     .i_axis_valid_fro  (i_s_axis_tvalid          ),//
     .i_axis_tuser_fro  (i_s_axis_tuser	          ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (lut_en                   ) 
);
 
  
  
endmodule
