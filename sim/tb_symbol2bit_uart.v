`timescale 1ns / 1ps
// Run as SystemVerilog. No board pin or complete RF receiver is required.
// The real tx_module_tx and generated FIFO model are used, at 125 MHz/115200.
module tb_symbol2bit_uart;
    localparam integer CLK_HZ = 125000000;
    localparam integer BAUD = 115200;
    localparam integer FRAME_BYTES = 1034;
    localparam realtime BIT_NS = 1.0e9 / BAUD;
    reg clk = 0;
    always #4 clk = ~clk;

    reg rst = 1, enable = 0, symbol_valid = 0;
    reg signed [21:0] symbol_data = 0;
    wire [7:0] byte_data;
    wire byte_valid, fifo_full, overflow, tx;
    wire byte_ready = !fifo_full;
    symbol2bit u_symbol2bit (
        .clk(clk), .rst(rst), .enable_i(enable),
        .symbol_valid_i(symbol_valid), .symbol_data_i(symbol_data),
        .byte_data_o(byte_data), .byte_valid_o(byte_valid),
        .byte_ready_i(byte_ready), .overflow_o(overflow)
    );
    // Same handshake as TCTM_uplink_top: accepted only on valid && !full.
    tx_module_tx u_serial_tx (
        .clk(clk), .rst(rst), .BAUD_RATE(28'd115200),
        .LOCAL_CLOCK_FREQ(28'd125000000),
        .din_en(byte_valid && !fifo_full), .din(byte_data),
        .tx_out(tx), .error(fifo_full), .STATE_ob(), .local_cnt_ob()
    );

    // A second, isolated packer permits deterministic downstream-stall tests.
    // It does not drive the UART or the exported capture files.
    reg unit_rst = 1, unit_enable = 0, unit_valid = 0, unit_ready = 0;
    reg signed [21:0] unit_symbol = 0;
    wire [7:0] unit_byte;
    wire unit_byte_valid, unit_overflow;
    symbol2bit u_unit (
        .clk(clk), .rst(unit_rst), .enable_i(unit_enable),
        .symbol_valid_i(unit_valid), .symbol_data_i(unit_symbol),
        .byte_data_o(unit_byte), .byte_valid_o(unit_byte_valid),
        .byte_ready_i(unit_ready), .overflow_o(unit_overflow)
    );

    reg [7:0] expected [0:4095];
    reg [7:0] frame [0:FRAME_BYTES-1];
    integer expected_count = 0, received_count = 0, accepted_count = 0;
    integer capture_file = 0;
    reg [7:0] decoded;
    integer bit_index;
    string output_dir = ".";

    always @(posedge clk) begin
        if (rst) accepted_count <= 0;
        else begin
            if (byte_valid && byte_ready) accepted_count <= accepted_count + 1;
            if (overflow) $fatal(1, "Unexpected overflow in normal UART integration test");
        end
    end

    // Independent ideal UART receiver. Validate the wire, not just FIFO inputs.
    initial begin
        wait (!rst);
        forever begin
            @(negedge tx);
            #(BIT_NS / 2.0);
            if (tx !== 1'b0) $fatal(1, "UART start-bit error");
            for (bit_index=0; bit_index<8; bit_index=bit_index+1) begin
                #(BIT_NS);
                decoded[bit_index] = tx; // UART data bits are LSB first.
            end
            #(BIT_NS);
            if (tx !== 1'b1) $fatal(1, "UART stop-bit error");
            if (received_count >= expected_count)
                $fatal(1, "Unexpected extra UART byte %02x", decoded);
            if (decoded !== expected[received_count])
                $fatal(1, "UART byte %0d: got %02x expected %02x",
                       received_count, decoded, expected[received_count]);
            if (!capture_file) $fatal(1, "No active binary output file");
            $fwrite(capture_file, "%c", decoded);
            received_count = received_count + 1;
        end
    end

    task automatic unit_bit(input bit value, input integer gap = 0);
        @(negedge clk); unit_valid = 1; unit_symbol = value ? 22'sd100 : -22'sd100;
        @(posedge clk); #1;
        if (gap) begin
            @(negedge clk); unit_valid = 0;
            repeat (gap) @(posedge clk);
            #1;
        end
    endtask

    task automatic unit_send_byte(input reg [7:0] value);
        integer k;
        for (k=7; k>=0; k=k-1) unit_bit(value[k], (k == 4) ? 3 : 0);
        @(negedge clk); unit_valid = 0;
    endtask

    task automatic check_unit;
        integer k;
        repeat (5) @(negedge clk);
        unit_rst = 0; unit_enable = 1;
        unit_send_byte(8'hA5);
        if (!unit_byte_valid || unit_byte !== 8'hA5 || unit_overflow)
            $fatal(1, "MSB-first packing/valid-gap test failed");
        repeat (5) @(negedge clk);
        if (!unit_byte_valid || unit_byte !== 8'hA5)
            $fatal(1, "Blocked byte was not retained");

        // Complete 3C on the same edge that A5 is accepted.
        for (k=7; k>0; k=k-1) unit_bit((8'h3C >> k) & 1'b1);
        @(negedge clk); unit_ready = 1; unit_valid = 1; unit_symbol = -22'sd100;
        @(posedge clk); #1;
        if (!unit_byte_valid || unit_byte !== 8'h3C || unit_overflow)
            $fatal(1, "Same-edge accept-and-replace test failed");
        @(negedge clk); unit_ready = 0; unit_valid = 0;

        unit_send_byte(8'hF0);
        if (!unit_byte_valid || unit_byte !== 8'h3C || !unit_overflow)
            $fatal(1, "Overflow must drop the NEW byte and preserve 3C");
        unit_enable = 0;
        repeat (3) @(negedge clk);
        if (!unit_byte_valid || unit_byte !== 8'h3C || !unit_overflow)
            $fatal(1, "Disable discarded a pending byte or cleared overflow");
        unit_ready = 1;
        @(posedge clk); #1;
        if (unit_byte_valid || !unit_overflow)
            $fatal(1, "Accepted byte not cleared, or sticky overflow lost");

        @(negedge clk); unit_enable = 1; unit_ready = 0;
        unit_bit(1); unit_bit(1); unit_bit(1);
        @(negedge clk); unit_valid = 0; unit_enable = 0;
        repeat (2) @(negedge clk);
        unit_enable = 1;
        unit_send_byte(8'h55);
        if (!unit_byte_valid || unit_byte !== 8'h55)
            $fatal(1, "Disable did not discard partial-byte state");

        unit_rst = 1;
        repeat (3) @(negedge clk);
        unit_rst = 0;
        // Exactly zero is nonnegative and must be interpreted as one.
        for (k=0; k<8; k=k+1) begin
            @(negedge clk); unit_valid = 1; unit_symbol = 0;
            @(posedge clk); #1;
        end
        if (!unit_byte_valid || unit_byte !== 8'hFF || unit_overflow)
            $fatal(1, "Reset/zero-symbol decision test failed");
        @(negedge clk); unit_valid = 0; unit_enable = 0; unit_ready = 1;
        $display("SYMBOL2BIT_UNIT_PASS: packing, gaps, stall, replace, overflow, disable, reset");
    endtask

    task automatic send_byte(input reg [7:0] value);
        integer k;
        expected[expected_count] = value;
        expected_count = expected_count + 1;
        for (k=7; k>=0; k=k-1) begin
            @(negedge clk);
            symbol_valid = 1;
            symbol_data = value[k] ? 22'sd100 : -22'sd100;
            @(posedge clk); #1;
            if (k == 3) begin
                @(negedge clk); symbol_valid = 0;
                repeat (2) @(posedge clk);
                #1;
            end
        end
        @(negedge clk); symbol_valid = 0;
    endtask

    task automatic drain_uart;
        wait (received_count == expected_count);
        // The monitor finishes at the stop-bit CENTER. Wait beyond its end.
        #(2.0 * BIT_NS);
        if (accepted_count != expected_count)
            $fatal(1, "FIFO handshake count: %0d expected %0d", accepted_count, expected_count);
    endtask

    function automatic [7:0] body_byte(input integer index, input integer number);
        // version=01, SCID=B5, VCID=1/2; VC count=100/101.
        case (index)
            0: body_byte = 8'h6D;
            1: body_byte = 8'h40 | (number + 1);
            2,3: body_byte = 0;
            4: body_byte = 100 + number;
            5: body_byte = number ? 8'h80 : 8'h00;
            6: body_byte = 7 + number;
            7: body_byte = 100 + number; // milliseconds, little endian
            8: body_byte = 0;
            9: body_byte = 8'h78 + number; // seconds=12345678/12345679
            10: body_byte = 8'h56;
            11: body_byte = 8'h34;
            12: body_byte = 8'h12;
            default: body_byte = ((index - 13)*37 + number) & 255;
        endcase
    endfunction

    task automatic make_frame(input integer number);
        integer i, k;
        reg [7:0] lfsr, mask;
        frame[0]=8'h1A; frame[1]=8'hCF; frame[2]=8'hFC; frame[3]=8'h1D;
        lfsr = 8'hFF;
        for (i=0; i<1030; i=i+1) begin
            for (k=7; k>=0; k=k-1) begin
                mask[k] = lfsr[7];
                lfsr = {lfsr[6:0], lfsr[7]^lfsr[4]^lfsr[2]^lfsr[0]};
            end
            if (i == 0 && mask !== 8'hFF) $fatal(1, "PN initial byte");
            if (i == 1 && mask !== 8'h48) $fatal(1, "PN second byte");
            if (i == 2 && mask !== 8'h0E) $fatal(1, "PN third byte");
            if (i == 3 && mask !== 8'hC0) $fatal(1, "PN fourth byte");
            if (i == 4 && mask !== 8'h9A) $fatal(1, "PN fifth byte");
            frame[i+4] = body_byte(i, number) ^ mask;
        end
    endtask

    integer i, frame_number;
    initial begin
        if ($value$plusargs("OUTPUT_DIR=%s", output_dir)) begin end
        check_unit();
        capture_file = $fopen($sformatf("%s/uart_short.bin", output_dir), "wb");
        if (!capture_file) $fatal(1, "Cannot create uart_short.bin; output directory must exist");
        repeat (10) @(negedge clk);
        rst = 0; enable = 1;
        repeat (40) @(negedge clk);
        send_byte(8'h1A); send_byte(8'hCF); send_byte(8'hFC); send_byte(8'h1D);
        send_byte(8'h55); send_byte(8'hAA); send_byte(8'h00); send_byte(8'hFF);
        drain_uart();
        $fclose(capture_file);
        $display("UART_SHORT_PASS: actual tx_out decoded into uart_short.bin (8 bytes)");

        capture_file = $fopen($sformatf("%s/uart_capture.bin", output_dir), "wb");
        if (!capture_file) $fatal(1, "Cannot create uart_capture.bin");
        for (frame_number=0; frame_number<2; frame_number=frame_number+1) begin
            make_frame(frame_number);
            for (i=0; i<FRAME_BYTES; i=i+1) send_byte(frame[i]);
            drain_uart(); // each burst fits the real 2048-byte FIFO
            $display("UART_CADU_PASS: frame %0d, 1034 decoded bytes", frame_number);
        end
        $fclose(capture_file);
        capture_file = 0;
        #(2.0 * BIT_NS);
        if (received_count != 2076 || accepted_count != 2076 || overflow)
            $fatal(1, "Final integration counters failed");
        $display("SYMBOL2BIT_UART_PASS: 2076 wire-decoded bytes; 115200 baud; real FIFO model");
        $finish;
    end
    initial begin
        #500000000;
        $fatal(1, "Simulation timeout (500 ms)");
    end
endmodule
