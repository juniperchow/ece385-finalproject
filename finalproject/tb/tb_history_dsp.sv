`timescale 1ns/1ps
`default_nettype none
module tb_history_dsp;
 logic sys_clk,ui_clk;
 initial begin sys_clk=0; forever #5 sys_clk=~sys_clk; end
 initial begin ui_clk=0; forever #3 ui_clk=~ui_clk; end
 logic arst,init_calib_complete,probe_async,start;

 logic busy,error,done,spectrum_valid,spectrum_last,spectrum_ready;
 logic [9:0] spectrum_bin,peak_bin;
 logic signed [15:0] spectrum_re,spectrum_im;
 logic [32:0] spectrum_power,peak_power;
 logic [25:0] peak_hz,app_addr;
 logic [2:0] app_cmd;
 logic app_en,app_rdy,app_wdf_wren,app_wdf_end,app_wdf_rdy;
 logic [63:0] app_wdf_data,app_rd_data;
 logic [7:0] app_wdf_mask;
 logic app_rd_data_valid,app_rd_data_end;
 wire frame_ready,frame_busy,frozen,fault,sample_valid,sample_last,sample_ready,dsp_busy,dsp_error;
 wire [15:0] sample_data;
 wire [31:0] sample_count,drop_count;
 recorder_ddr3 #(.SAMPLE_DIV(32),.RING_BITS(12)) acquisition(.*, .trigger_mode(1'b0),.trigger_rising(1'b0),
   .trigger_armed(),.trigger_captured(),.trigger_edge_rising(),
   .freeze(1'b0),.play_index(10'b0),.frame_start(start),.history_frames(),.view_index());
 logic_spectrum dsp(.clk(sys_clk),.rst(arst),.sample_valid(sample_valid),.sample_last(sample_last),
   .sample_data(sample_data),.sample_ready(sample_ready),.busy(dsp_busy),.error(dsp_error),
   .spectrum_valid(spectrum_valid),.spectrum_last(spectrum_last),.spectrum_ready(spectrum_ready),
   .spectrum_bin(spectrum_bin),.spectrum_re(spectrum_re),.spectrum_im(spectrum_im),
   .spectrum_power(spectrum_power),.peak_valid(done),.peak_bin(peak_bin),.peak_hz(peak_hz),.peak_power(peak_power));
 assign error=fault||dsp_error;
 assign busy=frame_busy||dsp_busy;
 logic [127:0] mem[0:511],wbuf;
 integer beat,pending,readbeat,delay_count,cycle,words,bin_count,fd;
 logic [31:0] rng;
 always @(negedge sys_clk) begin
   if (!arst) begin
     cycle=cycle+1;
     probe_async=(cycle%1280)<640;
     spectrum_ready=cycle%7!=0;
   end
 end
 always @(negedge ui_clk) begin
   if (!arst) begin
     rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
     app_rdy=rng[0]; app_wdf_rdy=rng[3]; app_rd_data_valid=0;app_rd_data_end=0;
     if (pending>=0) begin
       if (delay_count>0) delay_count=delay_count-1;
       else begin
         app_rd_data_valid=1; app_rd_data_end=(readbeat==1);
         app_rd_data=readbeat==0 ? mem[pending][63:0] : mem[pending][127:64];
         if(readbeat==1) pending=-1;
         else begin readbeat=1;delay_count=5;end
       end
     end
   end
 end
 always @(posedge ui_clk) if(!arst) begin
   if(app_wdf_wren&&app_wdf_rdy) begin
     if(app_wdf_end!==(beat==1)||app_wdf_mask!=0) $fatal(1,"bad write framing");
     wbuf[64*beat+:64]=app_wdf_data;beat=beat+1;
   end
   if(app_en&&app_rdy) begin
     if(app_addr>=4096||app_addr[2:0]!=0) $fatal(1,"bad address");
     if(app_cmd==0) begin
       if(beat!=2) $fatal(1,"missing write data");
       mem[app_addr[11:3]]=wbuf;beat=0;
     end else begin
       if(pending>=0) $fatal(1,"overlapping reads");
       pending=integer'(app_addr[11:3]);readbeat=0;delay_count=7;
     end
   end
 end
 always @(posedge sys_clk) if(!arst) begin
   // Log exact accepted DDR3 samples for an independent Python DSP comparison.
   if(sample_valid&&sample_ready) begin $fdisplay(fd,"S %0d",sample_data);words=words+1;end
   if(spectrum_valid&&spectrum_ready) begin
     if(spectrum_bin!=10'(bin_count)||spectrum_last!==(bin_count==512)) $fatal(1,"bin framing");
     $fdisplay(fd,"B %0d %0d %0d %0d",spectrum_bin,spectrum_re,spectrum_im,spectrum_power);
     bin_count=bin_count+1;
   end
 end
 initial begin
   arst=1;init_calib_complete=0;probe_async=0;start=0;spectrum_ready=0;
   app_rdy=0;app_wdf_rdy=0;app_rd_data=0;app_rd_data_valid=0;app_rd_data_end=0;
   beat=0;pending=-1;readbeat=0;delay_count=0;cycle=0;words=0;bin_count=0;rng=32'h38512345;wbuf=0;
   fd=$fopen("chain.txt","w");if(fd==0) $fatal(1,"trace open");
   repeat(8) @(negedge sys_clk);arst=0;init_calib_complete=1;
   wait(frame_ready);@(negedge sys_clk);start=1;
   @(negedge sys_clk);start=0;
   wait(done);#1;
   if(error||drop_count!=0||sample_count<=2048||words!=1024||bin_count!=513) $fatal(1,"chain counts/error");
   $fdisplay(fd,"P %0d %0d %0d",peak_bin,peak_hz,peak_power);$fclose(fd);
   $display("PASS continuous recorder native-MIG -> DSP with concurrent sampling (Python numerical check follows)");$finish;
 end
 initial begin #3000000;$fatal(1,"chain timeout");end
endmodule
`default_nettype wire
