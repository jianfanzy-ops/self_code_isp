////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Crveat Date           :       2025/8/1 
// Module Name           :       flv2_to_axis
// Tool Versions         :       modelsim 10.4
// Description           :       flv_to_axis  
// Vresion 1.0           :       File veated     

//-------------------- Modification History -----------------------------------
//2025/8/1             v1.0     :   File veated                       zhouyang  
`timescale 1ns/1ns
module flv2_to_axis #(
     parameter DEVICE_VENDOR        	= "Xilinx",
     parameter DEVICE_SERIES        	= "artixuplus" ,
     parameter PIXEL_WIDTH          	= 10    ,
	 parameter S_PIXEL_TAP_NUM			=  4    ,
	 parameter M_PIXEL_TAP_NUM			=  8    ,
	 parameter PIXEL_LINE_WIDTH_MAX		= 9520	,
	 parameter PIXEL_AXIS_USER_WIDTH	= 4	
)
(
	//global clock
	input	logic 			                          		i_pixel_clk       	,  			
	input	logic 			                          		i_pixel_rst_n     	,
	input	logic 			                          		i_stream_en     	,
	input   logic [15:0]									i_x_width			,
    input   logic                     						i_fval				,          
    input   logic                     						i_lval				,          
    input   logic [S_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	i_data_l			,  
    input   logic [S_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	i_data_r			,  	
	output	logic 			                         		o_m_axis_tvalid 	,         
	input	logic 			                         		i_m_axis_tready 	,
	output 	logic [M_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	o_m_axis_tdata  	,	
	output 	logic [PIXEL_AXIS_USER_WIDTH-1:0]           	o_m_axis_tuser  	,
    output	logic [31:0]									o_4to8_fifo_full_cnt=0				
);	

  `include "./define_isp.sv"  
  parameter FIFO_DEPTH = PIXEL_LINE_WIDTH_MAX/S_PIXEL_TAP_NUM;
  
  parameter ST_IDLE   = 3'b001;
  parameter ST_LINE_L = 3'b010;
  parameter ST_LINE_R = 3'b100;
   
  logic [2:0] cur_state=ST_IDLE;
  logic [2:0] nex_state;
   
  logic                     					r0_lval		; 
  logic                     					r0_fval		; 
  logic [S_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	r0_data_l	; 
  logic [S_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	r0_data_r	;
  logic											r_i_stream_en;
  logic sol=0;  
  logic eol  ; 

  logic sof=0;  
  logic eof  ;
  
  logic 			                         	ups_axis_tvalid;
  logic 			                         	ups_axis_tready; 
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           	ups_axis_tuser ; 
  logic [M_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	ups_axis_tdatal; 
  logic [M_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]	ups_axis_tdatar; 
 
  
  logic fifol_empty,fifol_full,r_fifol_full;
  logic fifor_empty,fifor_full,r_fifor_full;
  
  logic [PIXEL_AXIS_USER_WIDTH-1:0] 			fifol_axis_tuser;
  logic [M_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  fifol_axis_tdata;
  logic [PIXEL_AXIS_USER_WIDTH-1:0] 			fifor_axis_tuser;
  logic [M_PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]  fifor_axis_tdata; 
  
  logic 										rd_fifol_eol=0;
  logic [$clog2(FIFO_DEPTH):0]					rd_fifol_num  ; 
  
  logic fifol_rd_en;
  logic fifor_rd_en;
  
  always @ (posedge i_pixel_clk) begin 
		 r_i_stream_en	<=  i_stream_en;
		 r_fifol_full	<=  fifol_full;
         r_fifor_full	<=  fifor_full;
		 r0_lval		<=  i_lval  ;
		 r0_fval    	<=  i_fval  ;
		 r0_data_l  	<=  i_data_l;
		 r0_data_r  	<=  i_data_r;
  end 
  
  always @ (posedge i_pixel_clk) begin 
		 if(i_stream_en & ~r_i_stream_en)
			 o_4to8_fifo_full_cnt <= 0;
	else if(((~r_fifol_full & fifol_full) || (~r_fifor_full & fifor_full)) && i_stream_en)
			 o_4to8_fifo_full_cnt <= o_4to8_fifo_full_cnt + 1'b1;
  end 
  
   
  
//line flag
  always @ (posedge i_pixel_clk) begin 
		 if((~r0_lval) & i_lval)  
			 sol <= 1'b1;
	else 	 
			 sol <= 1'b0;
  end 
  
  assign eol = r0_lval & (~i_lval); 
  
//frame flag
  always @ (posedge i_pixel_clk) begin 
		 if((~r0_fval) & i_fval)  
			 sof <= 1'b1;
	else 	 
			 sof <= 1'b0;
  end 
  
  assign eof = r0_fval & (~i_fval);
  
//////////////stream_width_converter////////////////////////////
  assign ups_axis_tready = 1'b1;
  
isp_stream_width_converter_upsizer #(
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH		),
    .S_STREAM_WIDTH 		(S_PIXEL_TAP_NUM*PIXEL_WIDTH),
    .M_STREAM_WIDTH 		(M_PIXEL_TAP_NUM*PIXEL_WIDTH)
) 
u_l_stream_width_converter_upsizer
(
    .i_pixel_clk	    	(i_pixel_clk  				),
    .i_pixel_rst_n      	(i_pixel_rst_n				),
    .i_s_axis_tvalid    	(r0_fval&r0_lval&i_stream_en),
    .o_s_axis_tready    	(							),
    .i_s_axis_tdata     	(r0_data_l					),
    .i_s_axis_tuser     	({eof,eol,sol,sof}			),
    .o_m_axis_tvalid    	(ups_axis_tvalid			),
    .i_m_axis_tready    	(ups_axis_tready			),
    .o_m_axis_tdata     	(ups_axis_tdatal			),
    .o_m_axis_tuser     	(ups_axis_tuser				) 
);

isp_stream_width_converter_upsizer #(
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH		),
    .S_STREAM_WIDTH 		(S_PIXEL_TAP_NUM*PIXEL_WIDTH),
    .M_STREAM_WIDTH 		(M_PIXEL_TAP_NUM*PIXEL_WIDTH)
) 
u_r_stream_width_converter_upsizer
(
    .i_pixel_clk	    	(i_pixel_clk  				),
    .i_pixel_rst_n      	(i_pixel_rst_n				),
    .i_s_axis_tvalid    	(r0_fval&r0_lval&i_stream_en),
    .o_s_axis_tready    	(							),
    .i_s_axis_tdata     	(r0_data_r					),
    .i_s_axis_tuser     	({eof,eol,sol,sof}			),
    .o_m_axis_tvalid    	(							),
    .i_m_axis_tready    	(ups_axis_tready			),
    .o_m_axis_tdata     	(ups_axis_tdatar			),
    .o_m_axis_tuser     	( 							)  
);
  
  
isp_dc_fifo
# (
    .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
    .DATA_WIDTH     (M_PIXEL_TAP_NUM*PIXEL_WIDTH+PIXEL_AXIS_USER_WIDTH) ,
    .FIFO_DEPTH     (FIFO_DEPTH          )
)
u_isp_dc_fifo_l
(
    .Reset          (~(i_pixel_rst_n&i_stream_en)) , //System Reset
    .WrClk          (i_pixel_clk      	) , //(I)Wirte Clock
    .WrEn           (ups_axis_tvalid & ups_axis_tready) , //(I)Write Enable
    .WrData         ({ups_axis_tuser,ups_axis_tdatal} ) , //(I)Write Data
    .WrDNum         ( 			      	) , //(O)Write Data Number In Fifo
    .WrFull         (fifol_full			) , //(O)Write Full
    .RdClk          (i_pixel_clk		) , //(I)Read Clock
    .RdEn           (fifol_rd_en		) , //(I)Read Enable
    .RdData         ({fifol_axis_tuser,fifol_axis_tdata}) , //(O)Read Data
    .DataVal        (                 	) , //(O)Data Valid
    .RdDNum         (rd_fifol_num		) , //(O)Radd Data Number In Fifo
    .RdEmpty        (fifol_empty    	)   //(O)Read FifoEmpty
);
 
 
isp_dc_fifo
# (
    .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
    .DATA_WIDTH     (M_PIXEL_TAP_NUM*PIXEL_WIDTH+PIXEL_AXIS_USER_WIDTH) ,
    .FIFO_DEPTH     (FIFO_DEPTH          )
)
u_isp_dc_fifo_r
(
    .Reset          (~(i_pixel_rst_n&i_stream_en)) , //System Reset
    .WrClk          (i_pixel_clk      	) , //(I)Wirte Clock
    .WrEn           (ups_axis_tvalid & ups_axis_tready) , //(I)Write Enable
    .WrData         ({ups_axis_tuser,ups_axis_tdatar} ) , //(I)Write Data
    .WrDNum         ( 			      	) , //(O)Write Data Number In Fifo
    .WrFull         (fifor_full			) , //(O)Write Full
    .RdClk          (i_pixel_clk		) , //(I)Read Clock
    .RdEn           (fifor_rd_en		) , //(I)Read Enable
    .RdData         ({fifor_axis_tuser,fifor_axis_tdata}) , //(O)Read Data
    .DataVal        (                 	) , //(O)Data Valid
    .RdDNum         (			      	) , //(O)Radd Data Number In Fifo
    .RdEmpty        (fifor_empty     	)   //(O)Read FifoEmpty
);
 
  assign fifol_rd_en = ~fifol_empty && i_m_axis_tready && nex_state==ST_LINE_L;
  assign fifor_rd_en = ~fifor_empty && i_m_axis_tready && nex_state==ST_LINE_R;
  
///////////////////////////////////state machine/////////////////////////// 
  always @ (posedge i_pixel_clk) begin
		 if(~(i_pixel_rst_n&i_stream_en)) 
  			 cur_state <= ST_IDLE;
    else	
			 cur_state <= nex_state;
  end  
  
//3 steps statemachine two: fbw_n_state  combinatorial logic 
  always @ (*) begin
         case(cur_state)
             ST_IDLE   :  
			 	 if(fifol_axis_tuser[`SOL] & (~fifol_empty) && rd_fifol_num >= i_x_width[15:($clog2(M_PIXEL_TAP_NUM)+1)])
			 		 nex_state = ST_LINE_L;
			 	 else 
			 		 nex_state = ST_IDLE;
			 ST_LINE_L :
			     if(rd_fifol_eol & o_m_axis_tvalid & i_m_axis_tready)
			 		 nex_state = ST_LINE_R;
			 	 else 
			 		 nex_state = ST_LINE_L;
			 ST_LINE_R :
			     if(o_m_axis_tuser[`EOL] & o_m_axis_tvalid & i_m_axis_tready)
			 		 nex_state = ST_IDLE;
			 	 else 
			 		 nex_state = ST_LINE_R;
			 default:nex_state = ST_IDLE; 
		 endcase
  end
  
  always @ (posedge i_pixel_clk) begin
	if(i_m_axis_tready) begin 
		 case(nex_state) 
			 ST_IDLE : begin 
				 o_m_axis_tuser <= 0;
				 o_m_axis_tdata <= 0;
				 o_m_axis_tvalid<= 0;
				 rd_fifol_eol   <= 0;
			 end 
			 
			 ST_LINE_L:begin 
				 o_m_axis_tuser[`SOL:`SOF] <= ~fifol_empty ? fifol_axis_tuser[`SOL:`SOF] : 0;
				 o_m_axis_tuser[`EOF:`EOL] <= 0;				 
				 o_m_axis_tdata <= ~fifol_empty ? fifol_axis_tdata : 0;
				 o_m_axis_tvalid<= ~fifol_empty;
				 rd_fifol_eol	<= ~fifol_empty ? fifol_axis_tuser[`EOL] : 0;
			 end
			 
			 ST_LINE_R:begin 
				 rd_fifol_eol <= 0;
				 o_m_axis_tuser[`EOF:`EOL] <= ~fifor_empty ? fifor_axis_tuser[`EOF:`EOL] : 0;
				 o_m_axis_tuser[`SOL:`SOF] <= 0;
				 o_m_axis_tdata <= ~fifor_empty ? fifor_axis_tdata : 0;
				 o_m_axis_tvalid<= ~fifor_empty;
			 end
			 default :;
		 endcase 
	end 	 
  end 
 
endmodule
