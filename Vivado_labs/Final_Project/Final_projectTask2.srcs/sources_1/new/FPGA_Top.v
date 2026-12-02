`timescale 1ns / 1ps
// =====================================================================
// FPGA_Top  -  Basys3 top level (SET THIS AS THE SYNTHESIS TOP)        (NEW)
// ---------------------------------------------------------------------
// clk100  : 100 MHz board clock (W5)      btnC : CPU reset (U18)
// btnU    : FSM reset button, read by the program at 0x2008 (T18)
// btnL    : previous program (W19)        btnR : next program (T17)
// All buttons go through your Lab 5 debouncer (100 MHz clock, ~10.5 ms) before use.
// sw[15:0]: switches, read at 0x2004      led[15:0] : LEDs, written at 0x2000
//
// PROGRAM SELECTION (default set by PROGRAM parameter, switchable at runtime via btnL/btnR):
//     PROGRAM = 1 -> Task 1  : Lab 10 FSM countdown       (~1 s per step)
//     PROGRAM = 2 -> Task 2b : Fibonacci with stack, LEDs = fib(switches)
//     PROGRAM = 3 -> Task 2a : self-test of BLT/BGE/AUIPC, LEDs = 0x00FF if all pass
// =====================================================================
module FPGA_Top #(
    parameter PROGRAM        = 2,
    parameter DELAY_ITER     = 250000,          // 250000 iterations x 4 cycles / 1 MHz = 1 s
    parameter DEBOUNCE_LIMIT = 20'hFFFFF        // Lab 5 default: ~10.5 ms at 100 MHz (use ~20 in simulation)
)(
    input  wire        clk100,
    input  wire        btnC,
    input  wire        btnU,
    input  wire        btnL,
    input  wire        btnR,
    input  wire [15:0] sw,
    output wire [15:0] led
);
    // ---- 1 MHz processor clock ----
    wire clk_1MHz;
    ClockDivider #(.DIV(100)) u_clkdiv (.clk_in(clk100), .clk_out(clk_1MHz));

    // ---- Lab 5 debouncers on the 100 MHz board clock ----
    wire btnC_clean, btnU_clean, btnL_clean, btnR_clean;
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_rst  (.clk(clk100), .pbin(btnC), .pbout(btnC_clean));
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_btn  (.clk(clk100), .pbin(btnU), .pbout(btnU_clean));
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_btnL (.clk(clk100), .pbin(btnL), .pbout(btnL_clean));
    debouncer #(.WAIT_LIMIT(DEBOUNCE_LIMIT)) u_deb_btnR (.clk(clk100), .pbin(btnR), .pbout(btnR_clean));

    // ---- cross into the 1 MHz domain: 2-flop synchronisers + power-on reset ----
    reg [15:0] por = 16'hFFFF;                  // holds reset for 16 processor cycles after power-up
    reg        rs0 = 1'b1, rs1 = 1'b1;          // btnC_clean -> clk_1MHz
    reg        bt0 = 1'b0, bt1 = 1'b0;          // btnU_clean -> clk_1MHz
    reg        bl0 = 1'b0, bl1 = 1'b0, bl_prev = 1'b0; // btnL_clean -> clk_1MHz
    reg        br0 = 1'b0, br1 = 1'b0, br_prev = 1'b0; // btnR_clean -> clk_1MHz
    reg [15:0] sw_s0 = 0, sw_s1 = 0;            // switches   -> clk_1MHz
    reg [1:0]  prog_sel   = PROGRAM[1:0];       // active program (1, 2, or 3)
    reg        prog_reset = 1'b0;               // 1-cycle CPU reset pulse on program switch

    wire btnL_rise = bl1 & ~bl_prev;
    wire btnR_rise = br1 & ~br_prev;

    always @(posedge clk_1MHz) begin
        por     <= {por[14:0], 1'b0};
        rs0     <= btnC_clean;   rs1     <= rs0;
        bt0     <= btnU_clean;   bt1     <= bt0;
        bl0     <= btnL_clean;   bl1     <= bl0;   bl_prev <= bl1;
        br0     <= btnR_clean;   br1     <= br0;   br_prev <= br1;
        sw_s0   <= sw;           sw_s1   <= sw_s0;

        prog_reset <= 1'b0;
        if (btnR_rise && !btnL_rise) begin
            prog_sel   <= (prog_sel == 2'd3) ? 2'd1 : (prog_sel + 2'd1);
            prog_reset <= 1'b1;
        end else if (btnL_rise && !btnR_rise) begin
            prog_sel   <= (prog_sel == 2'd1) ? 2'd3 : (prog_sel - 2'd1);
            prog_reset <= 1'b1;
        end
    end
    wire cpu_reset = por[15] | rs1 | prog_reset;

    // ---- the processor ----
    TopLevelProcessor #(.PROGRAM(PROGRAM), .DELAY_ITER(DELAY_ITER)) u_cpu (
        .clk(clk_1MHz), .reset(cpu_reset),
        .switches(sw_s1), .button(bt1), .prog_sel(prog_sel), .leds(led));
endmodule