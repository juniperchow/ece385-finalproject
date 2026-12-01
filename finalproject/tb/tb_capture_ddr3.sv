`timescale 1ns/1ps
`default_nettype none
module tb_capture_ddr3;
 parameter integer SAMPLE_DIV=8;
 logic sys_clk=0, ui_clk=0;
 always #5 sys_clk=~sys_clk;
 always #3 ui_clk=~ui_clk;
 logic arst=1, init_calib_complete=0, probe_async=0, start=0;
 logic busy,done,error,sample_valid,sample_last,sample_ready=0;
 logic [15:0] sample_data;
 logic [25:0] app_addr;
 logic [2:0] app_cmd;
 logic app_en,app_rdy=0,app_wdf_wren,app_wdf_end,app_wdf_rdy=0;
 logic [63:0] app_wdf_data,app_rd_data=0;
 logic [7:0] app_wdf_mask;
 logic app_rd_data_valid=0,app_rd_data_end=0;
 capture_ddr3 #(.SAMPLE_DIV(SAMPLE_DIV)) dut (.*,.trigger_mode(2'd0));
 logic [127:0] memory[0:127];
 logic [127:0] write_buffer;
 integer wbeats=0, writes=0, reads=0, received=0, frames=0;
 integer pending=-1, gap=0, readbeat=0;
 logic [31:0] random_ui=32'h3852026;
 logic inject_error=0;
 logic stalled_cmd=0,stalled_wdf=0;
 logic [28:0] old_command;
 logic [64:0] old_write;
 // Independent UI FIFO model. Command and write-data stalls are unrelated.
 always @(negedge ui_clk) begin
   random_ui={random_ui[30:0],random_ui[31]^random_ui[21]^random_ui[1]^random_ui[0]};
   app_rdy=init_calib_complete && random_ui[0];
   app_wdf_rdy=init_calib_complete && random_ui[3];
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
       if (app_addr[2:0]!=0 || app_addr>=1024) $fatal(1,"unaligned/out of frame address");
       if (app_cmd==0) begin
         if (wbeats!=2 || app_addr!=26'((writes%128)*8)) $fatal(1,"write ordering/count");
         memory[app_addr[9:3]]=write_buffer; wbeats=0; writes=writes+1;
       end else if (app_cmd==1) begin
         if (writes%128!=0 || app_addr!=26'((reads%128)*8) || pending>=0) $fatal(1,"read ordering/count");
         pending=integer'(app_addr[9:3]); gap=integer'(random_ui[11:8])+2; readbeat=0; reads=reads+1;
       end else $fatal(1,"unexpected command");
     end
   end
 end
 // Oracle: sample the two-cycle-old input on every eighth post-reset system edge.
 // Arming is issued one system cycle after external start; capture is immediate mode.
 logic [1:0] history=0;
 logic expected[0:1023];
 integer ticks=0, expected_count=0, arm_delay=0;
 logic collecting=0;
 always @(posedge sys_clk) begin
   if (dut.rst) begin ticks=0; history=0; expected_count=0; collecting=0; arm_delay=0; received=0; end
   else begin
     ticks=ticks+1;
     if (start && !busy) begin expected_count=0; received=0; arm_delay=2; end
     if (arm_delay>0) begin
       arm_delay=arm_delay-1;
       if (arm_delay==0) collecting=1;
     end else if (collecting && ticks%SAMPLE_DIV==0) begin
       expected[expected_count]=history[1]; expected_count=expected_count+1;
       if (expected_count==1024) collecting=0;
     end
     history={history[0],probe_async};
     if (sample_valid && sample_ready) begin
       if (expected_count!=1024 || sample_data!=={15'b0,expected[received]})
         $fatal(1,"sample %0d mismatch got=%h expected=%b",received,sample_data,expected[received]);
       if (sample_last!==(received==1023)) $fatal(1,"bad last");
       received=received+1;
     end
     if (done) begin
       if (received!=1024) $fatal(1,"premature done");
       frames=frames+1;
     end
   end
 end
 integer stimulus=0;
 logic [16:0] held_sample;
 logic stalled_sample=0;
 always @(negedge sys_clk) begin
   stimulus=stimulus+1;
   probe_async=((stimulus*17 + stimulus/7)%23)<11;
   sample_ready=(stimulus%11)<7;
   if (!arst && stalled_sample && (!sample_valid || {sample_last,sample_data}!==held_sample))
     $fatal(1,"stream changed while stalled");
   stalled_sample=!arst && sample_valid && !sample_ready;
   held_sample={sample_last,sample_data};
 end
 task automatic launch;
   @(negedge sys_clk); start=1;
   @(negedge sys_clk); start=0;
 endtask
 initial begin
   repeat(8) @(negedge sys_clk); arst=0;
   repeat(8) @(negedge sys_clk);
   launch();
   // Capture completes before calibration. Bridge must wait without losing request.
   repeat(SAMPLE_DIV*1100) @(negedge sys_clk);
   init_calib_complete=1;
   wait(frames==1);
   launch(); wait(frames==2);
   if (writes!=256 || reads!=256) $fatal(1,"transaction totals");
   // Reset during a transaction also resets the MIG model; then recover.
   launch(); wait(app_wdf_wren);
   @(negedge sys_clk); arst=1; init_calib_complete=0;
   repeat(8) @(negedge sys_clk); arst=0;
   repeat(8) @(negedge sys_clk); init_calib_complete=1;
   launch(); wait(frames==3);
   inject_error=1; launch(); wait(error);
   if (done) $fatal(1,"failed read reported success");
   $display("PASS DDR3: 3 full frame roundtrips, stalls, calibration gating, reset recovery, malformed read");
   $finish;
 end
 initial begin #200000000; $fatal(1,"timeout"); end
endmodule
`default_nettype wire
