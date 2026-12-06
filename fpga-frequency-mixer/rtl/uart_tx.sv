`timescale 1ns/1ps
module uart_tx #(parameter int CLK_HZ=100_000_000, BAUD=115200)(
 input logic clk,rst,input logic [7:0] data,input logic valid,output logic ready,output logic tx);
 localparam int CPB=CLK_HZ/BAUD;
 typedef enum logic[1:0]{IDLE,START,DATA,STOP} st_t; st_t st;
 integer cnt; logic[2:0] bitn; logic[7:0] sh;
 always_ff @(posedge clk) begin
  if(rst) begin st<=IDLE;cnt<=0;bitn<=0;sh<=0;tx<=1;ready<=1;end else begin
   case(st)
    IDLE: begin tx<=1;ready<=1;if(valid) begin sh<=data;ready<=0;tx<=0;cnt<=CPB-1;st<=START;end end
    START: if(cnt==0) begin tx<=sh[0];bitn<=0;cnt<=CPB-1;st<=DATA;end else cnt<=cnt-1;
    DATA: if(cnt==0) begin if(bitn==7) begin tx<=1;cnt<=CPB-1;st<=STOP;end else begin bitn<=bitn+1;tx<=sh[bitn+1];cnt<=CPB-1;end end else cnt<=cnt-1;
    STOP: if(cnt==0) begin tx<=1;ready<=1;st<=IDLE;end else cnt<=cnt-1;
   endcase
  end
 end
endmodule
