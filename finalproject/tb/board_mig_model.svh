// Native UI functional model only. No DDR PHY/calibration/timing simulation.
assign ui_clk=sys_clk_p;
assign ui_clk_sync_rst=sys_rst;
assign init_calib_complete=!sys_rst;
logic [127:0] model_memory[0:131071],model_write;
integer model_beats=0,model_pending=-1,model_readbeat=0;
logic model_ready=0,model_valid=0,model_end=0;
logic [63:0] model_data=0;
logic inject_error=0;
assign app_rdy=model_ready;
assign app_wdf_rdy=model_ready;
assign app_rd_data_valid=model_valid;
assign app_rd_data_end=model_end;
assign app_rd_data=model_data;
always @(negedge ui_clk) begin
 model_ready=!sys_rst;model_valid=0;model_end=0;
 if(sys_rst) model_pending=-1;
 else if(model_pending>=0) begin
   model_valid=1;model_end=(model_readbeat==1)&&!inject_error;
   model_data=model_readbeat==0 ? model_memory[model_pending][63:0] : model_memory[model_pending][127:64];
   if(model_readbeat==1) model_pending=-1;else model_readbeat=1;
 end
end
always @(posedge ui_clk) begin
 if(sys_rst) model_beats=0;
 else begin
   if(app_wdf_wren&&app_wdf_rdy) begin
     if(model_beats>1||app_wdf_end!==(model_beats==1)) $fatal(1,"board model write framing");
     model_write[64*model_beats +:64]=app_wdf_data;model_beats=model_beats+1;
   end
   if(app_en&&app_rdy) begin
     if(app_addr[26:20]!=0||app_addr[2:0]!=0) $fatal(1,"board model address");
     if(app_cmd==0) begin
       if(model_beats!=2) $fatal(1,"board model write count");
       model_memory[app_addr[19:3]]=model_write;model_beats=0;
     end else begin
       if(model_pending>=0) $fatal(1,"board model overlapping reads");
       model_pending=integer'(app_addr[19:3]);model_readbeat=0;
     end
   end
 end
end
