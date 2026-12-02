`timescale 1ns / 1ps
// =====================================================================
// debouncer  -  YOUR Lab 5 debouncer (parameterised push-button debouncer)
// ---------------------------------------------------------------------
// Logic is exactly the Lab 5 module.  Only ADJUSTMENTS (marked "ADJUSTED"):
//   1. sync_0, sync_1 and pbout now have initial values (= 0).  In Lab 5 they had
//      none, so in SIMULATION pbout stays 'X' until the first button change and
//      that X would reach the processor.  On the FPGA the values start at 0 anyway.
// HOW IT IS USED HERE: it runs on the 100 MHz BOARD clock (clk100), exactly like Lab 5,
// so WAIT_LIMIT = 20'hFFFFF means about 10.5 ms (2^20 cycles x 10 ns).
// Its output is then re-synchronised into the 1 MHz processor clock in FPGA_Top.v.
// Port/parameter names are the same as Lab 5: debouncer #(.WAIT_LIMIT(..)) (.clk, .pbin, .pbout)
// =====================================================================
module debouncer #(
    parameter WAIT_LIMIT = 20'hFFFFF
)(
    input  wire clk,
    input  wire pbin,
    output reg  pbout = 1'b0                 // ADJUSTED: initial value
);
    reg [19:0] count  = 20'd0;
    reg        sync_0 = 1'b0;                // ADJUSTED: initial value
    reg        sync_1 = 1'b0;                // ADJUSTED: initial value

    // two-flop synchroniser for the asynchronous button
    always @(posedge clk) begin
        sync_0 <= pbin;
        sync_1 <= sync_0;
    end

    // output changes only after the synchronised input has differed for WAIT_LIMIT cycles
    always @(posedge clk) begin
        if (sync_1 == pbout) begin
            count <= 20'd0;
        end else begin
            count <= count + 1'b1;
            if (count >= WAIT_LIMIT) begin
                pbout <= sync_1;
                count <= 20'd0;
            end
        end
    end
endmodule