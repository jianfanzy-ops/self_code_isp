////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/3/20 
// Module Name           :       reverse_x
// Tool Versions         :       modelsim 10.4d
// Description           :       reverse_x axi_stream interface    
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2026/3/20            v1.0     :     File Created                     zhouyang  
//2026/12/10           v1.1     :     tuser high bits of the output line ends from the input line ends (EOF beat: input EOF beat)

module reverse_x#(
     parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 8	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048 
  
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		, 
     input  logic											 i_reverse_x_en		,
	 input  logic [15:0]									 i_x_width			,
	 input  logic [15:0]									 i_y_height			,
     input  logic                                            i_s_axis_tvalid  	,//
     output logic                                            o_s_axis_tready  	,//
     input  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       i_s_axis_tdata   	,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser   	,//
     output logic                                            o_m_axis_tvalid  =0,//
     input  logic                                            i_m_axis_tready    , //	
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] 		 o_m_axis_tdata     ,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser   =0 //
);  

  `include "./../define_isp.sv"  
   
  logic [$clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)-1:0] line0_wr_addr=0; 
  logic [$clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)-1:0] line0_rd_addr=0;
  
  logic ram_rd_en = 0;
  
  logic [15:0] s_cnt_y = 0;
 
  logic                                      r_s_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r_s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          r_s_axis_tuser ;
   
  logic                                      m_axis_tvalid=0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m_axis_tdata 	;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          m_axis_tuser 	;
   
  logic                                      m1_axis_tvalid=0;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m1_axis_tdata 	 ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          m1_axis_tuser 	 ;
  
  logic	reverse_x_en;
  //tuser high bits of the line ends: output SOL / EOL beats take those of the input SOL / EOL beats (frame status at EOF),
  //kept per line parity because the next line is written while this one is read
  logic [1:0][PIXEL_AXIS_USER_WIDTH-1:0]     sol_tuser    = 0;
  logic [1:0][PIXEL_AXIS_USER_WIDTH-1:0]     eol_tuser    = 0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          sol_tuser_wr = 0;//input SOL beat of the line being written
  logic                                      rd_par       = 0;//line parity of the read address
  logic                                      m_par        = 0;//line parity of m_axis
   
  assign o_s_axis_tready = i_m_axis_tready;
 
 
  syncroniser_isp #(
  	.WIDTH         	(PIXEL_TAP_NUM * PIXEL_WIDTH+PIXEL_AXIS_USER_WIDTH+1),
  	.SYNC_LATENCY  	(1				)
  )
  u_syncroniser_isp
  (	.i_clk			(i_pixel_clk				),		// Input clock
  	.i_in 			({i_s_axis_tvalid,i_s_axis_tdata,i_s_axis_tuser}), 		// Input
  	.i_condition	(o_s_axis_tready			),//
  	.o_out      	({r_s_axis_tvalid,r_s_axis_tdata,r_s_axis_tuser})
  );
  
  always @ (posedge i_pixel_clk) begin 
         if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & o_s_axis_tready)	
             s_cnt_y <= 0; 
	else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid & o_s_axis_tready)
		     s_cnt_y <= s_cnt_y + 1'b1;
  end 
  
  always @ (posedge i_pixel_clk) begin 
		 if(o_s_axis_tready) begin 
			  if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid)
				 line0_wr_addr <= 0;
		 else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid && s_cnt_y[0] == 0)
				 line0_wr_addr <= i_x_width[15:$clog2(PIXEL_TAP_NUM)] - 1'b1; 
		 else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid && s_cnt_y[0] == 1)
				 line0_wr_addr <= 0;  				 
		 else if(r_s_axis_tvalid && s_cnt_y[0] == 0)
				 line0_wr_addr <= line0_wr_addr + 1'b1;
		 else if(r_s_axis_tvalid && s_cnt_y[0] == 1)
				 line0_wr_addr <= line0_wr_addr - 1'b1;
		 end 
  end 	
  
	
	two_port_ram_isp 
	#(
	 .DATA_WIDTH     	(PIXEL_TAP_NUM * PIXEL_WIDTH+PIXEL_AXIS_USER_WIDTH),// Data x_width
	 .DATA_DEEPTH    	(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM	 ),// Data Depth   
	 .DATA_RD_LATENCY	(1									 ) // Greater than 0
	) 
	line_1_data_ram 
	(
	 .i_clk_wr     		(i_pixel_clk      					),
	 .i_wr_en      		(o_s_axis_tready & r_s_axis_tvalid 	), 
	 .i_wr_addr    		(line0_wr_addr  					),
	 .i_din        		({r_s_axis_tuser,r_s_axis_tdata}	),
	 .i_clk_rd     		(i_pixel_clk      					),	
	 .i_rd_en      		(ram_rd_en							),
	 .i_rd_oce     		(i_m_axis_tready            		),
	 .i_rd_addr    		(line0_rd_addr						),	
	 .o_dout       		({m_axis_tuser,m_axis_tdata}		)
	);
	
  always @ (posedge i_pixel_clk) begin 
		 if(i_m_axis_tready) begin  
			  m_axis_tvalid <= ram_rd_en;	
			  
			  if(r_s_axis_tuser[`EOL] & o_s_axis_tready & r_s_axis_tvalid)
				 ram_rd_en <= 1'b1; 
		 else if(ram_rd_en && line0_rd_addr == i_x_width[15:$clog2(PIXEL_TAP_NUM)] - 1'b1 && s_cnt_y[0] == 0)
				 ram_rd_en <= 1'b0;  
		 else if(ram_rd_en && line0_rd_addr == 0 && s_cnt_y[0] == 1)
				 ram_rd_en <= 1'b0; 
		 end 
  end 
	
  always @ (posedge i_pixel_clk) begin 
		 if(i_m_axis_tready) begin
			  if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid)
				 line0_rd_addr <= 0;		 
		 else if(r_s_axis_tuser[`EOL] & o_s_axis_tready & r_s_axis_tvalid && s_cnt_y[0] == 0)
				 line0_rd_addr <= i_x_width[15:$clog2(PIXEL_TAP_NUM)] - 1'b1; 
		 else if(r_s_axis_tuser[`EOL] & o_s_axis_tready & r_s_axis_tvalid && s_cnt_y[0] == 1)
				 line0_rd_addr <= 0;   
		 else if(ram_rd_en && s_cnt_y[0] == 1)
				 line0_rd_addr <= line0_rd_addr - 1'b1;
		 else if(ram_rd_en && s_cnt_y[0] == 0)
				 line0_rd_addr <= line0_rd_addr + 1'b1; 
		 end 
  end	

  always @ (posedge i_pixel_clk) begin 
    for(int i=0;i<PIXEL_TAP_NUM;i++) begin
		 if(i_m_axis_tready) begin   	 
			 m1_axis_tvalid 	 <= m_axis_tvalid;
			 m1_axis_tdata[i]    <= m_axis_tdata[PIXEL_TAP_NUM-1-i];
		     m1_axis_tuser[`SOL] <= m_axis_tuser[`EOL] && m_axis_tvalid;
		     m1_axis_tuser[`EOL] <= m_axis_tuser[`SOL] && m_axis_tvalid;
			 m1_axis_tuser[`EOF] <= s_cnt_y == i_y_height && m_axis_tuser[`SOL]&& m_axis_tvalid;
			 m1_axis_tuser[`SOF] <= s_cnt_y == 1		  && m_axis_tuser[`EOL]&& m_axis_tvalid;	 
			 for(int b=`EOF+1;b<PIXEL_AXIS_USER_WIDTH;b++) begin
			     m1_axis_tuser[b] <= m_axis_tuser[`EOL] ? sol_tuser[m_par][b] :
			                         m_axis_tuser[`SOL] ? eol_tuser[m_par][b] : m_axis_tuser[b];
			 end
		end 	 
     end
  end 

  always @ (posedge i_pixel_clk) begin
         if(o_s_axis_tready & r_s_axis_tvalid) begin
             if(r_s_axis_tuser[`SOL])
                 sol_tuser_wr <= r_s_axis_tuser;
             if(r_s_axis_tuser[`EOL]) begin
                 sol_tuser[s_cnt_y[0]] <= r_s_axis_tuser[`SOL] ? r_s_axis_tuser : sol_tuser_wr;
                 eol_tuser[s_cnt_y[0]] <= r_s_axis_tuser;
             end
         end
  end

  //the line read starts at its input EOL, m_axis is one clock after the read address
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready) begin
             if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid)
                 rd_par <= s_cnt_y[0];
             m_par <= rd_par;
         end
  end

//frame gap change en
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk    	),//    
     .i_pixel_rst_n     (i_pixel_rst_n  	),//
     .i_toggle_signal   (i_reverse_x_en		),//
     .i_axis_valid_bac  (m1_axis_tvalid		),//
     .i_axis_tuser_bac  (m1_axis_tuser		),//
     .i_axis_valid_fro  (i_s_axis_tvalid	),//
     .i_axis_tuser_fro  (i_s_axis_tuser 	),//
     .i_axis_ready      (i_m_axis_tready	),   	 
     .o_toggle_signal   (reverse_x_en		) 
);
 
 
  always @ (posedge i_pixel_clk) begin  
	if(i_m_axis_tready) begin
		if(reverse_x_en) begin 
			o_m_axis_tvalid	<= m1_axis_tvalid;
			o_m_axis_tdata 	<= m1_axis_tdata ;
			o_m_axis_tuser 	<= m1_axis_tuser ;
		end 
	else 
		begin
			o_m_axis_tvalid	<= i_s_axis_tvalid;
			o_m_axis_tdata 	<= i_s_axis_tdata ;
			o_m_axis_tuser 	<= i_s_axis_tuser ;   	
		end 
    end 
  end 

	 
  
 
endmodule 
