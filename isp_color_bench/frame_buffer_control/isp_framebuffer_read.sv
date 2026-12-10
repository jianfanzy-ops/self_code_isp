////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/9/3  
// Module Name           :       framebuffer_read
// Tool Versions         :       modelsim 10.4
// Description           :       framebuffer_read   
// Vresion 1.0           :       File Created     
//-------------------- Modification History -----------------------------------
//2024/9/3             v1.0     :     File Created                     zhouyang 
module isp_framebuffer_read#( 
  parameter DEVICE_VENDOR       = 0 			,
  parameter DEVICE_SERIES       = 0 			,
  parameter AXIS_DATA_WIDTH		= 10   			,
  parameter AXIS_USER_WIDTH     = 4   			,    
  parameter AXI_DATA_WIDTH		= 0	  			,
  parameter AXI_MAX_BURST_LEN 	= AXI_DATA_WIDTH/8 * 256 > 4096 ? 4096/(AXI_DATA_WIDTH/8) : 256,
  parameter ONE_MAX_BURST_BYTE	= AXI_MAX_BURST_LEN * AXI_DATA_WIDTH/8,
  parameter	ONE_LINE_NEED_ADDR	= 0,
  parameter AXIF_NUM			= 1  ,
  parameter PIXEL_LINE_WIDTH_MAX  = 4096 ,//unit: pixels, sets the FIFO depth
  parameter PIXEL_LINE_HEIGHT_MAX = 4096  //unit: lines, start line when the sensor is flipped
)
(
  input  logic                       					i_pixel_clk       			, 
  input  logic                       					i_pixel_rst_n     			, 
  input  logic                       					i_frame_sync				,  
  input  logic [15:0]									i_y_height					, 
  input  logic [15:0]									i_y_start					, 
  input  logic  										i_y_sensor_flip				,
  input  logic [31:0]                   				i_frame_read_start_addr		,
  input  logic [ 3:0]                   				i_line_max_burst_times		,
  input  logic [ 8:0]                   				i_line_end_burst_len		,
  input  logic [ 7:0]                   				i_line_axi_end_beat_Bnum	,//axi burst line end last beat valid stream byte num 
  output logic                       					o_m_axis_tvalid    			, 
  output logic [AXIS_USER_WIDTH-1:0] 					o_m_axis_tuser			 	, 
  output logic [AXIS_DATA_WIDTH-1:0] 					o_m_axis_tdata				,
  input  logic                       					i_m_axis_tready    			,
  input  logic                       					i_axi_clk	       			,
  input  logic                       					i_axi_rst_n 	   			,   
  output logic											o_axif_rd_start 			,	
  output logic [31:0]									o_axif_rd_adrs				,
  output logic [ 7:0] 									o_axif_rd_len				,
  output logic											o_axif_rd_dfull				,	
  input  logic  										i_axif_rd_dvalid   			, 
  input  logic [AXI_DATA_WIDTH-1:0]						i_axif_rd_data     			, 
  input  logic											i_axif_rd_done    		
  
);
  
  `include "./../define_isp.sv" 
  
  localparam FBC_FIFO_DEPTH_NUM = (PIXEL_LINE_WIDTH_MAX*2+4096-1)/4096;//unit: AXI_MAX_BURST_LEN, one 16-bit line
  parameter FIFO_DEPTH = FBC_FIFO_DEPTH_NUM*AXI_MAX_BURST_LEN;
  parameter FIFO_RESET_CYCLE = 8;
  parameter LATENCY			 = 3;
    
  logic										frame_sync_cdc    ;
  logic	[7:0]								frame_sync_shift= 0;
  
  logic         			          		axif_rd_start  =0;
  logic [31:0]  			          		axif_rd_adrs   =0;
  logic [7:0]  			              		axif_rd_len    =0;
  logic       			              		axif_rd_done     ; 
  logic                               		axif_burst_flag=0;  
  
  logic 									y_sensor_flip			; 
  logic [15:0]								y_height				; 
  logic [15:0]								y_start  				; 
  logic [15:0]								y_start_line			; 
  
  logic [31:0]                   			frame_read_start_addr	;
  logic [31:0]                   		 	start_addr				;
  
  logic [ 3:0]                   			line_max_burst_times	;
  logic [ 8:0]                   			line_end_burst_len		;
	 
  logic [ 7:0] 								line_burst_cnt		= 0; 
  logic [15:0]								line_cnt			= 0;  
  
  logic 									rdf_axis_tvalid       		; 
  logic 									rdf_axis_teol         		;
  logic 									rdf_axis_teof         		;
  logic 									rdf_axis_tsol			=1  ;
  logic 									rdf_axis_tsof			=1  ;
  logic [AXI_DATA_WIDTH-1:0] 				rdf_axis_tdata        		; 
  logic	[3:0]								rdf_axis_tuser 				; 
  
  logic  									fifo_wr_last                ;
  logic  									finally_wr_last             ;
  logic 									fifo_wr_en                  ;
  logic [AXI_DATA_WIDTH-1:0]				fifo_wr_data                ;
  
  logic  									fbr_fifo_wr_en          = 0 ;
  logic [AXI_DATA_WIDTH+2-1:0]				fbr_fifo_wr_data        = 0 ;
  logic [$clog2(FIFO_DEPTH):0]				fbr_fifo_wr_count           ;
  
  logic [AXI_DATA_WIDTH+2-1:0] 				rd_fifo_data 				;
  logic 									rd_fifo_empty    			;
  
  logic 									dwc_axis_tvalid      	;
  logic 									dwc_axis_tready      	;
  logic [AXIS_DATA_WIDTH-1:0]				dwc_axis_tdata       	;
  logic [3:0]								dwc_axis_tuser			;   
  
  logic										axif_rd_start_ready =  0;
  

 
  localparam S_RD_IDLE   = 2'b01;
  localparam S_RD        = 2'b10;
  
  logic [1:0] c_state=S_RD_IDLE;
  logic [1:0] n_state;
 
  isp_signal_sync #(
     .DELAY_TIMES (1 ),
     .WIDTH       (2+32+4+9+32+1)
)
  u_signal_sync_axi_clk
  (
     .i_clk   (i_axi_clk		),
     .i_clk_en(1				),
     .i_data  ({i_y_start,i_y_sensor_flip,i_y_height,i_line_max_burst_times,i_line_end_burst_len,i_frame_read_start_addr}),
     .o_data  ({  y_start,  y_sensor_flip,  y_height  ,line_max_burst_times  ,line_end_burst_len,  frame_read_start_addr}) 
  );
   
  always @ (posedge i_axi_clk) begin  
		 frame_sync_shift <= {frame_sync_shift[6:0],i_frame_sync};
  end 
  
  assign frame_sync_cdc = &frame_sync_shift;
  
  multiplier_top_isp #(
	 .DEVICE_VENDOR (DEVICE_VENDOR 		),
	 .DEVICE_SERIES (DEVICE_SERIES 		),
	 .WIDTH_IN_A    (16			   		),
	 .WIDTH_IN_B    (16            		),
  	 .LATENCY       (LATENCY       		)
  )
  u_multiplier_top
  (
  	 .i_clk         (i_axi_clk         	),
  	 .i_clk_en      (1'b1			   	),
  	 .i_data_a      (y_start_line		),
  	 .i_data_b      (ONE_LINE_NEED_ADDR	),
  	 .o_data_r      (start_addr			)	 
  ); 
  
//stage 1: c_state  <= n_state;   
  always @ (posedge i_axi_clk) 
		 if(~i_axi_rst_n) 
  			c_state <= S_RD_IDLE;
  else		c_state <= n_state;   
//stage 2: n_state change
 always @ (*) 
         case(c_state)
                S_RD_IDLE  :      if(axif_burst_flag & frame_sync_cdc)        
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
							
						if(~frame_sync_cdc)
							 y_start_line <= y_sensor_flip ? PIXEL_LINE_HEIGHT_MAX - y_start - 1'b1 : y_start;  
							 
						if(~frame_sync_cdc)
							 axif_rd_adrs <= start_addr + frame_read_start_addr;	
						else if(c_state == S_RD && line_burst_cnt == line_max_burst_times)
							 axif_rd_adrs <= start_addr + frame_read_start_addr;
						else if(c_state == S_RD)    
							 axif_rd_adrs <= axif_rd_adrs + ONE_MAX_BURST_BYTE; 
							
						if(~frame_sync_cdc || line_burst_cnt == line_max_burst_times)  
							 line_burst_cnt	<= 0;  
						
						if(~frame_sync_cdc)  
						     line_cnt <= 0;  
					 end	 
             S_RD  : begin 
			            if(c_state == S_RD_IDLE)
			                 axif_rd_start <= 1'b1;		
                        else if(axif_rd_start & axif_rd_start_ready) 
						     axif_rd_start <= 1'b0; 

			            if(c_state == S_RD_IDLE && line_burst_cnt == line_max_burst_times - 1'b1)
			                 axif_rd_len <= line_end_burst_len - 1'b1;
						else if(c_state == S_RD_IDLE)	
						     axif_rd_len <= AXI_MAX_BURST_LEN - 1'b1;
						
                        if(c_state == S_RD_IDLE && line_burst_cnt == line_max_burst_times - 1'b1) 
						     line_cnt <= line_cnt + 1'b1;

                        if(c_state == S_RD_IDLE) 
						     line_burst_cnt <= line_burst_cnt + 1'b1;
   
						if(c_state == S_RD_IDLE && line_burst_cnt == line_max_burst_times - 1'b1)
							 y_start_line <= y_sensor_flip ? y_start_line - AXIF_NUM : y_start_line + AXIF_NUM;
 
					end							 
             default : ;						  
         endcase 
  end 
  
  always @ (posedge i_axi_clk) begin  
         axif_rd_start_ready <= fbr_fifo_wr_count <= FIFO_DEPTH - AXI_MAX_BURST_LEN;  
  end 
  
  always @ (posedge i_axi_clk) begin 
		 if(~frame_sync_cdc)
			axif_burst_flag <= 1'b0;
	else if(frame_sync_cdc && line_cnt != y_height) 
			axif_burst_flag <= 1'b1; 
	else if(line_cnt == y_height)
			axif_burst_flag <= 1'b0; 
  end 
    
  assign o_axif_rd_start = axif_rd_start & axif_rd_start_ready;
  assign o_axif_rd_adrs	 = axif_rd_adrs	;
  assign o_axif_rd_len	 = axif_rd_len	;
  assign o_axif_rd_dfull = 0			;
  assign axif_rd_done    = i_axif_rd_done;
  
  assign fifo_wr_en      = i_axif_rd_dvalid;
  assign fifo_wr_data	 = i_axif_rd_data  ;
   
  assign fifo_wr_last    = fifo_wr_en && i_axif_rd_done && line_burst_cnt == line_max_burst_times;
  assign finally_wr_last = fifo_wr_en && i_axif_rd_done && (~axif_burst_flag);
 
  always @ (posedge i_axi_clk) begin
		 fbr_fifo_wr_data <= {finally_wr_last,fifo_wr_last,fifo_wr_data};
		 fbr_fifo_wr_en   <= fifo_wr_en;
  end

isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (2+AXI_DATA_WIDTH	  ) ,
     .FIFO_DEPTH     (FIFO_DEPTH		  )
)
u_frame_rd_data_fifo
(
     .Reset          ((~i_axi_rst_n)|(~frame_sync_cdc)), //System Reset
     .WrClk          (i_axi_clk           		), //(I)Wirte Clock
     .WrEn           (fbr_fifo_wr_en      		), //(I)Write Enable
     .WrData         (fbr_fifo_wr_data    		), //(I)Write Data
     .WrDNum         (fbr_fifo_wr_count	  		), //(O)Write Data Number In Fifo
     .WrFull         ( 				       		), //(O)Write Full
     .RdClk          (i_pixel_clk        		), //(I)Read Clock
     .RdEn           (rdf_axis_tvalid & rdf_axis_tready	), //(I)Read Enable
     .RdData         (rd_fifo_data		   		), //(O)Read Data
     .DataVal        (                    		), //(O)Data Valid
     .RdDNum         (					   		), //(O)Radd Data Number In Fifo
     .RdEmpty        (rd_fifo_empty      		)  //(O)Read FifoEmpty
);	 

  always @ (posedge i_pixel_clk) begin 
		 if(~frame_sync_cdc) 
		     rdf_axis_tsol <= 1'b1; 
	else if(rdf_axis_tvalid & rdf_axis_tready & rdf_axis_teol)
		     rdf_axis_tsol <= 1'b1;
	else if(rdf_axis_tvalid & rdf_axis_tready)		 
		     rdf_axis_tsol <= 1'b0;
  end
  
  always @ (posedge i_pixel_clk) begin 
		 if(~frame_sync_cdc) 
		     rdf_axis_tsof <= 1'b1; 
	else if(rdf_axis_tvalid & rdf_axis_tready)
		     rdf_axis_tsof <= 1'b0;
  end
   
  assign rdf_axis_tdata = rd_fifo_data[AXI_DATA_WIDTH-1:0];
  assign rdf_axis_teol  = rd_fifo_data[AXI_DATA_WIDTH];
  assign rdf_axis_teof  = rd_fifo_data[AXI_DATA_WIDTH+1];  
  
  assign rdf_axis_tvalid	  = ~rd_fifo_empty	;
  assign rdf_axis_tuser[`SOF] = rdf_axis_tsof 	;
  assign rdf_axis_tuser[`SOL] = rdf_axis_tsol	;
  assign rdf_axis_tuser[`EOL] = rdf_axis_teol	;
  assign rdf_axis_tuser[`EOF] = rdf_axis_teof	;
  
  isp_stream_width_converter_downsizer#(
     .PIXEL_AXIS_USER_WIDTH (AXIS_USER_WIDTH	),
  	 .S_STREAM_WIDTH	    (AXI_DATA_WIDTH		),	//8/16/32/64/128/256
  	 .M_STREAM_WIDTH        (AXIS_DATA_WIDTH	)
  )
  isp_stream_width_converter_downsizer
  (
      .i_pixel_clk	       (i_pixel_clk			),//    
      .i_pixel_rst_n       (frame_sync_cdc		),//
	  .i_line_axi_end_beat_Bnum	(i_line_axi_end_beat_Bnum),
      .i_s_axis_tvalid     (rdf_axis_tvalid		), 
      .o_s_axis_tready     (rdf_axis_tready		), 
      .i_s_axis_tdata      (rdf_axis_tdata		), 
      .i_s_axis_tuser      (rdf_axis_tuser		), 
  	  .o_m_axis_tvalid     (dwc_axis_tvalid		), 
      .i_m_axis_tready     (dwc_axis_tready		), 
      .o_m_axis_tdata      (dwc_axis_tdata		), 
      .o_m_axis_tuser      (dwc_axis_tuser		) 
  );
  
  
  stream_fifo_add_line_gap#(
     .TOTAL_WIDTH       (AXIS_DATA_WIDTH+AXIS_USER_WIDTH), 
     .LINE_GAP_CYCLE    (8)
  )   
  u_stream_fifo_add_line_gap
  (    
     .i_pixel_clk	  			(i_pixel_clk		),//    
     .i_pixel_rst_n				(frame_sync_cdc		), 
     .i_s_axis_tvalid  			(dwc_axis_tvalid	),//
     .o_s_axis_tready  			(dwc_axis_tready 	),//
     .i_s_axis_tdata   			({dwc_axis_tuser,dwc_axis_tdata}),//
     .i_s_axis_eol   			(dwc_axis_tuser[`EOL]	),//
     .o_m_axis_tvalid    		(o_m_axis_tvalid		),//  
     .i_m_axis_tready    		(i_m_axis_tready		),//  	
     .o_m_axis_tdata     		({o_m_axis_tuser,o_m_axis_tdata}),//  
     .o_m_axis_eol       		(	) //  
  );
   
   
  
endmodule
