`timescale 1ns / 1ps
// =====================================================================
// FPGA_Top  -  Basys3 top level (SET THIS AS THE SYNTHESIS TOP)        (NEW)
// ---------------------------------------------------------------------
// clk100  : 100 MHz board clock (W5)      btnC : CPU reset (U18)
// btnU    : FSM reset button, read by the program at 0x2008 (T18)
// Both buttons go through your Lab 5 debouncer (100 MHz clock, ~10.5 ms) before use.
// sw[15:14]: 2-bit program-select MUX:
//     2'b00 -> default (PROGRAM parameter)
//     2'b01 -> Task 1  : Lab 10 FSM countdown       (~1 s per step)
//     2'b10 -> Task 2b : Fibonacci with stack, LEDs = fib(sw[13:0])
//     2'b11 -> Task 2a : self-test of BLT/BGE/AUIPC, LEDs = 0x00FF if all pass
// sw[13:0] : program data switches, read at 0x2004 (upper 2 bits masked to 0)
// led[15:0]: LEDs, written at 0x2000
// =====================================================================
module FPGA_Top #(
    parameter PROGRAM        = 2,
    parameter DELAY_ITER     = 250000,          // 250000 iterations x 4 cycles / 1 MHz = 1 s
    parameter DEBOUNCE_LIMIT = 20'hFFFFF        // Lab 5 default: ~10.5 ms at 100 MHz (use ~20 in simulation)
)(
    input  wire        clk100,
    input  wire        btnC,
    input  wire        btnU,
    input  wire [15:0] sw,
    output wire [15:0] led
);
    // ---- 1 MHz processor clock ----
    wire clk_1MHz;
    ClockDivider #(.DIV(100)) u_clkdiv (.clk_in(clk100), .clk_out(clk_1MHz));

    // ---- Lab 5 debouncers on the 100 MHz board clock ----
    wire btnC_clean, btnU_clean;
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_rst (.clk(clk100), .pbin(btnC), .pbout(btnC_clean));
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_btn (.clk(clk100), .pbin(btnU), .pbout(btnU_clean));

    // ---- cross into the 1 MHz domain: 2-flop synchronisers + power-on reset ----
    reg [15:0] por = 16'hFFFF;                  // holds reset for 16 processor cycles after power-up
    reg        rs0 = 1'b1, rs1 = 1'b1;          // btnC_clean -> clk_1MHz
    reg        bt0 = 1'b0, bt1 = 1'b0;          // btnU_clean -> clk_1MHz
    reg [15:0] sw_s0 = 0, sw_s1 = 0;            // switches   -> clk_1MHz
    reg [1:0]  prog_prev  = 2'b00;              // previous sw[15:14] to detect program change
    reg        prog_reset = 1'b0;               // 1-cycle CPU reset pulse on program switch

    // 2-bit MUX: 00 = default PROGRAM parameter, 01 = Prog 1, 10 = Prog 2, 11 = Prog 3
    wire [1:0] prog_sel = (sw_s1[15:14] == 2'b00) ? PROGRAM[1:0] : sw_s1[15:14];

    always @(posedge clk_1MHz) begin
        por        <= {por[14:0], 1'b0};
        rs0        <= btnC_clean;   rs1 <= rs0;
        bt0        <= btnU_clean;   bt1 <= bt0;
        sw_s0      <= sw;           sw_s1 <= sw_s0;
        prog_prev  <= sw_s1[15:14];
        prog_reset <= (sw_s1[15:14] != prog_prev);
    end
    wire cpu_reset = por[15] | rs1 | prog_reset;

    // ---- the processor (mask sw[15:14] so program-select switches don't affect program input) ----
    TopLevelProcessor #(.PROGRAM(PROGRAM), .DELAY_ITER(DELAY_ITER)) u_cpu (
        .clk(clk_1MHz), .reset(cpu_reset),
        .switches({2'b00, sw_s1[13:0]}), .button(bt1), .prog_sel(prog_sel), .leds(led));
endmodule