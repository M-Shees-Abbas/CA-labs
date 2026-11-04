module ALU (
    input  [31:0] A,
    input  [31:0] B,
    input  [3:0]  ALUControl,
    output reg [31:0] ALUResult,
    output        Zero
);

    // ALUControl encoding
    localparam AND_OP = 4'b0000;
    localparam OR_OP  = 4'b0001;
    localparam ADD_OP = 4'b0010;
    localparam XOR_OP = 4'b0011;
    localparam SLL_OP = 4'b0100;
    localparam SRL_OP = 4'b0101;
    localparam SUB_OP = 4'b0110;
    localparam BEQ_OP = 4'b0111;   // subtract, Zero = 1 if A == B

    always @(*) begin
        case (ALUControl)
            AND_OP: ALUResult = A & B;
            OR_OP:  ALUResult = A | B;
            ADD_OP: ALUResult = A + B;
            XOR_OP: ALUResult = A ^ B;
            SLL_OP: ALUResult = A << B[4:0];
            SRL_OP: ALUResult = A >> B[4:0];
            SUB_OP: ALUResult = A - B;
            BEQ_OP: ALUResult = A - B;
            default: ALUResult = 32'b0;
        endcase
    end

    assign Zero = (ALUResult == 32'b0);

endmodule
