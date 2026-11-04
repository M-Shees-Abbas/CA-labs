`timescale 1ns / 1ps


module top_control (
    input  wire        clk,
    input  wire        pbin,             
    input  wire [15:0] physical_sw,
    output wire [15:0] physical_leds
);

    wire rst_clean;
    debouncer rst_db (.clk(clk), .pbin(pbin), .pbout(rst_clean));

    // Switch reader (Lab 5 module)
    wire [31:0] sw_read_data;
    leds u_sw (
        .clk(clk), .rst(rst_clean), .btns(16'd0),
        .writeData(32'd0), .writeEnable(1'b0), .readEnable(1'b1),
        .memAddress(30'd0), .switches(physical_sw),
        .readData(sw_read_data)
    );

    // LED driver (Lab 5 module)
    reg [31:0] led_write_data = 32'd0;
    switches led_writer (
        .clk(clk), .rst(rst_clean), .writeData(led_write_data),
        .writeEnable(1'b1), .readEnable(1'b0), .memAddress(30'd0),
        .readData(), .leds(physical_leds)
    );

    // Instruction fields held by the FSM
    reg [6:0] opcode_r = 7'd0;
    reg [2:0] funct3_r = 3'd0;
    reg [6:0] funct7_r = 7'd0;

    // Control path
    wire       RegWrite, ALUSrc, MemRead, MemWrite, MemtoReg, Branch;
    wire [3:0] ALUControl;

    ControlPath u_ctrl (
        .opcode(opcode_r), .funct3(funct3_r), .funct7(funct7_r),
        .RegWrite(RegWrite), .ALUSrc(ALUSrc), .MemRead(MemRead),
        .MemWrite(MemWrite), .MemtoReg(MemtoReg), .Branch(Branch),
        .ALUControl(ALUControl)
    );

    // FSM: READ the switches, then SHOW the control signals on the LEDs
    localparam S_READ = 1'b0;
    localparam S_SHOW = 1'b1;
    reg state = S_READ;

    always @(posedge clk or posedge rst_clean) begin
        if (rst_clean) begin
            state          <= S_READ;
            opcode_r       <= 7'd0;
            funct3_r       <= 3'd0;
            funct7_r       <= 7'd0;
            led_write_data <= 32'd0;
        end else begin
            case (state)
                S_READ: begin
                    opcode_r <= sw_read_data[7:1];
                    funct3_r <= sw_read_data[10:8];
                    funct7_r <= {1'b0, sw_read_data[11], 5'b00000};
                    state    <= S_SHOW;
                end
                S_SHOW: begin
                    led_write_data <= {22'd0, Branch, MemtoReg, MemWrite, MemRead,
                                       ALUSrc, RegWrite, ALUControl};
                    state          <= S_READ;
                end
            endcase
        end
    end
endmodule