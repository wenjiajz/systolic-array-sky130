module systolic_array #(parameter N = 2) (
    input  wire              clk, rst_n, clear,
    input  wire [N*8-1:0]    a_in,    // row i    = a_in[i*8 +: 8]
    input  wire [N*8-1:0]    b_in,    // column j = b_in[j*8 +: 8]
    output wire [N*N*32-1:0] c_out    // PE(i,j)  = c_out[(i*N+j)*32 +: 32]
);

// a_w[i][j] and b_w[i][j] are the values going into PE(i,j)
wire [7:0] a_w [0:N-1][0:N];     // N rows, N+1 wires per row
wire [7:0] b_w [0:N][0:N-1];     // N+1 wires per column, N columns

// chain of flip-flops: clear_d[k] is clear, k cycles later
reg [2*(N-1):1] clear_d;
integer k;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        clear_d <= 0;
    end else begin
        clear_d[1] <= clear;
        for (k = 2; k <= 2*(N-1); k = k + 1)
            clear_d[k] <= clear_d[k-1];
    end
end

// clear_wait[k] = clear after waiting k cycles (k = 0 is clear itself)
wire [2*(N-1):0] clear_wait;
assign clear_wait[0]         = clear;
assign clear_wait[2*(N-1):1] = clear_d;

genvar i, j;
generate
    // connect the array inputs to the left and top edges
    for (i = 0; i < N; i = i + 1) begin : edges
        assign a_w[i][0] = a_in[i*8 +: 8];   // row i
        assign b_w[0][i] = b_in[i*8 +: 8];   // column i
    end

    // N x N grid of PEs
    for (i = 0; i < N; i = i + 1) begin : row
        for (j = 0; j < N; j = j + 1) begin : col
            pe u_pe (
                .clk(clk), .rst_n(rst_n),
                .clear(clear_wait[i+j]),   // PE(i,j) waits i+j cycles
                .a_in (a_w[i][j]),    .b_in (b_w[i][j]),
                .a_out(a_w[i][j+1]),  .b_out(b_w[i+1][j]),
                .c_out(c_out[(i*N+j)*32 +: 32])
            );
        end
    end
endgenerate

endmodule
