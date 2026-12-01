`timescale 1ns/1ps
`default_nettype none
module tb_display_snapshot;
 logic sys_clk,pixel_clk,arst,wr_en,publish,frame_boundary;
 logic [10:0] wr_addr,rd_addr;
 logic [8:0] wr_data,rd_data;
 wire ready,visible;
 initial begin sys_clk=0;forever #5 sys_clk=~sys_clk;end
 initial begin pixel_clk=0;forever #7 pixel_clk=~pixel_clk;end
 display_snapshot dut(.*);
 task automatic write_bank(input integer tag);
   for(integer a=0;a<2048;a=a+1) begin
     @(negedge sys_clk);wr_en=1;wr_addr=11'(a);wr_data=9'(a^tag);
   end
   @(negedge sys_clk);wr_en=0;
 endtask
 task automatic check_bank(input integer tag);
   for(integer a=0;a<2048;a=a+1) begin
     @(negedge pixel_clk);rd_addr=11'(a);
     @(posedge pixel_clk);#1;
     if(rd_data!==9'(a^tag)) $fatal(1,"bank mismatch addr=%0d data=%h tag=%0d",a,rd_data,tag);
   end
 endtask
 task automatic swap;
   @(negedge pixel_clk);frame_boundary=1;
   @(negedge pixel_clk);frame_boundary=0;
   wait(ready);
 endtask
 initial begin
   arst=1;wr_en=0;publish=0;frame_boundary=0;wr_addr=0;rd_addr=0;wr_data=0;
   repeat(5) @(negedge sys_clk);arst=0;wait(ready);
   if(visible) $fatal(1,"uninitialized frame visible");
   write_bank(17);
   @(negedge sys_clk);publish=1;
   @(negedge sys_clk);publish=0;
   repeat(8) @(negedge pixel_clk);
   if(ready||visible) $fatal(1,"publication before blanking");
   // Writes attempted while waiting must be ignored.
   @(negedge sys_clk);wr_en=1;wr_addr=0;wr_data=0;
   @(negedge sys_clk);wr_en=0;
   swap();check_bank(17);
   fork write_bank(93);check_bank(17);join
   @(negedge sys_clk);publish=1;
   @(negedge sys_clk);publish=0;
   repeat(8) @(negedge pixel_clk);
   check_bank(17);swap();check_bank(93);
   @(negedge sys_clk);arst=1;
   repeat(5) @(negedge sys_clk);arst=0;wait(ready);
   if(visible) $fatal(1,"reset did not invalidate frame");
   $display("PASS display snapshot: full banks, stalls, boundary ownership, reset");$finish;
 end
 initial begin #1000000;$fatal(1,"snapshot timeout");end
endmodule
`default_nettype wire
