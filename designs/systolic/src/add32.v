module add32 (

    input wire signed [15:0] prod,
    input wire signed [31:0] cout,
    output wire signed [31:0] sum
);
    wire signed [31:0] prod_ext = {{16{prod[15]}},prod};
    assign sum = cout + prod_ext;
endmodule
