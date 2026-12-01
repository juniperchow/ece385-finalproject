`default_nettype none
// Two banks: {bank, kind (wave=0/spectrum=1), address[9:0]}.
// Both domains must share the reset request. Writer never touches the visible bank.
module display_snapshot(
 input wire logic sys_clk,pixel_clk,arst,
 input wire logic wr_en,
 input wire logic [10:0] wr_addr,
 input wire logic [8:0] wr_data,
 input wire logic publish,
 output wire logic ready,
 input wire logic frame_boundary,
 input wire logic [10:0] rd_addr,
 output logic [8:0] rd_data,
 output logic visible
);
 (* ram_style="block" *) logic [8:0] memory[0:4095];
 (* ASYNC_REG="TRUE" *) logic [1:0] sr,pr;
 (* ASYNC_REG="TRUE", SHREG_EXTRACT="NO" *) logic [1:0] req_sync,ack_sync;
 logic request,ack,front;
 always_ff @(posedge sys_clk or posedge arst)
   if(arst) sr<=2'b11; else sr<={sr[0],1'b0};
 always_ff @(posedge pixel_clk or posedge arst)
   if(arst) pr<=2'b11; else pr<={pr[0],1'b0};
 assign ready=!sr[1] && ack_sync[1]==request;
 always_ff @(posedge sys_clk) begin
   if(wr_en&&ready) memory[{!request,wr_addr}]<=wr_data;
 end
 always_ff @(posedge pixel_clk) rd_data<=memory[{front,rd_addr}];
 always_ff @(posedge sys_clk) begin
   if(sr[1]) begin request<=0;ack_sync<=0;end
   else begin
     ack_sync<={ack_sync[0],ack};
     if(publish&&ready) request<=~request;
   end
 end
 always_ff @(posedge pixel_clk) begin
   if(pr[1]) begin req_sync<=0;ack<=0;front<=0;visible<=0;end
   else begin
     req_sync<={req_sync[0],request};
     if(frame_boundary && req_sync[1]!=ack) begin
       front<=req_sync[1];ack<=req_sync[1];visible<=1;
     end
   end
 end
endmodule
`default_nettype wire
