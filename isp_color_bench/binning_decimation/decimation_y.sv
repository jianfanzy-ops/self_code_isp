////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2026/3/18
// Module Name           :       decimation_y
// Tool Versions         :       modelsim 10.4
// Description           :       decimation_y     
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2026/3/18     v1.0     :     File Created,only support mono          zhouyang
module decimation_y #(
     parameter    PIXEL_WIDTH            = 10,
     parameter    PIXEL_TAP_NUM          =  8,  
     parameter    PIXEL_AXIS_USER_WIDTH  =  4, 
	 parameter 	  DECIMATION_NUM		 =  2
	 
)
(
     input  logic                                        					 i_pixel_clk	  , 
     input  logic                                        					 i_pixel_rst_n    , 
	 input  logic [15:0]													 i_y_hegiht		  ,
     input  logic                                        					 i_s_axis_tvalid  , 
     output logic                                        					 o_s_axis_tready  , 
     input  logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0]  					 i_s_axis_tdata   , 
     input  logic [PIXEL_AXIS_USER_WIDTH-1:0]            					 i_s_axis_tuser   , 
     output logic [DECIMATION_NUM-1:0]					 					 o_m_axis_tvalid  , 
     input  logic                                        					 i_m_axis_tready  , 
     output logic [DECIMATION_NUM-1:0][PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0]   o_m_axis_tdata   , 
     output logic [DECIMATION_NUM-1:0][PIXEL_AXIS_USER_WIDTH-1:0]            o_m_axis_tuser     
);

  `include "./../define_isp.sv"
   
   logic [15:0] cnt_y=0;
    
   logic                                       r_s_axis_tvalid=0;
   logic [PIXEL_TAP_NUM-1:0] [PIXEL_WIDTH-1:0] r_s_axis_tdata =0;
   logic [PIXEL_AXIS_USER_WIDTH-1:0]           r_s_axis_tuser =0;
	 
  always @ (posedge i_pixel_clk) begin  
         if(i_m_axis_tready) begin 
			 r_s_axis_tvalid <= i_s_axis_tvalid  ;
			 r_s_axis_tdata  <= i_s_axis_tdata   ;
			 r_s_axis_tuser  <= i_s_axis_tuser   ;
		 end
  end 
	 
  always @ (posedge i_pixel_clk) begin 
         if(i_s_axis_tuser[`SOF] & i_s_axis_tvalid & i_m_axis_tready)	
             cnt_y <= 0; 
	else if(r_s_axis_tuser[`EOL] & r_s_axis_tvalid & i_m_axis_tready)
		     cnt_y <= cnt_y + 1'b1; 
  end 
 

  always @ (posedge i_pixel_clk) begin 
    for(int i=0;i<DECIMATION_NUM;i++)
         if(i_m_axis_tready) begin 
		 
            if(cnt_y[$clog2(DECIMATION_NUM)-1:0] == i) 	
			 o_m_axis_tvalid[i] <= r_s_axis_tvalid;  
		    else  
	         o_m_axis_tvalid[i] <= 1'b0;
			  
			 o_m_axis_tuser[i][`SOF] <= cnt_y[15:$clog2(DECIMATION_NUM)] == 0 && cnt_y[$clog2(DECIMATION_NUM)-1:0] == i && r_s_axis_tuser[`SOL];
			 o_m_axis_tuser[i][`SOL] <= r_s_axis_tuser[`SOL]; 
			 o_m_axis_tuser[i][`EOL] <= r_s_axis_tuser[`EOL]; 
			 o_m_axis_tuser[i][`EOF] <= cnt_y[15:$clog2(DECIMATION_NUM)] == i_y_hegiht[15:$clog2(DECIMATION_NUM)] - 1'b1 && 
										cnt_y[$clog2(DECIMATION_NUM)-1:0] == i && r_s_axis_tuser[`EOL]; 
    
		     o_m_axis_tdata[i] 	 	 <= r_s_axis_tdata;
   end
  end 

 assign o_s_axis_tready = i_m_axis_tready;


//
/*  logic [31:0] cnt_axis_in =0;
 
 always @ (posedge i_pixel_clk) begin
	if(o_m_axis_tvalid & i_m_axis_tready & o_m_axis_tuser[`SOF])
		 cnt_prnu_out <= PIXEL_TAP_NUM;
	else if(o_m_axis_tvalid & i_m_axis_tready)
		 cnt_prnu_out <= cnt_prnu_out + PIXEL_TAP_NUM;
 end  */












endmodule 

			






















