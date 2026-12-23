`timescale 1ns/1ps

// Self-checking testbench: multiplies many N x N matrices back to back
// and compares every element of C = A x B with a reference computed here.
module systolic_array_tb;

parameter  N = 2;      // array size, override with -Psystolic_array_tb.N=4
localparam M = 200;    // number of matrix pairs

reg clk = 0, rst_n = 0, clear = 0;
reg  [N*8-1:0]    a_in = 0, b_in = 0;
wire [N*N*32-1:0] c_out;

systolic_array #(.N(N)) dut (
    .clk(clk), .rst_n(rst_n), .clear(clear),
    .a_in(a_in), .b_in(b_in), .c_out(c_out)
);

always #5 clk = ~clk;

// A[m][row][col] and B[m][row][col]: the test matrices
reg signed [7:0] A [0:M-1][0:N-1][0:N-1];
reg signed [7:0] B [0:M-1][0:N-1][0:N-1];

integer cycle, checks, errors;
integer m, i, j, k, t;
integer expected;
reg signed [31:0] got;

// ---------- 1. choose the matrices ----------
task fill_matrices;
    for (m = 0; m < M; m = m + 1)
        for (i = 0; i < N; i = i + 1)
            for (j = 0; j < N; j = j + 1)
                case (m)
                    0: begin A[m][i][j] = i*N + j + 1; B[m][i][j] = N*N + i*N + j + 1; end // 1,2,3...
                    1: begin A[m][i][j] = -128;        B[m][i][j] = -128;              end // largest product
                    2: begin A[m][i][j] = -128;        B[m][i][j] = 127;               end // most negative
                    3: begin A[m][i][j] = $random;     B[m][i][j] = (i == j);          end // A x identity = A
                    default: begin A[m][i][j] = $random; B[m][i][j] = $random;         end
                endcase
endtask

// ---------- 2. drive the staggered inputs ----------
// Row i of A and column i of B start i cycles late.
task drive_inputs;
    begin
        clear = (cycle < M*N) && (cycle % N == 0);   // first pair of each matrix
        a_in  = 0;
        b_in  = 0;
        for (i = 0; i < N; i = i + 1) begin
            t = cycle - i;
            if (t >= 0 && t < M*N) begin
                a_in[i*8 +: 8] = A[t/N][i][t%N];     // walk along row i
                b_in[i*8 +: 8] = B[t/N][t%N][i];     // walk down column i
            end
        end
    end
endtask

// ---------- 3. check the results ----------
// PE(i,j) finishes a matrix i+j cycles after PE(0,0) does:
//   N-1 cycles for the last pair to be sent, i+j to travel, 2 for the PE pipeline.
task check_outputs;
    for (i = 0; i < N; i = i + 1)
        for (j = 0; j < N; j = j + 1) begin
            t = cycle - ((N-1) + (i+j) + 2);
            if (t >= 0 && t % N == 0 && t/N < M) begin
                m = t/N;
                expected = 0;
                for (k = 0; k < N; k = k + 1)
                    expected = expected + A[m][i][k] * B[m][k][j];
                got = c_out[(i*N+j)*32 +: 32];
                checks = checks + 1;
                if (got !== expected) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("FAIL: matrix %0d, C[%0d][%0d] = %0d, expected %0d",
                                 m, i, j, got, expected);
                end
            end
        end
endtask

initial begin
    $dumpfile("systolic_array_tb.vcd");
    $dumpvars(0, systolic_array_tb);

    checks = 0;
    errors = 0;
    fill_matrices;

    repeat (2) @(negedge clk);
    checks = checks + 1;
    if (c_out !== 0) begin
        errors = errors + 1;
        $display("FAIL: c_out is not 0 during reset");
    end
    rst_n = 1;

    // Inputs change on the falling edge, so they are stable at the rising edge.
    for (cycle = 0; cycle < M*N + 3*N; cycle = cycle + 1) begin
        @(negedge clk);
        check_outputs;
        drive_inputs;
    end

    if (errors == 0 && checks == M*N*N + 1)
        $display("PASS: N=%0d, %0d checks", N, checks);
    else
        $display("FAIL: N=%0d, %0d errors in %0d checks (expected %0d checks)",
                 N, errors, checks, M*N*N + 1);
    $finish;
end

endmodule
