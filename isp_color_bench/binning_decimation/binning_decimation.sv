////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15
// Module Name           :       binning_decimation
// Tool Versions         :       modelsim 10.4
// Description           :       binning or decimation     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/15     v1.0     :     File Created,only support mono          zhouyang
//2026/12/10    v1.1     :     tuser high bits pass (were 0): SOF / EOF beats from the input SOF / EOF beats
module binning_decimation#(
     parameter    PIXEL_WIDTH            = 10,
     parameter    PIXEL_TAP_NUM          = 8,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048,
     parameter    BIN_OR_DEC_MAX_MODE    ="4x4",
     parameter    EN_BN                  = 1	 
)
(
     input  logic                                        i_pixel_clk	  ,//    
     input  logic                                        i_pixel_rst_n    ,//
     input  logic                                        i_bayer_format_en,	
     input  logic                                        i_bin_or_dec_sel ,//0:decimation 1:binning 
     input  logic [1:0]                                  i_bin_or_dec_mode,//0:1x1 1:2x2 2:4x4
     input  logic [2:0]                                  i_binning_r_shift,//result right shift 
	 input  logic [15:0]                                 i_x_width        ,
	 input  logic [15:0]                                 i_y_height       ,
     input  logic                                        i_s_axis_tvalid  ,//
     output logic                                        o_s_axis_tready  ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata   ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser   ,//
     output logic                                        o_m_axis_tvalid  =0,//
     input  logic                                        i_m_axis_tready    , //	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata   =0,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser   =0 //
);

  `include "./../define_isp.sv"
  localparam RAM_RD_LATENCY = 2;
  
  logic [15:0] cnt_x   = 0;
  logic [15:0] cnt_y   = 0;
  logic [15:0] o_cnt_x = 0;
  logic [15:0] o_cnt_y = 0;
  logic [15:0] x_width    ;
  logic [15:0] y_height   ;
  
  logic [ 1:0] bin_or_dec_mode = 0;
  logic        bin_or_dec_sel  = 0;

  logic [$clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)-1:0] line1_wr_addr=0;
  logic [$clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)-1:0] line1_rd_addr=0;
  logic [$clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)-1:0] line2_wr_addr=0;
  
  logic [RAM_RD_LATENCY-1:0]                                     r_s_axis_tvalid = 0;
  logic [RAM_RD_LATENCY-1:0][PIXEL_AXIS_USER_WIDTH-1:0]          r_s_axis_tuser  = 0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                              hi_cur          = 0;//tuser of the latest input beat
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                              hi_sof          = 0;//tuser of the input SOF beat
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                              hi_eof          = 0;//tuser of the input EOF beat
  logic [RAM_RD_LATENCY-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_s_axis_tdata  = 0;

  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m_axis_tdata =0;//reverse tap 
  logic                                      m_axis_tvalid=0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          m_axis_tuser =0;
  
  logic                                             line_data_valid  ;
  logic      [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   line0_data    	 ;
  logic      [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   line1_data    	 ;
  logic      [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   line2_data    	 ;  
  logic      [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   line3_data    	 ; 
  logic [2:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_line0_data=0  	 ; 
  logic [2:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_line1_data=0  	 ;
  logic [2:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_line2_data=0  	 ;  
  logic [2:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_line3_data=0  	 ;
																	 
  assign o_s_axis_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk) begin   
    if(`i_pixel_valid &`i_sof)
  	     begin 
             x_width  <= i_x_width ;			                   
             y_height <= i_y_height;  		
         end
  end
  
  always @ (posedge i_pixel_clk)
         if(i_m_axis_tready)
         begin 
             for(int j=0;j<PIXEL_TAP_NUM;j++)
				r_s_axis_tdata[0][j] <= i_s_axis_tdata[PIXEL_TAP_NUM-1-j]; //reverse tap	
			 
             for(int i=1;i<RAM_RD_LATENCY;i++)
			 begin 
				r_s_axis_tvalid[0] <= i_s_axis_tvalid     ;
				r_s_axis_tvalid[i] <= r_s_axis_tvalid[i-1];
				if(`i_pixel_valid)
				begin 
					r_s_axis_tuser [0] <= i_s_axis_tuser  ;
				end
				r_s_axis_tuser [i] <= r_s_axis_tuser[i-1] ;
				r_s_axis_tdata [i] <= r_s_axis_tdata[i-1] ;
			 end
		 end
 
  always @ (posedge i_pixel_clk)
	if(i_m_axis_tready) begin 
         if(r_s_axis_tuser[0][`EOL] & r_s_axis_tvalid[0])
			line1_wr_addr <= 'd0;        
	else if(r_s_axis_tvalid[0])
			line1_wr_addr <= line1_wr_addr + 1'b1;
    end 
	
  always @ (posedge i_pixel_clk)
	if(i_m_axis_tready) begin 
		  if(i_s_axis_tuser[`EOL] & i_s_axis_tvalid)
	         line1_rd_addr <= 'd0;	
    else  if(i_s_axis_tvalid)
		     line1_rd_addr <= line1_rd_addr + 1'b1;
    end 
	
  always @ (posedge i_pixel_clk)
	if(i_m_axis_tready) begin 
	     if(r_s_axis_tuser[RAM_RD_LATENCY-1][`EOL] & r_s_axis_tvalid[RAM_RD_LATENCY-1])
	        line2_wr_addr <= 'd0;
    else if(r_s_axis_tvalid[RAM_RD_LATENCY-1])
		    line2_wr_addr <= line2_wr_addr + 1'b1;
    end 
 
generate if(EN_BN) begin 
	two_port_ram_isp 
	#(
	 .DATA_WIDTH     	(PIXEL_TAP_NUM * PIXEL_WIDTH       ),  // Data x_width
	 .DATA_DEEPTH    	(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM),  // Data Depth   
	 .DATA_RD_LATENCY	(RAM_RD_LATENCY                    )  // Greater than 0
	) 
	line_1_data_ram 
	(
	 .i_clk_wr     		(i_pixel_clk      			),
	 .i_wr_en      		(i_m_axis_tready & r_s_axis_tvalid[0]), 
	 .i_wr_addr    		(line1_wr_addr  			),
	 .i_din        		(r_s_axis_tdata[0]   	    ),
	 .i_clk_rd     		(i_pixel_clk      			),	
	 .i_rd_en      		(i_s_axis_tvalid            ),
	 .i_rd_oce     		(i_m_axis_tready            ),
	 .i_rd_addr    		(line1_rd_addr  			),	
	 .o_dout       		(line1_data           	 	)
	);
	
	two_port_ram_isp 
	#(
	 .DATA_WIDTH     	(PIXEL_TAP_NUM * PIXEL_WIDTH       ),  // Data x_width
	 .DATA_DEEPTH    	(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM),  // Data Depth   
	 .DATA_RD_LATENCY	(RAM_RD_LATENCY                    )  // Greater than 0
	) 
	line_2_data_ram 
	(
	 .i_clk_wr     		(i_pixel_clk      			      ),
	 .i_wr_en      		(i_m_axis_tready & r_s_axis_tvalid[RAM_RD_LATENCY-1]), 
	 .i_wr_addr    		(line2_wr_addr  			      ),
	 .i_din        		(line1_data            	          ),
	 .i_clk_rd     		(i_pixel_clk      			      ),	
	 .i_rd_en      		(i_s_axis_tvalid                  ),
	 .i_rd_oce     		(i_m_axis_tready                  ),
	 .i_rd_addr    		(line1_rd_addr  			      ),	
	 .o_dout       		(line2_data           	 	      )
	);	
	
	if(BIN_OR_DEC_MAX_MODE =="4x4") begin 
	two_port_ram_isp 
	#(
	 .DATA_WIDTH     	(PIXEL_TAP_NUM * PIXEL_WIDTH       ),  // Data x_width
	 .DATA_DEEPTH    	(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM),  // Data Depth   
	 .DATA_RD_LATENCY	(RAM_RD_LATENCY                    )  // Greater than 0
	) 
	line_3_data_ram 
	(
	 .i_clk_wr     		(i_pixel_clk      			),
	 .i_wr_en      		(i_m_axis_tready & r_s_axis_tvalid[RAM_RD_LATENCY-1]), 
	 .i_wr_addr    		(line2_wr_addr  			),
	 .i_din        		(line2_data   			    ),
	 .i_clk_rd     		(i_pixel_clk      			),	
	 .i_rd_en      		(i_s_axis_tvalid            ),
	 .i_rd_oce     		(i_m_axis_tready            ),
	 .i_rd_addr    		(line1_rd_addr  			),	
	 .o_dout       		(line3_data           	 	)
	);	
    end
end
endgenerate

  assign line0_data      = r_s_axis_tdata [RAM_RD_LATENCY-1];		
  assign line_data_valid = r_s_axis_tvalid[RAM_RD_LATENCY-1];
  
  always @ (posedge i_pixel_clk)
         if(!EN_BN)  
		    bin_or_dec_sel <= 0;
	else if(`i_pixel_valid & `i_sof)            
	        bin_or_dec_sel <= i_bin_or_dec_sel;	
			
  always @ (posedge i_pixel_clk)			
         if(`i_pixel_valid & `i_sof)            
	        bin_or_dec_mode <= i_bin_or_dec_mode;	 
			
			 
  always @ (posedge i_pixel_clk)
         if(i_m_axis_tready)  
         begin		 
			 r_line0_data[0] <= line0_data;
			 r_line1_data[0] <= line1_data;
			 r_line2_data[0] <= line2_data;
			 r_line3_data[0] <= line3_data;
		 for(int i=1;i<3;i++)
			begin 		 
			 r_line0_data[i] <= r_line0_data[i-1];
			 r_line1_data[i] <= r_line1_data[i-1];
			 r_line2_data[i] <= r_line2_data[i-1];
			 r_line3_data[i] <= r_line3_data[i-1];
			end  
         end
			 
//sync line0_data
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready) begin 
	     if(`i_sof & `i_pixel_valid)	
			 cnt_x   <= 0;
    else if(r_s_axis_tuser[RAM_RD_LATENCY-1][`EOL] & r_s_axis_tvalid[RAM_RD_LATENCY-1])	
             cnt_x   <= 0;		 
	else if(r_s_axis_tvalid[RAM_RD_LATENCY-1])
		     cnt_x <= cnt_x + 1'b1;
  end			 
			 
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready) begin 
	     if(`i_sof & `i_pixel_valid)	
			 cnt_y   <= 0;
    else if(r_s_axis_tuser[RAM_RD_LATENCY-1][`EOF] & r_s_axis_tvalid[RAM_RD_LATENCY-1])	
             cnt_y <= 0;		 
	else if(r_s_axis_tuser[RAM_RD_LATENCY-1][`EOL] & r_s_axis_tvalid[RAM_RD_LATENCY-1])
		     cnt_y <= cnt_y + 1'b1;
  end		
		  
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready)
	begin 
		o_m_axis_tvalid <= m_axis_tvalid;
		for(int j=0;j<PIXEL_TAP_NUM;j++)
		o_m_axis_tdata[j] <= m_axis_tdata[PIXEL_TAP_NUM-1-j];
	end	  
	
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready)
    begin
//       if(`i_sof & `i_pixel_valid)	
         if(`i_sol & `i_pixel_valid)	
			o_cnt_x <= 0; 	
	else if(o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM) && m_axis_tvalid)	
			o_cnt_x <= 0; 		 
    else if(m_axis_tvalid)
			o_cnt_x <= o_cnt_x + PIXEL_TAP_NUM;
    end 
	
  always @ (posedge i_pixel_clk)
    if(i_m_axis_tready)
    begin
         if(`i_sof & `i_pixel_valid)	
			o_cnt_y <= 0; 
	else if(o_cnt_y == (y_height >> bin_or_dec_mode) - 1'b1 && 
		    o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM) && m_axis_tvalid)	
			o_cnt_y <= 0; 
    else if(o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM) && m_axis_tvalid)
			o_cnt_y <= o_cnt_y + 1'b1;	 
    end	
	
  //tuser high bits (ISP flags, frame status): SOF beat from the input SOF beat, EOF beat from the input EOF beat,
  //other beats from the latest input beat
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready & line_data_valid) begin
             hi_cur <= r_s_axis_tuser[RAM_RD_LATENCY-1];
             if(r_s_axis_tuser[RAM_RD_LATENCY-1][`SOF])
                 hi_sof <= r_s_axis_tuser[RAM_RD_LATENCY-1];
             if(r_s_axis_tuser[RAM_RD_LATENCY-1][`EOF])
                 hi_eof <= r_s_axis_tuser[RAM_RD_LATENCY-1];
         end
  end

  always @ (posedge i_pixel_clk)         
         if(i_m_axis_tready)
		    begin 
             o_m_axis_tuser[`SOL] <= o_cnt_x == 0;	 
             o_m_axis_tuser[`EOL] <= o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM);
             o_m_axis_tuser[`SOF] <= o_cnt_y == 0 && o_cnt_x == 0;
             o_m_axis_tuser[`EOF] <= o_cnt_y == (y_height >> bin_or_dec_mode) - 1'b1 
			                      && o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM) && m_axis_tvalid;
             for(int b=`EOF+1;b<PIXEL_AXIS_USER_WIDTH;b++) begin
                 o_m_axis_tuser[b] <= (o_cnt_y == 0 && o_cnt_x == 0) ? hi_sof[b] :
                                      (o_cnt_y == (y_height >> bin_or_dec_mode) - 1'b1 &&
                                       o_cnt_x == ((x_width >> bin_or_dec_mode) - PIXEL_TAP_NUM)) ? hi_eof[b] : hi_cur[b];
             end
            end 

generate if(1) begin

  if(PIXEL_TAP_NUM == 1) begin 
  
  logic  [PIXEL_WIDTH+15:0]mono_sum     =0;
  logic                    mono_sum_val =0;
  logic  [PIXEL_WIDTH+15:0]mono_avg     =0;
  logic                    mono_avg_val =0;

  logic                    mono0_sum_val=0;
  logic  [PIXEL_WIDTH+3:0] mono0_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono1_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono2_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono3_sum    =0;
  
  
  always @ (posedge i_pixel_clk) 
         if(i_m_axis_tready) begin 
             case({bin_or_dec_sel,bin_or_dec_mode})
                3'b000 : begin //dec 1x1 
				             m_axis_tdata <= line0_data     ;
						  	 m_axis_tvalid  <= line_data_valid;	 
						 end	
				
                3'b001 : begin //dec 2x2 
							if(i_bayer_format_en) begin 
								 m_axis_tdata  <= line0_data;
								 m_axis_tvalid <= line_data_valid && ((cnt_y[1:0] == 2 && cnt_x[1:0] == 2) ||
																	  (cnt_y[1:0] == 2 && cnt_x[1:0] == 3) ||								
																	  (cnt_y[1:0] == 3 && cnt_x[1:0] == 2) ||				
																	  (cnt_y[1:0] == 3 && cnt_x[1:0] == 3) ); 
							end else begin 
								 m_axis_tdata  <= line0_data;	
								 m_axis_tvalid <= line_data_valid && cnt_x[0] == 1 && cnt_y[0] == 1;	
							end 
				         end
                3'b010 : begin //dec 4x4 
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 
									m_axis_tdata  <= line0_data;	
									m_axis_tvalid <= line_data_valid && cnt_x[1:0] == 3 && cnt_y[1:0] == 3;	 
							end 
				         end
						 
                3'b100 : begin //bin 1x1 
				             m_axis_tdata  <= line0_data >> i_binning_r_shift;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end	
				
                3'b101 : begin //bin 2x2 
				
							if(i_bayer_format_en) begin 
								 mono_sum_val <= line_data_valid && ((cnt_y[1:0] == 2 && cnt_x[1:0] == 2) ||
																	 (cnt_y[1:0] == 2 && cnt_x[1:0] == 3) ||								
																	 (cnt_y[1:0] == 3 && cnt_x[1:0] == 2) ||				
																	 (cnt_y[1:0] == 3 && cnt_x[1:0] == 3) );
								 mono_sum <= line0_data[0] + r_line0_data[1][0] + line2_data[0] + r_line2_data[1][0];
								 
								
							end else begin 
								if(cnt_x[0] == 1 && cnt_y[0] == 1)
								begin 
									mono_sum     <= line0_data[0] + line1_data[0] + r_line0_data[0][0] + r_line1_data[0][0];
									mono_sum_val <= 1'b1;
								end
								else 
								begin 
									mono_sum     <= mono_sum;
									mono_sum_val <= 1'b0;
								end
							end  
							
								mono_avg <= mono_sum >> i_binning_r_shift;
								mono_avg_val <= mono_sum_val;
								m_axis_tdata  <= mono_avg > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[PIXEL_WIDTH-1:0];	
								m_axis_tvalid <= mono_avg_val;	
							   
				         end
                3'b110 : 
						 begin //bin 4x4
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 
							
								if(cnt_x[1:0] == 3 && cnt_y[1:0] == 3)
								begin 
									mono0_sum    <= line0_data[0] + r_line0_data[0][0] + r_line0_data[1][0] + r_line0_data[2][0];
									mono1_sum    <= line1_data[0] + r_line1_data[0][0] + r_line1_data[1][0] + r_line1_data[2][0];
									mono2_sum    <= line2_data[0] + r_line2_data[0][0] + r_line2_data[1][0] + r_line2_data[2][0];
									mono3_sum    <= line3_data[0] + r_line3_data[0][0] + r_line3_data[1][0] + r_line3_data[2][0];								 
									mono0_sum_val<= 1'b1;
								end
								else 
								begin 
									mono0_sum_val<= 1'b0;
								end
								mono_sum <= mono0_sum + mono1_sum + mono2_sum + mono3_sum;
								mono_sum_val <= mono0_sum_val;
								mono_avg <= mono_sum >> i_binning_r_shift;
								mono_avg_val <= mono_sum_val;
								m_axis_tdata  <= mono_avg > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[PIXEL_WIDTH-1:0];	
								m_axis_tvalid <= mono_avg_val;	
								
							end 
				         end
						 
                default:begin 
				             m_axis_tdata<= line0_data;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end
             endcase
         end
		end  
  else if(PIXEL_TAP_NUM == 2) begin : PIXEL_TAP_NUM_2
  
  logic  	[PIXEL_WIDTH+15:0]mono_sum    	=0;
  logic[1:0][PIXEL_WIDTH+ 3:0]mono_sum_bayer=0;
  logic                    	  mono_sum_val	=0;
  logic[1:0][PIXEL_WIDTH+15:0]mono_avg    	=0;
  logic                       mono_avg_val	=0;
  
  logic                    mono0_sum_val=0;
  logic  [PIXEL_WIDTH+3:0] mono0_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono1_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono2_sum    =0;
  logic  [PIXEL_WIDTH+3:0] mono3_sum    =0;
  
  logic valid_out;
  
  always @ (posedge i_pixel_clk)  
         if(i_m_axis_tready) begin 
             case({bin_or_dec_sel,bin_or_dec_mode})
                3'b000 : begin //dec 1x1
				             m_axis_tdata  <= line0_data;
							 m_axis_tvalid <= line_data_valid;
						 end	 
                3'b001 : begin //dec 2x2 
							if(i_bayer_format_en) begin 
								 m_axis_tdata  <= line0_data;
								 m_axis_tvalid <= line_data_valid && (cnt_x[0] == 1) && (cnt_y[1:0] == 2 || cnt_y[1:0] == 3); 
							end else if(line_data_valid) begin  
								 m_axis_tdata  <= {m_axis_tdata[0],line0_data[0]};
								 m_axis_tvalid <= line_data_valid && cnt_x[0] == 1 && cnt_y[0] == 1;
							end 
						 end
                3'b010 : begin //dec 4x4  
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 
				             if(cnt_x[0] == 1 && line_data_valid)
				             m_axis_tdata  <= {m_axis_tdata[0],line0_data[0]};
						  	 m_axis_tvalid <= line_data_valid && cnt_x[1:0] == 3 && cnt_y[1:0] == 3;
							end 
						 end	

                3'b100 : begin //bin 1x1 
				             for(int i=0;i<PIXEL_TAP_NUM;i++)  
				             m_axis_tdata[i]  <= line0_data[i] >> i_binning_r_shift;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end	
				
                3'b101 : begin //bin 2x2  
				
							if(i_bayer_format_en) begin 
								 mono_sum_val <= line_data_valid && (cnt_x[0] == 1) && (cnt_y[1:0] == 2 || cnt_y[1:0] == 3); 
								for(int i=0;i<2;i++) begin 
								 mono_sum_bayer[i] <= line0_data[i] + r_line0_data[0][i] + line2_data[0] + r_line2_data[0][i];
								 mono_avg[i] <= mono_sum_bayer[i] >> i_binning_r_shift;
								 m_axis_tdata[i]  <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];
								end
								 mono_avg_val  <= mono_sum_val;
								 m_axis_tvalid <= mono_avg_val; 
								 
				            end else begin 
								if(cnt_y[0] == 1)begin 							 
									 mono_sum_val <= line_data_valid;
									 mono_sum     <= line0_data[0] + line0_data[1] + line1_data[0] + line1_data[1];
								end else
									 mono_sum_val <= 0;  		 
								 
								if(mono_sum_val)
								begin
									 mono_avg <= {mono_avg[0],(mono_sum >> i_binning_r_shift)};
									 mono_avg_val <= 1'b1;
								end
								else mono_avg_val <= 0; 
								
								for(int i=0;i<2;i++)
									 m_axis_tdata[i] <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];	
									 m_axis_tvalid   <= valid_out;	

							end  
				         end
                3'b110 : begin //bin 4x4
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 		
				             if(cnt_x[0] == 1 && cnt_y[1:0] == 3)
							 begin 
                                 mono0_sum    <= line0_data[0] + line0_data[1] + r_line0_data[0][0] + r_line0_data[0][1];
                                 mono1_sum    <= line1_data[0] + line1_data[1] + r_line1_data[0][0] + r_line1_data[0][1];
                                 mono2_sum    <= line2_data[0] + line2_data[1] + r_line2_data[0][0] + r_line2_data[0][1];
                                 mono3_sum    <= line3_data[0] + line3_data[1] + r_line3_data[0][0] + r_line3_data[0][1];								 
							     mono0_sum_val<= 1'b1;
							 end
							 else 
							 begin 
							     mono0_sum_val<= 1'b0;
							 end
							 mono_sum <= mono0_sum + mono1_sum + mono2_sum + mono3_sum;
							 
							 mono_sum_val <= mono0_sum_val;
							 
							 
							 if(mono_sum_val)
							 begin
							 mono_avg <= {mono_avg[0],(mono_sum >> i_binning_r_shift)};
                             mono_avg_val <= 1'b1;
							 end
							 else mono_avg_val <= 0; 	

								
							 for(int i=0;i<PIXEL_TAP_NUM;i++)
				             m_axis_tdata[i]  <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];	
							 
						  	 m_axis_tvalid <= valid_out;	
							end 
				         end
  
                default:begin 
				             m_axis_tdata  <= line0_data;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end
             endcase
         end
		 
		 en_draw #(
		     .DEC_TIMES  (2           )//even number,greater than 0 
		 )
		 u_en_draw (
	         .i_clk     (i_pixel_clk  ),   
	         .i_rst_n   (i_pixel_rst_n),
	         .i_valid   (mono_avg_val & i_m_axis_tready),
 	         .o_valid   (valid_out    )
         );
		 
		 
  end 
  else if(PIXEL_TAP_NUM >= 4) begin : PIXEL_TAP_NUM_4_8_16
  
  logic [(PIXEL_TAP_NUM/2)-1:0] [PIXEL_WIDTH+15:0]   mono_sum     	=0;
  logic                                              mono_sum_val 	=0;
  logic [PIXEL_TAP_NUM    -1:0][PIXEL_WIDTH+ 3:0]	 mono_sum_bayer	=0;
  logic [PIXEL_TAP_NUM    -1:0][PIXEL_WIDTH+15:0]    mono_avg     	=0;
  logic                                              mono_avg_val 	=0;
  
  logic                    mono0_sum_val=0;
  logic [(PIXEL_TAP_NUM/2)-1:0][PIXEL_WIDTH+3:0] mono0_sum    =0;
  logic [(PIXEL_TAP_NUM/2)-1:0][PIXEL_WIDTH+3:0] mono1_sum    =0;
  logic [(PIXEL_TAP_NUM/2)-1:0][PIXEL_WIDTH+3:0] mono2_sum    =0;
  logic [(PIXEL_TAP_NUM/2)-1:0][PIXEL_WIDTH+3:0] mono3_sum    =0;
  
  logic valid_out_2to1;
  logic valid_out_4to1; 
  
  always @ (posedge i_pixel_clk)
         if(i_m_axis_tready) begin 
             case({bin_or_dec_sel,bin_or_dec_mode})
                3'b000 : begin //dec 1x1
				             m_axis_tdata  <= line0_data;
							 m_axis_tvalid <= line_data_valid;
						 end	 
                3'b001 : begin //dec 2x2
								if(i_bayer_format_en) begin 
									if(line_data_valid)begin
										for(int i=0;i<(PIXEL_TAP_NUM/4);i++) begin 
											m_axis_tdata[i*2+0] <= line0_data[i*4+0];
											m_axis_tdata[i*2+1] <= line0_data[i*4+1];
											 
											m_axis_tdata[PIXEL_TAP_NUM-1:PIXEL_TAP_NUM/2] <= m_axis_tdata[PIXEL_TAP_NUM/2-1:0];  
										end
									end
								end 
								else begin 
									if(line_data_valid)begin
										for(int i=0;i<(PIXEL_TAP_NUM/2);i++) begin 
											m_axis_tdata[i] <= line0_data[2*i];
											m_axis_tdata[i+PIXEL_TAP_NUM/2]<=m_axis_tdata[i];
										end
									end		
								end 
								
								if(i_bayer_format_en) 
									m_axis_tvalid <= line_data_valid && cnt_x[0] == 1 && (cnt_y[1:0] == 2 || cnt_y[1:0] == 3);
								else 
									m_axis_tvalid <= line_data_valid && cnt_x[0] == 1 && cnt_y[0] == 1;
								  
							end
 
                3'b010 : begin //dec 4x4  
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 			
                             for(int i=0;i<(PIXEL_TAP_NUM/4);i++) 
                             begin 
							 if(line_data_valid)begin
                             m_axis_tdata[i] <= line0_data[4*i];
							 m_axis_tdata[i+(PIXEL_TAP_NUM/4)*1]<=m_axis_tdata[i];
							 m_axis_tdata[i+(PIXEL_TAP_NUM/4)*2]<=m_axis_tdata[i+(PIXEL_TAP_NUM/4)*1];							 
							 m_axis_tdata[i+(PIXEL_TAP_NUM/4)*3]<=m_axis_tdata[i+(PIXEL_TAP_NUM/4)*2];	
                             end							 
						  	 m_axis_tvalid <= line_data_valid && cnt_x[1:0] == 3 && cnt_y[1:0] == 3;
							 end 
							end
						 end	

                3'b100 : begin //bin 1x1 
				             for(int i=0;i<PIXEL_TAP_NUM;i++)    
				             m_axis_tdata[i]  <= line0_data[i] >> i_binning_r_shift;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end	
				
                3'b101 :
					begin //bin 2x2  
				
						if(i_bayer_format_en) begin	
							 	
							mono_sum_val <= line_data_valid && (cnt_y[1:0] == 2 || cnt_y[1:0] == 3); 
							
							for(int i=0;i<PIXEL_TAP_NUM/2;i++) begin 
								if(line_data_valid) begin 
								 mono_sum_bayer[i] <= line0_data[i+0] + line0_data[i+2] + line2_data[i+0] + line2_data[i+2];
								 mono_sum_bayer[i+(PIXEL_TAP_NUM/2)] <= mono_sum_bayer[i];	
								end				

								if(mono_sum_val) 
								 mono_avg[i] <= mono_sum_bayer[i] >> i_binning_r_shift;
								 mono_avg[i+PIXEL_TAP_NUM/2] <= mono_sum_bayer[i+PIXEL_TAP_NUM/2] >> i_binning_r_shift;
								 
								if(mono_avg_val)
								 m_axis_tdata[i]   <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];
								 m_axis_tdata[i+PIXEL_TAP_NUM/2]   <= mono_avg[i+PIXEL_TAP_NUM/2] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i+PIXEL_TAP_NUM/2][PIXEL_WIDTH-1:0];
							end  
								 mono_avg_val  <= mono_sum_val;
								 m_axis_tvalid <= valid_out_2to1;  
						 
						end else begin 
						
							for(int j=0;j<(PIXEL_TAP_NUM/2);j++) begin 
				             if(cnt_y[0] == 1)begin 							 
							 mono_sum_val <= line_data_valid;
							 mono_sum[j]  <= line0_data[2*j] + line0_data[2*j + 1] + line1_data[2*j] + line1_data[2*j + 1];
							 end else
                             mono_sum_val <= 0;  							 
							 
							 if(mono_sum_val)
							 begin
							 mono_avg[j] <=  mono_sum[j] >> i_binning_r_shift;
							 mono_avg[j+(PIXEL_TAP_NUM/2)] <= mono_avg[j];
                             mono_avg_val <= 1'b1;
							 end
							 else mono_avg_val <= 0; 
							 
							 for(int i=0;i<PIXEL_TAP_NUM;i++)
				             m_axis_tdata[i]  <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];	
							 
						  	 m_axis_tvalid <= valid_out_2to1;	
							end
						 end  
					end   
                3'b110 : begin //bin 4x4
							if(BIN_OR_DEC_MAX_MODE == "4x4") begin 
								for(int j=0;j<(PIXEL_TAP_NUM/4);j++) begin 
								if(cnt_y[1:0] == 3)begin 							 
								mono0_sum_val<= line_data_valid;
								mono0_sum[j] <= line0_data[4*j] + line0_data[4*j+1] + line0_data[4*j+2] + line0_data[4*j+3];
								mono1_sum[j] <= line1_data[4*j] + line1_data[4*j+1] + line1_data[4*j+2] + line1_data[4*j+3];
								mono2_sum[j] <= line2_data[4*j] + line2_data[4*j+1] + line2_data[4*j+2] + line2_data[4*j+3];
								mono3_sum[j] <= line3_data[4*j] + line3_data[4*j+1] + line3_data[4*j+2] + line3_data[4*j+3];
								end else
								mono0_sum_val <= 0; 
	
								mono_sum[j]  <= mono0_sum[j] + mono1_sum[j] + mono2_sum[j] + mono3_sum[j];
								mono_sum_val <= mono0_sum_val;
								
								
								if(mono_sum_val)
								begin
								mono_avg[j] <=  mono_sum[j] >> i_binning_r_shift;
								mono_avg[j+(PIXEL_TAP_NUM/4)*1] <= mono_avg[j];
								mono_avg[j+(PIXEL_TAP_NUM/4)*2] <= mono_avg[j+(PIXEL_TAP_NUM/4)*1];
								mono_avg[j+(PIXEL_TAP_NUM/4)*3] <= mono_avg[j+(PIXEL_TAP_NUM/4)*2];							 		
								mono_avg_val <= 1'b1;
								end
								else mono_avg_val <= 0; 							 					 
									
								for(int i=0;i<PIXEL_TAP_NUM;i++)
								m_axis_tdata[i]  <= mono_avg[i] > {PIXEL_WIDTH{1'b1}} ? {PIXEL_WIDTH{1'b1}} : mono_avg[i][PIXEL_WIDTH-1:0];	
								
								m_axis_tvalid <= valid_out_4to1;	
								end
							end	
                        end 
                default:begin 
				             m_axis_tdata  <= line0_data;
						  	 m_axis_tvalid <= line_data_valid;	 
						 end
             endcase
         end
		 
		 en_draw #(
		     .DEC_TIMES  (2           )//even number,greater than 0 
		 )
		 u_en_draw_4 (
	         .i_clk     (i_pixel_clk  ),   
	         .i_rst_n   (i_pixel_rst_n),
	         .i_valid   (mono_avg_val & i_m_axis_tready),
 	         .o_valid   (valid_out_2to1)
         );
		 en_draw #(
		     .DEC_TIMES  (4           )//even number,greater than 0 
		 )
		 u_en_draw_2 (
	         .i_clk     (i_pixel_clk  ),   
	         .i_rst_n   (i_pixel_rst_n),
	         .i_valid   (mono_avg_val & i_m_axis_tready),
 	         .o_valid   (valid_out_4to1)
         );
							
  end 
  end 
endgenerate



endmodule 

			






















