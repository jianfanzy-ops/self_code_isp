////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       zhouyang 
//                       
// Creat Date            :       2025/5/29  
// Module Name           :       axi_req_arbiter
// Tool Versions         :       modelsim 10.4
// Description           :       axi_req_arbiter   
// Vresion 1.0           :       File Created     
//-------------------- Modification History -----------------------------------
//2025/5/29            v1.0     :     File Created                     zhouyang 
module axi_req_arbiter_isp#(
     parameter USER_NUM   = 4,  
     parameter USER_WIDTH = 2  
)
(
  input  logic                                  i_axi_clk           ,
  input  logic                                  i_axi_rst_n         ,
  input  logic [USER_NUM-1:0]                   i_axif_req_start    ,
  input  logic [USER_NUM-1:0][31:0]             i_axif_req_adrs     ,
  input  logic [USER_NUM-1:0][ 7:0]             i_axif_req_len      ,
  input  logic                                  i_start_condition   ,
  output logic [USER_NUM-1:0]                   o_axif_req_done     =0,
  input  logic                                  i_axif_trans_end    ,
  output logic [USER_WIDTH-1:0]                 o_out_user_id       ,
  output logic                                  o_axif_req_start    ,
  output logic [31:0]                           o_axif_req_adrs     ,
  output logic [ 7:0]                           o_axif_req_len        
);

  parameter FIFO_DEPTH = USER_NUM*2 < 8 ? 8 : USER_NUM*2; 

  logic [USER_NUM-1:0] trans_busy = 0;
  
  logic [USER_NUM-1:0]        axif_req_start  =0;
  logic [USER_NUM-1:0][31:0]  axif_req_adrs   =0;
  logic [USER_NUM-1:0][ 7:0]  axif_req_len    =0;
  
  logic [USER_WIDTH-1:0]      out_user_id     =0;
  
  logic                       fifo_full         ;
  logic                       fifo_wr_en      =0;
  logic [32+8+USER_WIDTH-1:0] fifo_wr_data    =0;
  logic [USER_WIDTH-1:0]      fifo_wr_user_id =0;
  
  logic                       fifo_empty        ;
  logic                       fifo_rd_en        ;
  logic [32+8+USER_WIDTH-1:0] fifo_rd_data      ;
  
  always @ (posedge i_axi_clk) begin 
    for(int i=0;i<USER_NUM;i++)begin 
         if(fifo_rd_en)
			 trans_busy[fifo_rd_data[32+8+USER_WIDTH-1-:USER_WIDTH]] <= 1'b1;
    else if(i_axif_trans_end)			 
			 trans_busy[out_user_id] <= 1'b0;
	end		 
  end

  always @ (posedge i_axi_clk) begin 
    for(int i=0;i<USER_NUM;i++)begin 
         if(i_axif_req_start[i]) begin 
			 axif_req_start[i] <= i_axif_req_start[i];
             axif_req_adrs [i] <= i_axif_req_adrs [i];
	         axif_req_len  [i] <= i_axif_req_len  [i];
		 end else if(fifo_wr_en) begin 
			 axif_req_start[fifo_wr_user_id] <= 0;
             axif_req_adrs [fifo_wr_user_id] <= 0;
	         axif_req_len  [fifo_wr_user_id] <= 0;
         end		 
	end		 
  end

  always @ (posedge i_axi_clk) begin 
    for(int i=0;i<USER_NUM;i++)begin 
         o_axif_req_done[out_user_id] <= i_axif_trans_end;
    end
  end

generate if(USER_NUM == 4) begin : USER_NUM4

  always @ (posedge i_axi_clk) begin 
         if(fifo_wr_en) begin 
             fifo_wr_en    	 <= 0;
             fifo_wr_data  	 <= fifo_wr_data   ; 
			 fifo_wr_user_id <= fifo_wr_user_id;
  end else if(~fifo_full && axif_req_start[0]) begin 
             fifo_wr_en    	 <= 1;
             fifo_wr_data  	 <= {0,axif_req_len[0],axif_req_adrs[0]}; 
			 fifo_wr_user_id <= 0;
  end else if(~fifo_full && axif_req_start[1]) begin 	
             fifo_wr_en      <= 1;
             fifo_wr_data    <= {1,axif_req_len[1],axif_req_adrs[1]}; 
			 fifo_wr_user_id <= 1; 
  end else if(~fifo_full && axif_req_start[2]) begin 	 
             fifo_wr_en      <= 1;
             fifo_wr_data    <= {2,axif_req_len[2],axif_req_adrs[2]}; 
			 fifo_wr_user_id <= 2;
  end else if(~fifo_full && axif_req_start[3]) begin 
             fifo_wr_en      <= 1;
             fifo_wr_data    <= {3,axif_req_len[3],axif_req_adrs[3]}; 
			 fifo_wr_user_id <= 3;
  end else begin  
             fifo_wr_en      <= 0;
             fifo_wr_data    <= 0; 
			 fifo_wr_user_id <= fifo_wr_user_id;
  end
  end 


end if(USER_NUM == 2) begin : USER_NUM2

  always @ (posedge i_axi_clk) begin 
         if(fifo_wr_en) begin 
             fifo_wr_en    	 <= 0;
             fifo_wr_data  	 <= fifo_wr_data   ; 
			 fifo_wr_user_id <= fifo_wr_user_id;
  end else if(~fifo_full && axif_req_start[0]) begin 
             fifo_wr_en    	 <= 1;
             fifo_wr_data  	 <= {0,axif_req_len[0],axif_req_adrs[0]}; 
			 fifo_wr_user_id <= 0;
  end else if(~fifo_full && axif_req_start[1]) begin 	
             fifo_wr_en      <= 1;
             fifo_wr_data    <= {1,axif_req_len[1],axif_req_adrs[1]}; 
			 fifo_wr_user_id <= 1; 
  end else begin  
             fifo_wr_en      <= 0;
             fifo_wr_data    <= 0; 
			 fifo_wr_user_id <= fifo_wr_user_id;
  end
  end
 

end else if(USER_NUM == 1) begin : USER_NUM1

  always @ (posedge i_axi_clk) begin 
         if(fifo_wr_en) begin 
             fifo_wr_en    	 <= 0;
             fifo_wr_data  	 <= fifo_wr_data   ; 
			 fifo_wr_user_id <= fifo_wr_user_id;
  end else if(~fifo_full && axif_req_start[0]) begin 
             fifo_wr_en      <= 1;
             fifo_wr_data    <= {0,axif_req_len[0],axif_req_adrs[0]}; 
			 fifo_wr_user_id <= 0;
  end else begin  
             fifo_wr_en      <= 0;
             fifo_wr_data    <= 0; 
			 fifo_wr_user_id <= 0;
  end
  end 
end  
endgenerate
 
 assign o_out_user_id = out_user_id;
 
isp_dc_fifo
# (
     .FIFO_MODE      ("ShowAhead"         ) , //"Normal"; //"ShowAhead"
     .DATA_WIDTH     (32+8+USER_WIDTH     ) ,
     .FIFO_DEPTH     (FIFO_DEPTH          )
)
u_axif_req_fifo
(
     .Reset          (~i_axi_rst_n        ), //System Reset
     .WrClk          (i_axi_clk           ), //(I)Wirte Clock
     .WrEn           (fifo_wr_en          ), //(I)Write Enable
     .WrData         (fifo_wr_data        ), //(I)Write Data
     .WrDNum         (                    ), //(O)Write Data Number In Fifo
     .WrFull         (fifo_full           ), //(O)Write Full
     .RdClk          (i_axi_clk           ), //(I)Read Clock
     .RdEn           (fifo_rd_en          ), //(I)Read Enable
     .RdData         (fifo_rd_data        ), //(O)Read Data
     .DataVal        (                    ), //(O)Data Valid
     .RdDNum         (                    ), //(O)Radd Data Number In Fifo
     .RdEmpty        (fifo_empty          )  //(O)Read FifoEmpty
);	

 
  always @ (posedge i_axi_clk) begin 
		 if(fifo_rd_en)
			 out_user_id <= fifo_rd_data[32+8+USER_WIDTH-1-:USER_WIDTH];
  end
  

  always @ (posedge i_axi_clk) begin 
         if(~i_axi_rst_n)
             fifo_rd_en <= 0;
	else if(fifo_rd_en)
             fifo_rd_en <= 0;	
	else     
	         fifo_rd_en <= i_start_condition && (~fifo_empty) && trans_busy == 0; 
  end
  
  always @ (posedge i_axi_clk) begin 
         if(fifo_rd_en) begin 
			 o_axif_req_start <= 1'b1;
			 o_axif_req_len   <= fifo_rd_data[31+8-:8];
			 o_axif_req_adrs  <= fifo_rd_data[31:0];
	end else begin 
			 o_axif_req_start <= 1'b0;
			 o_axif_req_len   <= o_axif_req_len ;
			 o_axif_req_adrs  <= o_axif_req_adrs;
    end	
  end
 
  
endmodule
