`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :
// Function              :       per-sequence parameter table in distributed RAM: value table (+ frame table when
//                               EN_FRAME_LUT = 1), one write port, read port A for host readback, read port B for the sequence fetch
// Creat Date            :       2026/12/14
// Module Name           :       param_seq_lut
// Tool Versions         :       modelsim 10.4d
// Description           :       param_seq_lut
// Vresion 1.0           :       File Created

//-------------------- Modification History -----------------------------------
//2026/12/14           v1.0     :     File Created
//2026/12/14           v1.1     :     DATA_WIDTH parameter, frame table built only when EN_FRAME_LUT = 1
//2026/12/14           v1.2     :     IDX_W moved from the parameters to a localparam
//2026/12/14           v1.3     :     IDX_W at least 1 (SEQ_MAX = 1), frame table index from the offset in the frame section
//                                     (was wrong when SEQ_MAX is not a power of 2)

module param_seq_lut #(
    parameter int SEQ_MAX      = 32              ,
    parameter int DATA_WIDTH   = 32              ,//bits per table entry, <= 32
    parameter int EN_FRAME_LUT = 1                //1: value table + frame table 0: value table only
)(
    input  logic                    i_sys_clk        ,
    input  logic                    i_sys_rst_n      ,

    //write port
    input  logic                    i_lut_wr_en      ,
    input  logic [31:0]             i_lut_wr_addr    ,   //byte address (offset)
    input  logic [31:0]             i_lut_wr_din     ,   //low DATA_WIDTH bits are stored

    //read port A : host readback
    input  logic                    i_lut_rd_en_a    ,
    input  logic [31:0]             i_lut_rd_addr_a  ,
    output logic [31:0]             o_lut_rd_dout_a  ,   //DATA_WIDTH bits, zero extended
    output logic                    o_lut_rd_valid_a ,

    //read port B : sequence fetch
    input  logic                    i_lut_rd_en_b    ,
    input  logic [31:0]             i_lut_rd_addr_b  ,
    output logic [DATA_WIDTH-1:0]   o_lut_rd_dout_b  ,
    output logic                    o_lut_rd_valid_b
);

    localparam  IDX_W     = (SEQ_MAX > 1) ? $clog2(SEQ_MAX) : 1;           //table index bits
    localparam  VAL_BYTES = SEQ_MAX * 4;                                   //0x80
    localparam  FRM_BASE  = VAL_BYTES;                                     //0x80
    localparam  LUT_BYTES = (EN_FRAME_LUT != 0) ? FRM_BASE * 2 : VAL_BYTES;//0x100, value table only: 0x80

    wire wr_sel;
    wire ra_sel;
    wire rb_sel;

    wire [31:0]      wr_off;
    wire [31:0]      ra_off;
    wire [31:0]      rb_off;

    wire [IDX_W-1:0] wr_idx;
    wire [IDX_W-1:0] ra_idx;
    wire [IDX_W-1:0] rb_idx;

    //value table
    (* ram_style = "distributed" *)
    logic [DATA_WIDTH-1:0] value_lut [0:SEQ_MAX-1] = '{default: DATA_WIDTH'(100)}; //    value table : SEQ_MAX x DATA_WIDTH    byte addr 0x00 ~ 0x7C
    //frame table, EN_FRAME_LUT = 1 only
    (* ram_style = "distributed" *)
    logic [DATA_WIDTH-1:0] frame_lut [0:SEQ_MAX-1] = '{default: DATA_WIDTH'(1)};   //    frame table : SEQ_MAX x DATA_WIDTH    byte addr 0x80 ~ 0xFC

    generate
        if(DATA_WIDTH > 32) begin : CHK_DATA_WIDTH
            $error("param_seq_lut: DATA_WIDTH = %0d, must be <= 32", DATA_WIDTH);
        end
    endgenerate

    //frame table selected: 0 when EN_FRAME_LUT = 0 (LUT_BYTES = FRM_BASE)
    assign wr_sel = (EN_FRAME_LUT != 0) && (i_lut_wr_addr   >= FRM_BASE) && (i_lut_wr_addr   < LUT_BYTES);
    assign ra_sel = (EN_FRAME_LUT != 0) && (i_lut_rd_addr_a >= FRM_BASE) && (i_lut_rd_addr_a < LUT_BYTES);
    assign rb_sel = (EN_FRAME_LUT != 0) && (i_lut_rd_addr_b >= FRM_BASE) && (i_lut_rd_addr_b < LUT_BYTES);

    //offset in its own table: FRM_BASE has index bits set when SEQ_MAX is not a power of 2
    assign wr_off = wr_sel ? i_lut_wr_addr   - FRM_BASE : i_lut_wr_addr  ;
    assign ra_off = ra_sel ? i_lut_rd_addr_a - FRM_BASE : i_lut_rd_addr_a;
    assign rb_off = rb_sel ? i_lut_rd_addr_b - FRM_BASE : i_lut_rd_addr_b;

    assign wr_idx = wr_off[IDX_W+1:2];
    assign ra_idx = ra_off[IDX_W+1:2];
    assign rb_idx = rb_off[IDX_W+1:2];


    //write port
    always @(posedge i_sys_clk) begin
        if (i_lut_wr_en && (i_lut_wr_addr < LUT_BYTES) && !wr_sel)
            value_lut[wr_idx] <= i_lut_wr_din[DATA_WIDTH-1:0];
    end

    generate
        if(EN_FRAME_LUT != 0) begin : GEN_FRAME_LUT
            always @(posedge i_sys_clk) begin
                if (i_lut_wr_en && wr_sel)
                    frame_lut[wr_idx] <= i_lut_wr_din[DATA_WIDTH-1:0];
            end
        end
    endgenerate

    //read port A : host readback
    always @(posedge i_sys_clk) begin
        if (!i_sys_rst_n) begin
            o_lut_rd_dout_a  <= '0;
            o_lut_rd_valid_a <= 1'b0;
        end
        else begin
            o_lut_rd_valid_a <= i_lut_rd_en_a;
            if (i_lut_rd_en_a) begin
                if      (i_lut_rd_addr_a >= LUT_BYTES) o_lut_rd_dout_a <= '0;
                else if (ra_sel)                       o_lut_rd_dout_a <= 32'(frame_lut[ra_idx]);
                else                                   o_lut_rd_dout_a <= 32'(value_lut[ra_idx]);
            end
        end
    end


    //read port B : sequence fetch
    always @(posedge i_sys_clk) begin
        if (!i_sys_rst_n) begin
            o_lut_rd_dout_b  <= '0;
            o_lut_rd_valid_b <= 1'b0;
        end
        else begin
            o_lut_rd_valid_b <= i_lut_rd_en_b;
            if (i_lut_rd_en_b) begin
                if      (i_lut_rd_addr_b >= LUT_BYTES) o_lut_rd_dout_b <= '0;
                else if (rb_sel)                       o_lut_rd_dout_b <= frame_lut[rb_idx];
                else                                   o_lut_rd_dout_b <= value_lut[rb_idx];
            end
        end
    end

endmodule
