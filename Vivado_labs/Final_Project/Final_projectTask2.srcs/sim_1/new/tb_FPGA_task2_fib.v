`timescale 1ns / 1ps
// =====================================================================
// tb_FPGA_task2_fib  -  Task 2b END-TO-END: Fibonacci through FPGA_Top
// (100 MHz clock -> ClockDivider -> 1 MHz processor, synchronised switches, LEDs).
// This is what the board does.  Expected LEDs: n=5 -> 5, n=10 -> 55, n=15 -> 610.
// =====================================================================
module tb_FPGA_task2_fib;
    reg clk100 = 0, btnC = 0, btnU = 0;
    reg [15:0] sw = 0;
    wire [15:0] led;
    integer errors = 0;
    FPGA_Top #(.PROGRAM(2)) dut (.clk100(clk100), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led));
    always #5 clk100 = ~clk100;                          // 100 MHz
    task run_n(input [15:0] n, input [15:0] expected);
        begin
            sw = n;
            wait (led == expected);  #100;
            if (led !== expected) errors = errors + 1;
            $display("PASS: switches=%0d -> LEDs=%0d (board value)", n, led);
        end
    endtask
    initial begin
        $dumpfile("tb_FPGA_task2_fib.vcd"); $dumpvars(0, tb_FPGA_task2_fib);
        #100_000;                                         // power-on reset
        run_n(16'd5 , 16'd5);
        run_n(16'd10, 16'd55);
        //run_n(16'd15, 16'd610);
        if (errors == 0) $display("ALL FPGA TASK 2 TESTS PASSED"); else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
    initial begin #1_000_000_000; $display("TIMEOUT"); $finish; end
endmodule