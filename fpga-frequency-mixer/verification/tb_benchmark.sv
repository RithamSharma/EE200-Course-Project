`timescale 1ns/1ps
module tb_benchmark;
  parameter bit OPT=0;
  logic clk=0,rst=1,in_we=0,in_image_sel=0,start=0;
  logic [11:0] in_addr=0,out_addr=0;
  logic [7:0] in_pixel=0,out_pixel;
  logic busy,done,out_valid;
  logic [31:0] perf_total;
  logic [223:0] perf_phases;
  ee200_fpga_mixer_top #(.OPT_BITREV(OPT)) dut(.*);
  always #5 clk=~clk;
  logic [7:0] a[0:4095],b[0:4095],expected[0:4095];
  integer phases[0:6], kernel[0:9], stages[0:5];
  integer i,j,c,fd,errors,sum;
  string prefix;
  initial begin
    if (!$value$plusargs("prefix=%s",prefix)) prefix="results/bench";
    $readmemh({prefix,"_a.hex"},a);
    $readmemh({prefix,"_b.hex"},b);
    $readmemh({prefix,"_expected.hex"},expected);
    for(i=0;i<7;i=i+1) phases[i]=0;
    for(i=0;i<10;i=i+1) kernel[i]=0;
    for(i=0;i<6;i=i+1) stages[i]=0;
    repeat(4) @(negedge clk);
    rst=0;
    for(j=0;j<2;j=j+1) begin
      in_image_sel=j;
      for(i=0;i<4096;i=i+1) begin
        in_we=1;in_addr=i;in_pixel=j?b[i]:a[i];
        @(negedge clk);
      end
    end
    in_we=0;start=1;@(negedge clk);start=0;
    c=0;
    while(!done) begin
      if(!busy || c>1000000) $fatal(1,"busy/done timeout");
      phases[dut.phase]=phases[dut.phase]+1;
      kernel[dut.FFT.state]=kernel[dut.FFT.state]+1;
      if(dut.FFT.state>=2 && dut.FFT.state<=7)
        stages[dut.FFT.stage]=stages[dut.FFT.stage]+1;
      c=c+1;
      @(negedge clk);
    end
    if(c!==perf_total) $fatal(1,"total mismatch %d %d",c,perf_total);
    sum=0;
    for(i=0;i<7;i=i+1)begin
      if(phases[i]!==perf_phases[32*i+:32]) $fatal(1,"phase mismatch");
      sum=sum+phases[i];
    end
    if(sum!=c) $fatal(1,"sum mismatch");
    $display("TOTAL %0d",c);
    for(i=0;i<7;i=i+1) $display("PHASE %0d %0d",i,phases[i]);
    for(i=0;i<10;i=i+1) $display("KERNEL %0d %0d",i,kernel[i]);
    for(i=0;i<6;i=i+1) $display("STAGE %0d %0d",i,stages[i]);
    @(negedge clk);
    errors=0;
    fd=$fopen({prefix,"_rtl.hex"},"w");
    if(!fd) $fatal(1,"cannot open output");
    for(i=0;i<4096;i=i+1)begin
      out_addr=i;repeat(3) @(negedge clk);
      if(!out_valid) $fatal(1,"output not valid");
      if(out_pixel!==expected[i]) errors=errors+1;
      $fdisplay(fd,"%02x",out_pixel);
    end
    $fclose(fd);
    $display("PIXEL_MISMATCHES %0d",errors);
    if(errors) $fatal(1,"not bit-exact");
    $finish;
  end
endmodule
