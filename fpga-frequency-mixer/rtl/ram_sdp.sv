`timescale 1ns/1ps
module ram_sdp #(
  parameter int WIDTH=32,
  parameter int DEPTH=4096,
  parameter int AW=12
)(
  input logic clk,
  input logic we,
  input logic [AW-1:0] waddr,
  input logic [WIDTH-1:0] wdata,
  input logic [AW-1:0] raddr,
  output logic [WIDTH-1:0] rdata
);
  (* ram_style = "block" *) logic [WIDTH-1:0] mem [0:DEPTH-1];
  always_ff @(posedge clk) begin
    if(we) mem[waddr] <= wdata;
    rdata <= mem[raddr];
  end
endmodule
