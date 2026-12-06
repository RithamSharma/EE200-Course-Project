`timescale 1ns/1ps
// Accelerated UART clock ratio, actual serial RX/TX, full frame processing.
module tb_uart_perf;
  parameter bit OPT=1;
  localparam integer CPB=8;
  logic clk=0,rst=1,uart_rx_i=1,uart_tx_o,busy_led;
  ee200_uart_top #(.CLK_HZ(800),.BAUD(100),.OPT_BITREV(OPT)) dut(.*);
  always #5 clk=~clk;
  task send_byte(input logic [7:0] data);
    integer b;
    begin
      uart_rx_i=0;repeat(CPB) @(negedge clk);
      for(b=0;b<8;b=b+1)begin uart_rx_i=data[b];repeat(CPB) @(negedge clk);end
      uart_rx_i=1;repeat(CPB) @(negedge clk);
    end
  endtask
  task recv_byte(output logic [7:0] data);
    integer b;
    begin
      wait(uart_tx_o==0);
      repeat(CPB+CPB/2) @(negedge clk);
      for(b=0;b<8;b=b+1)begin
        data[b]=uart_tx_o;repeat(CPB) @(negedge clk);
      end
      if(uart_tx_o!==1) $fatal(1,"UART stop bit");
    end
  endtask
  logic [7:0] data;
  logic [255:0] packet;
  integer i,sum;
  initial begin
    repeat(4) @(negedge clk);rst=0;
    send_byte(8'hA0);for(i=0;i<4096;i=i+1)send_byte(8'd127);
    send_byte(8'hB0);for(i=0;i<4096;i=i+1)send_byte(8'd201);
    send_byte(8'hC0);recv_byte(data);
    if(data!==8'hE0) $fatal(1,"bad ack %h",data);
    repeat(CPB) @(negedge clk);
    send_byte(8'hF0);
    for(i=0;i<32;i=i+1)begin recv_byte(data);packet[8*i+:8]=data;end
    if(packet!==dut.perf_packet) $fatal(1,"UART packet mismatch");
    if(packet[31:0]!=(OPT?562444:587404)) $fatal(1,"bad counters");
    sum=0;for(i=1;i<8;i=i+1)sum=sum+packet[32*i+:32];
    if(sum!=packet[31:0])$fatal(1,"phase sum mismatch");
    $display("PASS UART counter readback: %0d cycles, sum %0d",packet[31:0],sum);
    $finish;
  end
  initial begin
    #30000000;
    $fatal(1,"timeout");
  end
endmodule
