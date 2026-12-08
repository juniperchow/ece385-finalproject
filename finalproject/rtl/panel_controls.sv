`default_nettype none
module panel_controls #(parameter integer SETTLE_CYCLES=2000000)(
 input wire logic clk,rst,
 input wire logic [12:0] switches_async,
 output logic [12:0] switches
);
 localparam integer CW=$clog2(SETTLE_CYCLES+1);
 (* ASYNC_REG="TRUE", SHREG_EXTRACT="NO" *) logic [12:0] switch_meta,switch_sync;
 logic [12:0] candidate;
 logic [CW-1:0] count;
 always_ff @(posedge clk) begin
   if(rst) begin switch_meta<=0;switch_sync<=0;candidate<=0;switches<=0;count<=0;end
   else begin
     switch_meta<=switches_async;switch_sync<=switch_meta;
     if(switch_sync!=candidate) begin candidate<=switch_sync;count<=0;end
     else if(count<CW'(SETTLE_CYCLES)) count<=count+1'b1;
     else switches<=candidate;
   end
 end
endmodule
`default_nettype wire
