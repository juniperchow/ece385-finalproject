`timescale 1ns/1ps
`default_nettype none
module tb_panel_controls;
 logic clk,rst=1;
 initial begin clk=0;forever #5 clk=~clk;end
 logic [12:0] switches_async=0;
 wire [12:0] switches;
 panel_controls #(.SETTLE_CYCLES(8)) dut(.*);
 initial begin
   repeat(3) @(negedge clk);rst=0;
   for(integer i=0;i<6;i=i+1) begin
     switches_async=13'(i);repeat(3) @(negedge clk);
     if(switches!=0) $fatal(1,"bouncing switch applied");
   end
   switches_async=13'h1513;repeat(14) @(negedge clk);
   if(switches!=13'h1513) $fatal(1,"settled vector not applied");
   switches_async=0;repeat(14) @(negedge clk);
   if(switches!=0) $fatal(1,"switch release not applied");
   $display("PASS switch synchronization and whole-vector settling");$finish;
 end
endmodule
`default_nettype wire
