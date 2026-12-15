// Self-checking testbench for the systolic-array processing element (pe).
//
// Timing convention used throughout:
//   1. Drive inputs.
//   2. Call step(): waits for the rising clock edge, then 1 ns more,
//      so the registers have updated.
//   3. Check outputs.
// Inputs therefore change 1 ns after an edge and are stable long
// before the next edge, so there are no races.
//
// The PE is pipelined: a product reaches c_out 2 edges after its inputs
// are driven (a_out/b_out still take 1 edge).
`timescale 1ns/1ps

module pe_tb;

    // ---------------- clock, DUT signals ----------------
    reg clk = 0;
    always #5 clk = ~clk;                 // 10 ns period (100 MHz)

    reg                rst_n = 0;
    reg                clear = 0;
    reg  signed [7:0]  a_in  = 0;
    reg  signed [7:0]  b_in  = 0;
    wire signed [7:0]  a_out, b_out;
    wire signed [31:0] c_out;

    pe dut (
        .clk   (clk),
        .rst_n (rst_n),
        .clear (clear),
        .a_in  (a_in),
        .b_in  (b_in),
        .a_out (a_out),
        .b_out (b_out),
        .c_out (c_out)
    );

    // ---------------- helpers ----------------
    integer errors = 0;
    integer checks = 0;
    integer expected;                     // reference running sum (test 6)
    integer i;                            // loop counter (test 6)

    // Wait for one rising edge, then let the registers settle.
    task step;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    // Send one a*b through both pipeline stages, then a zero bubble so the
    // next operation starts from a known state. Afterwards c_out shows the result.
    task mac(input signed [7:0] a, input signed [7:0] b, input clr);
        begin
            a_in = a; b_in = b; clear = clr;
            step;
            a_in = 0; b_in = 0; clear = 0;
            step;
        end
    endtask

    // Compare one signal against its expected value and report mismatches.
    // 8-bit signals passed in are sign-extended to 32 bits automatically.
    task check(input [8*16-1:0] name, input signed [31:0] got, input signed [31:0] exp);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                $display("  FAIL @%0t: %0s = %0d, expected %0d", $time, name, got, exp);
                errors = errors + 1;
            end
        end
    endtask

    // ---------------- tests ----------------
    initial begin
        $timeformat(-9, 0, " ns", 0);       // print %t in ns
        $dumpfile("pe_tb.vcd");
        $dumpvars(0, pe_tb);

        // ---- Test 1: reset ----
        // Hold reset while driving non-zero inputs and running the clock.
        // Every output must stay 0: reset beats everything.
        $display("Test 1: reset");
        a_in = 8'sd7; b_in = -8'sd3; clear = 0;
        step; step;
        check("a_out", a_out, 0);
        check("b_out", b_out, 0);
        check("c_out", c_out, 0);
        rst_n = 1;                          // release reset (1 ns after an edge)

        // ---- Test 2: clear loads this cycle's product (option B) ----
        // First build up a non-zero sum, so we can tell "clear" apart from
        // "accumulate". If clear were ignored, c_out would be 25 + 12 = 37.
        $display("Test 2: clear");
        mac(8'sd5, 8'sd5, 0);
        check("c_out", c_out, 25);          // 0 + 5*5

        a_in = 8'sd3; b_in = 8'sd4; clear = 1;
        step;
        check("a_out", a_out, 3);           // pass-through still works during clear
        check("b_out", b_out, 4);
        check("c_out", c_out, 25);          // latency: 3*4 is still in prod_reg
        a_in = 0; b_in = 0; clear = 0;
        step;
        check("c_out", c_out, 12);          // old sum discarded, 3*4 loaded

        // ---- Test 3: accumulation ----
        // Starting from 12 (left by test 2): add positive and negative
        // products, including one that takes the sum below zero.
        $display("Test 3: accumulate");
        check("c_out", c_out, 12);          // precondition: state left by test 2

        mac(8'sd2, 8'sd5, 0);
        check("c_out", c_out, 22);          // 12 + 2*5

        mac(-8'sd4, 8'sd3, 0);
        check("c_out", c_out, 10);          // 22 + (-4*3): negative product

        mac(-8'sd4, 8'sd3, 0);
        check("c_out", c_out, -2);          // 10 + (-12): crosses zero

        // ---- Test 4: pass-through delay ----
        // a_out/b_out are registers: they show what a_in/b_in were at the
        // LAST clock edge. Changing the inputs must not affect them until
        // the next edge.
        $display("Test 4: pass-through delay");
        a_in = -8'sd4; b_in = 8'sd3;
        step;
        check("a_out", a_out, -4);
        check("b_out", b_out, 3);

        a_in = 8'sd9; b_in = -8'sd7;        // change inputs, no clock edge yet
        #2;                                 // let any combinational path settle
        check("a_out", a_out, -4);          // unchanged: still the old value
        check("b_out", b_out, 3);

        step;                               // clock edge
        check("a_out", a_out, 9);           // now shows the new inputs
        check("b_out", b_out, -7);

        // ---- Test 5: signed edge cases ----
        // clear=1 loads a*b as a fresh sum, so each case is checked on its own.
        // These are the extremes of the signed 8-bit range.
        $display("Test 5: signed edge cases");
        mac(-8'sd128, -8'sd128, 1); check("c_out", c_out, 16384);   // largest product
        mac(-8'sd128,  8'sd127, 1); check("c_out", c_out, -16256);  // most negative product
        mac( 8'sd127,  8'sd127, 1); check("c_out", c_out, 16129);
        mac(-8'sd1,    8'sd1,   1); check("c_out", c_out, -1);      // all-ones result
        mac( 8'sd0,   -8'sd128, 1); check("c_out", c_out, 0);       // zero times anything

        // ---- Test 6: random dot product ----
        // 100 cycles of random inputs. The testbench keeps its own running
        // sum ("expected") and compares it with c_out after every cycle.
        // The first cycle uses clear=1 to start a new sum, like the array will.
        // No bubbles here: a new pair enters every cycle, so after each edge
        // c_out holds the sum up to the PREVIOUS pair.
        $display("Test 6: random dot product (100 cycles)");
        for (i = 0; i < 100; i = i + 1) begin
            a_in  = $random;                // keeps the low 8 bits
            b_in  = $random;
            clear = (i == 0);
            step;
            if (i > 0) check("c_out", c_out, expected);
            if (clear) expected = a_in * b_in;
            else       expected = expected + a_in * b_in;
        end
        a_in = 0; b_in = 0; clear = 0;
        step;                               // drain the last pair
        check("c_out", c_out, expected);

        // ---------------- summary ----------------
        if (errors == 0) $display("PASS: %0d checks", checks);
        else             $display("FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end

endmodule
