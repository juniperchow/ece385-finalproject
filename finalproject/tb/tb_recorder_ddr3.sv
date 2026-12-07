`timescale 1ns/1ps
`default_nettype none
module tb_recorder_ddr3;
 parameter integer RING_BITS=20,SAMPLE_DIV=32;
 localparam integer CAPACITY=1<<RING_BITS;
 logic sys_clk=0,ui_clk=0;
 always #5 sys_clk=~sys_clk;
 always #3 ui_clk=~ui_clk;
 logic arst=1,init_calib_complete=0,probe_async=0,freeze=0;
 logic [9:0] play_index=0;
 logic want_frames=0;
 wire frame_ready,frame_busy,frozen,fault,sample_valid,sample_last;
 wire frame_start;
 assign frame_start=want_frames&&frame_ready;
 wire [31:0] sample_count,drop_count;
 wire [10:0] history_frames;
 wire [9:0] view_index;
 wire [15:0] sample_data;
 logic sample_ready=1,hold_sink=0;
 wire [25:0] app_addr;
 wire [2:0] app_cmd;
 wire app_en,app_wdf_wren,app_wdf_end;
 logic app_rdy=0,app_wdf_rdy=0;
 wire [63:0] app_wdf_data;
 wire [7:0] app_wdf_mask;
 logic [63:0] app_rd_data=0;
 logic app_rd_data_valid=0,app_rd_data_end=0;
 recorder_ddr3 #(.RING_BITS(RING_BITS),.SAMPLE_DIV(SAMPLE_DIV)) dut(.*);
 logic expected[0:CAPACITY+32767];
 logic [127:0] memory[0:CAPACITY/8-1];
 logic [127:0] write_buffer;
 integer wbeats=0, writes=0, reads=0, received=0, frames=0;
 integer pending=-1, gap=0, readbeat=0;
 logic [31:0] random_ui=32'h3852026;
 logic inject_error=0,block_memory=0;
 logic stalled_cmd=0,stalled_wdf=0;
 logic [28:0] old_command;
 logic [64:0] old_write;
 // Independent UI FIFO model. Command and write-data stalls are unrelated.
 always @(negedge ui_clk) begin
   random_ui={random_ui[30:0],random_ui[31]^random_ui[21]^random_ui[1]^random_ui[0]};
   app_rdy=init_calib_complete && !block_memory && random_ui[0];
   app_wdf_rdy=init_calib_complete && !block_memory && random_ui[3];
   app_rd_data_valid=0; app_rd_data_end=0;
   if (arst) begin
     pending=-1; gap=0; readbeat=0;
   end else if (pending>=0) begin
     if (gap>0) gap=gap-1;
     else begin
       app_rd_data_valid=1;
       app_rd_data=readbeat==0 ? memory[pending][63:0] : memory[pending][127:64];
       app_rd_data_end=(readbeat==1) && !inject_error;
       if (readbeat==1) pending=-1;
       else begin readbeat=1; gap=integer'(random_ui[7:4]); end
     end
   end
 end
 always @(posedge ui_clk) begin
   if (arst) begin wbeats=0; writes=0; reads=0; stalled_cmd=0; stalled_wdf=0; end
   else begin
     if (!init_calib_complete && (app_en || app_wdf_wren)) $fatal(1,"traffic before calibration");
     if (stalled_cmd && (!app_en || {app_addr,app_cmd}!==old_command)) $fatal(1,"command changed while stalled");
     if (stalled_wdf && (!app_wdf_wren || {app_wdf_end,app_wdf_data}!==old_write)) $fatal(1,"write changed while stalled");
     stalled_cmd=app_en&&!app_rdy; old_command={app_addr,app_cmd};
     stalled_wdf=app_wdf_wren&&!app_wdf_rdy; old_write={app_wdf_end,app_wdf_data};
     if (app_wdf_wren && app_wdf_rdy) begin
       if (wbeats>1 || app_wdf_end!==(wbeats==1) || app_wdf_mask!=0) $fatal(1,"bad BL8 data framing");
       write_buffer[64*wbeats +:64]=app_wdf_data; wbeats=wbeats+1;
     end
     if (app_en && app_rdy) begin
       if (app_addr[2:0]!=0 || app_addr>=26'(CAPACITY)) $fatal(1,"unaligned/out of frame address");
       if (app_cmd==0) begin
         if (wbeats!=2 || app_addr!=26'((writes*8)%CAPACITY)) $fatal(1,"write ordering/count");
         for(integer k=0;k<8;k=k+1)
           if(write_buffer[16*k +:16]!=={15'b0,expected[writes*8+k]})
             $fatal(1,"DDR data mismatch at absolute sample %0d",writes*8+k);
         memory[app_addr[RING_BITS-1:3]]=write_buffer; wbeats=0; writes=writes+1;
       end else if (app_cmd==1) begin
         if (pending>=0) $fatal(1,"read ordering/count");
         pending=integer'(app_addr[RING_BITS-1:3]); gap=integer'(random_ui[11:8])+2; readbeat=0; reads=reads+1;
       end else $fatal(1,"unexpected command");
     end
   end
 end

 logic [1:0] input_history=0;
 integer captured=0,cycle=0,last_accept=0,stream_base=0,stream_pos=0;
 logic previous_running=0;
 always @(posedge sys_clk) begin
   if(dut.reset_pipe[1]) begin
     input_history=0;captured=0;cycle=0;last_accept=0;stream_pos=0;received=0;frames=0;previous_running=0;
   end else begin
     cycle=cycle+1;
     if(!init_calib_complete && sample_count!=0) $fatal(1,"captured before calibration");
     if(!dut.history.running) last_accept=0;
     if(dut.history.accept) begin
       if(last_accept!=0 && cycle-last_accept!=SAMPLE_DIV) $fatal(1,"sampling cadence gap");
       expected[captured]=input_history[1];captured=captured+1;last_accept=cycle;
     end
     input_history={input_history[0],probe_async};
     if(frame_start&&frame_ready) begin
       stream_pos=0;
       if(frozen) stream_base=((writes/128>CAPACITY/1024)?(writes/128-CAPACITY/1024):0)*1024+
                              ((integer'(play_index)<integer'(history_frames))?integer'(play_index):integer'(history_frames)-1)*1024;
       else stream_base=(writes/128-1)*1024;
     end
     if(sample_valid&&sample_ready) begin
       if(sample_data!=={15'b0,expected[stream_base+stream_pos]})
         $fatal(1,"readback mismatch base=%0d index=%0d got=%h",stream_base,stream_pos,sample_data);
       if(sample_last!==(stream_pos==1023)) $fatal(1,"bad frame last");
       stream_pos=stream_pos+1;received=received+1;
       if(sample_last) frames=frames+1;
     end
   end
 end
 logic [31:0] stimulus=32'h7385abcd;
 always @(negedge sys_clk) begin
   stimulus={stimulus[30:0],stimulus[31]^stimulus[21]^stimulus[1]^stimulus[0]};
   probe_async=stimulus[0];sample_ready=!hold_sink&&(stimulus[4]||stimulus[9]);
 end
 task automatic reset_all;
   @(negedge sys_clk); arst=1;init_calib_complete=0;want_frames=0;freeze=0;
   repeat(12) @(negedge sys_clk);arst=0;
   repeat(20) @(negedge sys_clk);
 endtask
 task automatic view(input logic [9:0] index_value);
   integer before_frames;
   begin
     @(negedge sys_clk);play_index=index_value;before_frames=frames;want_frames=1;
     wait(frame_busy);@(negedge sys_clk);want_frames=0;
     wait(frames>before_frames);@(negedge sys_clk);
   end
 endtask
 integer saved_count;
 initial begin
   reset_all();
   repeat(100) @(negedge sys_clk);
   if(sample_count!=0) $fatal(1,"calibration gating");
   init_calib_complete=1;want_frames=1;
   wait(sample_count>=CAPACITY+2048);
   @(negedge sys_clk);want_frames=0;freeze=1;
   wait(frozen&&!frame_busy);@(negedge sys_clk);
   if(fault||drop_count!=0||history_frames!=11'(CAPACITY/1024)||writes*8!=integer'(sample_count))
     $fatal(1,"continuous recording failed count=%0d writes=%0d history=%0d fault=%b",sample_count,writes,history_frames,fault);
   saved_count=integer'(sample_count);
   view(0);view(10'(CAPACITY/2048));view(10'(CAPACITY/1024-1));view(1023);
   repeat(100) @(negedge sys_clk);
   if(sample_count!=32'(saved_count)) $fatal(1,"freeze did not stop sampling");
   $display("PASS %0d-sample DDR ring: wrap, all writes checked, live frames, oldest/middle/latest playback, freeze",CAPACITY);
   freeze=0;want_frames=1;
   wait(sample_count>=32'(saved_count+2048));
   if(drop_count!=0||fault) $fatal(1,"resume failed");
   // Pin a frame until the ring would overwrite it. Overflow must be explicit,
   // and the delayed read must still return one complete, unmodified old frame.
   if(RING_BITS==12) begin
     @(negedge sys_clk);want_frames=0;wait(!frame_busy);
     @(negedge sys_clk);hold_sink=1;want_frames=1;
     wait(frame_busy);@(negedge sys_clk);want_frames=0;
     saved_count=frames;wait(fault);
     if(drop_count!=1) $fatal(1,"pinned-frame pressure not reported");
     @(negedge sys_clk);hold_sink=0;
     wait(frames>saved_count);
     $display("PASS pinned frame preserved under ring-wrap pressure and stalled reader");
     reset_all();init_calib_complete=1;
   end
   // Reset during outstanding transaction; model and bridge reset together.
   wait(app_wdf_wren);reset_all();
   block_memory=1;init_calib_complete=1;
   wait(fault);@(negedge sys_clk);
   if(drop_count!=1) $fatal(1,"overflow not reported");
   saved_count=integer'(sample_count);repeat(100) @(negedge sys_clk);
   if(sample_count!=32'(saved_count)) $fatal(1,"overflow must stop acquisition");
   block_memory=0;reset_all();init_calib_complete=1;want_frames=1;
   wait(frames>=1);
   inject_error=1;wait(fault);
   $display("PASS resume, transaction reset, forced overflow, reset recovery, malformed DDR read");
   $finish;
 end
 initial begin #200000000000; $fatal(1,"timeout");end
endmodule
`default_nettype wire
