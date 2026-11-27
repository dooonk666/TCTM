`timescale 1ns / 1ps
module tb_uart_test_source;
    localparam real BIT_NS = 1000000000.0/115200.0;
    reg clk=0, rst=1;
    always #4 clk=~clk;
    wire full, valid, tx;
    wire [7:0] data;
    uart_test_source #(.PERIOD_CYCLES(250000)) source (
        .clk(clk), .rst(rst), .ready_i(!full), .valid_o(valid), .data_o(data));
    tx_module_tx uart (
        .clk(clk), .rst(rst), .BAUD_RATE(28'd115200),
        .LOCAL_CLOCK_FREQ(28'd125000000), .din_en(valid && !full),
        .din(data), .tx_out(tx), .error(full));
    function automatic [7:0] expected(input integer i);
        case(i % 10)
            0: expected=8'h1A; 1: expected=8'hCF;
            2: expected=8'hFC; 3: expected=8'h1D;
            4: expected=8'h55; 5: expected=8'hAA;
            6: expected=8'h00; 7: expected=8'hFF;
            8: expected=8'h0D; 9: expected=8'h0A;
        endcase
    endfunction
    integer n,k;
    reg [7:0] value;
    initial begin
        repeat(30) @(negedge clk);
        rst=0;
        // Decode the physical UART waveform at nominal 115200 baud.
        for(n=0;n<20;n=n+1) begin
            @(negedge tx);
            #(BIT_NS/2);
            if(tx!==0) $fatal(1,"Missing start bit");
            for(k=0;k<8;k=k+1) begin
                #(BIT_NS); value[k]=tx;
            end
            #(BIT_NS);
            if(tx!==1) $fatal(1,"Missing stop bit");
            if(value!==expected(n)) $fatal(1,"Byte %0d: got %02h expected %02h",n,value,expected(n));
        end
        $display("UART_TEST_SOURCE_PASS: two complete bursts decoded at 115200 8N1 using real FIFO");
        $finish;
    end
    // Exercise backpressure independently of the normally empty TX FIFO.
    reg stall_ready=0;
    wire stall_valid;
    wire [7:0] stall_data;
    uart_test_source #(.PERIOD_CYCLES(4)) stalled_source (
        .clk(clk),.rst(rst),.ready_i(stall_ready),.valid_o(stall_valid),.data_o(stall_data));
    initial begin
        wait(!rst);
        wait(stall_valid);
        repeat(12) begin
            @(negedge clk);
            if(!stall_valid || stall_data!==8'h1A) $fatal(1,"Backpressure lost byte");
        end
        stall_ready=1;
        for(integer i=0;i<10;i=i+1) begin
            if(!stall_valid || stall_data!==expected(i)) $fatal(1,"Handshake sequence mismatch");
            @(negedge clk);
        end
        if(stall_valid) $fatal(1,"Extra byte in burst");
    end
    initial begin
        #10000000;
        $fatal(1,"UART test timeout");
    end
endmodule
