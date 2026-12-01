`timescale 1ns/1ps
module tb_vga_controller_720p;
 logic pixel_clk,reset;
 wire hsync,vsync,active_nblank;
 wire [10:0] drawX,drawY;
 initial begin pixel_clk=0;forever #6.734 pixel_clk=~pixel_clk;end
 vga_controller_720p dut(.*);
 integer active_count;
 initial begin
   reset=1;active_count=0;
   repeat(3) @(negedge pixel_clk);reset=0;
   for(integer y=0;y<750;y=y+1) begin
     for(integer x=0;x<1650;x=x+1) begin
       // Inspect current coordinates before the edge advances the raster.
       if(drawX!==11'(x)||drawY!==11'(y)) $fatal(1,"raster order");
       if(hsync!==((x>=1390)&&(x<1430))) $fatal(1,"horizontal sync polarity/width");
       if(vsync!==((y>=725)&&(y<730))) $fatal(1,"vertical sync polarity/width");
       if(active_nblank!==((x<1280)&&(y<720))) $fatal(1,"blanking");
       if(active_nblank) active_count=active_count+1;
       @(negedge pixel_clk);
     end
   end
   if(active_count!=921600 || drawX!=0 || drawY!=0) $fatal(1,"frame dimensions");
   $display("PASS 720p: every pixel, sync polarity, sync width, frame wrap");$finish;
 end
 initial begin #20000000;$fatal(1,"raster timeout");end
endmodule
