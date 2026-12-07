`timescale 1ns / 1ps
// Bit-level fault injection, no DTTL and no IP. Existing design RTL is the DUT.
// CRC/layout contract is documented in sim/README_telecommand_faults.md.
module tb_telecommand_deframer_faults;
parameter DATA_DIR="E:/k7_clean/sim/data";
parameter SOFTWARE_SCRAMBLED=1;
localparam integer MAX_BYTES=1024;
localparam integer EXPECTED_CASES=533;
reg clk=0;
always #5 clk=~clk;
reg rst=1;
reg symbol_valid_i=0;
reg signed [21:0] symbol_data_i=0;
wire bit_data=~symbol_data_i[21];
wire frame_valid,frame_error,sync_inverted,rx_ready,preamble_valid;
wire [15:0] address;
wire [7:0] format_byte;
wire [9:0] payload_length;
wire [4095:0] payload;
wire [2:0] error_code;
wire [5:0] preamble_bytes;
telecommand_deframer #(.SOFTWARE_SCRAMBLED(SOFTWARE_SCRAMBLED)) dut (
    .clk(clk),.rst(rst),.symbol_valid_i(symbol_valid_i),.symbol_data_i(symbol_data_i),
    .rx_ready_o(rx_ready),.frame_valid_o(frame_valid),.frame_ready_i(1'b1),
    .frame_address_o(address),.frame_format_o(format_byte),
    .payload_length_o(payload_length),.payload_data_o(payload),
    .sync_inverted_o(sync_inverted),.frame_error_o(frame_error),
    .frame_error_code_o(error_code),.preamble_valid_o(preamble_valid),.preamble_bytes_o(preamble_bytes)
);
reg [7:0] original [0:MAX_BYTES-1];
reg [8191:0] injected_bits;
reg [8191:0] recovery_bits;
reg [31:0] stimulus_config [0:0];
reg [8191:0] original_wire_hex=0;
reg [4199:0] expected_frame_hex=0,rx_frame_capture=0,saved_frame_hex=0;
reg [4095:0] expected_payload=0,saved_payload=0;
reg [71:0] direct_command_hex=0;
integer case_id=0,source_frame_id=0,fault_kind=0,fault_bit_index=0;
integer expected_accept=0,expected_inverted=0,expected_error=0,requires_crc=0;
integer nbytes,nbits,scan,i,j,k,tx_index=0,tx_byte_index=0;
reg [383:0] case_name=0;
reg tx_bit=0;
reg [7:0] tx_byte=0;
reg [2:0] phase=0; // 0=primary case; 1=idle flush; 2=good recovery; 3=between cases
wire [2:0] rx_state=dut.state;
wire rx_byte_valid=dut.accept_byte && dut.state!=3'd0;
wire [7:0] rx_byte=dut.rx_data_i;
reg [15:0] saved_sync=0;
reg [63:0] saved_tail=0;
integer primary_frames=0,recovery_frames=0,primary_errors=0,recovery_errors=0;
integer expected_payload_length=0,rx_byte_count=0;
reg [7:0] expected_format=0;
reg data_match=0,case_match=0,case_done=0,observed_inverted=0;
reg specific_error_seen=0;
reg [7:0] error_mask=0;
integer executed=0,passed=0,failed=0,pending_crc=0;
integer previous_case_id=0;
integer source_file,result_file,bit_file,event_file;

always @(posedge clk) begin
    if (!rst) begin
        if (dut.state==3'd0 && symbol_valid_i && dut.sync_is_valid) begin
            saved_sync=dut.sync_candidate;
            // Normalize only the DISPLAYED sync, based on the actual raw sync.
            // Actual payload/frame comparisons below still use actual DUT data.
            rx_frame_capture={4184'd0,dut.sync_candidate};
            if (dut.sync_candidate==16'h146F) rx_frame_capture={4184'd0,16'hEB90};
            rx_byte_count=2;
        end else if (rx_byte_valid) begin
            rx_frame_capture=(rx_frame_capture<<8) | rx_byte;
            rx_byte_count=rx_byte_count+1;
        end
    end
end
always @(posedge clk) begin
    #1;
    if (!rst) begin
        if (frame_error) begin
            if (phase==2) recovery_errors=recovery_errors+1;
            else primary_errors=primary_errors+1;
            error_mask[error_code]=1'b1;
            if (error_code==expected_error) specific_error_seen=1;
            $fdisplay(event_file,"%0t,%0d,%0d,ERROR,%0d",$time,case_id,phase,error_code);
        end
        if (frame_valid) begin
            saved_payload=0; direct_command_hex=0;
            data_match=1;
            if (payload_length!==expected_payload_length || format_byte!==expected_format ||
                address!==16'hB42E || dut.tail_shift!==64'hC5C5C5C5C5C5C579) data_match=0;
            if (^payload_length===1'bx || payload_length>512) $fatal(1,"Bad DUT output length");
            for(k=0;k<payload_length;k=k+1) begin
                saved_payload[k*8 +: 8]=payload[k*8 +: 8];
                if (payload[k*8 +: 8]!==expected_payload[k*8 +: 8]) data_match=0;
                if (format_byte==8'h39 && k<9) direct_command_hex=(direct_command_hex<<8)|payload[k*8 +: 8];
            end
            saved_tail=dut.tail_shift;
            saved_frame_hex=rx_frame_capture;
            if (saved_frame_hex!==expected_frame_hex || rx_byte_count!=nbytes-48) data_match=0;
            observed_inverted=sync_inverted;
            if (phase==2) begin
                recovery_frames=recovery_frames+1;
                if (!data_match || sync_inverted!==1'b0) recovery_errors=recovery_errors+1;
            end else begin
                primary_frames=primary_frames+1;
                if (!data_match || sync_inverted!==expected_inverted[0]) case_match=0;
            end
            $fdisplay(event_file,"%0t,%0d,%0d,FRAME,%0d",$time,case_id,phase,data_match);
        end
    end
end
task send_bit;
    input value;
    begin
        @(negedge clk); symbol_valid_i=1; tx_bit=value;
        tx_byte_index=tx_index/8;
        tx_byte={tx_byte[6:0],value};
        symbol_data_i=value ? 22'sd500 : -22'sd500;
        $fdisplay(bit_file,"%0d,%0d,%0d,%0d",case_id,phase,tx_index,value);
        @(posedge clk); #2;
        @(negedge clk); symbol_valid_i=0;
        @(posedge clk); #2;
        tx_index=tx_index+1;
    end
endtask
task send_idle;
    integer q;
    begin
        for(q=0;q<128;q=q+1) send_bit(q%2);
    end
endtask
task send_recovery;
    integer q;
    begin
        phase=2; tx_index=0;
        for(q=nbytes*8-1;q>=0;q=q-1) send_bit(recovery_bits[q]);
        // Keep phase=2 while flushing the good frame output.
        send_idle;
    end
endtask
initial begin
    $timeformat(-9,0,"",0);
    $readmemh({DATA_DIR,"/telecommand_fault_config.mem"},stimulus_config);
    if (stimulus_config[0]!==SOFTWARE_SCRAMBLED)
        $fatal(1,"Regenerate fault input with -SoftwareScrambled matching TB parameter");
    source_file=$fopen({DATA_DIR,"/telecommand_fault_stimulus.txt"},"r");
    result_file=$fopen("telecommand_fault_results.csv","w");
    bit_file=$fopen("telecommand_fault_tx_bits.csv","w");
    event_file=$fopen("telecommand_fault_events.csv","w");
    if (!source_file || !result_file || !bit_file || !event_file) $fatal(1,"Cannot open fault stimulus/results");
    $fdisplay(result_file,"case_id,source_frame_id,name,fault,frame_bit_index,status,expected_accept,received_frames,errors,error_mask_hex,recovery_frames,recovery_errors,inverted");
    $fdisplay(bit_file,"case_id,phase,bit_index,bit");
    $fdisplay(event_file,"time_ns,case_id,phase,event,value");
    repeat(10) @(negedge clk);
    rst=0;
    scan=$fscanf(source_file,"%d %d %d %d %d %d %d %d %d %d %s",case_id,source_frame_id,fault_kind,fault_bit_index,expected_accept,expected_inverted,expected_error,requires_crc,nbytes,nbits,case_name);
    while(scan==11) begin
        if (case_id!=previous_case_id+1) $fatal(1,"Fault manifest case sequence mismatch");
        previous_case_id=case_id;
        if (nbytes<61 || nbytes>MAX_BYTES || nbits>8192 || nbits<1) $fatal(1,"Bad case header");
        original_wire_hex=0;
        for(i=0;i<nbytes;i=i+1) begin
            if($fscanf(source_file,"%h",original[i])!=1) $fatal(1,"Missing source byte");
            original_wire_hex=(original_wire_hex<<8)|original[i];
        end
        if($fscanf(source_file,"%b",injected_bits)!=1) $fatal(1,"Missing injected bits");
        if($fscanf(source_file,"%b",recovery_bits)!=1) $fatal(1,"Missing encoded recovery bits; regenerate stimulus");
        expected_format=original[52]; expected_payload_length=nbytes-48-13;
        expected_payload=0; expected_frame_hex=0;
        for(i=48;i<nbytes;i=i+1) expected_frame_hex=(expected_frame_hex<<8)|original[i];
        for(i=0;i<expected_payload_length;i=i+1) expected_payload[i*8 +: 8]=original[53+i];
        primary_frames=0; recovery_frames=0; primary_errors=0; recovery_errors=0;
        specific_error_seen=0; error_mask=0; case_match=1; case_done=0; observed_inverted=0;
        begin
            executed=executed+1;
            phase=0; tx_index=0;
            for(j=nbits-1;j>=0;j=j-1) send_bit(injected_bits[j]);
            phase=1; send_idle;
            if(primary_frames!=expected_accept) case_match=0;
            if(expected_accept && primary_errors!=0) case_match=0;
            if(expected_error!=0 && !specific_error_seen) case_match=0;
            send_recovery;
            if(recovery_frames!=1 || recovery_errors!=0) case_match=0;
            phase=3; case_done=1;
            if(case_match) passed=passed+1; else failed=failed+1;
            $fdisplay(result_file,"%0d,%0d,%0s,%0d,%0d,%0s,%0d,%0d,%0d,%02h,%0d,%0d,%0d",case_id,source_frame_id,case_name,fault_kind,fault_bit_index,case_match?"PASS":"FAIL",expected_accept,primary_frames,primary_errors,error_mask,recovery_frames,recovery_errors,observed_inverted);
            if(!case_match) $display("FAULT_CASE_FAIL id=%0d name=%0s accepted=%0d expected=%0d errors=%0d recovery=%0d/%0d",case_id,case_name,primary_frames,expected_accept,primary_errors,recovery_frames,recovery_errors);
            repeat(2) begin @(posedge clk); #2; end
        end
        scan=$fscanf(source_file,"%d %d %d %d %d %d %d %d %d %d %s",case_id,source_frame_id,fault_kind,fault_bit_index,expected_accept,expected_inverted,expected_error,requires_crc,nbytes,nbits,case_name);
    end
    if(scan!=-1 && scan!=0) $fatal(1,"Malformed final case");
    $fclose(source_file); $fclose(result_file); $fclose(bit_file); $fclose(event_file);
    $display("FAULT_RESULT executed=%0d passed=%0d failed=%0d pending_crc=%0d",executed,passed,failed,pending_crc);
    if(executed!=EXPECTED_CASES || failed!=0) $fatal(1,"Fault test FAILED. Current unmodified RTL is expected to fail missing features.");
    $display("TELECOMMAND_FAULT_TEST_PASS software_scrambled=%0d",SOFTWARE_SCRAMBLED);
    $finish;
end
initial begin
    #100000000;
    $fatal(1,"Fault TB timeout");
end
endmodule
