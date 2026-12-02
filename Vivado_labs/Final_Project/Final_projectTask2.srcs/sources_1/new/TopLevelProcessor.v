`timescale 1ns / 1ps
// =====================================================================
// TopLevelProcessor  -  single-cycle RV32I processor           [MODIFIED]
// ---------------------------------------------------------------------
// Your Lab 11 top level, extended with:
//   BNE, BLT, BGE (branch decision in BranchControl), JAL, JALR (3-way next-PC),
//   LUI, AUIPC (ALU operand-A select ALUSrcA, U-type immediate),
//   write-back mux with PC+4 for JAL/JALR link register.
// Base instructions kept: ADD ADDI SUB SLL SRL AND OR XOR ANDI ORI XORI SLLI SRLI
//                         LW LH LB SW SH SB BEQ
// NEW for the project:  *BLT  *BGE  *AUIPC   (* = the three counted extra instructions)
// Needed by the Lab 10 program (counted as base, NOT extra): JAL JALR BNE LUI
//
// Parameters (pass them from FPGA_Top.v or the testbench):
//   PROGRAM    : 1 = Task 1 FSM, 2 = Task 2b Fibonacci, 3 = Task 2a self-test
//   DELAY_ITER : FSM delay-loop count (250000 = 1 s at 1 MHz; use ~40 in simulation)
// =====================================================================
module TopLevelProcessor #(
    parameter PROGRAM    = 1,
    parameter DELAY_ITER = 250000
)(
    input  wire        clk,          // processor clock (1 MHz on the FPGA)
    input  wire        reset,        // synchronous CPU reset (active high)
    input  wire [15:0] switches,     // memory-mapped input  @ 0x2004
    input  wire        button,       // memory-mapped input  @ 0x2008 (FSM reset button)
    output wire [15:0] leds          // memory-mapped output @ 0x2000
);
    // ---------------- internal signals ----------------
    wire [31:0] PC, PC_plus4, PC_branch_sel, PC_next, branch_target, jalr_target;
    wire [31:0] instruction, imm;
    wire [31:0] ReadData1, ReadData2, ALU_A, ALU_A_pc, ALU_B, ALUResult;
    wire [31:0] MemReadData, WB_alu_mem, WriteBackData;
    wire [3:0]  ALUControl_sig;
    wire [1:0]  ALUOp, ALUSrcA, WBSel;
    wire        RegWrite, MemRead, MemWrite, ALUSrc, Branch, Jal, Jalr;
    wire        Zero, LessThan, BranchTaken, TakeBranchOrJal;

    // instruction fields
    wire [6:0] opcode   = instruction[6:0];
    wire [4:0] rd       = instruction[11:7];
    wire [2:0] funct3   = instruction[14:12];
    wire [4:0] rs1      = instruction[19:15];
    wire [4:0] rs2      = instruction[24:20];
    wire       funct7b5 = instruction[30];

    // ---------------- program counter & next-PC selection ----------------
    ProgramCounter u_pc    (.clk(clk), .reset(reset), .PC_in(PC_next), .PC_out(PC));
    pcAdder        u_pcadd (.PC(PC), .PC_plus4(PC_plus4));
    branchAdder    u_bradd (.PC(PC), .imm(imm), .branch_target(branch_target));   // PC + (imm<<1): branches AND JAL

    BranchControl  u_brctl (.Branch(Branch), .funct3(funct3), .Zero(Zero),
                            .LessThan(LessThan), .BranchTaken(BranchTaken));      // NEW
    assign TakeBranchOrJal = BranchTaken | Jal;

    // next PC = JALR ? (rs1+imm)&~1 : (taken branch / JAL ? branch_target : PC+4)
    mux2 #(32) u_pcmux  (.in0(PC_plus4),      .in1(branch_target), .sel(TakeBranchOrJal), .out(PC_branch_sel));
    assign jalr_target = {ALUResult[31:1], 1'b0};                                  // clear bit 0 (RISC-V spec)
    mux2 #(32) u_jalrmux(.in0(PC_branch_sel), .in1(jalr_target),   .sel(Jalr),            .out(PC_next));  // NEW

    instructionMemory #(.OPERAND_LENGTH(31), .PROGRAM(PROGRAM), .DELAY_ITER(DELAY_ITER))
                   u_imem  (.instAddress(PC), .instruction(instruction));

    // ---------------- control ----------------
    MainControl u_ctrl (.opcode(opcode), .RegWrite(RegWrite), .ALUOp(ALUOp), .MemRead(MemRead),
                        .MemWrite(MemWrite), .ALUSrc(ALUSrc), .ALUSrcA(ALUSrcA), .WBSel(WBSel),
                        .Branch(Branch), .Jal(Jal), .Jalr(Jalr));
    ALUControl  u_aluctrl (.ALUOp(ALUOp), .funct3(funct3), .funct7(funct7b5), .ALUControl(ALUControl_sig));

    // ---------------- register file, immediate, ALU ----------------
    immGen u_imm (.inst(instruction), .imm(imm));

    RegisterFile u_rf (.clk(clk), .rst(reset), .WriteEnable(RegWrite),
                       .rs1(rs1), .rs2(rs2), .rd(rd), .WriteData(WriteBackData),
                       .ReadData1(ReadData1), .ReadData2(ReadData2));

    // ALU operand A:  00 = rs1 | 01 = PC (AUIPC) | 10 = 0 (LUI)                   NEW
    mux2 #(32) u_alua_pc (.in0(ReadData1), .in1(PC),       .sel(ALUSrcA[0]), .out(ALU_A_pc));
    mux2 #(32) u_alua_z  (.in0(ALU_A_pc),  .in1(32'b0),    .sel(ALUSrcA[1]), .out(ALU_A));
    // ALU operand B:  rs2 or immediate
    mux2 #(32) u_alusrc  (.in0(ReadData2), .in1(imm),      .sel(ALUSrc),     .out(ALU_B));

    ALU u_alu (.A(ALU_A), .B(ALU_B), .ALUControl(ALUControl_sig),
               .ALUResult(ALUResult), .Zero(Zero), .LessThan(LessThan));

    // ---------------- memory system (data memory, LEDs, switches, button) ----------------
    addressDecoderTop u_mem (.clk(clk), .rst(reset), .address(ALUResult),
                             .readEnable(MemRead), .writeEnable(MemWrite), .funct3(funct3),
                             .writeData(ReadData2), .switches(switches), .button(button),
                             .readData(MemReadData), .leds(leds));

    // ---------------- write back:  00 ALU | 01 memory | 10 PC+4 (JAL/JALR link) ----------------
    mux2 #(32) u_wb0 (.in0(ALUResult),  .in1(MemReadData), .sel(WBSel[0]), .out(WB_alu_mem));
    mux2 #(32) u_wb1 (.in0(WB_alu_mem), .in1(PC_plus4),    .sel(WBSel[1]), .out(WriteBackData));  // NEW
endmodule

// ======================================================================
// INNER MODULE: ProgramCounter   (instantiated by TopLevelProcessor)
// ======================================================================
// Program Counter: updates on every positive clock edge (synchronous reset)
module ProgramCounter (
    input  wire        clk,
    input  wire        reset,
    input  wire [31:0] PC_in,
    output reg  [31:0] PC_out
);
    always @(posedge clk) begin
        if (reset)
            PC_out <= 32'b0;
        else
            PC_out <= PC_in;
    end
endmodule

// ======================================================================
// INNER MODULE: pcAdder   (instantiated by TopLevelProcessor)
// ======================================================================
// Computes PC + 4 (next sequential instruction)
module pcAdder (
    input  wire [31:0] PC,
    output wire [31:0] PC_plus4
);
    assign PC_plus4 = PC + 32'd4;
endmodule

// ======================================================================
// INNER MODULE: branchAdder   (instantiated by TopLevelProcessor)
// ======================================================================
// Computes branch target = PC + (sign-extended immediate << 1)
module branchAdder (
    input  wire [31:0] PC,
    input  wire [31:0] imm,
    output wire [31:0] branch_target
);
    assign branch_target = PC + (imm << 1);
endmodule

// ======================================================================
// INNER MODULE: BranchControl   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// BranchControl  -  NEW MODULE (branch-condition logic for BNE / BLT / BGE)
// ---------------------------------------------------------------------
// Lab 11 used  PCSrc = Branch & Zero  (BEQ only).  The branch decision now
// depends on funct3 (instruction bits 14:12):
//     000 BEQ : Zero          001 BNE : ~Zero
//     100 BLT : LessThan      101 BGE : ~LessThan
//     110 BLTU / 111 BGEU     : not implemented (never taken)
// =====================================================================
module BranchControl (
    input  wire       Branch,        // from MainControl (instruction is a branch)
    input  wire [2:0] funct3,
    input  wire       Zero,          // from ALU (A - B == 0)
    input  wire       LessThan,      // from ALU (signed A < B)
    output reg        BranchTaken
);
    reg cond;
    always @(*) begin
        case (funct3)
            3'b000:  cond =  Zero;       // BEQ
            3'b001:  cond = ~Zero;       // BNE
            3'b100:  cond =  LessThan;   // BLT
            3'b101:  cond = ~LessThan;   // BGE
            default: cond = 1'b0;
        endcase
        BranchTaken = Branch & cond;
    end
endmodule

// ======================================================================
// INNER MODULE: mux2   (instantiated by TopLevelProcessor)
// ======================================================================
// 2-to-1 multiplexer: sel = 0 -> in0 (PC+4), sel = 1 -> in1 (branch target)
module mux2 #(parameter WIDTH = 32) (
    input  wire [WIDTH-1:0] in0,
    input  wire [WIDTH-1:0] in1,
    input  wire             sel,
    output wire [WIDTH-1:0] out
);
    assign out = sel ? in1 : in0;
endmodule

// ======================================================================
// INNER MODULE: instructionMemory   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// instructionMemory  -  instruction ROM (byte-organised, little-endian)   [MODIFIED]
// ---------------------------------------------------------------------
// Same interface as your Lab 10 module.  Changes for the final project:
//   * memory enlarged 256 -> 1024 bytes
//   * PROGRAM parameter selects which assembly program is loaded:
//         PROGRAM = 1 : Task 1  - Lab 10 FSM countdown           (FPGA demo)
//         PROGRAM = 2 : Task 2b - Fibonacci with stack + new instr. (FPGA demo)
//         PROGRAM = 3 : Task 2a - self-test of BLT / BGE / AUIPC    (LED = 0x00FF)
//   * DELAY_ITER sets the FSM delay-loop count (250000 = ~1 s at 1 MHz).
//     Use a small value (e.g. 40) in simulation so it finishes quickly.
// HOW TO CHANGE THE PROGRAM: edit FPGA_Top.v -> parameter PROGRAM, re-run
// synthesis/implementation, regenerate the bitstream.
// (Machine code below was produced from the .s files in /asm by an assembler
//  that reproduces all 40 machine-code words of your Lab 10 worksheet.)
// =====================================================================
module instructionMemory #(
    parameter OPERAND_LENGTH = 31,
    parameter PROGRAM        = 1,
    parameter DELAY_ITER     = 250000
)(
    input  [OPERAND_LENGTH:0] instAddress,
    output reg [31:0]         instruction
);
    reg [7:0] memory [0:1023];
    integer i;

    // lui/addi pair that loads DELAY_ITER into x6 (Task 1 delay routine)
    localparam [19:0] DELAY_HI20 = (DELAY_ITER + 2048) >> 12;
    localparam [11:0] DELAY_LO12 = DELAY_ITER & 32'hFFF;

    initial begin
        for (i = 0; i < 1024; i = i + 1) memory[i] = 8'h00;
        // ======== PROGRAM 1: TASK 1  - Lab 10 FSM (switch -> LED countdown)
        // source file: asm/task1_fsm_lab10.s  (41 instructions, 164 bytes)
        if (PROGRAM == 1) begin
            // main:
            {memory[3], memory[2], memory[1], memory[0]} = 32'h000024B7; // 0x00: lui x9, 2
            {memory[7], memory[6], memory[5], memory[4]} = 32'h20000113; // 0x04: addi sp, x0, 512
            {memory[11], memory[10], memory[9], memory[8]} = 32'h00000413; // 0x08: addi x8, x0, 0
            {memory[15], memory[14], memory[13], memory[12]} = 32'h0004A023; // 0x0C: sw x0, 0(x9)
            // main_loop:
            {memory[19], memory[18], memory[17], memory[16]} = 32'h00040C63; // 0x10: beq x8, x0, wait_state
            // countdown_state:
            {memory[23], memory[22], memory[21], memory[20]} = 32'h00090533; // 0x14: add x10, x18, x0
            {memory[27], memory[26], memory[25], memory[24]} = 32'h028000EF; // 0x18: jal x1, countdown
            {memory[31], memory[30], memory[29], memory[28]} = 32'h0004A023; // 0x1C: sw x0, 0(x9)
            {memory[35], memory[34], memory[33], memory[32]} = 32'h00000413; // 0x20: addi x8, x0, 0
            {memory[39], memory[38], memory[37], memory[36]} = 32'hFEDFF06F; // 0x24: jal x0, main_loop
            // wait_state:
            {memory[43], memory[42], memory[41], memory[40]} = 32'h0044A283; // 0x28: lw x5, 4(x9)
            {memory[47], memory[46], memory[45], memory[44]} = 32'hFE0282E3; // 0x2C: beq x5, x0, main_loop
            {memory[51], memory[50], memory[49], memory[48]} = 32'h00028933; // 0x30: add x18, x5, x0
            {memory[55], memory[54], memory[53], memory[52]} = 32'h0124A023; // 0x34: sw x18, 0(x9)
            {memory[59], memory[58], memory[57], memory[56]} = 32'h00100413; // 0x38: addi x8, x0, 1
            {memory[63], memory[62], memory[61], memory[60]} = 32'hFD5FF06F; // 0x3C: jal x0, main_loop
            // countdown:
            {memory[67], memory[66], memory[65], memory[64]} = 32'hFF810113; // 0x40: addi sp, sp, -8
            {memory[71], memory[70], memory[69], memory[68]} = 32'h00112223; // 0x44: sw x1, 4(sp)
            {memory[75], memory[74], memory[73], memory[72]} = 32'h01312023; // 0x48: sw x19, 0(sp)
            {memory[79], memory[78], memory[77], memory[76]} = 32'h000509B3; // 0x4C: add x19, x10, x0
            // count_loop:
            {memory[83], memory[82], memory[81], memory[80]} = 32'h0134A023; // 0x50: sw x19, 0(x9)
            {memory[87], memory[86], memory[85], memory[84]} = 32'h028000EF; // 0x54: jal x1, delay
            {memory[91], memory[90], memory[89], memory[88]} = 32'h00051A63; // 0x58: bne x10, x0, count_exit
            {memory[95], memory[94], memory[93], memory[92]} = 32'h00098663; // 0x5C: beq x19, x0, count_done
            {memory[99], memory[98], memory[97], memory[96]} = 32'hFFF98993; // 0x60: addi x19, x19, -1
            {memory[103], memory[102], memory[101], memory[100]} = 32'hFEDFF06F; // 0x64: jal x0, count_loop
            // count_done:
            {memory[107], memory[106], memory[105], memory[104]} = 32'h00000513; // 0x68: addi x10, x0, 0
            // count_exit:
            {memory[111], memory[110], memory[109], memory[108]} = 32'h00012983; // 0x6C: lw x19, 0(sp)
            {memory[115], memory[114], memory[113], memory[112]} = 32'h00412083; // 0x70: lw x1, 4(sp)
            {memory[119], memory[118], memory[117], memory[116]} = 32'h00810113; // 0x74: addi sp, sp, 8
            {memory[123], memory[122], memory[121], memory[120]} = 32'h00008067; // 0x78: jalr x0, 0(x1)
            // delay:
            {memory[127], memory[126], memory[125], memory[124]} = {DELAY_HI20, 5'd6, 7'b0110111}; // 0x7C: lui x6, 0x3D
            {memory[131], memory[130], memory[129], memory[128]} = {DELAY_LO12, 5'd6, 3'b000, 5'd6, 7'b0010011}; // 0x80: addi x6, x6, 0x90
            // delay_loop:
            {memory[135], memory[134], memory[133], memory[132]} = 32'h0084A283; // 0x84: lw x5, 8(x9)
            {memory[139], memory[138], memory[137], memory[136]} = 32'h00029A63; // 0x88: bne x5, x0, delay_reset
            {memory[143], memory[142], memory[141], memory[140]} = 32'hFFF30313; // 0x8C: addi x6, x6, -1
            {memory[147], memory[146], memory[145], memory[144]} = 32'hFE031AE3; // 0x90: bne x6, x0, delay_loop
            {memory[151], memory[150], memory[149], memory[148]} = 32'h00000513; // 0x94: addi x10, x0, 0
            {memory[155], memory[154], memory[153], memory[152]} = 32'h00008067; // 0x98: jalr x0, 0(x1)
            // delay_reset:
            {memory[159], memory[158], memory[157], memory[156]} = 32'h00100513; // 0x9C: addi x10, x0, 1
            {memory[163], memory[162], memory[161], memory[160]} = 32'h00008067; // 0xA0: jalr x0, 0(x1)
        end
        // ======== PROGRAM 2: TASK 2b - recursive Fibonacci with stack + BLT/BGE/AUIPC (FPGA demo)
        // source file: asm/task2_fibonacci_stack.s  (28 instructions, 112 bytes)
        else if (PROGRAM == 2) begin
            // main:
            {memory[3], memory[2], memory[1], memory[0]} = 32'h000024B7; // 0x00: lui x9, 2
            {memory[7], memory[6], memory[5], memory[4]} = 32'h20000113; // 0x04: addi sp, x0, 512
            // main_loop:
            {memory[11], memory[10], memory[9], memory[8]} = 32'h0044A503; // 0x08: lw x10, 4(x9)
            {memory[15], memory[14], memory[13], memory[12]} = 32'h01500293; // 0x0C: addi x5, x0, 21
            {memory[19], memory[18], memory[17], memory[16]} = 32'h00554463; // 0x10: blt x10, x5, n_ok
            {memory[23], memory[22], memory[21], memory[20]} = 32'h01400513; // 0x14: addi x10, x0, 20
            // n_ok:
            {memory[27], memory[26], memory[25], memory[24]} = 32'h00000317; // 0x18: auipc x6, hi(target)
            {memory[31], memory[30], memory[29], memory[28]} = 32'h010300E7; // 0x1C: jalr ra, lo(target)(x6)
            {memory[35], memory[34], memory[33], memory[32]} = 32'h00A4A023; // 0x20: sw x10, 0(x9)
            {memory[39], memory[38], memory[37], memory[36]} = 32'hFE5FF06F; // 0x24: jal x0, main_loop
            // fib:
            {memory[43], memory[42], memory[41], memory[40]} = 32'hFF410113; // 0x28: addi sp, sp, -12
            {memory[47], memory[46], memory[45], memory[44]} = 32'h00112423; // 0x2C: sw x1, 8(sp)
            {memory[51], memory[50], memory[49], memory[48]} = 32'h00A12223; // 0x30: sw x10, 4(sp)
            {memory[55], memory[54], memory[53], memory[52]} = 32'h01312023; // 0x34: sw x19, 0(sp)
            {memory[59], memory[58], memory[57], memory[56]} = 32'h00200293; // 0x38: addi x5, x0, 2
            {memory[63], memory[62], memory[61], memory[60]} = 32'h00555463; // 0x3C: bge x10, x5, fib_rec
            {memory[67], memory[66], memory[65], memory[64]} = 32'h0200006F; // 0x40: jal x0, fib_ret
            // fib_rec:
            {memory[71], memory[70], memory[69], memory[68]} = 32'hFFF50513; // 0x44: addi x10, x10, -1
            {memory[75], memory[74], memory[73], memory[72]} = 32'hFE1FF0EF; // 0x48: jal x1, fib
            {memory[79], memory[78], memory[77], memory[76]} = 32'h000509B3; // 0x4C: add x19, x10, x0
            {memory[83], memory[82], memory[81], memory[80]} = 32'h00412503; // 0x50: lw x10, 4(sp)
            {memory[87], memory[86], memory[85], memory[84]} = 32'hFFE50513; // 0x54: addi x10, x10, -2
            {memory[91], memory[90], memory[89], memory[88]} = 32'hFD1FF0EF; // 0x58: jal x1, fib
            {memory[95], memory[94], memory[93], memory[92]} = 32'h01350533; // 0x5C: add x10, x10, x19
            // fib_ret:
            {memory[99], memory[98], memory[97], memory[96]} = 32'h00012983; // 0x60: lw x19, 0(sp)
            {memory[103], memory[102], memory[101], memory[100]} = 32'h00812083; // 0x64: lw x1, 8(sp)
            {memory[107], memory[106], memory[105], memory[104]} = 32'h00C10113; // 0x68: addi sp, sp, 12
            {memory[111], memory[110], memory[109], memory[108]} = 32'h00008067; // 0x6C: jalr x0, 0(x1)
        end
        // ======== PROGRAM 3: TASK 2a - assembly self-test of BLT / BGE / AUIPC (LED = 0x00FF when all pass)
        // source file: asm/task2_instruction_selftest.s  (35 instructions, 140 bytes)
        else if (PROGRAM == 3) begin
            // main:
            {memory[3], memory[2], memory[1], memory[0]} = 32'h000024B7; // 0x00: lui x9, 2
            {memory[7], memory[6], memory[5], memory[4]} = 32'h00000E13; // 0x04: addi x28, x0, 0
            {memory[11], memory[10], memory[9], memory[8]} = 32'hFFB00093; // 0x08: addi x1, x0, -5
            {memory[15], memory[14], memory[13], memory[12]} = 32'h00300113; // 0x0C: addi x2, x0, 3
            // t1:
            {memory[19], memory[18], memory[17], memory[16]} = 32'h0020C463; // 0x10: blt x1, x2, t1p
            {memory[23], memory[22], memory[21], memory[20]} = 32'h0080006F; // 0x14: jal x0, t2
            // t1p:
            {memory[27], memory[26], memory[25], memory[24]} = 32'h001E0E13; // 0x18: addi x28, x28, 1
            // t2:
            {memory[31], memory[30], memory[29], memory[28]} = 32'h00114463; // 0x1C: blt x2, x1, t3
            {memory[35], memory[34], memory[33], memory[32]} = 32'h002E0E13; // 0x20: addi x28, x28, 2
            // t3:
            {memory[39], memory[38], memory[37], memory[36]} = 32'h00214463; // 0x24: blt x2, x2, t4
            {memory[43], memory[42], memory[41], memory[40]} = 32'h004E0E13; // 0x28: addi x28, x28, 4
            // t4:
            {memory[47], memory[46], memory[45], memory[44]} = 32'h00115463; // 0x2C: bge x2, x1, t4p
            {memory[51], memory[50], memory[49], memory[48]} = 32'h0080006F; // 0x30: jal x0, t5
            // t4p:
            {memory[55], memory[54], memory[53], memory[52]} = 32'h008E0E13; // 0x34: addi x28, x28, 8
            // t5:
            {memory[59], memory[58], memory[57], memory[56]} = 32'h00215463; // 0x38: bge x2, x2, t5p
            {memory[63], memory[62], memory[61], memory[60]} = 32'h0080006F; // 0x3C: jal x0, t6
            // t5p:
            {memory[67], memory[66], memory[65], memory[64]} = 32'h010E0E13; // 0x40: addi x28, x28, 16
            // t6:
            {memory[71], memory[70], memory[69], memory[68]} = 32'h0020D463; // 0x44: bge x1, x2, t7
            {memory[75], memory[74], memory[73], memory[72]} = 32'h020E0E13; // 0x48: addi x28, x28, 32
            // t7:
            {memory[79], memory[78], memory[77], memory[76]} = 32'h00000397; // 0x4C: auipc x7, 0
            {memory[83], memory[82], memory[81], memory[80]} = 32'h00000417; // 0x50: auipc x8, 0
            {memory[87], memory[86], memory[85], memory[84]} = 32'h407405B3; // 0x54: sub x11, x8, x7
            {memory[91], memory[90], memory[89], memory[88]} = 32'h00400613; // 0x58: addi x12, x0, 4
            {memory[95], memory[94], memory[93], memory[92]} = 32'h00C58463; // 0x5C: beq x11, x12, t7p
            {memory[99], memory[98], memory[97], memory[96]} = 32'h0080006F; // 0x60: jal x0, t8
            // t7p:
            {memory[103], memory[102], memory[101], memory[100]} = 32'h040E0E13; // 0x64: addi x28, x28, 64
            // t8:
            {memory[107], memory[106], memory[105], memory[104]} = 32'h00001697; // 0x68: auipc x13, 1
            {memory[111], memory[110], memory[109], memory[108]} = 32'h00C00893; // 0x6C: addi x17, x0, 12
            {memory[115], memory[114], memory[113], memory[112]} = 32'h0116D833; // 0x70: srl x16, x13, x17
            {memory[119], memory[118], memory[117], memory[116]} = 32'h00100613; // 0x74: addi x12, x0, 1
            {memory[123], memory[122], memory[121], memory[120]} = 32'h00C80463; // 0x78: beq x16, x12, t8p
            {memory[127], memory[126], memory[125], memory[124]} = 32'h0080006F; // 0x7C: jal x0, done
            // t8p:
            {memory[131], memory[130], memory[129], memory[128]} = 32'h080E0E13; // 0x80: addi x28, x28, 128
            // done:
            {memory[135], memory[134], memory[133], memory[132]} = 32'h01C4A023; // 0x84: sw x28, 0(x9)
            // halt:
            {memory[139], memory[138], memory[137], memory[136]} = 32'h0000006F; // 0x88: jal x0, halt
        end
    end

    // Output the instruction at the current program counter value.
    always @(*) begin
        instruction = {memory[instAddress[9:0] + 3], memory[instAddress[9:0] + 2],
                       memory[instAddress[9:0] + 1], memory[instAddress[9:0]]};
    end
endmodule

// ======================================================================
// INNER MODULE: MainControl   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// MainControl  -  main control unit                   [MODIFIED]
// ---------------------------------------------------------------------
// Added outputs for the final project:
//   ALUSrcA[1:0] : ALU operand A   00 = rs1 | 01 = PC (AUIPC) | 10 = zero (LUI)
//   WBSel[1:0]   : write-back      00 = ALU | 01 = memory (loads) | 10 = PC+4 (JAL/JALR)
//   Jal, Jalr    : jump instructions (always change the PC)
// (WBSel replaces the 1-bit MemtoReg of Lab 11.)
// ALUOp: 00 add | 01 subtract (branches) | 10 R-type | 11 I-type ALU
// =====================================================================
module MainControl (
    input  wire [6:0] opcode,
    output reg        RegWrite,
    output reg  [1:0] ALUOp,
    output reg        MemRead,
    output reg        MemWrite,
    output reg        ALUSrc,        // operand B: 0 = rs2, 1 = immediate
    output reg  [1:0] ALUSrcA,       // NEW
    output reg  [1:0] WBSel,         // NEW (replaces MemtoReg)
    output reg        Branch,
    output reg        Jal,           // NEW
    output reg        Jalr           // NEW
);
    always @(*) begin
        // defaults (all "do nothing")
        RegWrite = 0; ALUOp = 2'b00; MemRead = 0; MemWrite = 0; ALUSrc = 0;
        ALUSrcA = 2'b00; WBSel = 2'b00; Branch = 0; Jal = 0; Jalr = 0;
        case (opcode)
            7'b0110011: begin RegWrite = 1; ALUOp = 2'b10; end                            // R-type
            7'b0010011: begin RegWrite = 1; ALUOp = 2'b11; ALUSrc = 1; end                // ADDI/ANDI/ORI/...
            7'b0000011: begin RegWrite = 1; ALUSrc = 1; MemRead = 1; WBSel = 2'b01; end   // LW/LH/LB
            7'b0100011: begin ALUSrc = 1; MemWrite = 1; end                               // SW/SH/SB
            7'b1100011: begin ALUOp = 2'b01; Branch = 1; end                              // BEQ/BNE/BLT/BGE
            7'b1101111: begin RegWrite = 1; Jal = 1;  WBSel = 2'b10; end                  // JAL   (NEW)
            7'b1100111: begin RegWrite = 1; Jalr = 1; ALUSrc = 1; WBSel = 2'b10; end      // JALR  (NEW)
            7'b0110111: begin RegWrite = 1; ALUSrc = 1; ALUSrcA = 2'b10; end              // LUI   (NEW)
            7'b0010111: begin RegWrite = 1; ALUSrc = 1; ALUSrcA = 2'b01; end              // AUIPC (NEW)
            default: ;
        endcase
    end
endmodule

// ======================================================================
// INNER MODULE: ALUControl   (instantiated by TopLevelProcessor)
// ======================================================================
// ALU control unit (Lab 9)
module ALUControl (
    input  wire [1:0] ALUOp,
    input  wire [2:0] funct3,
    input  wire       funct7,     // funct7[5] (instruction bit 30)
    output reg  [3:0] ALUControl
);
    always @(*) begin
        case (ALUOp)
            2'b00: ALUControl = 4'b0010;                       // ADD (address calc)
            2'b01: ALUControl = 4'b0110;                       // SUB (beq compare)
            2'b10: case (funct3)                               // R-type
                       3'b000: ALUControl = funct7 ? 4'b0110 : 4'b0010; // SUB / ADD
                       3'b001: ALUControl = 4'b0100;           // SLL
                       3'b100: ALUControl = 4'b0011;           // XOR
                       3'b101: ALUControl = 4'b0101;           // SRL
                       3'b110: ALUControl = 4'b0001;           // OR
                       3'b111: ALUControl = 4'b0000;           // AND
                       default: ALUControl = 4'b0010;
                   endcase
            2'b11: case (funct3)                               // I-type ALU (funct7 is part of imm)
                       3'b000: ALUControl = 4'b0010;           // ADDI
                       3'b001: ALUControl = 4'b0100;           // SLLI
                       3'b100: ALUControl = 4'b0011;           // XORI
                       3'b101: ALUControl = 4'b0101;           // SRLI
                       3'b110: ALUControl = 4'b0001;           // ORI
                       3'b111: ALUControl = 4'b0000;           // ANDI
                       default: ALUControl = 4'b0010;
                   endcase
        endcase
    end
endmodule

// ======================================================================
// INNER MODULE: immGen   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// immGen  -  Immediate Generator                       [MODIFIED: LUI, AUIPC, JAL added]
// ---------------------------------------------------------------------
// Lab 11 version: I-type, S-type, B-type.   Final project adds:
//   U-type (LUI 0110111, AUIPC 0010111) : imm = inst[31:12] << 12
//   J-type (JAL 1101111)                : imm = (offset >> 1), sign-extended
// CONVENTION (unchanged from Lab 11): branch/jump immediates are produced
// WITHOUT their implicit bit 0, because branchAdder.v does "imm << 1".
// =====================================================================
module immGen (
    input  wire [31:0] inst,
    output reg  [31:0] imm
);
    wire [6:0] opcode = inst[6:0];

    always @(*) begin
        case (opcode)
            // I-type: loads, ALU-immediate, JALR
            7'b0000011,
            7'b0010011,
            7'b1100111: imm = {{20{inst[31]}}, inst[31:20]};

            // S-type: stores
            7'b0100011: imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};

            // B-type: BEQ/BNE/BLT/BGE  (bit 0 implied -> branchAdder does << 1)
            7'b1100011: imm = {{20{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8]};

            // U-type: LUI / AUIPC  (NEW)  -> upper 20 bits, lower 12 bits = 0
            7'b0110111,
            7'b0010111: imm = {inst[31:12], 12'b0};

            // J-type: JAL  (NEW)  -> imm[20|10:1|11|19:12], bit 0 implied
            7'b1101111: imm = {{12{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21]};

            default:    imm = 32'b0;
        endcase
    end
endmodule

// ======================================================================
// INNER MODULE: RegisterFile   (instantiated by TopLevelProcessor)
// ======================================================================
// 32 x 32 register file (Lab 7): 2 combinational read ports, 1 synchronous write port.
// x0 always reads 0 and writes to x0 are ignored.
module RegisterFile (
    input  wire        clk,
    input  wire        rst,
    input  wire        WriteEnable,
    input  wire [4:0]  rs1,
    input  wire [4:0]  rs2,
    input  wire [4:0]  rd,
    input  wire [31:0] WriteData,
    output wire [31:0] ReadData1,
    output wire [31:0] ReadData2
);
    reg [31:0] regs [31:0];
    integer i;

    initial for (i = 0; i < 32; i = i + 1) regs[i] = 32'b0;

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1) regs[i] <= 32'b0;
        end else if (WriteEnable && rd != 5'd0)
            regs[rd] <= WriteData;
    end

    assign ReadData1 = (rs1 == 5'd0) ? 32'b0 : regs[rs1];
    assign ReadData2 = (rs2 == 5'd0) ? 32'b0 : regs[rs2];
endmodule

// ======================================================================
// INNER MODULE: ALU   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// ALU  -  32-bit ALU                                   [MODIFIED: LessThan output added]
// ---------------------------------------------------------------------
// ALUControl: 0000 AND | 0001 OR | 0010 ADD | 0011 XOR | 0100 SLL | 0101 SRL | 0110 SUB
// NEW output LessThan = signed (A < B).  BranchControl uses it for BLT / BGE.
//   - It is computed directly from A and B, so BLT/BGE can keep ALUOp = SUB
//     like BEQ/BNE (Zero is then simply ignored by BLT/BGE).
//   - LUI / AUIPC use ADD:  LUI = 0 + imm,  AUIPC = PC + imm  (operand A is
//     selected in TopLevelProcessor through ALUSrcA).
// =====================================================================
module ALU (
    input  wire [31:0] A,
    input  wire [31:0] B,
    input  wire [3:0]  ALUControl,
    output reg  [31:0] ALUResult,
    output wire        Zero,
    output wire        LessThan          // NEW: 1 when signed(A) < signed(B)
);
    always @(*) begin
        case (ALUControl)
            4'b0000: ALUResult = A & B;
            4'b0001: ALUResult = A | B;
            4'b0010: ALUResult = A + B;
            4'b0011: ALUResult = A ^ B;
            4'b0100: ALUResult = A << B[4:0];
            4'b0101: ALUResult = A >> B[4:0];
            4'b0110: ALUResult = A - B;
            default: ALUResult = 32'b0;
        endcase
    end
    assign Zero     = (ALUResult == 32'b0);
    assign LessThan = ($signed(A) < $signed(B));       // NEW
endmodule

// ======================================================================
// INNER MODULE: addressDecoderTop   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// addressDecoderTop  -  memory system: decoder + data memory + LEDs + switches + button
//                                                        [MODIFIED: button input added]
// All LED/switch/button access goes through here (memory-mapped I/O) -
// the register file is NEVER wired directly to the board (project rule).
// =====================================================================
module addressDecoderTop (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] address,
    input  wire        readEnable,
    input  wire        writeEnable,
    input  wire [2:0]  funct3,
    input  wire [31:0] writeData,
    input  wire [15:0] switches,
    input  wire        button,          // NEW: debounced reset/FSM button
    output wire [31:0] readData,
    output wire [15:0] leds
);
    wire        DataMemWrite, DataMemRead, LEDWrite, SwitchReadEnable, ButtonReadEnable;
    wire [31:0] memData;
    reg  [15:0] led_reg;

    AddressDecoder u_dec (.address(address), .readEnable(readEnable), .writeEnable(writeEnable),
                          .DataMemWrite(DataMemWrite), .DataMemRead(DataMemRead),
                          .LEDWrite(LEDWrite), .SwitchReadEnable(SwitchReadEnable),
                          .ButtonReadEnable(ButtonReadEnable));

    DataMemory u_dmem (.clk(clk), .MemWrite(DataMemWrite), .address(address),
                       .funct3(funct3), .write_data(writeData), .read_data(memData));

    always @(posedge clk) begin               // LED register (write-only peripheral)
        if (rst)           led_reg <= 16'b0;
        else if (LEDWrite) led_reg <= writeData[15:0];
    end
    assign leds = led_reg;

    assign readData = DataMemRead      ? memData :
                      SwitchReadEnable ? {16'b0, switches} :
                      ButtonReadEnable ? {31'b0, button}   : 32'b0;
endmodule

// ======================================================================
// INNER MODULE: AddressDecoder   (instantiated by TopLevelProcessor)
// ======================================================================
// =====================================================================
// AddressDecoder  -  memory map                          [MODIFIED: new map]
// ---------------------------------------------------------------------
// Lab 8/11 map (0-511 data, 512 LEDs, 768 switches) cannot run the Lab 10
// program, which addresses its I/O at base 0x2000 (lui x9,2).  New map:
//     0x0000 - 0x01FF : Data memory (512 bytes)  - stack lives here (sp = 512)
//     0x2000          : LEDs          (write)
//     0x2004          : Switches      (read)
//     0x2008          : Reset button  (read)  - used by the Lab 10 FSM
// To use another base (e.g. lui x5,0x10000 -> 0x10000000) change IO_PAGE
// to address[31:12] of that base (0x10000 for 0x10000000).
// =====================================================================
module AddressDecoder #(
    parameter [19:0] IO_PAGE = 20'h00002        // address[31:12] of the I/O page
)(
    input  wire [31:0] address,
    input  wire        readEnable,
    input  wire        writeEnable,
    output wire        DataMemWrite,
    output wire        DataMemRead,
    output wire        LEDWrite,
    output wire        SwitchReadEnable,
    output wire        ButtonReadEnable
);
    wire is_dmem = (address[31:9]  == 23'b0);              // 0 - 511
    wire is_io   = (address[31:12] == IO_PAGE);            // I/O page
    wire [1:0] reg_sel = address[3:2];                     // word offset 0/4/8

    assign DataMemWrite     = writeEnable & is_dmem;
    assign DataMemRead      = readEnable  & is_dmem;
    assign LEDWrite         = writeEnable & is_io & (reg_sel == 2'b00);
    assign SwitchReadEnable = readEnable  & is_io & (reg_sel == 2'b01);
    assign ButtonReadEnable = readEnable  & is_io & (reg_sel == 2'b10);
endmodule

// ======================================================================
// INNER MODULE: DataMemory   (instantiated by TopLevelProcessor)
// ======================================================================
// Byte-addressable data memory covering addresses 0-511 (128 words), Lab 8.
// funct3 selects access size: 000 byte, 001 half, 010 word (loads sign-extend).
module DataMemory (
    input  wire        clk,
    input  wire        MemWrite,
    input  wire [31:0] address,
    input  wire [2:0]  funct3,
    input  wire [31:0] write_data,
    output reg  [31:0] read_data
);
    reg [31:0] mem [0:127];
    integer i;
    initial for (i = 0; i < 128; i = i + 1) mem[i] = 32'b0;

    wire [6:0]  widx = address[8:2];
    wire [31:0] word = mem[widx];

    // ---------------- read (combinational) ----------------
    always @(*) begin
        case (funct3[1:0])
            2'b00: case (address[1:0])                         // LB
                       2'd0: read_data = {{24{word[7]}},  word[7:0]};
                       2'd1: read_data = {{24{word[15]}}, word[15:8]};
                       2'd2: read_data = {{24{word[23]}}, word[23:16]};
                       default: read_data = {{24{word[31]}}, word[31:24]};
                   endcase
            2'b01: read_data = address[1] ? {{16{word[31]}}, word[31:16]}   // LH
                                          : {{16{word[15]}}, word[15:0]};
            default: read_data = word;                                       // LW
        endcase
    end

    // ---------------- write (synchronous) ----------------
    always @(posedge clk) begin
        if (MemWrite) begin
            case (funct3[1:0])
                2'b00: case (address[1:0])                     // SB
                           2'd0: mem[widx][7:0]   <= write_data[7:0];
                           2'd1: mem[widx][15:8]  <= write_data[7:0];
                           2'd2: mem[widx][23:16] <= write_data[7:0];
                           default: mem[widx][31:24] <= write_data[7:0];
                       endcase
                2'b01: if (address[1]) mem[widx][31:16] <= write_data[15:0];  // SH
                       else            mem[widx][15:0]  <= write_data[15:0];
                default: mem[widx] <= write_data;                              // SW
            endcase
        end
    end
endmodule