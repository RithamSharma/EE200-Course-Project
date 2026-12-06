`timescale 1ns/1ps
// 64-point radix-2 DIT FFT/IFFT, iterative single-butterfly architecture.
// Input/output are signed Q*.8. Twiddles are Q1.15. Natural-order I/O.
module fft64_iterative #(
    parameter int DATA_W = 32,
    parameter int FRAC   = 8,
    parameter int TW_FRAC= 15,
    parameter bit OPT_BITREV = 0
)(
    input  logic clk,
    input  logic rst,
    input  logic load_we,
    input  logic [5:0] load_addr,
    input  logic signed [DATA_W-1:0] load_re,
    input  logic signed [DATA_W-1:0] load_im,
    input  logic start,
    input  logic inverse,
    output logic busy,
    output logic done,
    input  logic [5:0] result_addr,
    output logic signed [DATA_W-1:0] result_re,
    output logic signed [DATA_W-1:0] result_im
);
  localparam int LOGN=6;
  logic signed [DATA_W-1:0] mem_re [0:63];
  logic signed [DATA_W-1:0] mem_im [0:63];
  logic inverse_q;

  logic [6:0] br_i;
  logic [2:0] stage;
  logic [5:0] grp;
  logic [5:0] j;
  logic [6:0] norm_i;

  function automatic logic [5:0] bitrev6(input logic [5:0] x);
    bitrev6 = {x[0],x[1],x[2],x[3],x[4],x[5]};
  endfunction

  function automatic logic signed [15:0] tw_re(input logic [4:0] k);
    begin case(k)
      5'd0: tw_re = 16'sd32767;
      5'd1: tw_re = 16'sd32610;
      5'd2: tw_re = 16'sd32138;
      5'd3: tw_re = 16'sd31357;
      5'd4: tw_re = 16'sd30274;
      5'd5: tw_re = 16'sd28899;
      5'd6: tw_re = 16'sd27246;
      5'd7: tw_re = 16'sd25330;
      5'd8: tw_re = 16'sd23170;
      5'd9: tw_re = 16'sd20788;
      5'd10: tw_re = 16'sd18205;
      5'd11: tw_re = 16'sd15447;
      5'd12: tw_re = 16'sd12540;
      5'd13: tw_re = 16'sd9512;
      5'd14: tw_re = 16'sd6393;
      5'd15: tw_re = 16'sd3212;
      5'd16: tw_re = 16'sd0;
      5'd17: tw_re = -16'sd3212;
      5'd18: tw_re = -16'sd6393;
      5'd19: tw_re = -16'sd9512;
      5'd20: tw_re = -16'sd12540;
      5'd21: tw_re = -16'sd15447;
      5'd22: tw_re = -16'sd18205;
      5'd23: tw_re = -16'sd20788;
      5'd24: tw_re = -16'sd23170;
      5'd25: tw_re = -16'sd25330;
      5'd26: tw_re = -16'sd27246;
      5'd27: tw_re = -16'sd28899;
      5'd28: tw_re = -16'sd30274;
      5'd29: tw_re = -16'sd31357;
      5'd30: tw_re = -16'sd32138;
      5'd31: tw_re = -16'sd32610;
      default: tw_re = 16'sd0;
    endcase end
  endfunction

  function automatic logic signed [15:0] tw_im_fwd(input logic [4:0] k);
    begin case(k)
      5'd0: tw_im_fwd = 16'sd0;
      5'd1: tw_im_fwd = -16'sd3212;
      5'd2: tw_im_fwd = -16'sd6393;
      5'd3: tw_im_fwd = -16'sd9512;
      5'd4: tw_im_fwd = -16'sd12540;
      5'd5: tw_im_fwd = -16'sd15447;
      5'd6: tw_im_fwd = -16'sd18205;
      5'd7: tw_im_fwd = -16'sd20788;
      5'd8: tw_im_fwd = -16'sd23170;
      5'd9: tw_im_fwd = -16'sd25330;
      5'd10: tw_im_fwd = -16'sd27246;
      5'd11: tw_im_fwd = -16'sd28899;
      5'd12: tw_im_fwd = -16'sd30274;
      5'd13: tw_im_fwd = -16'sd31357;
      5'd14: tw_im_fwd = -16'sd32138;
      5'd15: tw_im_fwd = -16'sd32610;
      5'd16: tw_im_fwd = -16'sd32768;
      5'd17: tw_im_fwd = -16'sd32610;
      5'd18: tw_im_fwd = -16'sd32138;
      5'd19: tw_im_fwd = -16'sd31357;
      5'd20: tw_im_fwd = -16'sd30274;
      5'd21: tw_im_fwd = -16'sd28899;
      5'd22: tw_im_fwd = -16'sd27246;
      5'd23: tw_im_fwd = -16'sd25330;
      5'd24: tw_im_fwd = -16'sd23170;
      5'd25: tw_im_fwd = -16'sd20788;
      5'd26: tw_im_fwd = -16'sd18205;
      5'd27: tw_im_fwd = -16'sd15447;
      5'd28: tw_im_fwd = -16'sd12540;
      5'd29: tw_im_fwd = -16'sd9512;
      5'd30: tw_im_fwd = -16'sd6393;
      5'd31: tw_im_fwd = -16'sd3212;
      default: tw_im_fwd = 16'sd0;
    endcase end
  endfunction

  logic [6:0] m, half;
  logic [5:0] idx0, idx1;
  logic [4:0] tw_idx;

  // Registered butterfly pipeline.  The old implementation performed
  // address decode + RAM muxing + four multiplies + complex add/sub +
  // butterfly writeback in one cycle.  These registers intentionally break
  // that path so DSP48 output registers can be inferred and 100 MHz timing
  // becomes realistic on Spartan-7.
  logic [5:0] idx0_q, idx1_q;
  logic signed [DATA_W-1:0] ar_q, ai_q, br_q, bi_q;
  logic signed [15:0] wr_q, wi_q;
  logic signed [DATA_W+15:0] p_rr_q, p_ii_q, p_ri_q, p_ir_q;
  logic signed [DATA_W+16:0] tr_w_q, ti_w_q;
  logic signed [DATA_W-1:0] tr_q, ti_q;

  typedef enum logic [3:0] {
    S_IDLE, S_BITREV, S_BFLY_ADDR, S_BFLY_RD, S_BFLY_MUL, S_BFLY_ACC,
    S_BFLY_SCALE, S_BFLY_WRITE, S_NORM, S_DONE
  } state_t;
  state_t state;

  always_comb begin
    m      = 7'd1 << (stage+1);
    half   = 7'd1 << stage;
    idx0   = (grp << (stage+1)) + j;
    idx1   = idx0 + half[5:0];
    tw_idx = j << (5-stage);

    result_re = mem_re[result_addr];
    result_im = mem_im[result_addr];
    busy = (state != S_IDLE) && (state != S_DONE);
    done = (state == S_DONE);
  end

  integer k;
  logic [5:0] rev;
  always_ff @(posedge clk) begin
    if (rst) begin
      state <= S_IDLE;
      br_i <= 0;
      stage <= 0;
      grp <= 0;
      j <= 0;
      norm_i <= 0;
      inverse_q <= 0;
      idx0_q <= 0;
      idx1_q <= 0;
      ar_q <= '0;
      ai_q <= '0;
      br_q <= '0;
      bi_q <= '0;
      wr_q <= '0;
      wi_q <= '0;
      p_rr_q <= '0;
      p_ii_q <= '0;
      p_ri_q <= '0;
      p_ir_q <= '0;
      tr_w_q <= '0;
      ti_w_q <= '0;
      tr_q <= '0;
      ti_q <= '0;
      for(k=0;k<64;k=k+1) begin
        mem_re[k] <= '0;
        mem_im[k] <= '0;
      end
    end else begin
      if (state==S_IDLE && load_we) begin
        mem_re[OPT_BITREV ? bitrev6(load_addr) : load_addr] <= load_re;
        mem_im[OPT_BITREV ? bitrev6(load_addr) : load_addr] <= load_im;
      end

      case(state)
        S_IDLE: begin
          if(start) begin
            inverse_q <= inverse;
            br_i <= 0;
            // The optimized loader already placed samples in bit-reversed order.
            stage <= 0; grp <= 0; j <= 0;
            state <= OPT_BITREV ? S_BFLY_ADDR : S_BITREV;
          end
        end

        S_BITREV: if (!OPT_BITREV) begin
          if(br_i < 64) begin
            rev = bitrev6(br_i[5:0]);
            if(br_i[5:0] < rev) begin
              mem_re[br_i[5:0]] <= mem_re[rev];
              mem_re[rev] <= mem_re[br_i[5:0]];
              mem_im[br_i[5:0]] <= mem_im[rev];
              mem_im[rev] <= mem_im[br_i[5:0]];
            end
            br_i <= br_i + 1;
          end else begin
            stage <= 0;
            grp <= 0;
            j <= 0;
            state <= S_BFLY_ADDR;
          end
        end else begin
          state <= S_IDLE; // unreachable when optimized
        end

        // Stage 1: register addresses/twiddle.  This isolates stage/group/j
        // address arithmetic from the 64-entry operand mux.
        S_BFLY_ADDR: begin
          idx0_q <= idx0;
          idx1_q <= idx1;
          wr_q <= tw_re(tw_idx);
          wi_q <= inverse_q
                  ? ((tw_idx==5'd16) ? 16'sd32767 : -tw_im_fwd(tw_idx))
                  : tw_im_fwd(tw_idx);
          state <= S_BFLY_RD;
        end

        // Stage 2: registered memory read / operand selection.
        S_BFLY_RD: begin
          ar_q <= mem_re[idx0_q];
          ai_q <= mem_im[idx0_q];
          br_q <= mem_re[idx1_q];
          bi_q <= mem_im[idx1_q];
          state <= S_BFLY_MUL;
        end

        // Stage 3: four registered products. Vivado can map these to DSP48E1
        // blocks with output registers instead of cascading them into the
        // butterfly adders in the same cycle.
        S_BFLY_MUL: begin
          p_rr_q <= br_q * wr_q;
          p_ii_q <= bi_q * wi_q;
          p_ri_q <= br_q * wi_q;
          p_ir_q <= bi_q * wr_q;
          state <= S_BFLY_ACC;
        end

        // Stage 4: registered complex-product accumulation.  Keeping this
        // separate from both the DSP multiply and butterfly writeback breaks
        // the long DSP->carry-chain path seen in the original timing report.
        S_BFLY_ACC: begin
          tr_w_q <= $signed(p_rr_q) - $signed(p_ii_q);
          ti_w_q <= $signed(p_ri_q) + $signed(p_ir_q);
          state <= S_BFLY_SCALE;
        end

        // Stage 5: fixed-point rescale into DATA_W.  This is deliberately a
        // register boundary so S_BFLY_WRITE only contains a DATA_W add/sub.
        S_BFLY_SCALE: begin
          tr_q <= tr_w_q >>> TW_FRAC;
          ti_q <= ti_w_q >>> TW_FRAC;
          state <= S_BFLY_WRITE;
        end

        // Stage 6: butterfly add/sub and writeback.  Only after writeback are
        // j/grp/stage advanced, so functional ordering is identical to the
        // original iterative FFT.
        S_BFLY_WRITE: begin
          mem_re[idx0_q] <= ar_q + tr_q;
          mem_im[idx0_q] <= ai_q + ti_q;
          mem_re[idx1_q] <= ar_q - tr_q;
          mem_im[idx1_q] <= ai_q - ti_q;

          if (j == half-1) begin
            j <= 0;
            if (grp == (64/m)-1) begin
              grp <= 0;
              if(stage==5) begin
                if(inverse_q) begin
                  norm_i <= 0;
                  state <= S_NORM;
                end else begin
                  state <= S_DONE;
                end
              end else begin
                stage <= stage+1;
                state <= S_BFLY_ADDR;
              end
            end else begin
              grp <= grp+1;
              state <= S_BFLY_ADDR;
            end
          end else begin
            j <= j+1;
            state <= S_BFLY_ADDR;
          end
        end

        S_NORM: begin
          if(norm_i < 64) begin
            mem_re[norm_i[5:0]] <= mem_re[norm_i[5:0]] >>> LOGN;
            mem_im[norm_i[5:0]] <= mem_im[norm_i[5:0]] >>> LOGN;
            norm_i <= norm_i+1;
          end else begin
            state <= S_DONE;
          end
        end

        S_DONE: state <= S_IDLE;
        default: state <= S_IDLE;
      endcase
    end
  end
endmodule
