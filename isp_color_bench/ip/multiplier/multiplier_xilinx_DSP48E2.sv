`timescale 1ns / 1ps

module multiplier_xilinx_DSP48E2 #(
    parameter integer A_WIDTH     = 32,
    parameter integer B_WIDTH     = 32,
    parameter integer LATENCY     = 16,
    parameter integer SIGNED_MODE = 0
)(
    input  logic                       i_clk,
    input  logic                       i_ce,
    input  logic [A_WIDTH-1:0]         i_a,
    input  logic [B_WIDTH-1:0]         i_b,
    output logic [A_WIDTH+B_WIDTH-1:0] o_p
);

    //======================================================================
    // Local parameters
    //======================================================================

    localparam integer PRODUCT_WIDTH = A_WIDTH + B_WIDTH;

    // Single DSP48E2:
    // signed   : 27 x 18
    // unsigned : 26 x 17 (leading zero required)
    localparam integer SINGLE_A_MAX = (SIGNED_MODE != 0) ? 27 : 26;
    localparam integer SINGLE_B_MAX = (SIGNED_MODE != 0) ? 18 : 17;

    localparam integer SINGLE_DIRECT_FIT = (A_WIDTH <= SINGLE_A_MAX) && (B_WIDTH <= SINGLE_B_MAX);
    localparam integer SINGLE_SWAP_FIT   = (A_WIDTH <= SINGLE_B_MAX) && (B_WIDTH <= SINGLE_A_MAX);
    localparam integer SINGLE_DSP_MODE   = SINGLE_DIRECT_FIT || SINGLE_SWAP_FIT;
    localparam integer SINGLE_SWAP       = (!SINGLE_DIRECT_FIT) && SINGLE_SWAP_FIT;

    // Wide multiplier uses safe signed DSP operands:
    //
    // X chunk = 26 bits + leading/sign bit -> DSP A[26:0]
    // Y chunk = 17 bits + leading/sign bit -> DSP B[17:0]
    localparam integer X_CHUNK_WIDTH = 26;
    localparam integer Y_CHUNK_WIDTH = 17;

    // Compare both operand orientations and choose the one requiring fewer DSPs.
    localparam integer DIRECT_X_CHUNKS = (A_WIDTH + X_CHUNK_WIDTH - 1) / X_CHUNK_WIDTH;
    localparam integer DIRECT_Y_CHUNKS = (B_WIDTH + Y_CHUNK_WIDTH - 1) / Y_CHUNK_WIDTH;
    localparam integer SWAP_X_CHUNKS   = (B_WIDTH + X_CHUNK_WIDTH - 1) / X_CHUNK_WIDTH;
    localparam integer SWAP_Y_CHUNKS   = (A_WIDTH + Y_CHUNK_WIDTH - 1) / Y_CHUNK_WIDTH;

    localparam integer DIRECT_DSP_COUNT = DIRECT_X_CHUNKS * DIRECT_Y_CHUNKS;
    localparam integer SWAP_DSP_COUNT   = SWAP_X_CHUNKS * SWAP_Y_CHUNKS;
    localparam integer WIDE_SWAP        = (SWAP_DSP_COUNT < DIRECT_DSP_COUNT);

    localparam integer X_WIDTH = WIDE_SWAP ? B_WIDTH : A_WIDTH;
    localparam integer Y_WIDTH = WIDE_SWAP ? A_WIDTH : B_WIDTH;

    localparam integer X_CHUNKS = (X_WIDTH + X_CHUNK_WIDTH - 1) / X_CHUNK_WIDTH;
    localparam integer Y_CHUNKS = (Y_WIDTH + Y_CHUNK_WIDTH - 1) / Y_CHUNK_WIDTH;

    localparam integer X_PAD_WIDTH = X_CHUNKS * X_CHUNK_WIDTH;
    localparam integer Y_PAD_WIDTH = Y_CHUNKS * Y_CHUNK_WIDTH;

    localparam integer WIDE_DSP_COUNT = X_CHUNKS * Y_CHUNKS;
    localparam integer DSP_COUNT      = SINGLE_DSP_MODE ? 1 : WIDE_DSP_COUNT;

    // DSP pipeline.
    localparam integer DSP_AREG = (LATENCY >= 4) ? 2 : (LATENCY >= 3) ? 1 : 0;
    localparam integer DSP_BREG = DSP_AREG;
    localparam integer DSP_MREG = (LATENCY >= 1) ? 1 : 0;
    localparam integer DSP_PREG = (LATENCY >= 2) ? 1 : 0;

    localparam integer DSP_INTERNAL_LATENCY = DSP_AREG + DSP_MREG + DSP_PREG;
    localparam integer EXTRA_LATENCY = (LATENCY > DSP_INTERNAL_LATENCY) ? LATENCY - DSP_INTERNAL_LATENCY : 0;

    // Extra width prevents overflow while accumulating signed partial products.
    localparam integer SUM_WIDTH = PRODUCT_WIDTH + 48;


    //======================================================================
    // Parameter checks
    //======================================================================

    initial begin
        if (A_WIDTH <= 0)
            $error("multiplier_xilinx_DSP48E2: A_WIDTH must be greater than 0");

        if (B_WIDTH <= 0)
            $error("multiplier_xilinx_DSP48E2: B_WIDTH must be greater than 0");

        if (LATENCY < 0)
            $error("multiplier_xilinx_DSP48E2: LATENCY must be >= 0");

        if ((SIGNED_MODE != 0) && (SIGNED_MODE != 1))
            $error("multiplier_xilinx_DSP48E2: SIGNED_MODE must be 0 or 1");
    end


    //======================================================================
    // Core multiplier output
    //======================================================================

    wire [PRODUCT_WIDTH-1:0] core_product;


    //======================================================================
    // Multiplier implementation
    //======================================================================

    generate

        //==================================================================
        // Single DSP48E2
        //
        // Preserve full signed 27 x 18 capability.
        //==================================================================

        if (SINGLE_DSP_MODE) begin : g_single_dsp

            logic signed [26:0] dsp_a_mult;
            logic signed [17:0] dsp_b_mult;

            wire [29:0] dsp_a_port;
            wire [17:0] dsp_b_port;
            wire [47:0] dsp_p;

            if (SINGLE_SWAP == 0) begin : g_no_swap

                if (SIGNED_MODE != 0) begin : g_signed
                    assign dsp_a_mult = $signed(i_a);
                    assign dsp_b_mult = $signed(i_b);
                end
                else begin : g_unsigned
                    assign dsp_a_mult = $signed({1'b0, i_a});
                    assign dsp_b_mult = $signed({1'b0, i_b});
                end

            end
            else begin : g_swap

                if (SIGNED_MODE != 0) begin : g_signed
                    assign dsp_a_mult = $signed(i_b);
                    assign dsp_b_mult = $signed(i_a);
                end
                else begin : g_unsigned
                    assign dsp_a_mult = $signed({1'b0, i_b});
                    assign dsp_b_mult = $signed({1'b0, i_a});
                end

            end

            assign dsp_a_port = {3'b111, dsp_a_mult};
            assign dsp_b_port = dsp_b_mult;

            DSP48E2 #(
                .AMULTSEL       ("A"),
                .A_INPUT        ("DIRECT"),
                .BMULTSEL       ("B"),
                .B_INPUT        ("DIRECT"),
                .PREADDINSEL    ("A"),
                .USE_MULT       ("MULTIPLY"),
                .USE_SIMD       ("ONE48"),
                .ACASCREG       (DSP_AREG),
                .AREG           (DSP_AREG),
                .BCASCREG       (DSP_BREG),
                .BREG           (DSP_BREG),
                .ADREG          (0),
                .ALUMODEREG     (0),
                .CARRYINREG     (0),
                .CARRYINSELREG  (0),
                .CREG           (0),
                .DREG           (0),
                .INMODEREG      (0),
                .MREG           (DSP_MREG),
                .OPMODEREG      (0),
                .PREG           (DSP_PREG)
            )
            u_dsp48e2_mult (
                .ACOUT              (),
                .BCOUT              (),
                .CARRYCASCOUT       (),
                .MULTSIGNOUT        (),
                .PCOUT              (),
                .OVERFLOW           (),
                .PATTERNBDETECT     (),
                .PATTERNDETECT      (),
                .UNDERFLOW          (),
                .CARRYOUT           (),
                .XOROUT             (),
                .P                  (dsp_p),

                .ACIN               (30'b0),
                .BCIN               (18'b0),
                .CARRYCASCIN        (1'b0),
                .MULTSIGNIN         (1'b0),
                .PCIN               (48'b0),

                .ALUMODE            (4'b0000),
                .CARRYINSEL         (3'b000),
                .INMODE             (5'b00000),
                .OPMODE             (9'b000000101),

                .A                  (dsp_a_port),
                .B                  (dsp_b_port),
                .C                  (48'hFFFFFFFFFFFF),
                .D                  (27'h7FFFFFF),
                .CARRYIN            (1'b0),

                .CLK                (i_clk),

                .CEA1               ((DSP_AREG == 2) ? i_ce : 1'b0),
                .CEA2               ((DSP_AREG >= 1) ? i_ce : 1'b0),
                .CEB1               ((DSP_BREG == 2) ? i_ce : 1'b0),
                .CEB2               ((DSP_BREG >= 1) ? i_ce : 1'b0),
                .CEM                ((DSP_MREG != 0) ? i_ce : 1'b0),
                .CEP                ((DSP_PREG != 0) ? i_ce : 1'b0),

                .CEAD               (1'b0),
                .CEALUMODE          (1'b0),
                .CEC                (1'b0),
                .CECARRYIN          (1'b0),
                .CECTRL             (1'b0),
                .CED                (1'b0),
                .CEINMODE           (1'b0),

                .RSTA               (1'b0),
                .RSTALLCARRYIN      (1'b0),
                .RSTALUMODE         (1'b0),
                .RSTB               (1'b0),
                .RSTC               (1'b0),
                .RSTCTRL            (1'b0),
                .RSTD               (1'b0),
                .RSTINMODE          (1'b0),
                .RSTM               (1'b0),
                .RSTP               (1'b0)
            );

            assign core_product = dsp_p[PRODUCT_WIDTH-1:0];

        end


        //==================================================================
        // Wide multiplier
        //
        // Operand decomposition:
        //
        // X = X0 + X1*2^26 + X2*2^52 + ...
        // Y = Y0 + Y1*2^17 + Y2*2^34 + ...
        //
        // X*Y = SUM(Xi * Yj * 2^(26*i + 17*j))
        //
        // Each Xi*Yj is calculated by one DSP48E2.
        //==================================================================

        else begin : g_wide_dsp

            logic [X_WIDTH-1:0] x_operand;
            logic [Y_WIDTH-1:0] y_operand;

            wire [X_PAD_WIDTH-1:0] x_padded;
            wire [Y_PAD_WIDTH-1:0] y_padded;

            wire [47:0] dsp_tile_p [0:X_CHUNKS-1][0:Y_CHUNKS-1];

            logic signed [SUM_WIDTH-1:0] partial_sum_comb;

            integer sum_x;
            integer sum_y;


            //------------------------------------------------------------------
            // Automatically choose operand orientation.
            //------------------------------------------------------------------

            if (WIDE_SWAP == 0) begin : g_no_swap
                always_comb begin
                    x_operand = i_a;
                    y_operand = i_b;
                end
            end
            else begin : g_swap
                always_comb begin
                    x_operand = i_b;
                    y_operand = i_a;
                end
            end


            //------------------------------------------------------------------
            // Sign/zero extend operands to complete chunk boundaries.
            //
            // For signed multiplication only the highest chunk is interpreted
            // as signed. All lower chunks are positive radix digits.
            //------------------------------------------------------------------

            if (SIGNED_MODE != 0) begin : g_signed_pad
                assign x_padded = {{(X_PAD_WIDTH-X_WIDTH){x_operand[X_WIDTH-1]}}, x_operand};
                assign y_padded = {{(Y_PAD_WIDTH-Y_WIDTH){y_operand[Y_WIDTH-1]}}, y_operand};
            end
            else begin : g_unsigned_pad
                assign x_padded = {{(X_PAD_WIDTH-X_WIDTH){1'b0}}, x_operand};
                assign y_padded = {{(Y_PAD_WIDTH-Y_WIDTH){1'b0}}, y_operand};
            end


            //------------------------------------------------------------------
            // DSP48E2 partial-product array.
            //------------------------------------------------------------------

            for (genvar gx = 0; gx < X_CHUNKS; gx = gx + 1) begin : g_x

                wire [X_CHUNK_WIDTH-1:0] x_chunk;

                assign x_chunk = x_padded[gx*X_CHUNK_WIDTH +: X_CHUNK_WIDTH];

                for (genvar gy = 0; gy < Y_CHUNKS; gy = gy + 1) begin : g_y

                    wire [Y_CHUNK_WIDTH-1:0] y_chunk;

                    wire [26:0] dsp_a_mult;
                    wire [17:0] dsp_b_mult;
                    wire [29:0] dsp_a_port;

                    assign y_chunk = y_padded[gy*Y_CHUNK_WIDTH +: Y_CHUNK_WIDTH];


                    //----------------------------------------------------------
                    // Highest chunk is signed when SIGNED_MODE=1.
                    // Other chunks are zero-extended positive values.
                    //----------------------------------------------------------

                    if ((SIGNED_MODE != 0) && (gx == X_CHUNKS-1)) begin : g_x_signed
                        assign dsp_a_mult = {x_chunk[X_CHUNK_WIDTH-1], x_chunk};
                    end
                    else begin : g_x_unsigned
                        assign dsp_a_mult = {1'b0, x_chunk};
                    end

                    if ((SIGNED_MODE != 0) && (gy == Y_CHUNKS-1)) begin : g_y_signed
                        assign dsp_b_mult = {y_chunk[Y_CHUNK_WIDTH-1], y_chunk};
                    end
                    else begin : g_y_unsigned
                        assign dsp_b_mult = {1'b0, y_chunk};
                    end

                    assign dsp_a_port = {3'b111, dsp_a_mult};


                    //----------------------------------------------------------
                    // Partial-product DSP48E2.
                    //----------------------------------------------------------

                    DSP48E2 #(
                        .AMULTSEL       ("A"),
                        .A_INPUT        ("DIRECT"),
                        .BMULTSEL       ("B"),
                        .B_INPUT        ("DIRECT"),
                        .PREADDINSEL    ("A"),
                        .USE_MULT       ("MULTIPLY"),
                        .USE_SIMD       ("ONE48"),
                        .ACASCREG       (DSP_AREG),
                        .AREG           (DSP_AREG),
                        .BCASCREG       (DSP_BREG),
                        .BREG           (DSP_BREG),
                        .ADREG          (0),
                        .ALUMODEREG     (0),
                        .CARRYINREG     (0),
                        .CARRYINSELREG  (0),
                        .CREG           (0),
                        .DREG           (0),
                        .INMODEREG      (0),
                        .MREG           (DSP_MREG),
                        .OPMODEREG      (0),
                        .PREG           (DSP_PREG)
                    )
                    u_dsp48e2_mult (
                        .ACOUT              (),
                        .BCOUT              (),
                        .CARRYCASCOUT       (),
                        .MULTSIGNOUT        (),
                        .PCOUT              (),
                        .OVERFLOW           (),
                        .PATTERNBDETECT     (),
                        .PATTERNDETECT      (),
                        .UNDERFLOW          (),
                        .CARRYOUT           (),
                        .XOROUT             (),
                        .P                  (dsp_tile_p[gx][gy]),

                        .ACIN               (30'b0),
                        .BCIN               (18'b0),
                        .CARRYCASCIN        (1'b0),
                        .MULTSIGNIN         (1'b0),
                        .PCIN               (48'b0),

                        .ALUMODE            (4'b0000),
                        .CARRYINSEL         (3'b000),
                        .INMODE             (5'b00000),
                        .OPMODE             (9'b000000101),

                        .A                  (dsp_a_port),
                        .B                  (dsp_b_mult),
                        .C                  (48'hFFFFFFFFFFFF),
                        .D                  (27'h7FFFFFF),
                        .CARRYIN            (1'b0),

                        .CLK                (i_clk),

                        .CEA1               ((DSP_AREG == 2) ? i_ce : 1'b0),
                        .CEA2               ((DSP_AREG >= 1) ? i_ce : 1'b0),
                        .CEB1               ((DSP_BREG == 2) ? i_ce : 1'b0),
                        .CEB2               ((DSP_BREG >= 1) ? i_ce : 1'b0),
                        .CEM                ((DSP_MREG != 0) ? i_ce : 1'b0),
                        .CEP                ((DSP_PREG != 0) ? i_ce : 1'b0),

                        .CEAD               (1'b0),
                        .CEALUMODE          (1'b0),
                        .CEC                (1'b0),
                        .CECARRYIN          (1'b0),
                        .CECTRL             (1'b0),
                        .CED                (1'b0),
                        .CEINMODE           (1'b0),

                        .RSTA               (1'b0),
                        .RSTALLCARRYIN      (1'b0),
                        .RSTALUMODE         (1'b0),
                        .RSTB               (1'b0),
                        .RSTC               (1'b0),
                        .RSTCTRL            (1'b0),
                        .RSTD               (1'b0),
                        .RSTINMODE          (1'b0),
                        .RSTM               (1'b0),
                        .RSTP               (1'b0)
                    );

                end

            end


            //------------------------------------------------------------------
            // Shift and accumulate partial products.
            //
            // DSP48E2 P is interpreted as signed because every DSP multiplier
            // itself is a two's-complement multiplier.
            //------------------------------------------------------------------

            always_comb begin

                partial_sum_comb = '0;

                for (sum_x = 0; sum_x < X_CHUNKS; sum_x = sum_x + 1) begin
                    for (sum_y = 0; sum_y < Y_CHUNKS; sum_y = sum_y + 1) begin

                        partial_sum_comb = partial_sum_comb +
                            ($signed({
                                {(SUM_WIDTH-48){dsp_tile_p[sum_x][sum_y][47]}},
                                dsp_tile_p[sum_x][sum_y]
                            }) <<< (sum_x*X_CHUNK_WIDTH + sum_y*Y_CHUNK_WIDTH));

                    end
                end

            end

            assign core_product = partial_sum_comb[PRODUCT_WIDTH-1:0];

        end

    endgenerate


    //======================================================================
    // Additional pipeline
    //
    // DSP48E2 internal maximum latency = 4.
    //
    // LATENCY > 4:
    //     add external output registers.
    //
    // All registers use the same i_ce.
    //======================================================================

    generate

        if (EXTRA_LATENCY == 0) begin : g_no_extra_latency

            always_comb begin
                o_p = core_product;
            end

        end
        else begin : g_extra_latency

            logic [PRODUCT_WIDTH-1:0] output_pipe [0:EXTRA_LATENCY-1];

            integer pipe_index;

            always_ff @(posedge i_clk) begin

                if (i_ce) begin

                    output_pipe[0] <= core_product;

                    for (pipe_index = 1; pipe_index < EXTRA_LATENCY; pipe_index = pipe_index + 1)
                        output_pipe[pipe_index] <= output_pipe[pipe_index-1];

                end

            end

            always_comb begin
                o_p = output_pipe[EXTRA_LATENCY-1];
            end

        end

    endgenerate

endmodule
