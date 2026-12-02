`timescale 1ns / 1ps
// =====================================================================
// tb_FPGA_Top  -  checks the 100 MHz -> 1 MHz clock divider and runs the full FPGA top level
// (PROGRAM = 3 self-test through ClockDivider, reset logic and synchronisers).
// =====================================================================
module tb_FPGA_Top;
    reg clk100 = 0, btnC = 0, btnU = 0, btnL = 0, btnR = 0;
    reg [15:0] sw = 0;
    wire [15:0] led;
    integer errors = 0;
    time t_prev = 0, period = 0;

    FPGA_Top #(.PROGRAM(3)) dut (.clk100(clk100), .btnC(btnC), .btnU(btnU), .btnL(btnL), .btnR(btnR), .sw(sw), .led(led));
    always #5 clk100 = ~clk100;                    // 100 MHz

    always @(posedge dut.clk_1MHz) begin           // measure processor-clock period
        if (t_prev != 0) period = $time - t_prev;
        t_prev = $time;
    end

    initial begin
        $dumpfile("tb_FPGA_Top.vcd"); $dumpvars(0, tb_FPGA_Top);
        #200_000;                                  // 200 us = 200 processor cycles
        if (period == 1000) $display("PASS: processor clock period = %0d ns = 1 MHz", period);
        else begin errors = errors + 1; $display("FAIL: processor clock period = %0d ns", period); end
        #1_000_000;                                // let the program finish
        if (led === 16'h00FF) $display("PASS: LEDs = 0x00FF through the full FPGA top level");
        else begin errors = errors + 1; $display("FAIL: LEDs = 0x%04h", led); end
        if (errors == 0) $display("ALL FPGA_TOP TESTS PASSED"); else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule