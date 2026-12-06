`timescale 1ns/1ps
module uart_rx #(parameter int CLK_HZ=100_000_000, BAUD=115200)(
 input logic clk,rst,input logic rx,output logic [7:0] data,output logic valid);
 localparam int CPB=CLK_HZ/BAUD;
 typedef enum logic[1:0]{IDLE,START,DATA,STOP} st_t; st_t st;
 integer cnt; logic[2:0] bitn; logic[7:0] sh;
 always_ff @(posedge clk) begin
  if(rst) begin st<=IDLE;cnt<=0;bitn<=0;sh<=0;data<=0;valid<=0;end else begin
   valid<=0;
   case(st)
    IDLE: if(!rx) begin cnt<=CPB/2;st<=START;end
    START: if(cnt==0) begin if(!rx) begin cnt<=CPB-1;bitn<=0;st<=DATA;end else st<=IDLE;end else cnt<=cnt-1;
    DATA: if(cnt==0) begin sh[bitn]<=rx;cnt<=CPB-1;if(bitn==7) st<=STOP;else bitn<=bitn+1;end else cnt<=cnt-1;
    STOP: if(cnt==0) begin if(rx) begin data<=sh;valid<=1;end st<=IDLE;end else cnt<=cnt-1;
   endcase
  end
 end
endmodule
