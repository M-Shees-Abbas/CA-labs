`timescale 1ns / 1ps
// =====================================================================
// tb_task2_selftest  -  assembly-level verification of BLT, BGE and AUIPC
// asm/task2_instruction_selftest.s writes its pass mask to the LEDs: 0x00FF = all 8 tests pass.
//   bit0..2 BLT (taken, not taken, equal)   bit3..5 BGE (taken, equal, not taken)
//   bit6..7 AUIPC (offset 0, upper-immediate)
// =====================================================================
module tb_task2_selftest;
    reg clk = 0, reset = 1;
    wire [15:0] leds;
    TopLevelProcessor #(.PROGRAM(3)) dut
        (.clk(clk), .reset(reset), .switches(16'd0), .button(1'b0), .leds(leds));
    always #500 clk = ~clk;                        // 1 MHz
    initial begin
        $dumpfile("tb_task2_selftest.vcd"); $dumpvars(0, tb_task2_selftest);
        repeat (3) @(posedge clk); #1 reset = 0;
        repeat (200) @(posedge clk);
        $display("pass mask x28 = 0x%02h   LEDs = 0x%04h   PC = 0x%02h (halt loop at 0x88)",
                 dut.u_rf.regs[28][7:0], leds, dut.PC);
        if (leds === 16'h00FF && dut.PC == 32'h88) $display("ALL 8 INSTRUCTION TESTS PASSED (BLT, BGE, AUIPC)");
        else $display("FAIL: mask 0x%02h (a missing bit shows which test failed)", leds[7:0]);
        $finish;
    end
endmodule