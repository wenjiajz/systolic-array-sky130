module pe (

    input wire clk, rst_n, clear,
    input wire signed [7:0] a_in, b_in,
    output reg signed [7:0] a_out, b_out,
    output reg signed [31:0] c_out


);

wire signed [15:0] mult;
wire signed [31:0] add;

mult8 multiplier (.a_in(a_in), .b_in(b_in), .prod(mult));
add32 adder (.prod(mult), .cout(c_out), .sum(add));

always@(posedge clk or negedge rst_n) begin

    if(!rst_n) begin

        a_out<=0;
        b_out<=0;
        c_out<=0;

    end else begin

        a_out<=a_in;
        b_out<=b_in;

        if (clear) begin

            c_out <= {{16{mult[15]}}, mult};

        end else begin

            c_out <= add;

        end

    end


end


endmodule
