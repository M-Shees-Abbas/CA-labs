`timescale 1ns / 1ps

// ALU control unit: ALUOp + funct3 + funct7 -> 4-bit ALUControl
// Output codes match ALU_32bit from Lab 6
module ALUControl (
    input  wire [1:0] ALUOp,
    input  wire [2:0] funct3,
    input  wire [6:0] funct7,
    output reg  [3:0] ALUControl
);

    localparam ALU_AND = 4'b0000;
    localparam ALU_OR  = 4'b0001;
    localparam ALU_ADD = 4'b0010;
    localparam ALU_XOR = 4'b0011;
    localparam ALU_SLL = 4'b0100;
    localparam ALU_SRL = 4'b0101;
    localparam ALU_SUB = 4'b0110;

    always @(*) begin
        ALUControl = ALU_ADD;                 // safe default

        case (ALUOp)
            2'b00: ALUControl = ALU_ADD;      // ADDI, loads, stores
            2'b01: ALUControl = ALU_SUB;      // BEQ

            2'b10: begin                      // R-type: decide from funct3 / funct7
                case (funct3)
                    3'b000: begin
                        if (funct7[5]) ALUControl = ALU_SUB;   // SUB
                        else           ALUControl = ALU_ADD;   // ADD
                    end
                    3'b001: ALUControl = ALU_SLL;
                    3'b100: ALUControl = ALU_XOR;
                    3'b101: ALUControl = ALU_SRL;
                    3'b110: ALUControl = ALU_OR;
                    3'b111: ALUControl = ALU_AND;
                endcase
            end
        endcase
    end
endmodule