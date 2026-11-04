`timescale 1ns / 1ps

// Main control unit: opcode -> datapath control signals
// Supported: R-type (ADD SUB SLL SRL AND OR XOR), ADDI, loads (LW LH LB),
//            stores (SW SH SB), BEQ
module MainControl (
    input  wire [6:0] opcode,
    output reg        RegWrite,
    output reg        ALUSrc,
    output reg        MemRead,
    output reg        MemWrite,
    output reg        MemtoReg,
    output reg        Branch,
    output reg  [1:0] ALUOp
);

    // Opcodes
    localparam OP_RTYPE  = 7'b0110011;
    localparam OP_ITYPE  = 7'b0010011;   // ADDI
    localparam OP_LOAD   = 7'b0000011;   // LW, LH, LB
    localparam OP_STORE  = 7'b0100011;   // SW, SH, SB
    localparam OP_BRANCH = 7'b1100011;   // BEQ

    // ALUOp meaning: 00 = add, 01 = subtract (compare), 10 = look at funct3/funct7
    always @(*) begin
        // Safe defaults (also used for any opcode we do not support)
        RegWrite = 1'b0;
        ALUSrc   = 1'b0;
        MemRead  = 1'b0;
        MemWrite = 1'b0;
        MemtoReg = 1'b0;
        Branch   = 1'b0;
        ALUOp    = 2'b00;

        case (opcode)
            OP_RTYPE: begin
                RegWrite = 1'b1;
                ALUOp    = 2'b10;
            end
            OP_ITYPE: begin
                RegWrite = 1'b1;
                ALUSrc   = 1'b1;
                ALUOp    = 2'b00;
            end
            OP_LOAD: begin
                RegWrite = 1'b1;
                ALUSrc   = 1'b1;
                MemRead  = 1'b1;
                MemtoReg = 1'b1;
                ALUOp    = 2'b00;
            end
            OP_STORE: begin
                ALUSrc   = 1'b1;
                MemWrite = 1'b1;
                ALUOp    = 2'b00;
            end
            OP_BRANCH: begin
                Branch   = 1'b1;
                ALUOp    = 2'b01;
            end
        endcase
    end
endmodule