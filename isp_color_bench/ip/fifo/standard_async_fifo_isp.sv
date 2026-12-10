module standard_async_fifo_isp #(
   parameter                   DATA_WIDTH  = 36,		// Data in/out width
   parameter                   ADDR_WIDTH  = 9 ,
   parameter                   DATA_RD_LATENCY  = 1
)
(	
   input                       rst		,// Asynchronous reset
   // Write port
   input                       wr_clk	,	// Write clock
   input                       wr_en	,	// Write enable
   input [DATA_WIDTH-1:0]      wr_data	,	// Write data
   output                      wr_full	,	// FIFO full flag
   // Read port
   input                       rd_clk	,	// Read clock
   input                       rd_en	,	// Read enable
   output reg [DATA_WIDTH-1:0] rd_data	,	// Read data
   output                      rd_empty		// FIFO empty flag
);
   //------------------------------------------------------------------------------
   //  FIFO-RTL architecture
   //------------------------------------------------------------------------------
   
   
   // Constants ---------------------------------------------------------------
   
   // Auxiliary values
   parameter [ADDR_WIDTH-1:0]  ZEROS = 'd0;
   
   // Types -------------------------------------------------------------------
   
    function logic [ADDR_WIDTH - 1:0] bin2gray;
	    input[ADDR_WIDTH - 1:0] bin;
        reg  [ADDR_WIDTH - 1:0] gray;
    begin
        gray = bin ^ {1'b0, bin[ADDR_WIDTH - 1:1]};
	end	
        return gray;
    endfunction
   
    function logic [ADDR_WIDTH - 1:0] gray2bin;
	    input[ADDR_WIDTH - 1:0] gray;
        reg  [ADDR_WIDTH - 1:0] bin;
    begin
        bin[ADDR_WIDTH - 1] = gray[ADDR_WIDTH - 1];
		for(int i=ADDR_WIDTH - 2; i >= 0;i--)
		bin[i] = gray[i] ^ bin[i+1];
	end	
        return bin;
    endfunction 
   
   
   // Generic memory block
   
   // Signals -----------------------------------------------------------------
   
   // Memory array for dual-port RAM
   reg [DATA_WIDTH-1:0]        ram[0:2**ADDR_WIDTH-1];
   
   // Status flags registers
   reg                         empty;
   reg                         full;
   
   // Read address pointers
   reg [ADDR_WIDTH-1:0]        read_addr;
   reg [ADDR_WIDTH-1:0]        read_addrgray;
   reg [ADDR_WIDTH-1:0]        read_nextgray;
   reg [ADDR_WIDTH-1:0]        read_lastgray;
   
   // Write address pointers
   reg [ADDR_WIDTH-1:0]        write_addr;
   reg [ADDR_WIDTH-1:0]        write_addrgray;
   reg [ADDR_WIDTH-1:0]        write_nextgray;
   
   // Read/write enable
   wire                        read_enable;
   wire                        write_enable;
   
   // Occupation status
   reg [ADDR_WIDTH-1:0]        read_truegray;
   reg [ADDR_WIDTH-1:0]        rag_writesync;
   wire [ADDR_WIDTH-1:0]       ra_writesync;
   reg [ADDR_WIDTH-1:0]        write_addrr;
   reg [ADDR_WIDTH-1:0]        fifostatus;
   
   // Empty/full comparators
   wire [ADDR_WIDTH-1:0]       ecomp;
   wire [ADDR_WIDTH-1:0]       fcomp;
   wire [ADDR_WIDTH:0]         emuxcyo;
   wire [ADDR_WIDTH:0]         fmuxcyo;
   
   // Output ports ------------------------------------------------------------
   
   // Status flags
   assign rd_empty = empty;
   assign wr_full = full;
   
   // Dual-port RAM -----------------------------------------------------------
   
   // Write port
   
   always @(posedge wr_clk)
      begin
         if (write_enable == 1'b1)
            ram[write_addr] <= wr_data;
      end
     
   // FIFO flags --------------------------------------------------------------
   
   // Empty flag
   
   always @(posedge rd_clk or posedge rst)
      if (rst == 1'b1)
         empty <= 1'b1;
      else 
      begin
         if (empty == 1'b1 | rd_en == 1'b1)
            empty <= emuxcyo[ADDR_WIDTH];
      end
   
   // Full flag
   
   always @(posedge wr_clk or posedge rst)
      if (rst == 1'b1)
         full <= 1'b1;
      else 
      begin
         if (full == 1'b1 | wr_en == 1'b1)
            full <= fmuxcyo[ADDR_WIDTH];
      end
   
   // Address pointers --------------------------------------------------------
   
   // Enable reads and writes
   assign read_enable = (rd_en & (~empty));
   assign write_enable = (wr_en & (~full));
   
   // Read pointers
   
   always @(posedge rd_clk or posedge rst)
      if (rst == 1'b1)
      begin
         read_addr <= ZEROS;
         read_nextgray <= {1'b1, ZEROS[ADDR_WIDTH - 2:0]};
         read_addrgray <= {1'b1, ZEROS[ADDR_WIDTH - 2:1], 1'b1};
         read_lastgray <= {1'b1, ZEROS[ADDR_WIDTH - 2:2], 2'b11};
      end
      else 
      begin
         if (read_enable == 1'b1)
         begin
            read_addr <= (read_addr + 1);
            read_nextgray <= bin2gray(read_addr);
            read_addrgray <= read_nextgray;
            read_lastgray <= read_addrgray;
         end
      end

   
   // Write pointers
   
   always @(posedge wr_clk or posedge rst)
      if (rst == 1'b1)
      begin
         write_addr <= ZEROS;
         write_nextgray <= {1'b1, ZEROS[ADDR_WIDTH - 2:0]};
         write_addrgray <= {1'b1, ZEROS[ADDR_WIDTH - 2:1], 1'b1};
      end
      else 
      begin
         if (write_enable == 1'b1)
         begin
            write_addr <= (write_addr + 1);
            write_nextgray <= bin2gray(write_addr);
            write_addrgray <= write_nextgray;
         end
      end

   
   // Occupation status -------------------------------------------------------
   
   // Read clock domain
   
   always @(posedge rd_clk or posedge rst)
      if (rst == 1'b1)
         read_truegray <= ZEROS;
      else 
         read_truegray <= bin2gray(read_addr);

   // Write clock domain
   
   always @(posedge wr_clk or posedge rst)
      if (rst == 1'b1)
      begin
         rag_writesync <= ZEROS;
         write_addrr <= ZEROS;
         fifostatus <= ZEROS;
      end
      else 
      begin
         rag_writesync <= read_truegray;
         write_addrr <= write_addr;
         fifostatus <= (write_addrr - ra_writesync);
      end

   
   // Gray code to binary conversion
   assign ra_writesync = gray2bin(rag_writesync);
   
   // Empty and full detection ------------------------------------------------
   
   // Gated empty status
   assign emuxcyo[0] = 1'b1;
   generate
      begin : A
         genvar                      i;
         for (i = 0; i <= ADDR_WIDTH - 1; i = i + 1)
         begin : EMPTY_STATUS_GEN
            assign ecomp[i] = ((~(write_addrgray[i] ^ read_addrgray[i])) & empty) | ((~(write_addrgray[i] ^ read_nextgray[i])) & (~empty));
            assign emuxcyo[i + 1] = emuxcyo[i] & ecomp[i];
         end
      end
   endgenerate
   
   // Gated full status
   assign fmuxcyo[0] = 1'b1;
   generate
      begin : B
         genvar                      i;
         for (i = 0; i <= ADDR_WIDTH - 1; i = i + 1)
         begin : FULL_STATUS_GEN
            assign fcomp[i] = ((~(read_lastgray[i] ^ write_addrgray[i])) & full) | ((~(read_lastgray[i] ^ write_nextgray[i])) & (~full));
            assign fmuxcyo[i + 1] = fmuxcyo[i] & fcomp[i];
         end
      end
   endgenerate
   
   
   
   
  reg [DATA_RD_LATENCY-1:0][DATA_WIDTH - 1 : 0] dout=0;
   
   
   // Read port
   
   always @(posedge rd_clk)
      begin
         if (read_enable == 1'b1)
            dout[0] <= ram[read_addr];
      end
  
generate if(DATA_RD_LATENCY > 1)
    always @ (posedge rd_clk)
           begin 
           for(int i=1;i<DATA_RD_LATENCY;i++)
	           dout[i] <= dout[i-1]; 
           end
endgenerate 
   
   
  assign 	 rd_data = dout[DATA_RD_LATENCY-1];
 
   
   
   
   
   
   
   
   
   
   
endmodule

