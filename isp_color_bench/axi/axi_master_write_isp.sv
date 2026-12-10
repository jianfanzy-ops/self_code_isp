module axi_master_write_isp#(
  parameter AXI_DATA_WIDTH          =  256
)
(
  input           ARESETN,
  input           ACLK,

  output [3:0]  M_AXI_AWID,
  output [31:0] M_AXI_AWADDR,
  output [7:0]  M_AXI_AWLEN,    // Burst Length: 0-255
  output [2:0]  M_AXI_AWSIZE,   // Burst Size: Fixed 2'b011
  output [1:0]  M_AXI_AWBURST,  // Burst Type: Fixed 2'b01(Incremental Burst)
  output        M_AXI_AWLOCK,   // Lock: Fixed 2'b00
  output [3:0]  M_AXI_AWCACHE,  // Cache: Fiex 2'b0011
  output [2:0]  M_AXI_AWPROT,   // Protect: Fixed 2'b000
  output [3:0]  M_AXI_AWQOS,    // QoS: Fixed 2'b0000
  output [0:0]  M_AXI_AWUSER,   // User: Fixed 32'd0
  output        M_AXI_AWVALID,
  input         M_AXI_AWREADY,

  // Master Write Data
  output [AXI_DATA_WIDTH-1:0] M_AXI_WDATA,
  output [AXI_DATA_WIDTH/8-1:0]  M_AXI_WSTRB,
  output        M_AXI_WLAST,
  output [0:0]  M_AXI_WUSER,
  output        M_AXI_WVALID,
  input         M_AXI_WREADY,
  
  // Master Write Response
  input [0:0]   M_AXI_BID,
  input [1:0]   M_AXI_BRESP,
  input [0:0]   M_AXI_BUSER,
  input         M_AXI_BVALID,
  output        M_AXI_BREADY,
  
  input          			WR_START,
  input [31:0]   			WR_ADRS,
  input [7:0]   			WR_LEN, 
  output         			WR_FIFO_RE,
  input          			WR_FIFO_EMPTY,
  input [AXI_DATA_WIDTH-1:0]  	WR_FIFO_DATA,
  output        			WR_DONE
);

  localparam S_WR_IDLE  = 3'd0;
  localparam S_WA_WAIT  = 3'd1;
  localparam S_WA_START = 3'd2;
  localparam S_WD_WAIT  = 3'd3;
  localparam S_WD_PROC  = 3'd4;
  localparam S_WR_WAIT  = 3'd5;
  localparam S_WR_DONE  = 3'd6;
  
  reg [2:0]   wr_state;
  reg [31:0]  reg_wr_adrs;
  reg         reg_awvalid;
  reg [7:0]   reg_w_len;


assign WR_DONE = (wr_state == S_WR_DONE);
assign WR_FIFO_RE  = (M_AXI_WVALID & M_AXI_WREADY );


  always @(posedge ACLK or negedge ARESETN) begin
    if(!ARESETN) begin
      wr_state            <= S_WR_IDLE;
      reg_wr_adrs[31:0]   <= 32'd0;
      reg_awvalid         <= 1'b0;
      reg_w_len[7:0]      <= 8'd0;
  end else begin
      case(wr_state)
        S_WR_IDLE: begin
          if(WR_START) begin
            wr_state          <= S_WA_WAIT;
            reg_wr_adrs[31:0] <= WR_ADRS[31:0];
          end
          reg_awvalid         <= 1'b0;
          reg_w_len[7:0]      <= 8'd0;
        end
        S_WA_WAIT: begin//写地址等待
          wr_state          <= S_WA_START;//等待一个周期
        end
        S_WA_START: begin
          wr_state            <= S_WD_WAIT;//写数据等待
          reg_awvalid         <= 1'b1;  
        end
        S_WD_WAIT: begin
          if(M_AXI_AWREADY) begin//等待写地址就绪
            wr_state        <= S_WD_PROC;
            reg_w_len       <= WR_LEN;
            reg_awvalid     <= 1'b0;
          end
        end
        S_WD_PROC: begin//等待AXI写数据就绪信号
          if(M_AXI_WREADY) begin//拉高了就可以输出fifo如使能信号开始读
            if(reg_w_len[7:0] == 8'd0 && M_AXI_WVALID) begin
              wr_state        <= S_WR_WAIT;
            end else if(M_AXI_WVALID)begin
              reg_w_len[7:0]  <= reg_w_len[7:0] -8'd1;
            end
          end
        end
        S_WR_WAIT: begin//等待写的AXI应答信号
          if(M_AXI_BVALID) begin//拉高表示写成功，然后状态机完成一次突发传输
              wr_state          <= S_WR_DONE;
          end
        end
        S_WR_DONE: begin
            wr_state <= S_WR_IDLE;
          end
        
        default: begin
          wr_state <= S_WR_IDLE;
        end
      endcase
      end
  end
   
  assign M_AXI_AWID         = 4'b0000;
  assign M_AXI_AWADDR[31:0] = reg_wr_adrs[31:0];
  assign M_AXI_AWLEN[7:0]   = WR_LEN;//一次突发传输数据个数
  assign M_AXI_AWSIZE[2:0]  = $clog2(AXI_DATA_WIDTH/8);//表示AXI总线每个数据宽度是16字节
  assign M_AXI_AWBURST[1:0] = 2'b01;
  assign M_AXI_AWLOCK       = 1'b0;
  assign M_AXI_AWCACHE[3:0] = 4'b0010;
  assign M_AXI_AWPROT[2:0]  = 3'b000;
  assign M_AXI_AWQOS[3:0]   = 4'b0000;
  assign M_AXI_AWUSER[0]    = 'b1;
  assign M_AXI_AWVALID      = reg_awvalid;
  assign M_AXI_WDATA[AXI_DATA_WIDTH-1:0]  = WR_FIFO_DATA[AXI_DATA_WIDTH-1:0];
  assign M_AXI_WSTRB        = {AXI_DATA_WIDTH{1'b1}};
  assign M_AXI_WLAST        =(reg_w_len[7:0] == 8'd0)?'b1:'b0;
  assign M_AXI_WUSER        = 1;
  assign M_AXI_WVALID       = wr_state == S_WD_PROC && (~WR_FIFO_EMPTY);
  assign M_AXI_BREADY       = M_AXI_BVALID;//这个信号是告诉AXI我收到你的应答
endmodule

