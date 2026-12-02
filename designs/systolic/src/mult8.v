module mult8 (

    input wire signed [7:0] a_in, b_in,
    output wire signed [15:0] prod

);
    assign prod = a_in*b_in;


endmodule
