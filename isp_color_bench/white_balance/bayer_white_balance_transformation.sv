////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2023/8/29 
// Module Name           :       bayer_white_balance_transformation.sv
// Tool Versions         :       quartus2 18.1 pro & modelsim 10.6d
// Description           :       bayer_white_balance_transformation.sv     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2023/8/29            v1.0     :     File Created                     zhouyang   
//2025/4/9             v2.0	    :     change to axi_stream interface   zhouyang
//2026/12/11            v2.1     :     i_seq_num [$clog2(SEQ_MAX_NUM):0], holds SEQ_MAX_NUM when it is a power of 2
module bayer_white_balance_transformation #(
     parameter    DEVICE_VENDOR          = "Xilinx"     ,//Anlu,Altera,Xilinx
     parameter    DEVICE_SERIES          = "artixuplus" ,//artixuplus
   	 parameter    PIXEL_WIDTH            = 10	,
     parameter    PIXEL_TAP_NUM          = 1 	,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4	,
	 parameter    DECIMALS_WIDTH         = 8    ,
	 parameter    SEQ_MAX_NUM            = 8      
)
(
     input                                                   i_pixel_clk           ,
	 input                                                   i_pixel_rst_n         , 
	 input                                                   i_transform_en        ,
     input                                                   i_seq_rst             ,
	 input  [$clog2(SEQ_MAX_NUM):0]						 i_seq_num			   ,
     input  [SEQ_MAX_NUM-1:0][15:0]                          i_frame_count         ,
	 input  [1 :0]                                           i_bayer_mode          , //0: rggb 1: grbg 2: bggr 3: gbrg
     input  [SEQ_MAX_NUM-1:0][15:0]                      	 i_balance_ratio_r     , 
     input  [SEQ_MAX_NUM-1:0][15:0]                      	 i_balance_ratio_g     , 
     input  [SEQ_MAX_NUM-1:0][15:0]                      	 i_balance_ratio_b     , 
     input  logic                                            i_s_axis_tvalid  	   , 
     output logic                                            o_s_axis_tready  	   , 
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]      i_s_axis_tdata   	   , 
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]                i_s_axis_tuser   	   , 
     output logic                                            o_m_axis_tvalid       , 
     input  logic                                            i_m_axis_tready       , 
     output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  	 o_m_axis_tdata        , 
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]                o_m_axis_tuser         
);
 
 `include "./../define_isp.sv"
 
  localparam MULT_LATENCY = 3;
  logic                                      transform_en  ;
  reg                                        y_status   = 0;//0:singular line  ;1:even line
  reg                                        x_status   = 0;//tapnum = 1; 0:singular column  ;1:even column
  reg  [PIXEL_TAP_NUM-1:0][15:0]             temp_ratio = 0;
  wire [PIXEL_TAP_NUM-1:0][15+PIXEL_WIDTH:0] temp_result   ; 

  logic                                      m_axis_tvalid;   
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] m_axis_tdata ;   
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          m_axis_tuser ;    

  logic                                      r0_s_axis_tvalid;   
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r0_s_axis_tdata ;   
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          r0_s_axis_tuser ;
  
  logic                                      r1_s_axis_tvalid;   
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] r1_s_axis_tdata ;   
  logic [PIXEL_AXIS_USER_WIDTH-1:0]          r1_s_axis_tuser ;

  logic [SEQ_MAX_NUM-1:0][15:0]            	 balance_ratio_r=0;
  logic [SEQ_MAX_NUM-1:0][15:0]            	 balance_ratio_g=0;
  logic [SEQ_MAX_NUM-1:0][15:0]            	 balance_ratio_b=0;

  logic [$clog2(SEQ_MAX_NUM)-1:0]            seq_index   =0; 

  logic [15:0]                              seq_frame_cnt  ;

  assign o_s_axis_tready = i_m_axis_tready;
  
  always @ (posedge i_pixel_clk) begin 
         if(`i_pixel_valid & `i_sof)
			 y_status <= 0;	        
	else if(i_s_axis_tvalid & i_s_axis_tuser[`SOL] & o_s_axis_tready) 
	         y_status <= ~y_status;
  end 	
  
  always @ (posedge i_pixel_clk) begin 
         if(`i_pixel_valid & `i_sol)
			 x_status <= 0;	        
	else if(i_s_axis_tvalid) 
	         x_status <= ~x_status;
  end
   
  always @ (posedge i_pixel_clk) begin 
         if(`i_pixel_valid & `i_sof) begin 
		     balance_ratio_r <= i_balance_ratio_r;
			 balance_ratio_g <= i_balance_ratio_g;
			 balance_ratio_b <= i_balance_ratio_b;
		end	 
  end   
  
always @(posedge i_pixel_clk) begin
    if ( i_seq_rst ) begin
        seq_index <= 0;
        seq_frame_cnt  <=  'd1  ;
    end
    else if (i_m_axis_tready) begin
        if ( `i_sof && i_s_axis_tuser[`FIR_FRAME]) begin
            seq_index <= 0;
            seq_frame_cnt  <=  'd1  ;
        end 
        else if (o_m_axis_tvalid && `o_eof) begin

            if ( seq_frame_cnt < i_frame_count[seq_index] ) begin
                seq_frame_cnt  <=  seq_frame_cnt + 'd1  ;
            end
            else begin

                seq_frame_cnt  <=  'd1  ;
                
                if (seq_index == i_seq_num - 1) begin
                    seq_index <= 0;
                end
                else begin
                    seq_index <= seq_index + 1;
                end                
            end
        end
    end
end
  
////0: rggb 1: grbg 2: bggr 3: gbrg  
generate 
if(PIXEL_TAP_NUM > 1) begin 
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready) begin
          case(i_bayer_mode)
                       0: temp_ratio <= y_status ? {(PIXEL_TAP_NUM>>1){balance_ratio_b[seq_index],balance_ratio_g[seq_index]}} : {(PIXEL_TAP_NUM>>1){balance_ratio_g[seq_index],balance_ratio_r[seq_index]}};
                       1: temp_ratio <= y_status ? {(PIXEL_TAP_NUM>>1){balance_ratio_g[seq_index],balance_ratio_b[seq_index]}} : {(PIXEL_TAP_NUM>>1){balance_ratio_r[seq_index],balance_ratio_g[seq_index]}};
                       2: temp_ratio <= y_status ? {(PIXEL_TAP_NUM>>1){balance_ratio_r[seq_index],balance_ratio_g[seq_index]}} : {(PIXEL_TAP_NUM>>1){balance_ratio_g[seq_index],balance_ratio_b[seq_index]}};
                       3: temp_ratio <= y_status ? {(PIXEL_TAP_NUM>>1){balance_ratio_g[seq_index],balance_ratio_r[seq_index]}} : {(PIXEL_TAP_NUM>>1){balance_ratio_b[seq_index],balance_ratio_g[seq_index]}};
                 default: temp_ratio <= y_status ? {(PIXEL_TAP_NUM>>1){balance_ratio_b[seq_index],balance_ratio_g[seq_index]}} : {(PIXEL_TAP_NUM>>1){balance_ratio_g[seq_index],balance_ratio_r[seq_index]}};
          endcase
         end
  end
end else begin 
 
  always @ (posedge i_pixel_clk) begin
         if(i_m_axis_tready) begin
          case(i_bayer_mode)
                       0: temp_ratio <= ~y_status ?(~x_status ? balance_ratio_r : balance_ratio_g) : (~x_status ? balance_ratio_g : balance_ratio_b);
                       1: temp_ratio <= ~y_status ?(~x_status ? balance_ratio_g : balance_ratio_r) : (~x_status ? balance_ratio_b : balance_ratio_g);
                       2: temp_ratio <= ~y_status ?(~x_status ? balance_ratio_b : balance_ratio_g) : (~x_status ? balance_ratio_g : balance_ratio_r);
                       3: temp_ratio <= ~y_status ?(~x_status ? balance_ratio_g : balance_ratio_b) : (~x_status ? balance_ratio_r : balance_ratio_g);
                 default: temp_ratio <= ~y_status ?(~x_status ? balance_ratio_r : balance_ratio_g) : (~x_status ? balance_ratio_g : balance_ratio_b);
          endcase
		end 
  end 
  
end  
endgenerate  
  
syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*PIXEL_WIDTH),
	 .SYNC_LATENCY (2)
)
u0_sync_stream
(	 .i_clk        (i_pixel_clk                     ),
	 .i_in         ({i_s_axis_tvalid,i_s_axis_tuser,i_s_axis_tdata}),
	 .i_condition  (i_m_axis_tready                 ),
	 .o_out        ({r0_s_axis_tvalid,r0_s_axis_tuser,r0_s_axis_tdata})
);
 
genvar j;
generate
 for(j=0; j<PIXEL_TAP_NUM;j=j+1) begin : RATIO_MULT
 
  multiplier_top_isp #(
     .DEVICE_VENDOR   (DEVICE_VENDOR   ),
     .DEVICE_SERIES   (DEVICE_SERIES   ),
     .WIDTH_IN_A      (PIXEL_WIDTH     ),
     .WIDTH_IN_B      (16              ),
  	 .LATENCY         (MULT_LATENCY    )
  )
  u_mult_wb
  (
  	 .i_clk           (i_pixel_clk       ),
  	 .i_clk_en        (i_m_axis_tready   ),
  	 .i_data_a        (r0_s_axis_tdata[j]),
  	 .i_data_b        (temp_ratio  [j]   ),
  	 .o_data_r        (temp_result [j]   )	 
  );
  
end
endgenerate


syncroniser_isp #(
     .WIDTH        (1+PIXEL_AXIS_USER_WIDTH+PIXEL_TAP_NUM*PIXEL_WIDTH),
	 .SYNC_LATENCY (MULT_LATENCY)
)
u1_sync_stream
(	 .i_clk        (i_pixel_clk                     ),
	 .i_in         ({r0_s_axis_tvalid,r0_s_axis_tuser,r0_s_axis_tdata}),
	 .i_condition  (i_m_axis_tready                 ),
	 .o_out        ({r1_s_axis_tvalid,r1_s_axis_tuser,r1_s_axis_tdata})
);


  always @ (posedge i_pixel_clk) begin
    for(int i=0;i<PIXEL_TAP_NUM;i++)
         if(i_m_axis_tready) begin
		     if(temp_result[i][15+PIXEL_WIDTH:DECIMALS_WIDTH+PIXEL_WIDTH] > 0) 
			     m_axis_tdata    [i] <= {PIXEL_WIDTH{1'b1}};
             else 
			     m_axis_tdata    [i] <= temp_result[i][DECIMALS_WIDTH+PIXEL_WIDTH-1 : DECIMALS_WIDTH];
             m_axis_tvalid       <= r1_s_axis_tvalid;
			 m_axis_tuser        <=	r1_s_axis_tuser ; 
         end
  end
  
  
frame_gap_toggle #(
     .TOG_WIDTH              (1),
     .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH)        
)
u_frame_gap_toggle
(
     .i_pixel_clk	    (i_pixel_clk              ), 
     .i_pixel_rst_n     (i_pixel_rst_n            ), 
     .i_toggle_signal   (i_transform_en           ), 
     .i_axis_valid_bac  (m_axis_tvalid            ), 
     .i_axis_tuser_bac  (m_axis_tuser             ), 
     .i_axis_valid_fro  (i_s_axis_tvalid          ), 
     .i_axis_tuser_fro  (i_s_axis_tuser           ), 
     .i_axis_ready      (i_m_axis_tready          ), 
     .o_toggle_signal   (transform_en             ) 
);
  
  
 
  always @ (posedge i_pixel_clk)
		 if(i_m_axis_tready) begin
			if(transform_en) begin 
				o_m_axis_tvalid <= m_axis_tvalid  ;
				o_m_axis_tdata  <= m_axis_tdata   ;
				o_m_axis_tuser  <= m_axis_tuser|{1'b1,{`WB_FLAG{1'b0}}};
		    end 
	    else 
            begin
				o_m_axis_tvalid <= i_s_axis_tvalid;
				o_m_axis_tdata  <= i_s_axis_tdata ;
				o_m_axis_tuser  <= i_s_axis_tuser|{1'b0,{`WB_FLAG{1'b0}}} ;	
		    end 	                
  end  
  
  
  
  
  
  
  
 

endmodule
