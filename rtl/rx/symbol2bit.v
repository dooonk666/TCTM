// 非负判为 1，负数判为 0；先收到的比特放在字节最高位；只累计有效符号

`timescale 1ns / 1ps

module symbol2bit(
    input wire clk,
    input wire rst,
    
    input wire enable_i, // track_enable
    input wire symbol_valid_i,
    input wire signed [21:0] symbol_data_i,

    input wire byte_ready_i, // FIFO ready signal from the next stage
    output reg overflow_o,

    output reg byte_valid_o,  // 有有效字节
    output reg [7:0] byte_data_o
);

reg [2:0] bit_count;
reg [7:0] byte_data;

wire decision_bit = ~symbol_data_i[21];  // 非负判为 1，负数判为 0
wire [7:0] assemble_byte = {byte_data[6:0], decision_bit};

always@(posedge clk or posedge rst) begin
    if(rst) begin
        bit_count <= 3'd0;
        byte_data <= 8'd0;
        byte_valid_o <= 1'b0;
        byte_data_o <= 8'd0;
        overflow_o <= 1'b0;
    end
    else begin
        // 字节被接收后才清除有效标志（字节有效 而且tx模块可以接收）
        if(byte_valid_o && byte_ready_i) byte_valid_o <= 1'b0;
        // 跟踪模块停止工作 就丢弃当前接收数据 
        if(!enable_i) begin
            bit_count <= 3'd0;
            byte_data <= 8'd0;
        end
        else if(symbol_valid_i) begin
            byte_data <= assemble_byte;
            if(bit_count == 3'd7) begin
                bit_count <= 3'd0;
                // 
                if(!byte_valid_o || byte_ready_i) begin
                    byte_data_o <= assemble_byte;
                    byte_valid_o <= 1'b1;
                end else begin
                    overflow_o <= 1'b1;
                end
            end else begin
                bit_count <= bit_count + 3'd1;
            end
        end
    end
end

endmodule