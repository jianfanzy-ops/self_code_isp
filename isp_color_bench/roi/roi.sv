////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2024/4/15
// Module Name           :       roi
// Tool Versions         :       modelsim 10.4
// Description           :       region of interest     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2024/4/15     v1.0     :     File Created                       zhouyang
//2026/12/10    v1.1     :     tuser high bits pass; EOL / EOF also from the input EOL / EOF when the frame is
//                             narrower / shorter than the ROI; an ROI EOL before the input EOL waits for it
//2026/12/10    v1.2     :     the last ROI line end waits for the input EOF, a released beat takes the tuser
//                             high bits (frame status) of the releasing input beat
module roi #(
     parameter    PIXEL_WIDTH            = 10          ,
     parameter    PIXEL_TAP_NUM          = 1         ,  
     parameter    PIXEL_AXIS_USER_WIDTH  = 4          
)
(
     input  logic                                        i_pixel_clk	 ,//    
     input  logic                                        i_pixel_rst_n   ,//
     input  logic [15:0]                                 i_roi_width     ,//
     input  logic [15:0]                                 i_roi_height    ,//
     input  logic [15:0]                                 i_x_offset      ,
     input  logic [15:0]                                 i_y_offset      ,
     input  logic                                        i_s_axis_tvalid ,//
     output logic                                        o_s_axis_tready ,//
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  i_s_axis_tdata  ,//
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            i_s_axis_tuser  ,//
     output logic                                        o_m_axis_tvalid =0,//
     input  logic                                        i_m_axis_tready ,//	
     output logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  o_m_axis_tdata  =0,//
     output logic [PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser  =0//
);

  `include "./../define_isp.sv"

  reg [15:0] cnt_x = 50;
  reg [15:0] cnt_y = 50;
  
  logic [15:0] x_star=0;
  logic [15:0] y_star=0;  
  logic [15:0] x_end=0;
  logic [15:0] y_end=0;

  logic                                       r_s_axis_tvalid;
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] r_s_axis_tdata ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           r_s_axis_tuser ;

  logic                                       in_roi        ;
  logic                                       roi_sol       ;
  logic                                       roi_eol       ;
  logic                                       roi_last_line ;
  logic                                       in_eol        ;
  logic                                       in_eof        ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           roi_tuser     ;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           rel_tuser     ;//held beat on release
  //line end inside the ROI before the input EOL (input EOF on the last ROI line): that beat waits for it
  logic                                       hold_valid = 0;
  logic                                       hold_last  = 0;//held beat ends the last ROI line
  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] hold_tdata = 0;
  logic [PIXEL_AXIS_USER_WIDTH-1:0]           hold_tuser = 0;


  always @ (posedge i_pixel_clk) begin 
       if(`i_pixel_valid &`i_sof)
  	    begin 
             x_star<= i_x_offset;		
             y_star<= i_y_offset;		
             x_end <= i_x_offset + i_roi_width ;
             y_end <= i_y_offset + i_roi_height;			                   
  		end
  end
  
  always @ (posedge i_pixel_clk) begin  
         if(i_m_axis_tready)
	        begin 
			 r_s_axis_tvalid <= i_s_axis_tvalid  ;
			 r_s_axis_tdata  <= i_s_axis_tdata   ;
			 r_s_axis_tuser  <= i_s_axis_tuser   ;
            end
  end

  assign o_s_axis_tready = i_m_axis_tready;
		 
  always @ (posedge i_pixel_clk) begin
         if(i_s_axis_tuser[`SOL] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_x <= 0; 
	else if(r_s_axis_tvalid & i_m_axis_tready)
		     cnt_x <= cnt_x + PIXEL_TAP_NUM;
  end		 
			 
  always @ (posedge i_pixel_clk) begin 
         if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_y <= 0; 
	else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid & i_m_axis_tready)
		     cnt_y <= cnt_y + 1'b1;
  end 

  assign in_roi        = cnt_x >= x_star && cnt_x < x_end && cnt_y >= y_star && cnt_y < y_end;
  assign roi_sol       = cnt_x == x_star;
  assign roi_eol       = cnt_x == x_end - PIXEL_TAP_NUM;
  assign roi_last_line = cnt_y == y_end - 1'b1;
  assign in_eol        = r_s_axis_tuser[`EOL];
  assign in_eof        = r_s_axis_tuser[`EOF];

  //high bits pass, line / frame flags rebuilt: the line ends at the ROI EOL or the input EOL, whichever comes first
  always_comb begin
      roi_tuser       = r_s_axis_tuser;
      roi_tuser[`SOF] = roi_sol & (cnt_y == y_star);
      roi_tuser[`SOL] = roi_sol;
      roi_tuser[`EOL] = roi_eol | in_eol;
      roi_tuser[`EOF] = (roi_eol | in_eol) & (roi_last_line | in_eof);
  end

  //released beat: line flags of the held beat, EOF and high bits (frame status) of the releasing input beat
  always_comb begin
      rel_tuser       = hold_tuser;
      rel_tuser[`EOF] = in_eof;
      for(int b=`EOF+1; b<PIXEL_AXIS_USER_WIDTH; b++) begin
          rel_tuser[b] = r_s_axis_tuser[b];
      end
  end

  always @ (posedge i_pixel_clk) begin
         if(!i_pixel_rst_n) begin
             o_m_axis_tvalid <= 1'b0;
             hold_valid      <= 1'b0;
         end
    else if(i_m_axis_tready) begin
             //held beat leaves at the input EOL (input EOF for the last ROI line), outside the ROI
             if(hold_valid & r_s_axis_tvalid & (hold_last ? in_eof : in_eol)) begin
                 o_m_axis_tvalid      <= 1'b1;
                 o_m_axis_tdata       <= hold_tdata;
                 o_m_axis_tuser       <= rel_tuser;
                 hold_valid           <= 1'b0;
             end
        else if(r_s_axis_tvalid & in_roi & (roi_eol | in_eol) & ~(roi_last_line ? in_eof : in_eol)) begin
                 o_m_axis_tvalid      <= 1'b0;
                 hold_valid           <= 1'b1;
                 hold_last            <= roi_last_line;
                 hold_tdata           <= r_s_axis_tdata;
                 hold_tuser           <= roi_tuser;
             end
        else begin
                 o_m_axis_tvalid      <= r_s_axis_tvalid & in_roi;
                 o_m_axis_tdata       <= r_s_axis_tdata;
                 o_m_axis_tuser       <= roi_tuser;
             end
         end
  end
  
endmodule 





