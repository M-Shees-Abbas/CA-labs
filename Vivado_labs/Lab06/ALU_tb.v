`timescale 1ns / 1ps

module ALU_tb;

    reg  [31:0] A, B;
    reg  [3:0]  ALUControl;
    wire [31:0] ALUResult;
    wire        Zero;

    integer errors = 0;

    ALU uut (
        .A(A),
        .B(B),
        .ALUControl(ALUControl),
        .ALUResult(ALUResult),
        .Zero(Zero)
    );

    // Apply one test and compare with expected values
    task check;
        input [3:0]  ctrl;
        input [31:0] a_in;
        input [31:0] b_in;
        input [31:0] expected;
        input        expected_zero;
        begin
            ALUControl = ctrl;
            A = a_in;
            B = b_in;
            #10;
            if (ALUResult !== expected || Zero !== expected_zero) begin
                $display("FAIL: ctrl=%b A=%h B=%h -> Result=%h Zero=%b (expected %h, %b)",
                          ctrl, a_in, b_in, ALUResult, Zero, expected, expected_zero);
                errors = errors + 1;
            end else begin
                $display("PASS: ctrl=%b A=%h B=%h -> Result=%h Zero=%b",
                          ctrl, a_in, b_in, ALUResult, Zero);
            end
        end
    endtask

    initial begin
        // AND, OR, ADD, XOR, SLL, SRL, SUB, BEQ
        check(4'b0000, 32'h10101010, 32'h01010101, 32'h00000000, 1'b1); // AND
        check(4'b0001, 32'h10101010, 32'h01010101, 32'h11111111, 1'b0); // OR
        check(4'b0010, 32'h10101010, 32'h01010101, 32'h11111111, 1'b0); // ADD
        check(4'b0011, 32'h10101010, 32'h01010101, 32'h11111111, 1'b0); // XOR
        check(4'b0100, 32'h00000001, 32'h00000004, 32'h00000010, 1'b0); // SLL by 4
        check(4'b0101, 32'h00000100, 32'h00000004, 32'h00000010, 1'b0); // SRL by 4
        check(4'b0110, 32'h10101010, 32'h01010101, 32'h0F0F0F0F, 1'b0); // SUB
        check(4'b0111, 32'h12345678, 32'h12345678, 32'h00000000, 1'b1); // BEQ equal
        check(4'b0111, 32'h12345678, 32'h12345679, 32'hFFFFFFFF, 1'b0); // BEQ not equal
        check(4'b0010, 32'hFFFFFFFF, 32'h00000001, 32'h00000000, 1'b1); // ADD overflow wrap

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TEST(S) FAILED", errors);

        $finish;
    end

    initial begin
        $dumpfile("ALU_tb.vcd");
        $dumpvars(0, ALU_tb);
    end

endmodule
