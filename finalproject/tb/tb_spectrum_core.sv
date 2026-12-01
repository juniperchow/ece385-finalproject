`timescale 1ns/1ps
`default_nettype none
module tb_spectrum_core;
 parameter integer DIGITAL=0;
 logic clk;
 initial begin clk=0; forever #5 clk=~clk; end
 logic rst,sample_valid,sample_last,sample_ready,busy,error;
 logic signed [15:0] sample_data;
 logic spectrum_valid,spectrum_last,spectrum_ready;
 logic [9:0] spectrum_bin,peak_bin;
 logic signed [15:0] spectrum_re,spectrum_im;
 logic [32:0] spectrum_power,peak_power;
 logic peak_valid;
 logic [25:0] peak_hz;
 generate if (DIGITAL==0) begin : g_signed
   spectrum_core dut(.*);
 end else begin : g_digital
   logic_spectrum dut(.*);
 end endgenerate
 logic [15:0] samples[0:1023];
 logic [67:0] expected[0:512];
 string input_file,expected_file;
 integer expected_peak,expected_hz,expected_power,received,cycles;
 logic [31:0] rng;
 logic stalled;
 logic [75:0] held;
 always @(negedge clk) begin
   if (!rst) begin
     if (stalled && (!spectrum_valid || {spectrum_last,spectrum_bin,spectrum_re,spectrum_im,spectrum_power}!==held))
       $fatal(1,"output changed while stalled");
     rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
     spectrum_ready=rng[0] || rng[3];
     stalled=spectrum_valid&&!spectrum_ready;
     held={spectrum_last,spectrum_bin,spectrum_re,spectrum_im,spectrum_power};
   end else begin spectrum_ready=0; stalled=0; end
 end
 always @(posedge clk) begin
   if (!rst) begin
     cycles=cycles+1;
     if (spectrum_valid && spectrum_ready) begin
       if (spectrum_bin!==10'(received) || spectrum_last!==(received==512)) $fatal(1,"bin order/last");
       if ({spectrum_re,spectrum_im,spectrum_power}!==expected[received][64:0])
         $fatal(1,"bin %0d mismatch got re=%0d im=%0d power=%0d expected=%h",received,spectrum_re,spectrum_im,spectrum_power,expected[received]);
       received=received+1;
     end
   end
 end
 task automatic reset_dut;
   @(negedge clk); rst=1; sample_valid=0; sample_last=0;
   repeat(4) @(negedge clk);
   received=0; cycles=0; rst=0;
 endtask
 task automatic send_frame;
   received=0;
   for(integer n=0;n<1024;n=n+1) begin
     // Bubbles on ingress; source holds its payload until accepted.
     repeat(n%3) @(negedge clk);
     sample_data=$signed(samples[n]); sample_valid=1; sample_last=(n==1023);
     do @(posedge clk); while (!sample_ready);
     @(negedge clk); sample_valid=0;
   end
 endtask
 initial begin
   rst=1; sample_valid=0; sample_last=0; sample_data=0; spectrum_ready=0;
   received=0;cycles=0;rng=32'h38512345;stalled=0;held=0;
   if (!$value$plusargs("input=%s",input_file)) input_file="tone37_input.mem";
   if (!$value$plusargs("expected=%s",expected_file)) expected_file="tone37_expected.mem";
   $readmemh(input_file,samples); $readmemh(expected_file,expected);
   expected_peak=0; expected_power=0;
   for(integer k=1;k<513;k=k+1) begin
     if (expected[k][32:0] > 33'(expected_power)) begin
       expected_peak=k; expected_power=32'(expected[k][32:0]);
     end
   end
   expected_hz=(expected_peak*100000+512)/1024;
   if ($value$plusargs("peak=%d",expected_peak)) begin end
   if ($value$plusargs("hz=%d",expected_hz)) begin end
   if ($value$plusargs("power=%d",expected_power)) begin end
   reset_dut();
   // Two frames without reset check accumulator/state/result ownership.
   repeat(2) begin
     send_frame(); wait(peak_valid); #1;
     if (received!=513 || error || peak_bin!=10'(expected_peak) || peak_hz!=26'(expected_hz) || peak_power!=33'(expected_power))
       $fatal(1,"peak/count mismatch got bin=%0d hz=%0d power=%0d",peak_bin,peak_hz,peak_power);
     @(negedge clk);
   end
   // Reset in processing then recover.
   send_frame(); repeat(50) @(negedge clk); reset_dut();
   send_frame(); wait(peak_valid); #1;
   if (received!=513 || peak_bin!=10'(expected_peak)) $fatal(1,"reset recovery");
   // Premature last must reject the frame, not silently transform it.
   @(negedge clk); sample_valid=1;sample_last=1;
   @(negedge clk); sample_valid=0;
   if (!error) $fatal(1,"missing framing error");
   reset_dut();
   // Missing last at index 1023 must also reject.
   for(integer n=0;n<1024;n=n+1) begin
     sample_valid=1; sample_last=0;
     @(negedge clk);
   end
   sample_valid=0;
   if (!error) $fatal(1,"missing absent-last error");
   $display("PASS spectrum %s",input_file); $finish;
 end
 initial begin #10000000; $fatal(1,"watchdog"); end
endmodule
`default_nettype wire
