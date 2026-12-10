////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/5/21
// Module Name           :       sharpen_usm
// Tool Versions         :       modelsim 10.4d
// Description           :       sharpen_usm   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/5/21            v1.0     :     File Created                     zhouyang  

//usm:unhsarpen mask
module sharpen_usm#(
     parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 4	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
     parameter    PIXEL_LINE_WIDTH_MAX	 = 2048 
)    
(    
     input  logic                                            i_pixel_clk	  	,//    
     input  logic                                            i_pixel_rst_n		,   
     input  logic [15:0] 									 i_x_width          ,
     input  logic [15:0] 									 i_y_height         , 
	 input  logic [ 2:0]      							     i_sp_weight	    ,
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
//smooth process video    
  logic											   smooth_tvalid;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       smooth_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                smooth_tuser ;
  
  logic	[1:0]									   r_smooth_tvalid;
  logic [1:0][PIXEL_AXIS_USER_WIDTH-1:0]           r_smooth_tuser ;
//input video  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       src_tdata    ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       r_src_tdata  ;
//get mask data
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       mask_tdata   ;//
  logic [PIXEL_TAP_NUM-1:0]                        mask_mark    ;//1: mask_tdata is negative number
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH  :0]       usm_tdata    =0;
  
  logic [2:0]  frame_rst_shift=0;
  logic        frame_rst_n;
  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       r_s_axis_tdata ;
  logic                                            r_s_axis_tvalid; 
  
  assign o_s_axis_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk) begin
		 if(i_m_axis_tready) 
		 begin
             r_src_tdata <= src_tdata                ;
			 r_smooth_tvalid[0] <= smooth_tvalid     ;
			 r_smooth_tuser [0] <= smooth_tuser      ;
			 r_smooth_tvalid[1] <= r_smooth_tvalid[0];
			 r_smooth_tuser [1] <= r_smooth_tuser [0];
         end
  end	 
//frame end reset fifo 
  always @ (posedge i_pixel_clk) begin
		 frame_rst_shift <= {frame_rst_shift[1:0],(`i_sof & `i_pixel_valid)};
  end	 
  
  assign frame_rst_n = ~(|frame_rst_shift);

syncroniser_isp #(
     .WIDTH        (PIXEL_WIDTH * PIXEL_TAP_NUM + 1),
	 .SYNC_LATENCY (5 )
)
u_delay_stream
(	 .i_clk        (i_pixel_clk                     ),
	 .i_in         ({i_s_axis_tvalid,i_s_axis_tdata}),
	 .i_condition  (i_m_axis_tready                 ),
	 .o_out        ({r_s_axis_tvalid,r_s_axis_tdata})
);


//delay input video until it to be smooth video  
fifo_top_isp #(
    .FIFO_MODE       ("FWFT"                          ),//or "FWFT" "STANDARD"
	.DATA_WIDTH	     (PIXEL_WIDTH * PIXEL_TAP_NUM     ),
	.ADDR_WIDTH	     (($clog2(PIXEL_LINE_WIDTH_MAX/PIXEL_TAP_NUM)) + 1)
)
u_src_video
(
	.i_wr_clk     (i_pixel_clk                      ),
	.i_wr_rst_n   (i_pixel_rst_n & frame_rst_n      ),	
	.i_wr_en      (r_s_axis_tvalid & i_m_axis_tready),
	.i_wr_data    (r_s_axis_tdata                   ),
	.o_wr_full    (                                 ),
	.i_rd_clk     (i_pixel_clk                      ),
	.i_rd_rst_n   (i_pixel_rst_n & frame_rst_n      ),
	.i_rd_en      (smooth_tvalid & i_m_axis_tready  ),
	.o_rd_data    (src_tdata                        ),
	.o_rd_empty   (                                 )
);

//get smooth video by gauss filter
gauss_filter#(
     .PIXEL_WIDTH            (PIXEL_WIDTH           ),
     .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),  
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
     .PIXEL_LINE_WIDTH_MAX	 (PIXEL_LINE_WIDTH_MAX	)
) 
u_smooth_video  
(    
     .i_pixel_clk	         (i_pixel_clk	    ), 
     .i_pixel_rst_n		     (i_pixel_rst_n		),  
     .i_filter_en 		     (1'b1     		    ),  
     .i_x_width              (i_x_width         ),
     .i_y_height             (i_y_height        ),
     .i_s_axis_tvalid        (i_s_axis_tvalid   ),
     .o_s_axis_tready        (				    ),
     .i_s_axis_tdata         (i_s_axis_tdata    ),
     .i_s_axis_tuser         (i_s_axis_tuser    ),
     .o_m_axis_tvalid        (smooth_tvalid     ),
     .i_m_axis_tready        (i_m_axis_tready   ),	
     .o_m_axis_tdata         (smooth_tdata      ),
     .o_m_axis_tuser         (smooth_tuser      )
); 

//get mask data by source video sub smooth data
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
		     if(src_tdata[i] > smooth_tdata[i])
			     begin 
				   mask_mark[i]  <= 1'b0; 
		           mask_tdata[i] <= src_tdata[i] - smooth_tdata[i];
				 end 
		else     begin   
                   mask_mark[i]  <= 1'b1; 		
		           mask_tdata[i] <= smooth_tdata[i] - src_tdata[i];	
    end          end 
    end 
  end
  
//get sharpeness data by source video adds multiple of mask data  
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin 
 		 for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
	        case(i_sp_weight)
             0 : usm_tdata[i] <= r_src_tdata[i];//0 times mask data + source video 
			 
             1 : if(~mask_mark[i])//1 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  mask_tdata[i];
                 else if(r_src_tdata[i] >=  mask_tdata[i])
                     usm_tdata[i] <= r_src_tdata[i] -  mask_tdata[i]; 
				 else  
				     usm_tdata[i] <= 0;
             2 : if(~mask_mark[i])//2 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0};
                 else if(r_src_tdata[i] >=  {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0}) 
                     usm_tdata[i] <= r_src_tdata[i] -  {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0}; 
				 else  
				     usm_tdata[i] <= 0;	 
             3 : if(~mask_mark[i])//3 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0} + mask_tdata[i];
                 else if(r_src_tdata[i] >= ({mask_tdata[i][PIXEL_WIDTH-1:1],1'b0} + mask_tdata[i]))
                     usm_tdata[i] <= r_src_tdata[i] - ({mask_tdata[i][PIXEL_WIDTH-1:1],1'b0} + mask_tdata[i]); 
				 else 
				     usm_tdata[i] <= 0; 
             4 : if(~mask_mark[i])//4 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} ;
                 else if(r_src_tdata[i] >=  {mask_tdata[i][PIXEL_WIDTH-1:2],2'b0})
                     usm_tdata[i] <= r_src_tdata[i] -  {mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} ;
				 else  
				     usm_tdata[i] <= 0;
             5 : if(~mask_mark[i])//5 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + mask_tdata[i];
                 else if(r_src_tdata[i] >= ({mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + mask_tdata[i]))
                     usm_tdata[i] <= r_src_tdata[i] - ({mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + mask_tdata[i]);
				 else  
				     usm_tdata[i] <= 0;
             6 :  if(~mask_mark[i])//6 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0};
                  else if(r_src_tdata[i] >= ({mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0}))
                     usm_tdata[i] <= r_src_tdata[i] - ({mask_tdata[i][PIXEL_WIDTH-1:2],2'b0} + {mask_tdata[i][PIXEL_WIDTH-1:1],1'b0});
				 else 
				     usm_tdata[i] <= 0;
             7 :  if(~mask_mark[i])//7 times mask data + source video 
			         usm_tdata[i] <= r_src_tdata[i] +  {mask_tdata[i][PIXEL_WIDTH-1:3],3'b0} - mask_tdata[i];
                  else if(r_src_tdata[i] >= ({mask_tdata[i][PIXEL_WIDTH-1:3],3'b0} - mask_tdata[i]))
                     usm_tdata[i] <= r_src_tdata[i] - ({mask_tdata[i][PIXEL_WIDTH-1:3],3'b0} - mask_tdata[i]);
				 else 
				     usm_tdata[i] <= 0; 
             default:usm_tdata[i] <= r_src_tdata[i];
            endcase
    end
    end
  end
  
//output axis interface	
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin  	
     o_m_axis_tvalid <= r_smooth_tvalid[1];	
     o_m_axis_tuser  <= r_smooth_tuser [1];
    end
  end
  
//output video
  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin  	
 	for(int i=0;i<PIXEL_TAP_NUM;i++) begin 
           if(usm_tdata[i][PIXEL_WIDTH] == 1)
	         o_m_axis_tdata[i] <= {PIXEL_WIDTH{1'b1}};
    else     o_m_axis_tdata[i] <= usm_tdata[i];			 
	  
    end
    end 
  end

  
endmodule
