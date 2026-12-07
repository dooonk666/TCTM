`timescale 1ns / 1ps
//
// 星地遥控帧解帧器（协议 3.1）
//
// Input: signed symbol integrals, one bit per symbol_valid_i.
// Search RAW EB90/146F, then correct whole-frame polarity before decoding.
// Direct command: repeated 36-bit code, exact OC1..42 membership, NO scrambling.
// Software: optionally descramble DATA+CRC+TAIL, always check CRC before publish.
// SOFTWARE_SCRAMBLED defaults to 1. This is a MANUAL REFERENCE, not active RTL.
//
// payload_data_o[7:0] 是第 0 个数据字节，最多保存 512 字节。
// frame_valid_o 为 ready/valid 风格，可在 frame_ready_i=0 时保持。
//
module telecommand_deframer #(
    parameter [15:0] EXPECTED_ADDRESS = 16'hB42E,
    parameter        CHECK_ADDRESS    = 1'b1,
    parameter        SOFTWARE_SCRAMBLED = 1'b1,
    parameter [63:0] FRAME_TAIL       = 64'hC5C5C5C5C5C5C579
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         symbol_valid_i,
    input  wire signed [21:0] symbol_data_i,
    output wire         rx_ready_o,

    output reg          frame_valid_o,
    input  wire         frame_ready_i,
    output reg  [15:0]  frame_address_o,
    output reg  [7:0]   frame_format_o,
    output reg  [9:0]   payload_length_o,
    output reg  [4095:0] payload_data_o,
    output reg          sync_inverted_o,

    output reg          frame_error_o,
    // 1: 地址错误；2: 格式错误；3: 帧尾错误；4: OC错误；5: CRC错误
    output reg  [2:0]   frame_error_code_o,

    // One pulse for each search-state run reaching 48 consecutive 55 bytes.
    // A work-period marker upstream is needed to distinguish an equally long idle.
    output reg          preamble_valid_o,
    output reg  [5:0]    preamble_bytes_o
);

    localparam [2:0] ST_SEARCH = 3'd0;
    localparam [2:0] ST_ADDR   = 3'd1;
    localparam [2:0] ST_FORMAT = 3'd2;
    localparam [2:0] ST_DATA   = 3'd3;
    localparam [2:0] ST_TAIL   = 3'd4;
    localparam [2:0] ST_HOLD   = 3'd5;

    reg [2:0]  state;
    reg [15:0] sync_shift;
    reg [15:0] address_shift;
    reg [7:0]  format_byte;
    reg [9:0]  payload_count;
    reg [9:0]  payload_length;
    reg [2:0]  addr_count;
    reg [2:0]  tail_count;
    reg [63:0] tail_shift;
    reg [8:0]  alternating_count;
    reg        previous_bit;
    // 本测试约定：正电平表示 1，负电平表示 0。
    // 因此积分结果 >= 0 判为 1，< 0 判为 0。
    wire bit_data;
    assign bit_data = ~symbol_data_i[21];

    // RAW sync search; polarity correction is latched for each frame.
    wire frame_bit = (state == ST_SEARCH) ? bit_data :
                     (bit_data ^ sync_inverted_o);
    reg [7:0] descrambler_state;
    reg [15:0] crc_running;
    reg [15:0] crc_received;
    wire software_body = (format_byte != 8'h39) &&
                         ((state == ST_DATA) || (state == ST_TAIL));
    wire decoded_bit = frame_bit ^
        ((SOFTWARE_SCRAMBLED && software_body) ? descrambler_state[0] : 1'b0);

    reg [7:0] symbol_shift;
    reg [2:0] symbol_bit_count;

    wire [7:0] rx_data_i;
    wire rx_valid_i;

    // 当前 bit_data 加进来之后得到的 8 位数据。
    // 发送端必须按 MSB first，即每字节高位先发送。
    assign rx_data_i = {symbol_shift[6:0],decoded_bit};
    assign rx_valid_i = symbol_valid_i && (symbol_bit_count == 3'd7);

    assign rx_ready_o = (state != ST_HOLD);

    wire accept_byte;
    assign accept_byte = rx_valid_i && rx_ready_o;

    // 搜索同步头时，每收到一个有效比特，都检查最近的 16 位。
    wire [15:0] sync_candidate;
    wire [15:0] sync_xor;
    wire        sync_is_valid;

    assign sync_candidate = {sync_shift[14:0], bit_data};
    assign sync_xor       = sync_candidate ^ 16'hEB90;
    assign sync_is_valid  = (sync_xor == 16'h0000) || (sync_xor == 16'hFFFF);

    always@(posedge clk or posedge rst) begin
        if(rst) begin
            symbol_shift <= 8'd0;
            symbol_bit_count <= 3'd0;
        end
        else if(state == ST_HOLD) begin
            symbol_shift <= 8'd0;
            symbol_bit_count <= 3'd0;
        end
        else if(symbol_valid_i) begin
            symbol_shift <= rx_data_i;
            // 当前比特是同步头的最后一位。
            // 从下一个比特开始，重新数地址字段的 8 位。
            if(state == ST_SEARCH && sync_is_valid) symbol_bit_count <= 3'd0;
            else if(symbol_bit_count == 3'd7) symbol_bit_count <= 3'd0;
            else symbol_bit_count <= symbol_bit_count + 3'd1;
        end
    end


    // CRC contract: format + payload excluding its LAST TWO CRC bytes.
    // CRC bytes are high first; init FFFF, MSB first, poly 8005, xorout 0000.
    // Total payload_length_o still INCLUDES those two CRC bytes.
    function [15:0] crc16_byte;
        input [15:0] previous;
        input [7:0] value;
        reg [15:0] c;
        integer bit_index;
        begin
            c = previous ^ {value, 8'd0};
            for (bit_index=0; bit_index<8; bit_index=bit_index+1)
                if (c[15]) c = (c << 1) ^ 16'h8005;
                else c = c << 1;
            crc16_byte = c;
        end
    endfunction

    function oc_code_valid;
        input [35:0] code;
        begin
            case (code)
                36'h7C918C75D: oc_code_valid = 1'b1; // OC1
                36'h7C839A42C: oc_code_valid = 1'b1; // OC2
                36'h7C886E723: oc_code_valid = 1'b1; // OC3
                36'h7C6A5F871: oc_code_valid = 1'b1; // OC4
                36'h7CDC49763: oc_code_valid = 1'b1; // OC5
                36'h7C57382DE: oc_code_valid = 1'b1; // OC6
                36'h7C23168EC: oc_code_valid = 1'b1; // OC7
                36'h6D985F969: oc_code_valid = 1'b1; // OC8
                36'h6DA47E3B8: oc_code_valid = 1'b1; // OC9
                36'h6D676D382: oc_code_valid = 1'b1; // OC10
                36'h6DC697897: oc_code_valid = 1'b1; // OC11
                36'h6D27CDAB6: oc_code_valid = 1'b1; // OC12
                36'h6D90EC2D6: oc_code_valid = 1'b1; // OC13
                36'h6D23F1BE9: oc_code_valid = 1'b1; // OC14
                36'h6D98D2DA7: oc_code_valid = 1'b1; // OC15
                36'h5E3489A58: oc_code_valid = 1'b1; // OC16
                36'h5EED68692: oc_code_valid = 1'b1; // OC17
                36'h5EDA17254: oc_code_valid = 1'b1; // OC18
                36'h5E73D5962: oc_code_valid = 1'b1; // OC19
                36'h5E27A5C16: oc_code_valid = 1'b1; // OC20
                36'h5E58C0D27: oc_code_valid = 1'b1; // OC21
                36'h5E73B8A90: oc_code_valid = 1'b1; // OC22
                36'h5E48F12A5: oc_code_valid = 1'b1; // OC23
                36'h4F806AD47: oc_code_valid = 1'b1; // OC24
                36'h4F34928D0: oc_code_valid = 1'b1; // OC25
                36'h4F6C68582: oc_code_valid = 1'b1; // OC26
                36'h4FF962183: oc_code_valid = 1'b1; // OC27
                36'h4F586A06D: oc_code_valid = 1'b1; // OC28
                36'h4FC0B2963: oc_code_valid = 1'b1; // OC29
                36'h4F5F32708: oc_code_valid = 1'b1; // OC30
                36'h4F68432E6: oc_code_valid = 1'b1; // OC31
                36'h3A23988F7: oc_code_valid = 1'b1; // OC32
                36'h3A76859D2: oc_code_valid = 1'b1; // OC33
                36'h3A5678A8B: oc_code_valid = 1'b1; // OC34
                36'h3A968AC65: oc_code_valid = 1'b1; // OC35
                36'h3A836B675: oc_code_valid = 1'b1; // OC36
                36'h3A8F91672: oc_code_valid = 1'b1; // OC37
                36'h3A8A23961: oc_code_valid = 1'b1; // OC38
                36'h3A981C76B: oc_code_valid = 1'b1; // OC39
                36'h2B9E85713: oc_code_valid = 1'b1; // OC40
                36'h2B879CF16: oc_code_valid = 1'b1; // OC41
                36'h2B587B79A: oc_code_valid = 1'b1; // OC42
                default: oc_code_valid = 1'b0;
            endcase
        end
    endfunction
    wire [71:0] direct_command_wire = {
        payload_data_o[7:0], payload_data_o[15:8], payload_data_o[23:16],
        payload_data_o[31:24], payload_data_o[39:32], payload_data_o[47:40],
        payload_data_o[55:48], payload_data_o[63:56], payload_data_o[71:64]
    };
    wire direct_command_ok =
        (direct_command_wire[71:36] == direct_command_wire[35:0]) &&
        oc_code_valid(direct_command_wire[71:36]);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            descrambler_state <= 8'hFF;
            crc_running <= 16'hFFFF;
            crc_received <= 16'd0;
        end else if (state == ST_SEARCH && symbol_valid_i && sync_is_valid) begin
            descrambler_state <= 8'hFF;
            crc_running <= 16'hFFFF;
            crc_received <= 16'd0;
        end else begin
            // Right shift, output bit 0. First 40 bits: FF399E5A68.
            // Advance ONCE per accepted software data/tail bit, including CRC.
            if (symbol_valid_i && software_body && SOFTWARE_SCRAMBLED)
                descrambler_state <= {
                    descrambler_state[0] ^ descrambler_state[1] ^
                    descrambler_state[2] ^ descrambler_state[3] ^
                    descrambler_state[4] ^ descrambler_state[6],
                    descrambler_state[7:1]
                };
            if (accept_byte && state == ST_FORMAT) begin
                crc_running <= crc16_byte(16'hFFFF, rx_data_i);
                crc_received <= 16'd0;
                descrambler_state <= 8'hFF;
            end else if (accept_byte && state == ST_DATA && format_byte != 8'h39) begin
                if (payload_count < payload_length - 10'd2)
                    crc_running <= crc16_byte(crc_running, rx_data_i);
                else if (payload_count == payload_length - 10'd2)
                    crc_received[15:8] <= rx_data_i;
                else
                    crc_received[7:0] <= rx_data_i;
            end
        end
    end

    // 3.1.1 直控：72 bit；3.1.2 间接遥控：32/64/128/256/512 byte。
    function [9:0] format_to_length;
        input [7:0] fmt;
        begin
            case (fmt)
                8'h39: format_to_length = 10'd9;
                8'h5A: format_to_length = 10'd32;
                8'h69: format_to_length = 10'd64;
                8'h96: format_to_length = 10'd128;
                8'hA5: format_to_length = 10'd256;
                8'hC9: format_to_length = 10'd512;
                default: format_to_length = 10'd0;
            endcase
        end
    endfunction



    always @(posedge clk or posedge rst) begin
        if (rst) begin
            alternating_count <= 9'd0;
            previous_bit      <= 1'b0;
            preamble_valid_o  <= 1'b0;
            preamble_bytes_o  <= 6'd0;
        end else begin
            preamble_valid_o <= 1'b0;

            if (state != ST_SEARCH) begin
                alternating_count <= 9'd0;
            end else if (symbol_valid_i) begin
                previous_bit <= bit_data;

                if ((alternating_count == 9'd0) ||
                    (bit_data == previous_bit)) begin
                    // 第一个比特，或者交替序列被打断。
                    alternating_count <= 9'd1;
                    preamble_bytes_o  <= 6'd0;
                end else if (alternating_count < 9'd384) begin
                    alternating_count <= alternating_count + 9'd1;

                    preamble_bytes_o <=
                        (alternating_count + 9'd1) >> 3;

                    if (alternating_count == 9'd383)
                        preamble_valid_o <= 1'b1;
                end
            end
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state              <= ST_SEARCH;
            sync_shift         <= 16'd0;
            address_shift      <= 16'd0;
            format_byte        <= 8'd0;
            payload_count      <= 10'd0;
            payload_length     <= 10'd0;
            addr_count         <= 3'd0;
            tail_count         <= 3'd0;
            tail_shift         <= 64'd0;
            frame_valid_o      <= 1'b0;
            frame_address_o    <= 16'd0;
            frame_format_o     <= 8'd0;
            payload_length_o   <= 10'd0;
            sync_inverted_o    <= 1'b0;
            frame_error_o      <= 1'b0;
            frame_error_code_o <= 3'd0;
        end else begin
            frame_error_o <= 1'b0;
            // 离开搜索状态后清空搜索窗口，
            // 下次搜索时不拼接上一次同步头的残留。
            if (state != ST_SEARCH)
                sync_shift <= 16'd0;

            if (state == ST_HOLD) begin
                if (frame_ready_i) begin
                    frame_valid_o <= 1'b0;
                    state <= ST_SEARCH;
                end
            end else if (((state == ST_SEARCH) && symbol_valid_i) ||((state != ST_SEARCH) && accept_byte)) begin
                case (state)
                    ST_SEARCH: begin
                        sync_shift <= sync_candidate;
                        if (sync_is_valid) begin
                            state           <= ST_ADDR;
                            addr_count      <= 3'd0;
                            address_shift   <= 16'd0;
                            sync_inverted_o <= (sync_xor == 16'hFFFF);
                        end
                    end

                    ST_ADDR: begin
                        if (addr_count == 3'd0) begin
                            address_shift[15:8] <= rx_data_i;
                            addr_count <= 3'd1;
                        end else begin
                            address_shift[7:0] <= rx_data_i;
                            addr_count <= 3'd0;
                            if (CHECK_ADDRESS && ({address_shift[15:8], rx_data_i} != EXPECTED_ADDRESS)) begin
                                frame_error_o      <= 1'b1;
                                frame_error_code_o <= 3'd1;
                                state              <= ST_SEARCH;
                            end else begin
                                state <= ST_FORMAT;
                            end
                        end
                    end

                    ST_FORMAT: begin
                        format_byte    <= rx_data_i;
                        payload_length <= format_to_length(rx_data_i);
                        if (format_to_length(rx_data_i) == 10'd0) begin
                            frame_error_o      <= 1'b1;
                            frame_error_code_o <= 3'd2;
                            state              <= ST_SEARCH;
                        end else begin
                            payload_count <= 10'd0;
                            tail_count    <= 3'd0;
                            tail_shift    <= 64'd0;
                            state         <= ST_DATA;
                        end
                    end

                    ST_DATA: begin
                        payload_data_o[(payload_count * 8) +: 8] <= rx_data_i;
                        if (payload_count == payload_length - 1'b1) begin
                            payload_count <= payload_count;
                            tail_count    <= 3'd0;
                            tail_shift    <= 64'd0;
                            state         <= ST_TAIL;
                        end else begin
                            payload_count <= payload_count + 1'b1;
                        end
                    end

                    ST_TAIL: begin
                        tail_shift <= {tail_shift[55:0], rx_data_i};
                        if (tail_count == 3'd7) begin
                            if ({tail_shift[55:0], rx_data_i} != FRAME_TAIL) begin
                                frame_error_o      <= 1'b1;
                                frame_error_code_o <= 3'd3;
                                state              <= ST_SEARCH;
                            end else if (format_byte == 8'h39 && !direct_command_ok) begin
                                frame_error_o      <= 1'b1;
                                frame_error_code_o <= 3'd4;
                                state              <= ST_SEARCH;
                            end else if (format_byte != 8'h39 && crc_received != crc_running) begin
                                frame_error_o      <= 1'b1;
                                frame_error_code_o <= 3'd5;
                                state              <= ST_SEARCH;
                            end else begin
                                frame_address_o  <= address_shift;
                                frame_format_o   <= format_byte;
                                payload_length_o <= payload_length;
                                frame_valid_o    <= 1'b1;
                                state            <= ST_HOLD;
                            end
                        end else begin
                            tail_count <= tail_count + 1'b1;
                        end
                    end

                    default: state <= ST_SEARCH;
                endcase
            end
        end
    end
endmodule
