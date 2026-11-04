`timescale 1ns / 1ps

// Lab 6 top level: ALU + FSM, using the Lab 5 interface modules.
//
// Note on Lab 5 module names (they are swapped compared to what you might expect):
//   module "leds"     (leds.v)       -> reads the 16 board switches   (readData)
//   module "switches" (switches_v.v) -> holds the value shown on the LEDs (leds output)
//   module "debouncer" (rst_db.v)    -> button debouncer (pbin -> pbout)
//
// Switch mapping:
//   sw[3:0] = ALUControl
//   sw[5:4] = which byte of the 32-bit result to show (0 = lowest byte)
// LED mapping:
//   led[7:0]   = selected byte of ALUResult
//   led[11:8]  = ALUControl that was used
//   led[12]    = 0
//   led[14:13] = byte select
//   led[15]    = Zero flag
//
// btnC = run the FSM once, btnR = reset

module top (
    input         clk,       // 100 MHz
    input         btnC,      // step / run
    input         btnR,      // reset
    input  [15:0] sw,
    output [15:0] led
);

    // ------------------------------------------------------------
    // Debounce the buttons (Lab 5 debouncer)
    // ------------------------------------------------------------
    wire rst;
    wire btn_clean;

    debouncer db_rst (.clk(clk), .pbin(btnR), .pbout(rst));
    debouncer db_btn (.clk(clk), .pbin(btnC), .pbout(btn_clean));

    // One-cycle pulse when the button is pressed
    reg  btn_prev = 1'b0;
    wire btn_pulse = btn_clean & ~btn_prev;

    always @(posedge clk) btn_prev <= btn_clean;

    // ------------------------------------------------------------
    // Fixed operands
    // ------------------------------------------------------------
    wire [31:0] A = 32'h10101010;
    wire [31:0] B = 32'h01010101;

    // ------------------------------------------------------------
    // FSM signals
    // ------------------------------------------------------------
    localparam IDLE    = 3'd0;
    localparam READ    = 3'd1;
    localparam CAPTURE = 3'd2;
    localparam EXEC    = 3'd3;
    localparam WRITE   = 3'd4;

    reg [2:0] state = IDLE;

    reg [3:0]  ctrl_reg   = 4'd0;
    reg [1:0]  byte_reg   = 2'd0;
    reg [31:0] result_reg = 32'd0;
    reg        zero_reg   = 1'b0;

    // ------------------------------------------------------------
    // ALU
    // ------------------------------------------------------------
    wire [31:0] alu_result;
    wire        alu_zero;

    ALU alu_inst (
        .A(A),
        .B(B),
        .ALUControl(ctrl_reg),
        .ALUResult(alu_result),
        .Zero(alu_zero)
    );

    // ------------------------------------------------------------
    // Switch reader (Lab 5 module "leds")
    // ------------------------------------------------------------
    wire        sw_read_en = (state == READ);
    wire [31:0] sw_data;

    leds switch_reader (
        .clk(clk),
        .rst(rst),
        .btns(16'd0),
        .writeData(32'd0),
        .writeEnable(1'b0),
        .readEnable(sw_read_en),
        .memAddress(30'd0),
        .switches(sw),
        .readData(sw_data)
    );

    // ------------------------------------------------------------
    // LED writer (Lab 5 module "switches")
    // ------------------------------------------------------------
    // Pick which byte of the result goes to the LEDs
    reg [7:0] result_byte;
    always @(*) begin
        case (byte_reg)
            2'd0: result_byte = result_reg[7:0];
            2'd1: result_byte = result_reg[15:8];
            2'd2: result_byte = result_reg[23:16];
            2'd3: result_byte = result_reg[31:24];
        endcase
    end

    // led[15] = Zero, led[14:13] = byte select, led[12] = 0,
    // led[11:8] = ALUControl, led[7:0] = result byte
    wire [15:0] led_word = {zero_reg, byte_reg, 1'b0, ctrl_reg, result_byte};

    wire led_write_en = (state == WRITE);

    switches led_writer (
        .clk(clk),
        .rst(rst),
        .writeData({16'd0, led_word}),
        .writeEnable(led_write_en),
        .readEnable(1'b0),
        .memAddress(30'd0),
        .readData(),
        .leds(led)
    );

    // ------------------------------------------------------------
    // FSM: IDLE -> READ -> CAPTURE -> EXEC -> WRITE -> IDLE
    // ------------------------------------------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state      <= IDLE;
            ctrl_reg   <= 4'd0;
            byte_reg   <= 2'd0;
            result_reg <= 32'd0;
            zero_reg   <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (btn_pulse)
                        state <= READ;
                end

                READ: begin
                    // switch reader is latching the switches this cycle
                    state <= CAPTURE;
                end

                CAPTURE: begin
                    // switch value is now in sw_data
                    ctrl_reg <= sw_data[3:0];
                    byte_reg <= sw_data[5:4];
                    state    <= EXEC;
                end

                EXEC: begin
                    // ALU now uses the new ALUControl, so its output is valid
                    result_reg <= alu_result;
                    zero_reg   <= alu_zero;
                    state      <= WRITE;
                end

                WRITE: begin
                    // LED writer is latching led_word this cycle
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
