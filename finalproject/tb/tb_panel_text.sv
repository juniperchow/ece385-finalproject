`timescale 1ns/1ps
`default_nettype none
module tb_panel_text;
 logic clk,rst=1,load=0,ready;
 initial begin clk=0;forever #5 clk=~clk;end
 logic [7:0] index=0,character;
 logic frozen=0,freeze_pending=0,fault=0,armed=0,triggered=0,rising=0;
 logic [31:0] sample_count=0,drop_count=0;
 logic [25:0] peak_hz=0;
 logic [10:0] history_frames=0;
 logic [9:0] view_index=0;
 panel_text dut(.*);
 task automatic check_text(input integer offset,input string expected);
   for(integer i=0;i<expected.len();i=i+1) begin
     index=8'(offset+i);#1;
     if(character!==expected[i]) $fatal(1,"character %0d expected %c got %c",offset+i,expected[i],character);
   end
 endtask
 task automatic convert;
   @(negedge clk);load=1;@(negedge clk);load=0;
   wait(ready);@(negedge clk);
 endtask
 initial begin
   repeat(3) @(negedge clk);rst=0;
   convert();check_text(0,"LIVE  PEAK 00000 HZ");check_text(8+64,"0000000000");check_text(11,"00000");
   sample_count=1048576;drop_count=1;peak_hz=2500;history_frames=1024;view_index=1023;frozen=1;
   convert();check_text(0,"PLAY  PEAK 02500 HZ");check_text(64+8,"0001048576");
   check_text(64+28,"0000000001");check_text(128+8,"1024");check_text(128+27,"1023");
   sample_count=32'hffffffff;drop_count=32'hffffffff;peak_hz=50000;
   convert();check_text(64+8,"4294967295");check_text(64+28,"4294967295");check_text(0,"PLAY  PEAK 50000 HZ");
   peak_hz=195;convert();check_text(0,"PLAY  PEAK 00195 HZ");
   frozen=0;freeze_pending=1;check_text(0,"WAIT");armed=1;check_text(0,"ARMF");rising=1;check_text(0,"ARMR");
   armed=0;triggered=1;check_text(0,"TRIG");fault=1;check_text(0,"FAIL");
   $display("PASS status text: decimal range, peak, history, modes");$finish;
 end
 initial begin #100000;$fatal(1,"panel timeout");end
endmodule
`default_nettype wire
