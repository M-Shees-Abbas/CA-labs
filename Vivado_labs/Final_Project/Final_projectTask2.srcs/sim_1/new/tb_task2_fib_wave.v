`timescale 1ns / 1ps
// =====================================================================
// tb_task2_fib_wave  -  SHORT Fibonacci run made for the report waveform (n = 5)
// Use THIS testbench for the stack screenshot: fib(5) finishes in about 0.4 ms,
// so sp (x2) shows a clear stair-case down (pushes) and back up (pops) to 512.
// Add to the waveform: PC, instruction, dut.u_rf.regs[2] (sp), dut.u_rf.regs[10] (a0),
// dut.u_rf.regs[1] (ra), leds.  Expected: leds = 5, lowest sp = 452 (5 nested frames x 12 bytes).
// =====================================================================
module tb_task2_fib_wave;
    reg clk = 0, reset = 1;
    reg [15:0] switches = 16'd5;
    wire [15:0] leds;
    integer min_sp = 512, cycles = 0;
    TopLevelProcessor #(.PROGRAM(2)) dut
        (.clk(clk), .reset(reset), .switches(switches), .button(1'b0), .leds(leds));
    always #500 clk = ~clk;                      // 1 MHz
    always @(posedge clk) if (!reset) begin
        cycles = cycles + 1;
        if (dut.PC >= 32'h08 && $signed(dut.u_rf.regs[2]) < min_sp) min_sp = $signed(dut.u_rf.regs[2]);
    end
    initial begin
        $dumpfile("tb_task2_fib_wave.vcd"); $dumpvars(0, tb_task2_fib_wave);
        repeat (3) @(posedge clk); #1 reset = 0;
        wait (leds == 16'd5);
        repeat (20) @(posedge clk);
        $display("fib(5) = %0d on LEDs after %0d cycles (%0d us); lowest sp = %0d", leds, cycles, cycles, min_sp);
        $finish;
    end
endmodule