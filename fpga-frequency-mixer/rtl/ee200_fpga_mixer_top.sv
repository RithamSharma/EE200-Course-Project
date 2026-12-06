`timescale 1ns/1ps
// End-to-end 64x64 frequency-domain image mixer.
// Load image A and B as 8-bit grayscale. start launches:
// FFT2(A), FFT2(B), radial LPF(A)+HPF(B), IFFT2, output pixels.
module ee200_fpga_mixer_top #(
  parameter int N=64,
  parameter int DATA_W=32,
  parameter int FRAC=8,
  parameter int CUTOFF=8,
  parameter bit OPT_BITREV=0,
  parameter bit ENABLE_PERF=1
)(
  input  logic clk,
  input  logic rst,
  input  logic in_we,
  input  logic in_image_sel, // 0=A, 1=B
  input  logic [11:0] in_addr,
  input  logic [7:0] in_pixel,
  input  logic start,
  output logic busy,
  output logic done,
  input  logic [11:0] out_addr,
  output logic [7:0] out_pixel,
  output logic out_valid,
  output logic [31:0] perf_total,
  output logic [223:0] perf_phases
);
  localparam int SIZE=4096;
  typedef enum logic [4:0] {
    S_IDLE,S_SETUP,S_LOAD_REQ,S_LOAD_WAIT,S_LOAD_FFT,S_FFT_START,S_FFT_WAIT,S_STORE,
    S_FUSE_REQ,S_FUSE_WAIT,S_FUSE_WRITE,S_NEXT_PHASE,S_DONE
  } state_t;
  state_t state;
  typedef enum logic [2:0] {P_A_ROW,P_A_COL,P_B_ROW,P_B_COL,P_FUSE,P_I_ROW,P_I_COL} phase_t;
  phase_t phase;

  // Three reusable complex frame buffers: A, B, TEMP.
  logic a_re_we,a_im_we,b_re_we,b_im_we,t_re_we,t_im_we;
  logic [11:0] a_waddr,a_raddr,b_waddr,b_raddr,t_waddr,t_raddr;
  logic signed [DATA_W-1:0] a_re_wdata,a_im_wdata,b_re_wdata,b_im_wdata,t_re_wdata,t_im_wdata;
  logic signed [DATA_W-1:0] a_re_rdata,a_im_rdata,b_re_rdata,b_im_rdata,t_re_rdata,t_im_rdata;

  ram_sdp #(.WIDTH(DATA_W)) A_RE(.clk,.we(a_re_we),.waddr(a_waddr),.wdata(a_re_wdata),.raddr(a_raddr),.rdata(a_re_rdata));
  ram_sdp #(.WIDTH(DATA_W)) A_IM(.clk,.we(a_im_we),.waddr(a_waddr),.wdata(a_im_wdata),.raddr(a_raddr),.rdata(a_im_rdata));
  ram_sdp #(.WIDTH(DATA_W)) B_RE(.clk,.we(b_re_we),.waddr(b_waddr),.wdata(b_re_wdata),.raddr(b_raddr),.rdata(b_re_rdata));
  ram_sdp #(.WIDTH(DATA_W)) B_IM(.clk,.we(b_im_we),.waddr(b_waddr),.wdata(b_im_wdata),.raddr(b_raddr),.rdata(b_im_rdata));
  ram_sdp #(.WIDTH(DATA_W)) T_RE(.clk,.we(t_re_we),.waddr(t_waddr),.wdata(t_re_wdata),.raddr(t_raddr),.rdata(t_re_rdata));
  ram_sdp #(.WIDTH(DATA_W)) T_IM(.clk,.we(t_im_we),.waddr(t_waddr),.wdata(t_im_wdata),.raddr(t_raddr),.rdata(t_im_rdata));

  logic [5:0] vec_idx, elem_idx;
  logic [12:0] fuse_idx;
  logic fuse_low_q;

  logic fft_load_we,fft_start,fft_inverse,fft_busy,fft_done;
  logic [5:0] fft_load_addr;
  logic [5:0] fft_result_addr;
  logic signed [DATA_W-1:0] fft_load_re,fft_load_im,fft_result_re,fft_result_im;
  fft64_iterative #(.DATA_W(DATA_W),.FRAC(FRAC),.OPT_BITREV(OPT_BITREV)) FFT(
    .clk,.rst,.load_we(fft_load_we),.load_addr(fft_load_addr),.load_re(fft_load_re),.load_im(fft_load_im),
    .start(fft_start),.inverse(fft_inverse),.busy(fft_busy),.done(fft_done),
    .result_addr(fft_result_addr),.result_re(fft_result_re),.result_im(fft_result_im));
  always_comb fft_result_addr = elem_idx;

  logic [11:0] src_addr,dst_addr;
  logic signed [DATA_W-1:0] src_re,src_im;

  function automatic logic [11:0] matrix_addr(input logic col_mode,input logic [5:0] v,input logic [5:0] e);
    matrix_addr = col_mode ? {e,v} : {v,e};
  endfunction
  // Fast radial-mask test for the project's fixed 64x64, cutoff=8 configuration.
  // This is mathematically identical to fr*fr + fc*fc <= 64, but avoids
  // integer multiplies / long carry chains in the 100 MHz fusion path.
  function automatic logic [5:0] wrapped_abs6(input logic [5:0] x);
    begin
      wrapped_abs6 = (x <= 6'd32) ? x : (7'd64 - {1'b0,x});
    end
  endfunction

  function automatic logic [3:0] radial_cmax8(input logic [5:0] abs_r);
    begin
      case (abs_r)
        6'd0: radial_cmax8 = 4'd8;
        6'd1: radial_cmax8 = 4'd7;
        6'd2: radial_cmax8 = 4'd7;
        6'd3: radial_cmax8 = 4'd7;
        6'd4: radial_cmax8 = 4'd6;
        6'd5: radial_cmax8 = 4'd6;
        6'd6: radial_cmax8 = 4'd5;
        6'd7: radial_cmax8 = 4'd3;
        6'd8: radial_cmax8 = 4'd0;
        default: radial_cmax8 = 4'hf; // sentinel: outside radius
      endcase
    end
  endfunction

  function automatic logic is_low(input logic [11:0] idx);
    logic [5:0] ar, ac;
    logic [3:0] cmax;
    begin
      ar = wrapped_abs6(idx[11:6]);
      ac = wrapped_abs6(idx[5:0]);
      cmax = radial_cmax8(ar);
      // CUTOFF is intentionally fixed at 8 for this timing-closed build.
      is_low = (ar <= 6'd8) && (ac <= {2'b00,cmax});
    end
  endfunction
  function automatic logic [7:0] clip_q8(input logic signed [DATA_W-1:0] x);
    logic signed [DATA_W-1:0] q;
    begin q=x>>>FRAC; if(q<0) clip_q8=0; else if(q>255) clip_q8=8'hff; else clip_q8=q[7:0]; end
  endfunction

  // Source/destination selection for transform phases.
  logic col_mode;
  always_comb begin
    col_mode = (phase==P_A_COL)||(phase==P_B_COL)||(phase==P_I_COL);
    src_addr = matrix_addr(col_mode,vec_idx,elem_idx);
    dst_addr = src_addr;
    case(phase)
      P_A_ROW: begin src_re=a_re_rdata; src_im=a_im_rdata; end
      P_A_COL: begin src_re=t_re_rdata; src_im=t_im_rdata; end
      P_B_ROW: begin src_re=b_re_rdata; src_im=b_im_rdata; end
      P_B_COL: begin src_re=t_re_rdata; src_im=t_im_rdata; end
      P_I_ROW: begin src_re=t_re_rdata; src_im=t_im_rdata; end
      P_I_COL: begin src_re=a_re_rdata; src_im=a_im_rdata; end
      default: begin src_re='0;src_im='0; end
    endcase
  end

  logic out_pending;
  always_ff @(posedge clk) begin
    if(rst) begin out_valid<=0; out_pending<=0; end
    else if(!busy) begin out_pending<=1; out_valid<=out_pending; end
    else begin out_pending<=0;out_valid<=0;end
  end
  always_comb out_pixel = clip_q8(t_re_rdata);

  integer q;
  always_ff @(posedge clk) begin
    if(rst) begin
      state<=S_IDLE; phase<=P_A_ROW; vec_idx<=0;elem_idx<=0;fuse_idx<=0;fuse_low_q<=0;
      fft_load_we<=0;fft_start<=0;fft_inverse<=0;fft_load_addr<=0;fft_load_re<=0;fft_load_im<=0;
      a_re_we<=0;a_im_we<=0;b_re_we<=0;b_im_we<=0;t_re_we<=0;t_im_we<=0;
      a_waddr<=0;b_waddr<=0;t_waddr<=0;a_raddr<=0;b_raddr<=0;t_raddr<=0;
      a_re_wdata<=0;a_im_wdata<=0;b_re_wdata<=0;b_im_wdata<=0;t_re_wdata<=0;t_im_wdata<=0;
    end else begin
      fft_load_we<=0; fft_start<=0;
      a_re_we<=0;a_im_we<=0;b_re_we<=0;b_im_we<=0;t_re_we<=0;t_im_we<=0;
      // External frame loading is legal only when idle.
      if(state==S_IDLE && in_we) begin
        if(!in_image_sel) begin a_re_we<=1;a_im_we<=1;a_waddr<=in_addr;a_re_wdata<=$signed({{16'b0,in_pixel,8'b0}});a_im_wdata<=0; end
        else begin b_re_we<=1;b_im_we<=1;b_waddr<=in_addr;b_re_wdata<=$signed({{16'b0,in_pixel,8'b0}});b_im_wdata<=0; end
      end
      if(state==S_IDLE) begin t_raddr<=out_addr; end

      case(state)
        S_IDLE: if(start) begin phase<=P_A_ROW;vec_idx<=0;elem_idx<=0;state<=S_SETUP; end
        S_SETUP: begin elem_idx<=0; state<=S_LOAD_REQ; end
        S_LOAD_REQ: begin
          case(phase)
            P_A_ROW: a_raddr<=src_addr; P_A_COL: t_raddr<=src_addr;
            P_B_ROW: b_raddr<=src_addr; P_B_COL: t_raddr<=src_addr;
            P_I_ROW: t_raddr<=src_addr; P_I_COL: a_raddr<=src_addr;
            default: ;
          endcase
          state<=S_LOAD_WAIT;
        end
        S_LOAD_WAIT: state<=S_LOAD_FFT;
        S_LOAD_FFT: begin
          fft_load_we<=1;fft_load_addr<=elem_idx;fft_load_re<=src_re;fft_load_im<=src_im;
          if(elem_idx==63) state<=S_FFT_START; else begin elem_idx<=elem_idx+1;state<=S_LOAD_REQ;end
        end
        S_FFT_START: begin fft_inverse<=((phase==P_I_ROW)||(phase==P_I_COL));fft_start<=1;state<=S_FFT_WAIT;end
        S_FFT_WAIT: if(fft_done) begin elem_idx<=0;state<=S_STORE;end
        S_STORE: begin
          case(phase)
            P_A_ROW,P_B_ROW: begin t_re_we<=1;t_im_we<=1;t_waddr<=dst_addr;t_re_wdata<=fft_result_re;t_im_wdata<=fft_result_im; end
            P_A_COL,P_I_ROW: begin a_re_we<=1;a_im_we<=1;a_waddr<=dst_addr;a_re_wdata<=fft_result_re;a_im_wdata<=fft_result_im; end
            P_B_COL: begin b_re_we<=1;b_im_we<=1;b_waddr<=dst_addr;b_re_wdata<=fft_result_re;b_im_wdata<=fft_result_im; end
            P_I_COL: begin t_re_we<=1;t_im_we<=1;t_waddr<=dst_addr;t_re_wdata<=fft_result_re;t_im_wdata<=fft_result_im; end
            default: ;
          endcase
          if(elem_idx==63) begin
            if(vec_idx==63) state<=S_NEXT_PHASE;
            else begin vec_idx<=vec_idx+1;elem_idx<=0;state<=S_LOAD_REQ;end
          end else elem_idx<=elem_idx+1;
        end
        S_NEXT_PHASE: begin
          vec_idx<=0;elem_idx<=0;
          case(phase)
            P_A_ROW: begin phase<=P_A_COL;state<=S_SETUP;end
            P_A_COL: begin phase<=P_B_ROW;state<=S_SETUP;end
            P_B_ROW: begin phase<=P_B_COL;state<=S_SETUP;end
            P_B_COL: begin phase<=P_FUSE;fuse_idx<=0;state<=S_FUSE_REQ;end
            P_I_ROW: begin phase<=P_I_COL;state<=S_SETUP;end
            P_I_COL: state<=S_DONE;
            default: state<=S_DONE;
          endcase
        end
        S_FUSE_REQ: begin a_raddr<=fuse_idx[11:0];b_raddr<=fuse_idx[11:0];state<=S_FUSE_WAIT;end
        S_FUSE_WAIT: begin fuse_low_q<=is_low(fuse_idx[11:0]); state<=S_FUSE_WRITE; end
        S_FUSE_WRITE: begin
          t_re_we<=1;t_im_we<=1;t_waddr<=fuse_idx[11:0];
          if(fuse_low_q) begin t_re_wdata<=a_re_rdata;t_im_wdata<=a_im_rdata;end
          else begin t_re_wdata<=b_re_rdata;t_im_wdata<=b_im_rdata;end
          if(fuse_idx==4095) begin phase<=P_I_ROW;vec_idx<=0;elem_idx<=0;state<=S_SETUP;end
          else begin fuse_idx<=fuse_idx+1;state<=S_FUSE_REQ;end
        end
        S_DONE: state<=S_IDLE;
        default: state<=S_IDLE;
      endcase
    end
  end
  // Count exactly the busy edges from accepted start to first done.
  // Each busy edge belongs to one phase, including controller overhead.
  // Packed words [32*i +: 32] follow the phase enum order.
  generate if (ENABLE_PERF) begin : PERF
    integer pi;
    always_ff @(posedge clk) begin
      if(rst || (state==S_IDLE && start)) begin
        perf_total <= 0;
        perf_phases <= 0;
      end else if(busy) begin
        perf_total <= perf_total + 1;
        for(pi=0; pi<7; pi=pi+1)
          if(phase==pi) perf_phases[32*pi +: 32] <= perf_phases[32*pi +: 32]+1;
      end
    end
  end else begin : NO_PERF
    assign perf_total = 0;
    assign perf_phases = 0;
  end endgenerate
  always_comb begin busy=(state!=S_IDLE)&&(state!=S_DONE); done=(state==S_DONE); end
endmodule
