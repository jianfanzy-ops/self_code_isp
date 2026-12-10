`timescale 1ns / 1ps
////////////////////////////////////////////////////////////////////////////
// Function              :       testbench of multiplier_xilinx_DSP48E2: 8 checkers, widths / latency / signed,
//                               continuous, stalled and random CE. Inputs are driven and every check is done
//                               on the rising edge. glbl is instantiated here for the DSP48E2 model (glbl.GSR).
// Module Name           :       tb_multiplier_xilinx_DSP48E2
// Tool Versions         :       questa 2024.1
//-------------------- Modification History -----------------------------------
//2026/12/10           v1.1     :     rising edge only (was falling edge + #1), glbl instance added

module tb_multiplier_xilinx_DSP48E2;

    localparam time CLK_PERIOD = 10ns;
    localparam integer CHECKER_NUM = 8;

    logic clk;

    logic [CHECKER_NUM-1:0] checker_fail;
    logic [CHECKER_NUM-1:0] checker_done;


    //==========================================================================
    // glbl of the Xilinx unisims: the DSP48E2 model finds glbl.GSR here
    //==========================================================================

    glbl glbl ();


    //==========================================================================
    // Clock
    //==========================================================================

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;


    //==========================================================================
    // Checker 0
    //
    // Single DSP regression
    // 16 x 16 unsigned
    // LATENCY = 0
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (16),
        .B_WIDTH        (16),
        .LATENCY        (0),
        .SIGNED_MODE    (0),
        .RANDOM_COUNT   (200),
        .NAME           ("U16x16_L0")
    )
    u_checker_0 (
        .i_clk          (clk),
        .o_fail         (checker_fail[0]),
        .o_done         (checker_done[0])
    );


    //==========================================================================
    // Checker 1
    //
    // Wide multiplier
    // 32 x 32 unsigned
    // LATENCY = 1
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (32),
        .B_WIDTH        (32),
        .LATENCY        (1),
        .SIGNED_MODE    (0),
        .RANDOM_COUNT   (200),
        .NAME           ("U32x32_L1")
    )
    u_checker_1 (
        .i_clk          (clk),
        .o_fail         (checker_fail[1]),
        .o_done         (checker_done[1])
    );


    //==========================================================================
    // Checker 2
    //
    // Wide signed multiplier
    // 32 x 32 signed
    // LATENCY = 2
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (32),
        .B_WIDTH        (32),
        .LATENCY        (2),
        .SIGNED_MODE    (1),
        .RANDOM_COUNT   (200),
        .NAME           ("S32x32_L2")
    )
    u_checker_2 (
        .i_clk          (clk),
        .o_fail         (checker_fail[2]),
        .o_done         (checker_done[2])
    );


    //==========================================================================
    // Checker 3
    //
    // 40 x 18 causes automatic operand orientation optimization.
    //
    // Direct:
    //      ceil(40/26) * ceil(18/17)
    //      = 2 * 2
    //      = 4 DSP
    //
    // Swap:
    //      ceil(18/26) * ceil(40/17)
    //      = 1 * 3
    //      = 3 DSP
    //
    // DUT should automatically select swap.
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (40),
        .B_WIDTH        (18),
        .LATENCY        (3),
        .SIGNED_MODE    (0),
        .RANDOM_COUNT   (200),
        .NAME           ("U40x18_L3")
    )
    u_checker_3 (
        .i_clk          (clk),
        .o_fail         (checker_fail[3]),
        .o_done         (checker_done[3])
    );


    //==========================================================================
    // Checker 4
    //
    // Wide signed multiplier
    // LATENCY = 4
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (48),
        .B_WIDTH        (24),
        .LATENCY        (4),
        .SIGNED_MODE    (1),
        .RANDOM_COUNT   (200),
        .NAME           ("S48x24_L4")
    )
    u_checker_4 (
        .i_clk          (clk),
        .o_fail         (checker_fail[4]),
        .o_done         (checker_done[4])
    );


    //==========================================================================
    // Checker 5
    //
    // 64 x 64 unsigned
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (64),
        .B_WIDTH        (64),
        .LATENCY        (4),
        .SIGNED_MODE    (0),
        .RANDOM_COUNT   (200),
        .NAME           ("U64x64_L4")
    )
    u_checker_5 (
        .i_clk          (clk),
        .o_fail         (checker_fail[5]),
        .o_done         (checker_done[5])
    );


    //==========================================================================
    // Checker 6
    //
    // 64 x 64 signed
    // LATENCY > DSP internal maximum
    //
    // DSP internal = 4
    // Extra pipeline = 2
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (64),
        .B_WIDTH        (64),
        .LATENCY        (6),
        .SIGNED_MODE    (1),
        .RANDOM_COUNT   (200),
        .NAME           ("S64x64_L6")
    )
    u_checker_6 (
        .i_clk          (clk),
        .o_fail         (checker_fail[6]),
        .o_done         (checker_done[6])
    );


    //==========================================================================
    // Checker 7
    //
    // Single DSP signed maximum-width regression:
    //
    // DSP48E2 signed multiplier = 27 x 18
    //==========================================================================

    multiplier_checker #(
        .A_WIDTH        (27),
        .B_WIDTH        (18),
        .LATENCY        (4),
        .SIGNED_MODE    (1),
        .RANDOM_COUNT   (200),
        .NAME           ("S27x18_L4")
    )
    u_checker_7 (
        .i_clk          (clk),
        .o_fail         (checker_fail[7]),
        .o_done         (checker_done[7])
    );


    //==========================================================================
    // Final result
    //==========================================================================

    initial begin

        wait (&checker_done);

        @(posedge clk);

        $display("");
        $display("======================================================================");
        $display("                         FINAL RESULT");
        $display("======================================================================");

        if (|checker_fail) begin

            $display("TEST FAILED");
            $display("");
            $display("checker_fail = %b", checker_fail);

            if (checker_fail[0]) $display("FAIL : U16x16_L0");
            if (checker_fail[1]) $display("FAIL : U32x32_L1");
            if (checker_fail[2]) $display("FAIL : S32x32_L2");
            if (checker_fail[3]) $display("FAIL : U40x18_L3");
            if (checker_fail[4]) $display("FAIL : S48x24_L4");
            if (checker_fail[5]) $display("FAIL : U64x64_L4");
            if (checker_fail[6]) $display("FAIL : S64x64_L6");
            if (checker_fail[7]) $display("FAIL : S27x18_L4");

            $display("======================================================================");

            $fatal(1);

        end
        else begin

            $display("TEST PASS");
            $display("");
            $display("All DSP48E2 multiplier tests passed.");
            $display("======================================================================");

            $finish;

        end

    end


    //==========================================================================
    // Timeout
    //==========================================================================

    initial begin

        #100us;

        $display("");
        $display("======================================================================");
        $display("ERROR: SIMULATION TIMEOUT");
        $display("checker_done = %b", checker_done);
        $display("======================================================================");

        $fatal(1);

    end

endmodule



//==============================================================================
// Generic checker
//
// Rising edge only:
//   - drive_data waits for a rising edge and changes ce / a / b with nonblocking
//     assignments, the DUT samples them at the next rising edge
//   - the scoreboard runs at the rising edge and reads the values before that edge:
//     ce / a / b that the DUT samples now, and dut_p of the previous edge
//==============================================================================

module multiplier_checker #(
    parameter integer A_WIDTH      = 32,
    parameter integer B_WIDTH      = 32,
    parameter integer LATENCY      = 4,
    parameter integer SIGNED_MODE  = 0,
    parameter integer RANDOM_COUNT = 200,
    parameter string  NAME         = "MULT"
)(
    input  logic i_clk,
    output logic o_fail,
    output logic o_done
);

    localparam integer PRODUCT_WIDTH = A_WIDTH + B_WIDTH;
    localparam integer PIPE_DEPTH    = (LATENCY > 0) ? LATENCY : 1;
    localparam integer GSR_CYCLES    = 20;//unit: clocks, glbl.GSR is active for about 100 ns


    //==========================================================================
    // DUT signals
    //==========================================================================

    logic                       ce;
    logic [A_WIDTH-1:0]         a;
    logic [B_WIDTH-1:0]         b;
    logic [PRODUCT_WIDTH-1:0]   dut_p;


    //==========================================================================
    // DUT
    //==========================================================================

    multiplier_xilinx_DSP48E2 #(
        .A_WIDTH        (A_WIDTH),
        .B_WIDTH        (B_WIDTH),
        .LATENCY        (LATENCY),
        .SIGNED_MODE    (SIGNED_MODE)
    )
    u_dut (
        .i_clk          (i_clk),
        .i_ce           (ce),
        .i_a            (a),
        .i_b            (b),
        .o_p            (dut_p)
    );


    //==========================================================================
    // Checker state
    //==========================================================================

    logic                           check_enable;

    logic [PRODUCT_WIDTH-1:0]       expected_pipe [0:PIPE_DEPTH-1];
    logic [PIPE_DEPTH-1:0]          valid_pipe;

    logic [PRODUCT_WIDTH-1:0]       previous_output;      //dut_p read at the previous edge
    logic                           previous_output_valid;
    logic                           previous_ce;          //ce sampled at the previous edge

    integer                         error_count;
    integer                         ce_count;
    integer                         pipe_index;
    integer                         test_index;


    //==========================================================================
    // Full-width reference multiplication
    //
    // Do not use longint here because DUT supports widths > 64 bit.
    //
    // Both operands are first extended to PRODUCT_WIDTH.
    // Therefore the reference multiplication does not lose upper bits.
    //==========================================================================

    function automatic logic [PRODUCT_WIDTH-1:0] calc_product(
        input logic [A_WIDTH-1:0] a_value,
        input logic [B_WIDTH-1:0] b_value
    );

        logic [PRODUCT_WIDTH-1:0]        unsigned_a;
        logic [PRODUCT_WIDTH-1:0]        unsigned_b;

        logic signed [PRODUCT_WIDTH-1:0] signed_a;
        logic signed [PRODUCT_WIDTH-1:0] signed_b;

        begin

            unsigned_a = {{B_WIDTH{1'b0}}, a_value};
            unsigned_b = {{A_WIDTH{1'b0}}, b_value};

            signed_a = $signed({{B_WIDTH{a_value[A_WIDTH-1]}}, a_value});
            signed_b = $signed({{A_WIDTH{b_value[B_WIDTH-1]}}, b_value});

            if (SIGNED_MODE != 0)
                calc_product = signed_a * signed_b;
            else
                calc_product = unsigned_a * unsigned_b;

        end

    endfunction


    //==========================================================================
    // Random A
    //
    // Generate bit-by-bit so widths above 32/64 are also supported.
    //==========================================================================

    function automatic logic [A_WIDTH-1:0] random_a();

        integer bit_index;

        begin

            for (bit_index = 0; bit_index < A_WIDTH; bit_index = bit_index + 1)
                random_a[bit_index] = $urandom_range(0, 1);

        end

    endfunction


    //==========================================================================
    // Random B
    //==========================================================================

    function automatic logic [B_WIDTH-1:0] random_b();

        integer bit_index;

        begin

            for (bit_index = 0; bit_index < B_WIDTH; bit_index = bit_index + 1)
                random_b[bit_index] = $urandom_range(0, 1);

        end

    endfunction


    //==========================================================================
    // Drive data
    //
    // Inputs change right after a rising edge (nonblocking),
    // DUT and scoreboard sample them at the next rising edge.
    //==========================================================================

    task automatic drive_data(
        input logic                     ce_value,
        input logic [A_WIDTH-1:0]       a_value,
        input logic [B_WIDTH-1:0]       b_value
    );

        begin

            @(posedge i_clk);

            ce <= ce_value;
            a  <= a_value;
            b  <= b_value;

        end

    endtask


    //==========================================================================
    // Initial checker state
    //==========================================================================

    initial begin

        ce                    = 1'b0;
        a                     = '0;
        b                     = '0;

        o_fail                = 1'b0;
        o_done                = 1'b0;

        check_enable          = 1'b0;

        error_count           = 0;
        ce_count              = 0;

        valid_pipe            = '0;

        previous_output       = '0;
        previous_output_valid = 1'b0;
        previous_ce           = 1'b0;

        for (pipe_index = 0; pipe_index < PIPE_DEPTH; pipe_index = pipe_index + 1)
            expected_pipe[pipe_index] = '0;


        //======================================================================
        // Wait for Xilinx glbl.GSR startup period.
        //
        // glbl normally keeps GSR active for approximately 100 ns.
        // DUT itself has no user reset.
        //======================================================================

        repeat (GSR_CYCLES) @(posedge i_clk);

        check_enable <= 1'b1;


        //======================================================================
        // Initialize pipeline with known values
        //
        // LATENCY + 2 CE cycles guarantee that the registered datapath
        // contains known data.
        //======================================================================

        $display("");
        $display("[%0t] %-16s : START", $time, NAME);

        repeat (LATENCY + 2)
            drive_data(1'b1, '0, '0);


        //======================================================================
        // Basic unsigned-compatible values
        //======================================================================

        drive_data(1'b1, '0, '0);

        drive_data(
            1'b1,
            {{(A_WIDTH-1){1'b0}}, 1'b1},
            {{(B_WIDTH-1){1'b0}}, 1'b1}
        );

        drive_data(
            1'b1,
            {{(A_WIDTH-2){1'b0}}, 2'b10},
            {{(B_WIDTH-2){1'b0}}, 2'b11}
        );

        drive_data(1'b1, '1, '1);


        //======================================================================
        // Signed corner cases
        //
        // These are also legal unsigned vectors.
        //======================================================================

        // -1 x 1
        drive_data(
            1'b1,
            '1,
            {{(B_WIDTH-1){1'b0}}, 1'b1}
        );


        // minimum signed A x 1
        drive_data(
            1'b1,
            {1'b1, {(A_WIDTH-1){1'b0}}},
            {{(B_WIDTH-1){1'b0}}, 1'b1}
        );


        // maximum signed A x maximum signed B
        drive_data(
            1'b1,
            {1'b0, {(A_WIDTH-1){1'b1}}},
            {1'b0, {(B_WIDTH-1){1'b1}}}
        );


        // minimum signed x minimum signed
        drive_data(
            1'b1,
            {1'b1, {(A_WIDTH-1){1'b0}}},
            {1'b1, {(B_WIDTH-1){1'b0}}}
        );


        // -1 x -1
        drive_data(1'b1, '1, '1);


        //======================================================================
        // Continuous CE
        //======================================================================

        for (test_index = 0; test_index < RANDOM_COUNT; test_index = test_index + 1)
            drive_data(1'b1, random_a(), random_b());


        //======================================================================
        // CE = 0
        //
        // LATENCY > 0:
        //     output must hold.
        //
        // LATENCY = 0:
        //     output remains combinational.
        //======================================================================

        for (test_index = 0; test_index < 20; test_index = test_index + 1)
            drive_data(1'b0, random_a(), random_b());


        //======================================================================
        // Resume
        //======================================================================

        for (test_index = 0; test_index < 30; test_index = test_index + 1)
            drive_data(1'b1, random_a(), random_b());


        //======================================================================
        // Alternating CE
        //======================================================================

        for (test_index = 0; test_index < 60; test_index = test_index + 1)
            drive_data(test_index[0], random_a(), random_b());


        //======================================================================
        // Explicit non-continuous CE
        //
        // CE:
        //
        // 1 0 0 1 0 1 1 0 0 0 1 0 1 1
        //======================================================================

        drive_data(1'b1, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());

        drive_data(1'b1, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());

        drive_data(1'b1, random_a(), random_b());
        drive_data(1'b1, random_a(), random_b());

        drive_data(1'b0, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());

        drive_data(1'b1, random_a(), random_b());
        drive_data(1'b0, random_a(), random_b());

        drive_data(1'b1, random_a(), random_b());
        drive_data(1'b1, random_a(), random_b());


        //======================================================================
        // Random CE
        //
        // Approximately 60% CE=1.
        //======================================================================

        for (test_index = 0; test_index < RANDOM_COUNT; test_index = test_index + 1)
            drive_data(($urandom_range(0, 99) < 60), random_a(), random_b());


        //======================================================================
        // Long stall
        //======================================================================

        for (test_index = 0; test_index < 50; test_index = test_index + 1)
            drive_data(1'b0, random_a(), random_b());


        //======================================================================
        // Resume after long stall
        //======================================================================

        for (test_index = 0; test_index < 30; test_index = test_index + 1)
            drive_data(1'b1, random_a(), random_b());


        //======================================================================
        // Flush, then two edges so that the last output has been compared
        //======================================================================

        repeat (LATENCY + 4)
            drive_data(1'b1, '0, '0);

        repeat (2) @(posedge i_clk);


        //======================================================================
        // Result
        //======================================================================

        if (error_count == 0) begin

            $display(
                "[%0t] %-16s : PASS A=%0d B=%0d LATENCY=%0d SIGNED=%0d CE_COUNT=%0d",
                $time,
                NAME,
                A_WIDTH,
                B_WIDTH,
                LATENCY,
                SIGNED_MODE,
                ce_count
            );

        end
        else begin

            $display(
                "[%0t] %-16s : FAIL A=%0d B=%0d LATENCY=%0d SIGNED=%0d ERRORS=%0d",
                $time,
                NAME,
                A_WIDTH,
                B_WIDTH,
                LATENCY,
                SIGNED_MODE,
                error_count
            );

        end

        o_done = 1'b1;

    end


    //==========================================================================
    // Scoreboard, at the rising edge
    //==========================================================================

    generate

        //======================================================================
        // LATENCY = 0
        //
        // Pure combinational multiplier, CE has no effect:
        // dut_p before the edge belongs to a / b before the edge.
        //======================================================================

        if (LATENCY == 0) begin : g_check_latency_0

            logic [PRODUCT_WIDTH-1:0] expected_product;

            always @(posedge i_clk) begin

                if (check_enable) begin

                    expected_product = calc_product(a, b);

                    if (dut_p !== expected_product) begin

                        o_fail = 1'b1;
                        error_count = error_count + 1;

                        $display(
                            "[%0t] ERROR %-16s LAT=0 CE=%0d A=%h B=%h EXPECT=%h ACTUAL=%h",
                            $time,
                            NAME,
                            ce,
                            a,
                            b,
                            expected_product,
                            dut_p
                        );

                    end

                end

            end

        end


        //======================================================================
        // LATENCY > 0
        //
        // dut_p before this edge is the output of the previous edge, so it is
        // compared with the reference pipeline before it advances at this edge.
        //======================================================================

        else begin : g_check_latency_n

            always @(posedge i_clk) begin

                if (check_enable) begin


                    //----------------------------------------------------------
                    // Compare the output of the previous edge.
                    //----------------------------------------------------------

                    if (valid_pipe[PIPE_DEPTH-1]) begin

                        if (dut_p !== expected_pipe[PIPE_DEPTH-1]) begin

                            o_fail = 1'b1;
                            error_count = error_count + 1;

                            $display(
                                "[%0t] ERROR %-16s LAT=%0d CE_COUNT=%0d EXPECT=%h ACTUAL=%h",
                                $time,
                                NAME,
                                LATENCY,
                                ce_count,
                                expected_pipe[PIPE_DEPTH-1],
                                dut_p
                            );

                        end

                    end


                    //----------------------------------------------------------
                    // CE=0 at the previous edge must have frozen the output.
                    //----------------------------------------------------------

                    if (!previous_ce && previous_output_valid) begin

                        if (dut_p !== previous_output) begin

                            o_fail = 1'b1;
                            error_count = error_count + 1;

                            $display(
                                "[%0t] ERROR %-16s CE=0 OUTPUT CHANGED OLD=%h NEW=%h",
                                $time,
                                NAME,
                                previous_output,
                                dut_p
                            );

                        end

                    end


                    //----------------------------------------------------------
                    // Remember output and CE of this edge.
                    //----------------------------------------------------------

                    if (valid_pipe[PIPE_DEPTH-1]) begin
                        previous_output       = dut_p;
                        previous_output_valid = 1'b1;
                    end

                    previous_ce = ce;


                    //----------------------------------------------------------
                    // Reference pipeline advances only when CE=1.
                    //----------------------------------------------------------

                    if (ce) begin

                        ce_count = ce_count + 1;

                        for (pipe_index = PIPE_DEPTH-1; pipe_index > 0; pipe_index = pipe_index - 1) begin
                            expected_pipe[pipe_index] = expected_pipe[pipe_index-1];
                            valid_pipe[pipe_index]    = valid_pipe[pipe_index-1];
                        end

                        expected_pipe[0] = calc_product(a, b);
                        valid_pipe[0]    = 1'b1;

                    end

                end

            end

        end

    endgenerate

endmodule
