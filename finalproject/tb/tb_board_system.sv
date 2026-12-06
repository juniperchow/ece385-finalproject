`timescale 1ns/1ps
`default_nettype none
module tb_board_system;
 logic Clk=0,sys_clk_p=0,reset_rtl_0=1,probe_async=0;
 always #5 Clk=~Clk;
 always #3 sys_clk_p=~sys_clk_p;
 wire sys_clk_n=~sys_clk_p;
 logic [10:0] SW=0;
 wire [3:0] LED;
 mb_hdmi_top dut(.Clk(Clk),.sys_clk_p(sys_clk_p),.sys_clk_n(sys_clk_n),
 .reset_rtl_0(reset_rtl_0),.probe_async(probe_async),.SW(SW),.LED(LED),
 .ddr3_dq(),.ddr3_dqs_p(),.ddr3_dqs_n(),.ddr3_addr(),.ddr3_ba(),.ddr3_ras_n(),.ddr3_cas_n(),
 .ddr3_we_n(),.ddr3_reset_n(),.ddr3_ck_p(),.ddr3_ck_n(),.ddr3_cke(),.ddr3_dm(),.ddr3_odt(),
 .hdmi_tmds_clk_n(),.hdmi_tmds_clk_p(),.hdmi_tmds_data_n(),.hdmi_tmds_data_p());
 integer stimulus=0,publications=0,white_pixels=0,wave_pixels=0,spectrum_pixels=0;
 always @(posedge dut.pixel_clk) if(dut.ded&&dut.visible) begin
   if({dut.red,dut.green,dut.blue}==12'hfff) white_pixels=white_pixels+1;
   if({dut.red,dut.green,dut.blue}==12'h0f8) wave_pixels=wave_pixels+1;
   if({dut.red,dut.green,dut.blue}==12'h38f) spectrum_pixels=spectrum_pixels+1;
 end
 always @(negedge Clk) begin stimulus=stimulus+1;probe_async=(stimulus%100000)<50000;end
 always @(posedge Clk) if(dut.publish) publications=publications+1;
 function automatic [7:0] shown_char(input integer offset);
   return 8'(dut.snapshot.memory[(dut.snapshot.front?2048:0)+1792+offset]);
 endfunction
 task automatic await_mode(input logic [31:0] mode);
   begin
     wait(dut.visible);
     while({shown_char(0),shown_char(1),shown_char(2),shown_char(3)}!==mode)
       @(negedge dut.pixel_clk);
   end
 endtask
 integer held_count,old_publications;
 initial begin
   repeat(20) @(negedge Clk);reset_rtl_0=0;
   await_mode("LIVE");
   if(!LED[0]||!LED[2]||LED[1]||dut.recorded_samples<1024) $fatal(1,"live status");
   if(dut.shown_peak<900||dut.shown_peak>1100) $fatal(1,"1kHz peak unexpected");
   wait(publications>=3);
   if(white_pixels==0||wave_pixels==0||spectrum_pixels==0) $fatal(1,"missing text/waveform/spectrum pixels");
   @(negedge Clk);SW=1;
   await_mode("PLAY");held_count=integer'(dut.recorded_samples);
   if(!dut.frozen||LED[2]||LED[1]||dut.shown_view!=0) $fatal(1,"freeze oldest frame");
   @(negedge Clk);SW=3;
   wait(dut.shown_view==1);old_publications=publications;
   wait(publications>old_publications);repeat(2) @(negedge dut.pixel_clk);
   if(dut.recorded_samples!=32'(held_count)||dut.shown_peak<900||dut.shown_peak>1100) $fatal(1,"playback changed recording");
   if(dut.dropped_samples!=0) $fatal(1,"unexpected drop");
   @(negedge Clk);SW=0;await_mode("LIVE");
   if(dut.recorded_samples<=32'(held_count)) $fatal(1,"resume did not record");
   dut.memory_controller.inject_error=1;
   await_mode("FAIL");
   if(!LED[1]) $fatal(1,"error LED missing");
   $display("PASS full custom board pipeline: capture, DDR model, FFT, metadata publication, live/freeze/playback/resume/error UI");
   $finish;
 end
 initial begin #300000000; $fatal(1,"board system timeout");end
endmodule
`default_nettype wire
