////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/6/10 
// Module Name           :       bayer_ccm
// Tool Versions         :       modelsim 10.4d
// Description           :       bayer_ccm   
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/6/10            v1.0     :     File Created                     zhouyang  
//2026/7/06            v1.0     :     add One tap                      zhouyang  
//2026/12/15           v1.1     :     EN_MATRIX_OUTPUT = 1: also the corrected 3x3 window o_m_axis_3x3_tdata,
//                                     lines above / below corrected with 6 more multipliers per tap
//2026/12/15           v1.2     :     o_s_axis_tready driven by matrix_3x3_gen only (the assign was a second driver)
`timescale 1ns/1ps
module bayer_ccm #(
    parameter DEVICE_VENDOR          = "Xilinx",
    parameter DEVICE_SERIES          = "kintexuplus",
    parameter PIXEL_WIDTH            = 8       ,
    parameter PIXEL_TAP_NUM          = 4       ,
    parameter PIXEL_AXIS_USER_WIDTH  = 4       ,
	parameter PIXEL_LINE_WIDTH_MAX	 = 5120    ,
	parameter DECIMAIL_WIDTH         = 12      ,
	parameter INTEGER_WIDTH          = 4       ,
    parameter EN_MATRIX_OUTPUT       = 0        //1: also the corrected 3x3 window (o_m_axis_3x3_tdata) 0: center only
)
(
    input                                             i_pixel_clk     ,
    input                                             i_pixel_rst_n   ,
    input                                             i_ccm_en        ,
    input [8:0][DECIMAIL_WIDTH+INTEGER_WIDTH:0]       i_ccm_ratio     , // [C11,C12,C13,C21,C22,C23,C31,C32,C33]
    input [1:0]                                       i_bayer_format  ,//0: rggb 1: grbg 2: bggr 3: gbrg
    input [15:0]                                      i_x_width       ,
    input [15:0]                                      i_y_height      ,
    input                                             i_s_axis_tvalid ,
    output                                            o_s_axis_tready ,
    input [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]        i_s_axis_tdata  ,
    input [PIXEL_AXIS_USER_WIDTH-1:0]                 i_s_axis_tuser  ,
    input                                             i_m_axis_tready ,
    output logic [PIXEL_AXIS_USER_WIDTH-1:0]          o_m_axis_tuser  ,
    output logic                                      o_m_axis_tvalid ,
    output logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] o_m_axis_tdata  ,
    output logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] o_m_axis_3x3_tdata = 0 //EN_MATRIX_OUTPUT = 1: 0 1 2 / 3 4 5 / 6 7 8, 4 = o_m_axis_tdata
);

`include "./../define_isp.sv"
 
  parameter MULT_LATENCY = 3; 

  //Bayer position of a pixel: 0 R, 1 G on the R line, 2 G on the B line, 3 B
  function logic [1:0] BAYER_POS (input logic [1:0] fmt, input logic row_odd, input logic col_odd);
      case(fmt)
          `RGGB  : BAYER_POS = { row_odd,  col_odd};
          `GRBG  : BAYER_POS = { row_odd, ~col_odd};
          `BGGR  : BAYER_POS = {~row_odd, ~col_odd};
          `GBRG  : BAYER_POS = {~row_odd,  col_odd};
          default: BAYER_POS = { row_odd,  col_odd};
      endcase
  endfunction

  //coefficient line of a Bayer position: 0 (C11..C13) for R, 1 for G, 2 for B
  function logic [1:0] CCM_LINE (input logic [1:0] pos);
      CCM_LINE = (pos == 2'd0) ? 2'd0 : (pos == 2'd3) ? 2'd2 : 2'd1;
  endfunction

  logic                                            m_matrix_3x3_tvalid;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  m_matrix_3x3_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                m_matrix_3x3_tuser ;

  logic                                            matrix_3x3_tvalid;
  logic                                            matrix_3x3_tready;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]  matrix_3x3_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                matrix_3x3_tuser ;
  logic [15:0]                                     matrix_3x3_cnt_x =0;
  logic [15:0]                                     matrix_3x3_cnt_y =0;
  
  logic [15:0]                                     matrix_2x2_cnt_y =0;
  logic [15:0]                                     matrix_2x2_cnt_x =0;
  logic                                            matrix_2x2_tvalid;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                matrix_2x2_tuser ;
  logic [PIXEL_TAP_NUM-1:0][3:0][PIXEL_WIDTH:0]    matrix_2x2_tdata =0;
  
  logic                                            m_axis_tvalid;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                m_axis_tuser ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]       m_axis_tdata =0;
  
  logic [8:0]       ccm_sign; // Sign bit,1 is a negative number.
  logic [8:0][DECIMAIL_WIDTH+INTEGER_WIDTH-1:0] ccm_abs ; // Absolute value( integer +   decimal)
  
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]  selected_pixels=0;
  logic [PIXEL_TAP_NUM-1:0][2:0][DECIMAIL_WIDTH+INTEGER_WIDTH-1:0] coeff_abs      =0;
  logic [PIXEL_TAP_NUM-1:0][2:0]                   coeff_sign     =0;
  logic [PIXEL_TAP_NUM-1:0][2:0]                   r_coeff_sign     ;
  
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH+DECIMAIL_WIDTH+INTEGER_WIDTH-1:0] product_abs   ; //  
  logic [PIXEL_TAP_NUM-1:0][2:0] 							     product_sign  ; // temp sign
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH+INTEGER_WIDTH-1:0]  product_scaled; // 9 bits 

  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+INTEGER_WIDTH-1+2:0]       sum_pos, sum_neg=0;//  
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH+INTEGER_WIDTH-1+2:0]       sum_raw         =0;//  
  
  logic ccm_en;
  
  logic tap1_x_odd;
  logic tap1_y_odd;

  //EN_MATRIX_OUTPUT = 1: the lines above / below the center corrected too, [0] above (rows y-1 / y), [1] below (rows y / y+1)
  logic [PIXEL_TAP_NUM-1:0][1:0][3:0][PIXEL_WIDTH:0]                                matrix_2x2_ab_tdata = 0;//[0] pixel [1] horizontal [2] vertical [3] diagonal
  logic [PIXEL_TAP_NUM-1:0][1:0][1:0]                                               ab_pos                 ;//Bayer position, see BAYER_POS
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0][PIXEL_WIDTH-1:0]                              selected_pixels_ab  = 0;//[0] R [1] G [2] B
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0][DECIMAIL_WIDTH+INTEGER_WIDTH-1:0]             coeff_abs_ab        = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0]                                               coeff_sign_ab       = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0]                                               r_coeff_sign_ab        ;
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0][PIXEL_WIDTH+DECIMAIL_WIDTH+INTEGER_WIDTH-1:0] product_abs_ab         ;
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0]                                               product_sign_ab     = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][2:0][PIXEL_WIDTH+INTEGER_WIDTH-1:0]                product_scaled_ab   = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH+INTEGER_WIDTH-1+2:0]                   sum_pos_ab          = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH+INTEGER_WIDTH-1+2:0]                   sum_neg_ab          = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH+INTEGER_WIDTH-1+2:0]                   sum_raw_ab          = 0;
  logic [PIXEL_TAP_NUM-1:0][1:0][PIXEL_WIDTH-1:0]                                   m_axis_ab_tdata     = 0;

  //window of the corrected pixels: a beat waits for the next one (its right column), the line end beat leaves at once
  logic                                                                             win_step               ;
  logic                                                                             win_cur_tvalid      = 0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                                                 win_cur_tuser       = 0;
  logic [PIXEL_TAP_NUM-1:0][2:0][PIXEL_WIDTH-1:0]                                   win_cur_tdata       = 0;//[0] above [1] center line [2] below
  logic [2:0][PIXEL_WIDTH-1:0]                                                      win_prev_tdata      = 0;//last column of the previous beat
  logic [2:0][PIXEL_WIDTH-1:0]                                                      win_next_tdata         ;//first column of the next beat
  logic                                                                             win_tvalid             ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]                                                 win_tuser              ;
  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]                                        win_tdata              ;
  logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0]                                   win_3x3_tdata          ;

  assign tap1_x_odd = matrix_2x2_cnt_x[0];
  assign tap1_y_odd = matrix_2x2_cnt_y[0]; 
  
  matrix_3x3_gen#(
    .PIXEL_WIDTH            (PIXEL_WIDTH           ),
    .PIXEL_TAP_NUM          (PIXEL_TAP_NUM         ),
    .PIXEL_AXIS_USER_WIDTH  (PIXEL_AXIS_USER_WIDTH ),
    .PIXEL_LINE_WIDTH_MAX	(PIXEL_LINE_WIDTH_MAX  )	
  )
  u_matrix_3x3_gen    
  (    
  	.i_pixel_clk	  		(i_pixel_clk			),//    
  	.i_pixel_rst_n	  		(i_pixel_rst_n			),
  	.i_x_width        		(i_x_width				),
  	.i_y_height       		(i_y_height				),
  	.i_s_axis_tvalid  		(i_s_axis_tvalid		),//
  	.o_s_axis_tready  		(o_s_axis_tready		),//
  	.i_s_axis_tdata   		(i_s_axis_tdata 		),//
  	.i_s_axis_tuser   		(i_s_axis_tuser 		),//
  	.o_m_axis_tvalid  		(m_matrix_3x3_tvalid	),//
  	.i_m_axis_tready  		(  matrix_3x3_tready 	), //	
  	.o_m_axis_tdata   		(m_matrix_3x3_tdata 	),//
  	.o_m_axis_tuser   		(m_matrix_3x3_tuser 	) //
  ); 
 
  assign matrix_3x3_tready = i_m_axis_tready;

  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
		matrix_3x3_tuser  <= m_matrix_3x3_tuser ;
		matrix_3x3_tdata  <= m_matrix_3x3_tdata ;
		matrix_3x3_tvalid <= m_matrix_3x3_tvalid;
    end
  end
  
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
		 if(m_matrix_3x3_tvalid & m_matrix_3x3_tuser[`SOF])
             matrix_3x3_cnt_y <= 0;	 
    else if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid)	
             matrix_3x3_cnt_y <= 0;	 
	else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)
		     matrix_3x3_cnt_y <= matrix_3x3_cnt_y + 1'b1;
    end	
  end
 
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
		 if(m_matrix_3x3_tvalid & m_matrix_3x3_tuser[`SOF])
             matrix_3x3_cnt_x <= 0;	 
    else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid)	
             matrix_3x3_cnt_x <= 0;	 
	else if(matrix_3x3_tvalid)
		     matrix_3x3_cnt_x <= matrix_3x3_cnt_x + 1'b1;
    end	
  end
  
//1
//matrix_2x2_tdata
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
		 matrix_2x2_cnt_y <= matrix_3x3_cnt_y;
		 matrix_2x2_cnt_x <= matrix_3x3_cnt_x;
        if(matrix_3x3_tuser[`EOF] & matrix_3x3_tvalid) begin 
		
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][0] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][4];
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][1] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][3];				 
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][2] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][1];	 
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][3] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][0]; 
			
			if(PIXEL_TAP_NUM >= 2) begin 
            for(int i=0;i<PIXEL_TAP_NUM-1;i++)begin 
			 matrix_2x2_tdata[i][0] <= matrix_3x3_tdata[i][4];
			 matrix_2x2_tdata[i][1] <= matrix_3x3_tdata[i][5];				 
			 matrix_2x2_tdata[i][2] <= matrix_3x3_tdata[i][1];	 
			 matrix_2x2_tdata[i][3] <= matrix_3x3_tdata[i][2]; 
		    end
			end
			
		end	
		else if(matrix_3x3_tvalid && matrix_3x3_cnt_y == i_y_height - 1'b1) begin 

			for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
			 matrix_2x2_tdata[i][0] <= matrix_3x3_tdata[i][4];
			 matrix_2x2_tdata[i][1] <= matrix_3x3_tdata[i][5];				 
			 matrix_2x2_tdata[i][2] <= matrix_3x3_tdata[i][1];	 
			 matrix_2x2_tdata[i][3] <= matrix_3x3_tdata[i][2]; 
		    end
  
        end 
		else if(matrix_3x3_tuser[`EOL] & matrix_3x3_tvalid) begin         
		
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][0] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][4];
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][1] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][3];				 
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][2] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][7];	 
			 matrix_2x2_tdata[PIXEL_TAP_NUM-1][3] <= matrix_3x3_tdata[PIXEL_TAP_NUM-1][6];
		
			if(PIXEL_TAP_NUM >= 2) begin 
            for(int i=0;i<PIXEL_TAP_NUM-1;i++)begin 
			 matrix_2x2_tdata[i][0] <= matrix_3x3_tdata[i][4];
			 matrix_2x2_tdata[i][1] <= matrix_3x3_tdata[i][5];				 
			 matrix_2x2_tdata[i][2] <= matrix_3x3_tdata[i][7];	 
			 matrix_2x2_tdata[i][3] <= matrix_3x3_tdata[i][8]; 
		    end
			end
		
		end 
		else begin 
            for(int i=0;i<PIXEL_TAP_NUM;i++)begin 
			 matrix_2x2_tdata[i][0] <= matrix_3x3_tdata[i][4];
			 matrix_2x2_tdata[i][1] <= matrix_3x3_tdata[i][5];				 
			 matrix_2x2_tdata[i][2] <= matrix_3x3_tdata[i][7];	 
			 matrix_2x2_tdata[i][3] <= matrix_3x3_tdata[i][8]; 
		    end
		end	
	end 
  end
  
syncroniser_isp #(
     .WIDTH        (1 + PIXEL_AXIS_USER_WIDTH),
	 .SYNC_LATENCY (1 )
)
u_sync_one_matrix_2x2
(	 .i_clk        (i_pixel_clk                         ),
	 .i_in         ({matrix_3x3_tvalid,matrix_3x3_tuser}),
	 .i_condition  (i_m_axis_tready                     ),
	 .o_out        ({matrix_2x2_tvalid,matrix_2x2_tuser})
);
  
  always @ (*) begin 
    for (int i=0; i<9; i++) begin
        ccm_sign[i]  = i_ccm_ratio[i][DECIMAIL_WIDTH+INTEGER_WIDTH];
        ccm_abs [i]  = i_ccm_ratio[i][DECIMAIL_WIDTH+INTEGER_WIDTH-1:0];
    end
  end
//2
generate
if (PIXEL_TAP_NUM == 1) begin : GEN_CCM_TAP1

  always @ (posedge i_pixel_clk) begin
    if(i_m_axis_tready) begin
      case(i_bayer_format)

        `RGGB: begin
          case({tap1_y_odd, tap1_x_odd})
            2'b00: begin // R
              selected_pixels[0][0] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][3];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [0], ccm_abs [1], ccm_abs [2]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[0], ccm_sign[1], ccm_sign[2]};
            end

            2'b01: begin // G on R line
              selected_pixels[0][0] <= matrix_2x2_tdata[0][1];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][2];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b10: begin // G on B line
              selected_pixels[0][0] <= matrix_2x2_tdata[0][2];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][1];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b11: begin // B
              selected_pixels[0][0] <= matrix_2x2_tdata[0][3];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][0];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [6], ccm_abs [7], ccm_abs [8]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[6], ccm_sign[7], ccm_sign[8]};
            end
          endcase
        end

        `GRBG: begin
          case({tap1_y_odd, tap1_x_odd})
            2'b00: begin // G
              selected_pixels[0][0] <= matrix_2x2_tdata[0][1];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][2];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b01: begin // R
              selected_pixels[0][0] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][3];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [0], ccm_abs [1], ccm_abs [2]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[0], ccm_sign[1], ccm_sign[2]};
            end

            2'b10: begin // B
              selected_pixels[0][0] <= matrix_2x2_tdata[0][3];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][0];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [6], ccm_abs [7], ccm_abs [8]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[6], ccm_sign[7], ccm_sign[8]};
            end

            2'b11: begin // G
              selected_pixels[0][0] <= matrix_2x2_tdata[0][2];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][1];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end
          endcase
        end

        `BGGR: begin
          case({tap1_y_odd, tap1_x_odd})
            2'b00: begin // B
              selected_pixels[0][0] <= matrix_2x2_tdata[0][3];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][0];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [6], ccm_abs [7], ccm_abs [8]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[6], ccm_sign[7], ccm_sign[8]};
            end

            2'b01: begin // G on B line
              selected_pixels[0][0] <= matrix_2x2_tdata[0][2];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][1];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b10: begin // G on R line
              selected_pixels[0][0] <= matrix_2x2_tdata[0][1];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][2];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b11: begin // R
              selected_pixels[0][0] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][3];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [0], ccm_abs [1], ccm_abs [2]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[0], ccm_sign[1], ccm_sign[2]};
            end
          endcase
        end

        `GBRG: begin
          case({tap1_y_odd, tap1_x_odd})
            2'b00: begin // G
              selected_pixels[0][0] <= matrix_2x2_tdata[0][2];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][1];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end

            2'b01: begin // B
              selected_pixels[0][0] <= matrix_2x2_tdata[0][3];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][0];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [6], ccm_abs [7], ccm_abs [8]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[6], ccm_sign[7], ccm_sign[8]};
            end

            2'b10: begin // R
              selected_pixels[0][0] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][1] <= (matrix_2x2_tdata[0][1] + matrix_2x2_tdata[0][2]) >> 1;
              selected_pixels[0][2] <= matrix_2x2_tdata[0][3];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [0], ccm_abs [1], ccm_abs [2]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[0], ccm_sign[1], ccm_sign[2]};
            end

            2'b11: begin // G
              selected_pixels[0][0] <= matrix_2x2_tdata[0][1];
              selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
              selected_pixels[0][2] <= matrix_2x2_tdata[0][2];
              {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
              {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
            end
          endcase
        end

        default: begin
          selected_pixels[0][0] <= matrix_2x2_tdata[0][0];
          selected_pixels[0][1] <= matrix_2x2_tdata[0][0];
          selected_pixels[0][2] <= matrix_2x2_tdata[0][0];
          {coeff_abs [0][0], coeff_abs [0][1], coeff_abs [0][2]} <= {ccm_abs [3], ccm_abs [4], ccm_abs [5]};
          {coeff_sign[0][0], coeff_sign[0][1], coeff_sign[0][2]} <= {ccm_sign[3], ccm_sign[4], ccm_sign[5]};
        end

      endcase
    end
  end

end else begin : GEN_CCM_TAP_MULTI

//2
  always @ (posedge i_pixel_clk) begin 
    if(i_m_axis_tready) begin 
        case(i_bayer_format)
			 `RGGB :  
					 if(matrix_2x2_cnt_y[0] == 1'b0) begin //line number is 0,2,4,8,10........    
                         //R11’ = R11*a11 + (G12+G21)/2 *a12+ B22*a13       //RG  01
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		    //GB  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][0]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][3]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [0],ccm_abs [1],ccm_abs [2]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[0],ccm_sign[1],ccm_sign[2]};
                         end
						 //G12’= R13*a21+G12*a22+B22*a23                  	//GR  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		    //BG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][1]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][2]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
						 
			         end else if(matrix_2x2_cnt_y[0] == 1'b1) begin//line number is 1,3,5,7,9........  
                         //G21’= R31*a21+G21*a22+B22*a23                   //GB  01 
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		   //RG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][2]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][1]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
						 //B22’= R33*a31+(G23+G32)*a32+B22*a33             //BG  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		   //GR  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][3]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][0]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [6],ccm_abs [7],ccm_abs [8]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[6],ccm_sign[7],ccm_sign[8]};
                         end
                     end
			 `GRBG :  
					 if(matrix_2x2_cnt_y[0] == 1'b0) begin //line number is 0,2,4,8,10........    
                         //G    											//GR  01
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		    //BG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][1]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][2];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
						 //R         										//RG  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		    //GB  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][0]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][3];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [0],ccm_abs [1],ccm_abs [2]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[0],ccm_sign[1],ccm_sign[2]};
                         end
						 
			         end else if(matrix_2x2_cnt_y[0] == 1'b1) begin//line number is 1,3,5,7,9........  
                         //B                                    			//BG  01 
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		   	//GR  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][3]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][0]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [6],ccm_abs [7],ccm_abs [8]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[6],ccm_sign[7],ccm_sign[8]};
                         end
						 //G                                               //GB  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		   //RG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][2]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][1];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
                     end
			 `BGGR :
					 if(matrix_2x2_cnt_y[0] == 1'b0) begin //line number is 0,2,4,8,10........    
                         //B    											//BG  01
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		    //GR  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][3]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][0]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [6],ccm_abs [7],ccm_abs [8]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[6],ccm_sign[7],ccm_sign[8]};
                         end
						 //G         										//GB  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		    //RG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][2]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][1];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]}; 
                         end
						 
			         end else if(matrix_2x2_cnt_y[0] == 1'b1) begin//line number is 1,3,5,7,9........  
                         //G                                    			//GR  01 
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		   	//BG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][1]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][2];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
						 //R                                               //RG  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		   //GB  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][0]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][3];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [0],ccm_abs [1],ccm_abs [2]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[0],ccm_sign[1],ccm_sign[2]};
                         end
                     end
			 `GBRG :
					 if(matrix_2x2_cnt_y[0] == 1'b0) begin //line number is 0,2,4,8,10........    
                         //G    											//GB  01
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		    //RG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][2]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][1];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
						 //B         										//BG  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		    //GR  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][3]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][0]; 
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [6],ccm_abs [7],ccm_abs [8]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[6],ccm_sign[7],ccm_sign[8]};
                         end
						 
			         end else if(matrix_2x2_cnt_y[0] == 1'b1) begin//line number is 1,3,5,7,9........  
                         //R                                    			//RG  01 
						 for(int i=0;i<PIXEL_TAP_NUM;i=i+2) begin 		   	//GB  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][0]; 
							 selected_pixels[i][1] <=(matrix_2x2_tdata[i][1] + matrix_2x2_tdata[i][2]) >> 1;  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][3];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [0],ccm_abs [1],ccm_abs [2]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[0],ccm_sign[1],ccm_sign[2]};
                         end
						 //G                                               //GR  01
                         for(int i=1;i<PIXEL_TAP_NUM;i=i+2) begin 		   //BG  23
							 selected_pixels[i][0] <= matrix_2x2_tdata[i][1]; 
							 selected_pixels[i][1] <= matrix_2x2_tdata[i][0];  
							 selected_pixels[i][2] <= matrix_2x2_tdata[i][2];
							{coeff_abs [i][0],coeff_abs [i][1],coeff_abs [i][2]} <= {ccm_abs [3],ccm_abs [4],ccm_abs [5]}; 
							{coeff_sign[i][0],coeff_sign[i][1],coeff_sign[i][2]} <= {ccm_sign[3],ccm_sign[4],ccm_sign[5]};
                         end
                     end	 
             default:;   		
		endcase			 
    end
 end
 
   

end
endgenerate

//2+MULT_LATENCY+1
generate
for(genvar i=0; i<PIXEL_TAP_NUM; i++) begin : GEN_MULT
    for(genvar j=0; j<3; j++) begin : GEN_CH
        multiplier_top_isp #(
			 .DEVICE_VENDOR   	(DEVICE_VENDOR			),
			 .DEVICE_SERIES   	(DEVICE_SERIES			),
			 .WIDTH_IN_A		(DECIMAIL_WIDTH+INTEGER_WIDTH),
			 .WIDTH_IN_B		(PIXEL_WIDTH  			),
			 .LATENCY		 	(MULT_LATENCY 			)
		)
        u_mult(
             .i_clk	 			(i_pixel_clk			),
             .i_clk_en			(o_s_axis_tready		),
             .i_data_a			(coeff_abs[i][j]		),
             .i_data_b			(selected_pixels[i][j]	),
             .o_data_r			(product_abs[i][j]		)
        );
		
         syncroniser_isp #(
            .WIDTH				(3						),
            .SYNC_LATENCY		(MULT_LATENCY			)
        	)
        u_sync_user_mult (
            .i_clk				(i_pixel_clk			),
            .i_in				(coeff_sign[i][j]		),
        	.i_condition		(o_s_axis_tready		),
            .o_out				(r_coeff_sign[i][j]		)
        );		 

        // 存储符号位和缩放后的乘积
        always @ (posedge i_pixel_clk) begin
		       if(o_s_axis_tready)begin 
                 product_sign  [i][j] <= r_coeff_sign[i][j];
                 product_scaled[i][j] <= product_abs [i][j][PIXEL_WIDTH+DECIMAIL_WIDTH+INTEGER_WIDTH-1:DECIMAIL_WIDTH];
               end			
        end
    end
end
endgenerate
 
//2+MULT_LATENCY+1+2
  always @ (posedge i_pixel_clk) begin
	if (i_m_axis_tready) begin
		for (int i=0; i<PIXEL_TAP_NUM; i++) begin
			sum_pos[i] <= (product_sign[i][0] ?  'd0 : product_scaled[i][0]) +
						  (product_sign[i][1] ?  'd0 : product_scaled[i][1]) +
						  (product_sign[i][2] ?  'd0 : product_scaled[i][2]);
						
			sum_neg[i] <= (product_sign[i][0] ? product_scaled[i][0] :  'd0) +
						  (product_sign[i][1] ? product_scaled[i][1] :  'd0) +
						  (product_sign[i][2] ? product_scaled[i][2] :  'd0);
						
			sum_raw[i] <= (sum_pos[i] >= sum_neg[i]) ? 
						  (sum_pos[i]  - sum_neg[i]) :  'd0;
		end
    end
  end
//2+MULT_LATENCY+1+2+1
  always @ (posedge i_pixel_clk) begin
  for (int i=0; i<PIXEL_TAP_NUM; i++) begin 
      	if (i_m_axis_tready) begin 
  			     m_axis_tdata[i] <= (sum_raw[i] > {PIXEL_WIDTH{1'b1}}) ? {PIXEL_WIDTH{1'b1}} : sum_raw[i][PIXEL_WIDTH-1:0];
  		end
  end
  end
  
  
  syncroniser_isp #(
     .WIDTH        (PIXEL_AXIS_USER_WIDTH+1),
  	 .SYNC_LATENCY (2+MULT_LATENCY+1+2+1   )
  )
  u_delay_one_stream
  (	 .i_clk        (i_pixel_clk                         ),
  	 .i_in         ({matrix_3x3_tuser,matrix_3x3_tvalid}),
  	 .i_condition  (i_m_axis_tready                     ),
  	 .o_out        ({m_axis_tuser,m_axis_tvalid}        )
  );
  
  
//EN_MATRIX_OUTPUT = 1: lines above / below corrected with the same pipeline, then the 3x3 window of the corrected pixels
generate
if(EN_MATRIX_OUTPUT) begin : GEN_MATRIX_OUT
    //1: 2x2 blocks inside the window, the line end beat takes the left neighbor of its last pixel
    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                matrix_2x2_ab_tdata[i][0][0] <= matrix_3x3_tdata[i][`M3X3_TC];
                matrix_2x2_ab_tdata[i][0][2] <= matrix_3x3_tdata[i][`M3X3_MC];
                matrix_2x2_ab_tdata[i][1][0] <= matrix_3x3_tdata[i][`M3X3_BC];
                matrix_2x2_ab_tdata[i][1][2] <= matrix_3x3_tdata[i][`M3X3_MC];
                if((i == PIXEL_TAP_NUM-1) && matrix_3x3_tuser[`EOL]) begin
                    matrix_2x2_ab_tdata[i][0][1] <= matrix_3x3_tdata[i][`M3X3_TL];
                    matrix_2x2_ab_tdata[i][0][3] <= matrix_3x3_tdata[i][`M3X3_ML];
                    matrix_2x2_ab_tdata[i][1][1] <= matrix_3x3_tdata[i][`M3X3_BL];
                    matrix_2x2_ab_tdata[i][1][3] <= matrix_3x3_tdata[i][`M3X3_ML];
                end
                else begin
                    matrix_2x2_ab_tdata[i][0][1] <= matrix_3x3_tdata[i][`M3X3_TR];
                    matrix_2x2_ab_tdata[i][0][3] <= matrix_3x3_tdata[i][`M3X3_MR];
                    matrix_2x2_ab_tdata[i][1][1] <= matrix_3x3_tdata[i][`M3X3_BR];
                    matrix_2x2_ab_tdata[i][1][3] <= matrix_3x3_tdata[i][`M3X3_MR];
                end
            end
        end
    end

    //lines above / below have the other row parity than the center line
    always_comb begin
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            for(int r=0;r<2;r++) begin
                ab_pos[i][r] = BAYER_POS(i_bayer_format, ~matrix_2x2_cnt_y[0], (PIXEL_TAP_NUM == 1) ? matrix_2x2_cnt_x[0] : 1'(i));
            end
        end
    end

    //2: R / G / B of the pixel, coefficient line of its color
    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                for(int r=0;r<2;r++) begin
                    case(ab_pos[i][r])
                        2'd0: begin//R
                            selected_pixels_ab[i][r][0] <= matrix_2x2_ab_tdata[i][r][0];
                            selected_pixels_ab[i][r][1] <= (matrix_2x2_ab_tdata[i][r][1] + matrix_2x2_ab_tdata[i][r][2]) >> 1;
                            selected_pixels_ab[i][r][2] <= matrix_2x2_ab_tdata[i][r][3];
                        end
                        2'd1: begin//G on the R line: R horizontal, B vertical
                            selected_pixels_ab[i][r][0] <= matrix_2x2_ab_tdata[i][r][1];
                            selected_pixels_ab[i][r][1] <= matrix_2x2_ab_tdata[i][r][0];
                            selected_pixels_ab[i][r][2] <= matrix_2x2_ab_tdata[i][r][2];
                        end
                        2'd2: begin//G on the B line: R vertical, B horizontal
                            selected_pixels_ab[i][r][0] <= matrix_2x2_ab_tdata[i][r][2];
                            selected_pixels_ab[i][r][1] <= matrix_2x2_ab_tdata[i][r][0];
                            selected_pixels_ab[i][r][2] <= matrix_2x2_ab_tdata[i][r][1];
                        end
                        default: begin//B
                            selected_pixels_ab[i][r][0] <= matrix_2x2_ab_tdata[i][r][3];
                            selected_pixels_ab[i][r][1] <= (matrix_2x2_ab_tdata[i][r][1] + matrix_2x2_ab_tdata[i][r][2]) >> 1;
                            selected_pixels_ab[i][r][2] <= matrix_2x2_ab_tdata[i][r][0];
                        end
                    endcase
                    for(int j=0;j<3;j++) begin
                        coeff_abs_ab [i][r][j] <= ccm_abs [3*CCM_LINE(ab_pos[i][r])+j];
                        coeff_sign_ab[i][r][j] <= ccm_sign[3*CCM_LINE(ab_pos[i][r])+j];
                    end
                end
            end
        end
    end

    //2+MULT_LATENCY
    for(genvar i=0; i<PIXEL_TAP_NUM; i++) begin : GEN_MULT_AB
        for(genvar r=0; r<2; r++) begin : GEN_LINE
            for(genvar j=0; j<3; j++) begin : GEN_CH
                multiplier_top_isp #(
                    .DEVICE_VENDOR  (DEVICE_VENDOR                  ),
                    .DEVICE_SERIES  (DEVICE_SERIES                  ),
                    .WIDTH_IN_A     (DECIMAIL_WIDTH+INTEGER_WIDTH   ),
                    .WIDTH_IN_B     (PIXEL_WIDTH                    ),
                    .LATENCY        (MULT_LATENCY                   )
                ) u_mult (
                    .i_clk          (i_pixel_clk                    ),
                    .i_clk_en       (i_m_axis_tready                ),
                    .i_data_a       (coeff_abs_ab[i][r][j]          ),
                    .i_data_b       (selected_pixels_ab[i][r][j]    ),
                    .o_data_r       (product_abs_ab[i][r][j]        )
                );
            end
            syncroniser_isp #(
                .WIDTH          (3                              ),
                .SYNC_LATENCY   (MULT_LATENCY                   )
            ) u_sync_sign (
                .i_clk          (i_pixel_clk                    ),
                .i_in           (coeff_sign_ab[i][r]            ),
                .i_condition    (i_m_axis_tready                ),
                .o_out          (r_coeff_sign_ab[i][r]          )
            );
        end
    end

    //2+MULT_LATENCY+1
    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            product_sign_ab <= r_coeff_sign_ab;
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                for(int r=0;r<2;r++) begin
                    for(int j=0;j<3;j++) begin
                        product_scaled_ab[i][r][j] <= product_abs_ab[i][r][j][PIXEL_WIDTH+DECIMAIL_WIDTH+INTEGER_WIDTH-1:DECIMAIL_WIDTH];
                    end
                end
            end
        end
    end

    //2+MULT_LATENCY+1+2
    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                for(int r=0;r<2;r++) begin
                    sum_pos_ab[i][r] <= (product_sign_ab[i][r][0] ? 'd0 : product_scaled_ab[i][r][0]) +
                                        (product_sign_ab[i][r][1] ? 'd0 : product_scaled_ab[i][r][1]) +
                                        (product_sign_ab[i][r][2] ? 'd0 : product_scaled_ab[i][r][2]);
                    sum_neg_ab[i][r] <= (product_sign_ab[i][r][0] ? product_scaled_ab[i][r][0] : 'd0) +
                                        (product_sign_ab[i][r][1] ? product_scaled_ab[i][r][1] : 'd0) +
                                        (product_sign_ab[i][r][2] ? product_scaled_ab[i][r][2] : 'd0);
                    sum_raw_ab[i][r] <= (sum_pos_ab[i][r] >= sum_neg_ab[i][r]) ? (sum_pos_ab[i][r] - sum_neg_ab[i][r]) : 'd0;
                end
            end
        end
    end

    //2+MULT_LATENCY+1+2+1: same delay as m_axis_tdata
    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready) begin
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                for(int r=0;r<2;r++) begin
                    m_axis_ab_tdata[i][r] <= (sum_raw_ab[i][r] > {PIXEL_WIDTH{1'b1}}) ? {PIXEL_WIDTH{1'b1}} : sum_raw_ab[i][r][PIXEL_WIDTH-1:0];
                end
            end
        end
    end

    //window: the beat waits for the next beat, as in matrix_3x3_gen
    assign win_step = m_axis_tvalid & i_m_axis_tready;

    always @ (posedge i_pixel_clk) begin
        if(~i_pixel_rst_n)
            win_cur_tvalid <= 1'b0;
        else if(win_step)
            win_cur_tvalid <= 1'b1;
        else if(i_m_axis_tready & win_cur_tuser[`EOL])
            win_cur_tvalid <= 1'b0;
    end

    always @ (posedge i_pixel_clk) begin
        if(win_step) begin
            win_cur_tuser <= m_axis_tuser;
            for(int i=0;i<PIXEL_TAP_NUM;i++) begin
                win_cur_tdata[i] <= {m_axis_ab_tdata[i][1], m_axis_tdata[i], m_axis_ab_tdata[i][0]};
            end
        end
    end

    assign win_tvalid     = win_cur_tvalid & (win_step | win_cur_tuser[`EOL]);
    assign win_tuser      = win_cur_tuser;
    assign win_next_tdata = {m_axis_ab_tdata[0][1], m_axis_tdata[0], m_axis_ab_tdata[0][0]};

    always @ (posedge i_pixel_clk) begin
        if(i_m_axis_tready & win_tvalid)
            win_prev_tdata <= win_cur_tdata[PIXEL_TAP_NUM-1];
    end

    //columns outside the image (line start / end) are don't care
    always_comb begin
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            win_tdata[i] = win_cur_tdata[i][1];
            for(int r=0;r<3;r++) begin
                win_3x3_tdata[i][3*r+1] = win_cur_tdata[i][r];
                if(i == 0)
                    win_3x3_tdata[i][3*r] = win_prev_tdata[r];
                else
                    win_3x3_tdata[i][3*r] = win_cur_tdata[(i == 0) ? 0 : i-1][r];
                if(i == PIXEL_TAP_NUM-1)
                    win_3x3_tdata[i][3*r+2] = win_next_tdata[r];
                else
                    win_3x3_tdata[i][3*r+2] = win_cur_tdata[(i == PIXEL_TAP_NUM-1) ? i : i+1][r];
            end
        end
    end
end
else begin : GEN_NO_MATRIX_OUT
    assign win_step       = 1'b0;
    assign win_next_tdata = '0;
    assign win_tvalid     = m_axis_tvalid;
    assign win_tuser      = m_axis_tuser;
    assign win_tdata      = m_axis_tdata;
    assign win_3x3_tdata  = '0;
    always_comb begin
        ab_pos = '0;
    end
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
     .i_toggle_signal   (i_ccm_en                 ),//
     .i_axis_valid_bac  (win_tvalid               ),//
     .i_axis_tuser_bac  (win_tuser                ),//
     .i_axis_valid_fro  (matrix_3x3_tvalid        ),//
     .i_axis_tuser_fro  (matrix_3x3_tuser         ),//
     .i_axis_ready      (i_m_axis_tready          ),   	 
     .o_toggle_signal   (ccm_en                   ) 
);
 
  always @ (posedge i_pixel_clk) begin 
    for (int i=0; i<PIXEL_TAP_NUM; i++) begin
	if(i_m_axis_tready) begin
			if(ccm_en) begin 
				o_m_axis_tvalid    <= win_tvalid;
				o_m_axis_tdata[i]  <= win_tdata [i];
				o_m_axis_tuser     <= win_tuser|{1'b1,{`CCM_FLAG{1'b0}}};
		    end 
	    else 
            begin
				o_m_axis_tvalid    <= matrix_3x3_tvalid;
				o_m_axis_tdata[i]  <= matrix_3x3_tdata[i][4];
				o_m_axis_tuser     <= matrix_3x3_tuser | {1'b0,{`CCM_FLAG{1'b0}}};    	
		    end 
    end			
    end  
  end
  
  


  //3x3 window out: corrected, or the raw window in bypass
  always @ (posedge i_pixel_clk) begin
      if(i_m_axis_tready) begin
          if(EN_MATRIX_OUTPUT == 0)
              o_m_axis_3x3_tdata <= '0;
          else if(ccm_en)
              o_m_axis_3x3_tdata <= win_3x3_tdata;
          else
              o_m_axis_3x3_tdata <= matrix_3x3_tdata;
      end
  end

  //////////////debug///////////////////

endmodule
