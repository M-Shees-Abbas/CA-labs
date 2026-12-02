`timescale 1ns / 1ps
// =====================================================================
// ClockDivider  -  100 MHz board clock -> 1 MHz processor clock   (NEW, project requirement)
// ---------------------------------------------------------------------
// DIV = 100 : clk_out toggles every DIV/2 = 50 input cycles -> 100 MHz / 100 = 1 MHz.
// The CLOCK_BUFFER_TYPE attribute makes Vivado put the divided clock on a global
// clock buffer (BUFG) so it is routed as a proper clock.  The XDC file declares it
// with create_generated_clock so timing is analysed at 1 MHz (1000 ns period).
// =====================================================================
module ClockDivider #(
    parameter DIV = 100
)(
    input  wire clk_in,
    output wire clk_out
);
    reg [$clog2(DIV)-1:0] count = 0;
    (* CLOCK_BUFFER_TYPE = "BUFG" *) reg clk_reg = 1'b0;

    always @(posedge clk_in) begin
        if (count == (DIV/2) - 1) begin
            count   <= 0;
            clk_reg <= ~clk_reg;
        end else
            count <= count + 1'b1;
    end
    assign clk_out = clk_reg;
endmodule