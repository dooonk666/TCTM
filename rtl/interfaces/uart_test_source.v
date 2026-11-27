`timescale 1ns / 1ps

// Queue one short, recognizable burst per second into the existing UART FIFO.
module uart_test_source #(
    parameter integer CLOCK_HZ = 125000000,
    parameter integer PERIOD_CYCLES = CLOCK_HZ
)(
    input wire clk,
    input wire rst,
    input wire ready_i,
    output wire valid_o,
    output reg [7:0] data_o
);
    reg [31:0] gap_count;
    reg [3:0] byte_index;
    reg sending;

    assign valid_o = sending && !rst;
    always @(*) begin
        case (byte_index)
            0: data_o = 8'h1A;
            1: data_o = 8'hCF;
            2: data_o = 8'hFC;
            3: data_o = 8'h1D;
            4: data_o = 8'h55;
            5: data_o = 8'hAA;
            6: data_o = 8'h00;
            7: data_o = 8'hFF;
            8: data_o = 8'h0D;
            9: data_o = 8'h0A;
            default: data_o = 8'h00;
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            gap_count <= 0;
            byte_index <= 0;
            sending <= 0;
        end else if (sending) begin
            // Hold the same byte until the FIFO accepts it.
            if (ready_i) begin
                if (byte_index == 9) begin
                    byte_index <= 0;
                    sending <= 0;
                end else byte_index <= byte_index + 1'b1;
            end
        end else if (gap_count == PERIOD_CYCLES-1) begin
            gap_count <= 0;
            sending <= 1;
        end else gap_count <= gap_count + 1'b1;
    end
endmodule
