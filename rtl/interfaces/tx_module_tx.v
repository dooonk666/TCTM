`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:    11:43:56 08/04/2017 
// Design Name: 
// Module Name:    tx_module 
// Project Name: 
// Target Devices: 
// Tool versions: 
// Description: 
//
// Dependencies: 
//
// Revision: 
// Revision 0.01 - File Created
// Additional Comments: 
//
//////////////////////////////////////////////////////////////////////////////////
module tx_module_tx(
	input clk,
	input rst,
	input [27:0]BAUD_RATE,
	input [27:0]LOCAL_CLOCK_FREQ,
	input din_en,
	input [7:0] din,
	output reg tx_out,
	output wire error,
	wire [3:0]STATE_ob,
	wire [27:0]local_cnt_ob
   );

//	************* User Configuration *******************
//	parameter BAUD_RATE=28'd19200;
//	parameter LOCAL_CLOCK_FREQ=28'd40960000;
//	parameter overflow_threshold=LOCAL_CLOCK_FREQ-BAUD_RATE;
//	
// ****************************************************

reg [27:0]  overflow_threshold;
always@(posedge clk)begin
    overflow_threshold <=LOCAL_CLOCK_FREQ-BAUD_RATE;
end

    reg [3:0] STATE;
	
	reg [27:0] local_cnt;

assign STATE_ob = STATE;
assign local_cnt_ob = local_cnt;

	parameter IDLE=4'd0;
	parameter LOADING=4'd1;
	parameter START=4'd2;
	parameter BIT0=4'd3;
	parameter BIT1=4'd4;
	parameter BIT2=4'd5;
	parameter BIT3=4'd6;
	parameter BIT4=4'd7;
	parameter BIT5=4'd8;
	parameter BIT6=4'd9;
	parameter BIT7=4'd10;
	parameter TERMINATION=4'd11;
	
	reg new_data_coming;
	
	reg rd_en;
	wire [7:0] transmit_byte;
	wire empty;
	
	always @(posedge clk or posedge rst)begin	//FSM control
		if(rst==1'b1)begin
			STATE <= IDLE;
		end
		else begin
			case(STATE)
				IDLE:begin
					if((empty!=1'b1)&&(local_cnt>=overflow_threshold))begin
						STATE <= LOADING;
					end
					else begin
						STATE <= IDLE;
					end
				end
				
				LOADING:begin
					STATE <= START;
				end
				
				START:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT0;
					end
					else begin
						STATE <= START;
					end
				end
				
				BIT0:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT1;
					end
					else begin
						STATE <= BIT0;
					end
				end
				
				BIT1:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT2;
					end
					else begin
						STATE <= BIT1;
					end
				end
				
				BIT2:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT3;
					end
					else begin
						STATE <= BIT2;
					end
				end
				
				BIT3:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT4;
					end
					else begin
						STATE <= BIT3;
					end
				end
				
				BIT4:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT5;
					end
					else begin
						STATE <= BIT4;
					end
				end
				
				BIT5:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT6;
					end
					else begin
						STATE <= BIT5;
					end
				end
				
				BIT6:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= BIT7;
					end
					else begin
						STATE <= BIT6;
					end
				end
				
				BIT7:begin
					if(local_cnt>=overflow_threshold)begin
						STATE <= TERMINATION;
					end
					else begin
						STATE <= BIT7;
					end
				end
				
				TERMINATION:begin
					if(local_cnt>=overflow_threshold)begin
						if(new_data_coming==1'b1)begin
							STATE <= START;
						end
						else begin
							STATE <= IDLE;
						end
					end
					else begin
						STATE <= TERMINATION;
					end
				end
				
				default:begin
					STATE <= IDLE;
				end
			endcase
		end
	end
	
	always @(posedge clk or posedge rst)begin		// counter control
		if(rst==1'b1)begin
			local_cnt <= 28'd0;
		end
		else begin
			case(STATE)
				LOADING:begin
					local_cnt <= 28'd0;
				end
				
				default:begin
					if(local_cnt>=overflow_threshold)begin
						local_cnt <= local_cnt - overflow_threshold;
					end
					else begin
						local_cnt <= local_cnt + BAUD_RATE;
					end
				end
			endcase
		end
	end
	
	always @(posedge clk or posedge rst)begin		// buffer output control
		if(rst==1'b1)begin
			rd_en <= 1'b0;
			new_data_coming <= 1'b0;
		end
		else begin
			case(STATE)
				IDLE:begin
					if((empty!=1'b1)&&(local_cnt>=overflow_threshold))begin
						rd_en <= 1'b1;
						new_data_coming <= 1'b0;
					end
					else begin
						rd_en <= 1'b0;
						new_data_coming <= 1'b0;
					end
				end
				
				BIT7:begin		// continual output
					if((empty!=1'b1)&&(local_cnt>=overflow_threshold))begin
						rd_en <= 1'b1;
						new_data_coming <= 1'b1;
					end
					else begin
						rd_en <= 1'b0;
						new_data_coming <= 1'b0;
					end
				end
					
				TERMINATION:begin
					rd_en <= 1'b0;
					new_data_coming <= new_data_coming;
				end
				
				default:begin
					rd_en <= 1'b0;
					new_data_coming <= 1'b0;
				end
			endcase
		end
	end
	
	always @(posedge clk or posedge rst)begin		// output control
		if(rst==1'b1)begin
			tx_out <= 1'b1;
		end
		else begin
			case(STATE)
				START:begin
					tx_out <= 1'b0;
				end
				
				BIT0:begin
					tx_out <= transmit_byte[0];
				end
				
				BIT1:begin
					tx_out <= transmit_byte[1];
				end
				
				BIT2:begin
					tx_out <= transmit_byte[2];
				end
				
				BIT3:begin
					tx_out <= transmit_byte[3];
				end
				
				BIT4:begin
					tx_out <= transmit_byte[4];
				end
				
				BIT5:begin
					tx_out <= transmit_byte[5];
				end
				
				BIT6:begin
					tx_out <= transmit_byte[6];
				end
				
				BIT7:begin
					tx_out <= transmit_byte[7];
				end
				
				default:begin
					tx_out <= 1'b1;
				end
			endcase
		end
	end
	
	RS_422_transmit_fifo_tx transmition_buffer_tx (
	.clk(clk), // input clk
	.srst(rst), // input rst
	.din(din), // input [7 : 0] din
	.wr_en(din_en), // input wr_en
	.rd_en(rd_en), // input rd_en
	.dout(transmit_byte), // output [7 : 0] dout
	.full(error), // output full
	.empty(empty) // output empty
	);
	
endmodule
