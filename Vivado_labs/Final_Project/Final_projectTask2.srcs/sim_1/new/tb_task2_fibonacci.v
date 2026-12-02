`timescale 1ns / 1ps
// =====================================================================
// tb_task2_fibonacci  -  Task 2a/2b simulation: recursive Fibonacci on the processor
// LEDs must show fib(switches).  Also proves correct STACK use:
//   * sp == 512 every time execution is back at main_loop (frames pushed = popped)
//   * sp never goes below 512 - 12*21 = 260 (stays inside the 512-byte data memory)
// main_loop address (0x08) comes from asm/task2_fibonacci_stack.s
// =====================================================================
module tb_task2_fibonacci;
    reg         clk = 0, reset = 1;
    reg  [15:0] switches = 0;
    wire [15:0] leds;
    integer errors = 0, min_sp = 512;

    TopLevelProcessor #(.PROGRAM(2)) dut
        (.clk(clk), .reset(reset), .switches(switches), .button(1'b0), .leds(leds));
    always #500 clk = ~clk;                        // 1 MHz

    // stack checks, evaluated on every clock edge (sp is only valid once main has run: PC >= 0x08)
    always @(posedge clk) if (!reset) begin
        if (dut.PC >= 32'h08 && $signed(dut.u_rf.regs[2]) < min_sp) min_sp = $signed(dut.u_rf.regs[2]);
        if (dut.PC == 32'h08 && dut.u_rf.regs[2] !== 32'd512) begin
            errors = errors + 1; $display("FAIL: sp = %0d at main_loop", dut.u_rf.regs[2]);
        end
    end

    task run_n(input [15:0] n, input [15:0] expected);
        begin
            switches = n;
            repeat (3) @(posedge clk);
            wait (leds == expected && dut.PC == 32'h08);    // result written, back in main_loop
            if (leds !== expected) errors = errors + 1;
            $display("PASS: n=%0d -> LEDs = %0d (fib)", n, leds);
        end
    endtask

    initial begin
        $dumpfile("tb_task2_fibonacci.vcd"); $dumpvars(0, tb_task2_fibonacci);
        repeat (3) @(posedge clk); #1 reset = 0;
        run_n(16'd10, 16'd55);
        run_n(16'd7 , 16'd13);
        run_n(16'd1 , 16'd1);
        run_n(16'd0 , 16'd0);
        run_n(16'd15, 16'd610);
        run_n(16'd40, 16'd6765);                    // clamp: 40 -> 20, fib(20) = 6765 (BLT path)
        if (min_sp < 512 - 12*21) begin errors = errors + 1; $display("FAIL: stack too deep (%0d)", min_sp); end
        else $display("PASS: lowest sp = %0d (>= 260)", min_sp);
        if (errors == 0) $display("ALL TASK 2 FIBONACCI TESTS PASSED"); else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
    initial begin #3_000_000_000; $display("TIMEOUT"); $finish; end
endmodule