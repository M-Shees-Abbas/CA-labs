`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// design_sources.v : reg_file, full_adder, adder_32bit, sub_32bit, alu_32bit
//////////////////////////////////////////////////////////////////////////////

//////////////////////////////////////////////////////////////////////////////
// RegisterFile.v : 32 x 32-bit register file, x0 hardwired to zero
//////////////////////////////////////////////////////////////////////////////
module reg_file (
    input  wire        clk,
    input  wire        rst,          // synchronous active-high reset
    input  wire        WriteEnable,
    input  wire [4:0]  rs1,
    input  wire [4:0]  rs2,
    input  wire [4:0]  rd,
    input  wire [31:0] WriteData,
    output wire [31:0] ReadData1,    // asynchronous read
    output wire [31:0] ReadData2
);
    reg [31:0] regs [31:0];
    integer i;

    assign ReadData1 = (rs1 == 5'd0) ? 32'b0 : regs[rs1];
    assign ReadData2 = (rs2 == 5'd0) ? 32'b0 : regs[rs2];

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1)
                regs[i] <= 32'b0;
        end else if (WriteEnable && rd != 5'd0) begin
            regs[rd] <= WriteData;
        end
    end
endmodule

//////////////////////////////////////////////////////////////////////////////
// ALU_modules.v : full_adder, adder_32bit, sub_32bit, alu_32bit
//////////////////////////////////////////////////////////////////////////////

// 1-bit full adder
module full_adder (
    input  a,
    input  b,
    input  cin,
    output sum,
    output cout
);
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (cin & (a ^ b));
endmodule

// 32-bit ripple-carry adder built from full_adder
// (the file you pasted as "32 bit adder" contained full_adder again,
//  so adder_32bit is written here)
module adder_32bit (
    input  [31:0] a,
    input  [31:0] b,
    input         cin,
    output [31:0] sum,
    output        cout
);
    wire [32:0] c;
    assign c[0] = cin;
    genvar i;
    generate
        for (i = 0; i < 32; i = i + 1) begin : FA
            full_adder fa (.a(a[i]), .b(b[i]), .cin(c[i]), .sum(sum[i]), .cout(c[i+1]));
        end
    endgenerate
    assign cout = c[32];
endmodule

// 32-bit subtractor: a - b = a + ~b + 1   (cout = 1 means no borrow)
module sub_32bit (
    input  [31:0] a,
    input  [31:0] b,
    output [31:0] diff,
    output        cout
);
    adder_32bit add_inst (.a(a), .b(~b), .cin(1'b1), .sum(diff), .cout(cout));
endmodule

// 32-bit ALU (registered outputs, as in the ALU lab)
// zero = 1 when a == b (a - b == 0), used for BEQ-style compares
module alu_32bit (
    input              clk,
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire        cin,
    input  wire [3:0]  ALU_op,
    output reg         cout,
    output reg  [31:0] result,
    output reg         zero
);
    localparam AND_OP = 4'd0;
    localparam OR_OP  = 4'd1;
    localparam XOR_OP = 4'd2;
    localparam ADD_OP = 4'd3;
    localparam SUB_OP = 4'd4;
    localparam SLL_OP = 4'd5;
    localparam SRL_OP = 4'd6;

    wire [31:0] sll_out = {a[30:0], 1'b0};   // shift left  by 1
    wire [31:0] srl_out = {1'b0, a[31:1]};   // shift right by 1 (FIXED: was {1'b0, a[30:0]})

    wire [31:0] add_out, sub_out;
    wire        add_cout, sub_cout;

    adder_32bit adder (.a(a), .b(b), .cin(cin), .sum(add_out), .cout(add_cout));
    sub_32bit   sub   (.a(a), .b(b), .diff(sub_out), .cout(sub_cout));

    always @(posedge clk) begin
        cout = 1'b0;
        zero = (sub_out == 32'd0);

        case (ALU_op)
            AND_OP: result = a & b;
            OR_OP : result = a | b;
            XOR_OP: result = a ^ b;
            ADD_OP: begin result = add_out; cout = add_cout; end
            SUB_OP: begin result = sub_out; cout = sub_cout; end
            SLL_OP: result = sll_out;
            SRL_OP: result = srl_out;
            default: result = 32'b0;
        endcase
    end
endmodule