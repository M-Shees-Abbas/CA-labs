`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// testbenches.v : RegisterFile_tb (register file only)
//                 RF_ALU_FSM_tb   (integrated FSM + ALU + register file)
// Set the desired testbench as the simulation top module.
//////////////////////////////////////////////////////////////////////////////

//////////////////////////////////////////////////////////////////////////////
// RegisterFile_tb.v : directed self-checking testbench for reg_file
//////////////////////////////////////////////////////////////////////////////
module RegisterFile_tb;
    reg         clk = 0, rst = 1, WriteEnable = 0;
    reg  [4:0]  rs1 = 0, rs2 = 0, rd = 0;
    reg  [31:0] WriteData = 0;
    wire [31:0] ReadData1, ReadData2;
    integer pass = 0, fail = 0, k;

    reg_file dut (.clk(clk), .rst(rst), .WriteEnable(WriteEnable),
                  .rs1(rs1), .rs2(rs2), .rd(rd), .WriteData(WriteData),
                  .ReadData1(ReadData1), .ReadData2(ReadData2));

    always #5 clk = ~clk;

    task check(input ok, input [8*40-1:0] name);
        begin
            if (ok) begin pass = pass + 1; $display("[PASS] %0s", name); end
            else    begin fail = fail + 1; $display("[FAIL] %0s  (rd1=%h rd2=%h)", name, ReadData1, ReadData2); end
        end
    endtask

    task write(input [4:0] r, input [31:0] d);
        begin
            @(negedge clk); rd = r; WriteData = d; WriteEnable = 1;
            @(negedge clk); WriteEnable = 0;
        end
    endtask

    initial begin
        $dumpfile("RegisterFile_tb.vcd"); $dumpvars(0, RegisterFile_tb);

        repeat (2) @(negedge clk);
        rst = 0;

        // 1. write then read back
        write(5'd1, 32'hDEADBEEF);
        write(5'd2, 32'h12345678);
        rs1 = 5'd1; rs2 = 5'd2; #1;
        check(ReadData1 === 32'hDEADBEEF, "write/read x1");
        check(ReadData2 === 32'h12345678, "write/read x2 (2nd port)");

        // 2. x0 hardwired to zero
        write(5'd0, 32'hFFFFFFFF);
        rs1 = 5'd0; #1;
        check(ReadData1 === 32'b0, "x0 stays zero after write");

        // 3. WriteEnable = 0 must not write
        @(negedge clk); rd = 5'd3; WriteData = 32'hAAAAAAAA; WriteEnable = 0;
        @(negedge clk); rs1 = 5'd3; #1;
        check(ReadData1 === 32'b0, "no write when WriteEnable=0");

        // 4. read-after-write in the next cycle
        write(5'd31, 32'hCAFEF00D);
        rs1 = 5'd31; #1;
        check(ReadData1 === 32'hCAFEF00D, "read-after-write x31");

        // 5. same register on both read ports
        rs1 = 5'd1; rs2 = 5'd1; #1;
        check(ReadData1 === ReadData2, "both ports same register");

        // 6. all registers write/read
        for (k = 1; k < 32; k = k + 1) write(k[4:0], 32'h1000 + k);
        begin : allchk
            reg okall; okall = 1;
            for (k = 1; k < 32; k = k + 1) begin
                rs1 = k[4:0]; #1;
                if (ReadData1 !== 32'h1000 + k) okall = 0;
            end
            check(okall, "all 31 registers independent");
        end

        // 7. reset clears everything
        @(negedge clk); rst = 1;
        @(negedge clk); rst = 0;
        rs1 = 5'd1; rs2 = 5'd31; #1;
        check(ReadData1 === 0 && ReadData2 === 0, "reset clears registers");

        $display("RegisterFile_tb: %0d passed, %0d failed", pass, fail);
        $finish;
    end
endmodule

//////////////////////////////////////////////////////////////////////////////
// RF_ALU_FSM_tb.v : integrated FSM testbench for Register File + ALU
//
// FSM:  IDLE -> INIT_REGS -> (READ_REGISTERS -> ALU_OPERATION ->
//       WRITE_REGISTERS -> VERIFY_RAW) x8 -> (CHECK_SETUP -> CHECK_ZERO) x2
//       -> FLAG_CHECK -> DONE
//
// Register map
//   x1 = 0x10101010   x2 = 0x01010101   x3 = 0x00000005   x11 = 0x10101010
//   x4  = x1 + x2     x5  = x1 - x2     x6  = x1 & x2     x7  = x1 | x2
//   x8  = x1 ^ x2     x9  = x1 << 1     x10 = x1 >> 1
//   x0  <- ALU result attempt (must stay 0)
//   BEQ-style: x1 vs x11 (equal)   -> zero=1 -> flag x12 = 1 written
//              x1 vs x2  (unequal) -> zero=0 -> flag x13 NOT written (stays 0)
//////////////////////////////////////////////////////////////////////////////
module RF_ALU_FSM_tb;

    // ---------------- clock / reset / start ----------------
    reg clk = 0, rst = 1, start = 0;
    always #5 clk = ~clk;

    // ---------------- DUT signals ----------------
    reg         WriteEnable;
    reg  [4:0]  rs1, rs2, rd;
    reg  [31:0] WriteData;
    wire [31:0] ReadData1, ReadData2;

    reg         cin;
    reg  [3:0]  alu_op;
    wire [31:0] alu_result;
    wire        alu_cout, alu_zero;

    // ---------------- instantiate modules ----------------
    reg_file RF (
        .clk(clk), .rst(rst), .WriteEnable(WriteEnable),
        .rs1(rs1), .rs2(rs2), .rd(rd), .WriteData(WriteData),
        .ReadData1(ReadData1), .ReadData2(ReadData2)
    );

    alu_32bit ALU (
        .clk(clk), .a(ReadData1), .b(ReadData2), .cin(cin),
        .ALU_op(alu_op), .cout(alu_cout), .result(alu_result), .zero(alu_zero)
    );

    // ---------------- constants ----------------
    localparam [31:0] X1_VAL  = 32'h10101010;
    localparam [31:0] X2_VAL  = 32'h01010101;
    localparam [31:0] X3_VAL  = 32'h00000005;
    localparam [31:0] X11_VAL = 32'h10101010;

    localparam [3:0] OP_AND = 4'd0, OP_OR  = 4'd1, OP_XOR = 4'd2,
                     OP_ADD = 4'd3, OP_SUB = 4'd4, OP_SLL = 4'd5, OP_SRL = 4'd6;

    // ---------------- FSM states ----------------
    localparam [3:0]
        IDLE            = 4'd0,
        INIT_REGS       = 4'd1,
        READ_REGISTERS  = 4'd2,
        ALU_OPERATION   = 4'd3,
        WRITE_REGISTERS = 4'd4,
        VERIFY_RAW      = 4'd5,
        CHECK_SETUP     = 4'd6,
        CHECK_ZERO      = 4'd7,
        FLAG_CHECK      = 4'd8,
        DONE            = 4'd9;

    reg [3:0] state, next_state;

    reg [2:0]  init_idx;     // 0..3
    reg [3:0]  op_idx;       // 0..7
    reg        cmp_idx;      // 0 = equal compare, 1 = unequal compare
    reg [31:0] wr_data_q;    // data written (for read-after-write check)

    integer pass_cnt = 0, fail_cnt = 0;

    // ---------------- helper functions ----------------
    function [3:0] cur_op(input [3:0] i);
        case (i)
            4'd0: cur_op = OP_ADD;
            4'd1: cur_op = OP_SUB;
            4'd2: cur_op = OP_AND;
            4'd3: cur_op = OP_OR;
            4'd4: cur_op = OP_XOR;
            4'd5: cur_op = OP_SLL;
            4'd6: cur_op = OP_SRL;
            default: cur_op = OP_ADD;       // idx 7: ADD -> x0
        endcase
    endfunction

    function [4:0] cur_rd(input [3:0] i);
        cur_rd = (i == 4'd7) ? 5'd0 : (5'd4 + {1'b0, i});   // x4..x10, then x0
    endfunction

    function [31:0] golden(input [3:0] op, input [31:0] a, input [31:0] b);
        case (op)
            OP_AND: golden = a & b;
            OP_OR : golden = a | b;
            OP_XOR: golden = a ^ b;
            OP_ADD: golden = a + b;
            OP_SUB: golden = a - b;
            OP_SLL: golden = a << 1;
            OP_SRL: golden = a >> 1;
            default: golden = 32'b0;
        endcase
    endfunction

    function golden_cout(input [3:0] op, input [31:0] a, input [31:0] b);
        reg [32:0] t;
        begin
            t = {1'b0, a} + {1'b0, b};
            case (op)
                OP_ADD:  golden_cout = t[32];
                OP_SUB:  golden_cout = (a >= b);    // 1 = no borrow
                default: golden_cout = 1'b0;
            endcase
        end
    endfunction

    function [8*16-1:0] state_name(input [3:0] s);
        case (s)
            IDLE:            state_name = "IDLE";
            INIT_REGS:       state_name = "INIT_REGS";
            READ_REGISTERS:  state_name = "READ_REGISTERS";
            ALU_OPERATION:   state_name = "ALU_OPERATION";
            WRITE_REGISTERS: state_name = "WRITE_REGISTERS";
            VERIFY_RAW:      state_name = "VERIFY_RAW";
            CHECK_SETUP:     state_name = "CHECK_SETUP";
            CHECK_ZERO:      state_name = "CHECK_ZERO";
            FLAG_CHECK:      state_name = "FLAG_CHECK";
            DONE:            state_name = "DONE";
            default:         state_name = "???";
        endcase
    endfunction

    task check(input ok, input [8*32-1:0] name);
        begin
            if (ok) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] t=%0t  %0s", $time, name);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] t=%0t  %0s", $time, name);
            end
        end
    endtask

    // ---------------- FSM: combinational outputs / next state ----------------
    reg [4:0]  init_rd;
    reg [31:0] init_val;

    always @* begin
        case (init_idx)
            3'd0:    begin init_rd = 5'd1;  init_val = X1_VAL;  end
            3'd1:    begin init_rd = 5'd2;  init_val = X2_VAL;  end
            3'd2:    begin init_rd = 5'd3;  init_val = X3_VAL;  end
            default: begin init_rd = 5'd11; init_val = X11_VAL; end
        endcase
    end

    always @* begin
        next_state  = state;
        WriteEnable = 1'b0;
        rs1 = 5'd0;  rs2 = 5'd0;  rd = 5'd0;
        WriteData   = 32'b0;
        alu_op      = OP_ADD;
        cin         = 1'b0;

        case (state)
            IDLE: if (start) next_state = INIT_REGS;

            INIT_REGS: begin                       // write known constants
                WriteEnable = 1'b1;
                rd          = init_rd;
                WriteData   = init_val;
                if (init_idx == 3'd3) next_state = READ_REGISTERS;
            end

            READ_REGISTERS: begin                  // select x1, x2
                rs1 = 5'd1; rs2 = 5'd2; alu_op = cur_op(op_idx);
                next_state = ALU_OPERATION;
            end

            ALU_OPERATION: begin                   // ALU result valid here
                rs1 = 5'd1; rs2 = 5'd2; alu_op = cur_op(op_idx);
                next_state = WRITE_REGISTERS;
            end

            WRITE_REGISTERS: begin                 // write ALU result to rd
                rs1 = 5'd1; rs2 = 5'd2; alu_op = cur_op(op_idx);
                WriteEnable = 1'b1;
                rd          = cur_rd(op_idx);
                WriteData   = alu_result;
                next_state  = VERIFY_RAW;
            end

            VERIFY_RAW: begin                      // read it back next cycle
                rs1 = cur_rd(op_idx);
                next_state = (op_idx == 4'd7) ? CHECK_SETUP : READ_REGISTERS;
            end

            CHECK_SETUP: begin                     // BEQ-style compare setup
                rs1 = 5'd1;
                rs2 = cmp_idx ? 5'd2 : 5'd11;
                alu_op = OP_SUB;
                next_state = CHECK_ZERO;
            end

            CHECK_ZERO: begin                      // conditional flag write
                rs1 = 5'd1;
                rs2 = cmp_idx ? 5'd2 : 5'd11;
                alu_op = OP_SUB;
                WriteEnable = alu_zero;            // only write if equal
                rd          = cmp_idx ? 5'd13 : 5'd12;
                WriteData   = 32'd1;
                next_state  = cmp_idx ? FLAG_CHECK : CHECK_SETUP;
            end

            FLAG_CHECK: begin
                rs1 = 5'd12; rs2 = 5'd13;
                next_state = DONE;
            end

            DONE: next_state = DONE;
            default: next_state = IDLE;
        endcase
    end

    // ---------------- FSM: sequential + self-checks ----------------
    always @(posedge clk) begin
        if (rst) begin
            state     <= IDLE;
            init_idx  <= 3'd0;
            op_idx    <= 4'd0;
            cmp_idx   <= 1'b0;
            wr_data_q <= 32'b0;
        end else begin
            state <= next_state;

            case (state)
                INIT_REGS:
                    if (init_idx != 3'd3) init_idx <= init_idx + 1'b1;

                ALU_OPERATION: begin
                    // operands coming out of the register file
                    check(ReadData1 === X1_VAL, "ALU input a = x1");
                    check(ReadData2 === X2_VAL, "ALU input b = x2");
                    // ALU result and carry
                    check(alu_result === golden(cur_op(op_idx), ReadData1, ReadData2),
                          "ALU result correct");
                    check(alu_cout === golden_cout(cur_op(op_idx), ReadData1, ReadData2),
                          "ALU cout correct");
                    $display("       op=%0d  a=%h b=%h  result=%h cout=%b zero=%b",
                             cur_op(op_idx), ReadData1, ReadData2,
                             alu_result, alu_cout, alu_zero);
                end

                WRITE_REGISTERS:
                    wr_data_q <= alu_result;

                VERIFY_RAW: begin
                    // register written last cycle must read back (x0 -> 0)
                    check(ReadData1 === ((cur_rd(op_idx) == 5'd0) ? 32'b0 : wr_data_q),
                          "read-after-write");
                    if (cur_rd(op_idx) == 5'd0)
                        check(ReadData1 === 32'b0, "x0 stays zero");
                    op_idx <= op_idx + 1'b1;
                end

                CHECK_ZERO: begin
                    check(alu_zero === ~cmp_idx, "ALU zero flag (BEQ)");
                    if (!cmp_idx) cmp_idx <= 1'b1;
                end

                FLAG_CHECK: begin
                    check(ReadData1 === 32'd1, "flag x12 written (equal)");
                    check(ReadData2 === 32'd0, "flag x13 not written (!equal)");
                end
            endcase
        end
    end

    // ---------------- print FSM state transitions ----------------
    always @(state)
        $display("[FSM ] t=%0t  -> %0s  (op_idx=%0d)", $time, state_name(state), op_idx);

    // ---------------- stimulus / summary ----------------
    initial begin
        $dumpfile("RF_ALU_FSM_tb.vcd");
        $dumpvars(0, RF_ALU_FSM_tb);

        repeat (3) @(posedge clk);
        #1 rst = 0;
        @(posedge clk); #1 start = 1;
        @(posedge clk); #1 start = 0;

        wait (state == DONE);
        repeat (3) @(posedge clk);

        // final register-file dump
        $display("---- final register contents ----");
        begin : dump
            integer r;
            for (r = 0; r < 14; r = r + 1)
                $display("x%0d = %h", r, RF.regs[r]);
        end

        $display("=================================================");
        $display(" RESULT: %0d checks passed, %0d failed", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display(" ALL TESTS PASSED");
        else               $display(" SOME TESTS FAILED");
        $display("=================================================");
        $finish;
    end

    // watchdog
    initial begin
        #20000;
        $display("[ERROR] timeout - FSM did not reach DONE");
        $finish;
    end
endmodule