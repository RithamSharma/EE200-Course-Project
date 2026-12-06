`timescale 1ns/1ps
// Board-facing wrapper. Protocol:
// A0 + 4096 bytes = load image A; B0 + 4096 = image B; C0=start; D0=read 4096 result bytes.
// FPGA replies E0 when processing completes, then D0 streams the result.
module ee200_uart_top #(
 parameter int CLK_HZ=100_000_000,
 parameter int BAUD=115200,
 parameter bit OPT_BITREV=0,
 parameter bit ENABLE_PERF=1
)(input logic clk,input logic rst,input logic uart_rx_i,output logic uart_tx_o,output logic busy_led);
 logic [7:0] rx_data;logic rx_valid;logic [7:0] tx_data;logic tx_valid,tx_ready;
 uart_rx #(.CLK_HZ(CLK_HZ),.BAUD(BAUD)) RX(.clk,.rst,.rx(uart_rx_i),.data(rx_data),.valid(rx_valid));
 uart_tx #(.CLK_HZ(CLK_HZ),.BAUD(BAUD)) TX(.clk,.rst,.data(tx_data),.valid(tx_valid),.ready(tx_ready),.tx(uart_tx_o));
 logic in_we,in_sel,start,core_busy,core_done;logic[11:0] in_addr,out_addr;logic[7:0] in_pixel,out_pixel;logic out_valid;
 logic [31:0] perf_total; logic [223:0] perf_phases;
 logic [255:0] perf_packet;
 assign perf_packet={perf_phases,perf_total};
 ee200_fpga_mixer_top #(.OPT_BITREV(OPT_BITREV),.ENABLE_PERF(ENABLE_PERF)) CORE(.clk,.rst,.in_we,.in_image_sel(in_sel),.in_addr,.in_pixel,.start,.busy(core_busy),.done(core_done),.out_addr,.out_pixel,.out_valid,.perf_total,.perf_phases);
 assign busy_led=core_busy;
 typedef enum logic[3:0]{U_CMD,U_LOAD_A,U_LOAD_B,U_WAIT,U_ACK,U_READ_REQ,U_READ_WAIT,U_READ_WAIT2,U_READ_SEND,U_PERF_SEND} us_t;us_t us;
 logic[12:0] count;logic done_latched;
 always_ff @(posedge clk) begin
  if(rst) begin us<=U_CMD;count<=0;in_we<=0;in_sel<=0;in_addr<=0;in_pixel<=0;start<=0;tx_valid<=0;tx_data<=0;out_addr<=0;done_latched<=0;end else begin
   in_we<=0;start<=0;tx_valid<=0;if(core_done)done_latched<=1;
   case(us)
    U_CMD: if(rx_valid) case(rx_data)
      8'hA0:begin count<=0;in_sel<=0;us<=U_LOAD_A;end
      8'hB0:begin count<=0;in_sel<=1;us<=U_LOAD_B;end
      8'hC0:begin start<=1;done_latched<=0;us<=U_WAIT;end
      8'hF0:if(ENABLE_PERF && done_latched&&!core_busy)begin count<=0;us<=U_PERF_SEND;end
      8'hD0:if(done_latched&&!core_busy)begin count<=0;out_addr<=0;us<=U_READ_REQ;end
      default:;
    endcase
    U_LOAD_A,U_LOAD_B: if(rx_valid) begin in_we<=1;in_addr<=count[11:0];in_pixel<=rx_data;if(count==4095)begin count<=0;us<=U_CMD;end else count<=count+1;end
    U_WAIT: if(core_done) us<=U_ACK;
    U_ACK: if(tx_ready)begin tx_data<=8'hE0;tx_valid<=1;done_latched<=1;us<=U_CMD;end
    U_READ_REQ: begin out_addr<=count[11:0];us<=U_READ_WAIT;end
    U_READ_WAIT: us<=U_READ_WAIT2;
    U_READ_WAIT2: if(out_valid)us<=U_READ_SEND;
    U_READ_SEND: if(tx_ready)begin tx_data<=out_pixel;tx_valid<=1;if(count==4095)begin count<=0;us<=U_CMD;end else begin count<=count+1;out_addr<=count[11:0]+1'b1;us<=U_READ_WAIT;end end
    // F0 returns eight unsigned little-endian words: total, then seven phases.
    U_PERF_SEND: if(tx_ready && !tx_valid)begin
      tx_data<=perf_packet[8*count[4:0] +: 8];tx_valid<=1;
      if(count==31)begin count<=0;us<=U_CMD;end else count<=count+1;
    end
    default:us<=U_CMD;
   endcase
  end
 end
endmodule
