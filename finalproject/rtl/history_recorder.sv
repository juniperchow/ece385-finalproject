`default_nettype none
// Continuous one-bit acquisition; 2048-word BRAM elasticity, BL8 DDR ring.
// All ports synchronous to clk except probe_async. freeze/play_index are debounced upstream.
module history_recorder #(
 parameter integer SAMPLE_DIV=1000, RING_BITS=20
)(
 input wire logic clk,rst,enable,probe_async,freeze,
 input wire logic trigger_mode,trigger_rising,
 output wire logic trigger_armed,trigger_captured,
 output logic trigger_edge_rising,
 input wire logic [9:0] play_index,
 input wire logic frame_start,
 output wire logic frame_ready,
 output logic frame_busy,frozen,fault,
 output logic [31:0] sample_count,drop_count,
 output logic [10:0] history_frames,
 output logic [9:0] view_index,
 output wire logic sample_valid,sample_last,
 output wire logic [15:0] sample_data,
 input wire logic sample_ready,
 output wire logic req_valid,req_write,
 output wire logic [25:0] req_addr,
 output wire logic [127:0] req_data,
 input wire logic req_ready,rsp_valid,protocol_error,
 input wire logic [127:0] rsp_data
);
 localparam integer DIV_BITS=$clog2(SAMPLE_DIV), FRAMES=1<<(RING_BITS-10);
 generate if(SAMPLE_DIV<4 || RING_BITS<12 || RING_BITS>20) begin : invalid_parameters
   invalid_history_configuration invalid_config();
 end endgenerate
 (* ASYNC_REG="TRUE", SHREG_EXTRACT="NO" *) logic [1:0] probe_sync;
 always_ff @(posedge clk) if(rst) probe_sync<=0;else probe_sync<={probe_sync[0],probe_async};
 logic [DIV_BITS-1:0] divider;
 // Single shot: finish/drain the live frame, wait for an edge, then record a
 // fresh aligned frame. Waiting introduces an intentional acquisition gap;
 // sample_count counts accepted samples, not elapsed wall-clock time.
 typedef enum logic [2:0] {T_OFF,T_PREP,T_ARMED,T_CAPTURE,T_DRAIN,T_HOLD} trigger_t;
 trigger_t trigger_state;
 logic probe_previous;
 wire trigger_request=trigger_mode&&!freeze;
 wire edge_match=trigger_edge_rising ? (!probe_previous&&probe_sync[1])
                                      : (probe_previous&&!probe_sync[1]);
 wire fire=enable&&!fault&&trigger_request&&trigger_state==T_ARMED&&edge_match;
 assign trigger_armed=trigger_request&&trigger_state==T_ARMED&&!fault;
 assign trigger_captured=trigger_request&&trigger_state==T_HOLD&&!fault;
 logic [11:0] fifo_wr,fifo_rd;
 wire [11:0] used=fifo_wr-fifo_rd;
 wire running=enable&&!fault&&(trigger_request ?
       (trigger_state==T_CAPTURE ||
       ((trigger_state==T_OFF||trigger_state==T_PREP)&&sample_count[9:0]!=0)) :
       (!frozen&&(!freeze||sample_count[9:0]!=0)));
 // The detected edge is sample zero. Remaining samples retain SAMPLE_DIV cadence.
 wire tick=fire||(running&&divider==DIV_BITS'(SAMPLE_DIV-1));
 wire accept=tick&&used<12'd2048;
 (* ram_style="block" *) logic [15:0] fifo[0:2047];
 logic [15:0] fifo_q;
 typedef enum logic [3:0] {IDLE,FETCH,LATCH,WREQ,WWAIT,RREQ,RWAIT,EMIT,FAILED} state_t;
 state_t state;
 always_ff @(posedge clk) begin
   if(accept) fifo[fifo_wr[10:0]]<={15'b0,probe_sync[1]};
   if(state==FETCH) fifo_q<=fifo[fifo_rd[10:0]];
 end
 logic [127:0] payload,read_payload;
 logic [2:0] lane,read_lane;
 logic [6:0] read_burst;
 logic [RING_BITS-1:0] write_address,read_base;
 logic [RING_BITS-11:0] next_frame;
 wire [RING_BITS-11:0] oldest=next_frame-(RING_BITS-10)'(history_frames);
 wire [9:0] selected=play_index<10'(history_frames) || history_frames==1024 ? play_index : 10'(history_frames-1'b1);
 // Invalidate an old slot before overwriting its first burst. Never overwrite a frame being read.
 wire protected_write=frame_busy && write_address[RING_BITS-1:10]==read_base[RING_BITS-1:10];
 assign frame_ready=enable&&!fault&&!frame_busy&&history_frames!=0&&state==IDLE;
 assign sample_valid=state==EMIT;
 assign sample_data=read_payload[16*read_lane +:16];
 assign sample_last=read_burst==127&&read_lane==7;
 assign req_valid=state==WREQ||state==RREQ;
 assign req_write=state==WREQ;
 assign req_addr=state==WREQ ? 26'(write_address) : 26'(read_base)+{16'b0,read_burst,3'b0};
 assign req_data=payload;
 always_ff @(posedge clk) begin
   if(rst) begin
     divider<=0;fifo_wr<=0;fifo_rd<=0;state<=IDLE;payload<=0;read_payload<=0;
     lane<=0;read_lane<=0;read_burst<=0;write_address<=0;read_base<=0;next_frame<=0;
     frame_busy<=0;frozen<=0;fault<=0;sample_count<=0;drop_count<=0;history_frames<=0;view_index<=0;
     trigger_state<=T_OFF;trigger_edge_rising<=0;probe_previous<=0;
   end else begin
     probe_previous<=probe_sync[1];
     if(!trigger_request) trigger_state<=T_OFF;
     else if(enable&&!fault) case(trigger_state)
       T_OFF: begin trigger_edge_rising<=trigger_rising;trigger_state<=T_PREP;end
       T_PREP: if(sample_count[9:0]==0&&used==0&&state==IDLE) trigger_state<=T_ARMED;
       T_ARMED: if(fire) trigger_state<=T_CAPTURE;
       T_CAPTURE: if(accept&&sample_count[9:0]==1023) trigger_state<=T_DRAIN;
       T_DRAIN: if(used==0&&state==IDLE) trigger_state<=T_HOLD;
       T_HOLD: trigger_state<=T_HOLD;
       default: trigger_state<=T_OFF;
     endcase
     if(!running||tick) divider<=0;else divider<=divider+1'b1;
     if(accept) begin fifo_wr<=fifo_wr+1'b1;sample_count<=sample_count+1'b1;end
     // Stop on the first lost sample; never present subsequent data as contiguous.
     if(tick&&used==2048) begin drop_count<=drop_count+1'b1;fault<=1;end
     if(trigger_request) frozen<=trigger_state==T_HOLD;
     else begin
       if(freeze&&sample_count[9:0]==0&&used==0&&state==IDLE) frozen<=1;
       if(!freeze&&!frame_busy&&state==IDLE) frozen<=0;
     end
     case(state)
       IDLE: begin
         if(frame_start&&frame_ready) begin
           frame_busy<=1;read_burst<=0;
           read_base<=frozen&&!trigger_captured ? {((RING_BITS-10)'(oldest+ (RING_BITS-10)'(selected))),10'b0}
                             : {((RING_BITS-10)'(next_frame-1'b1)),10'b0};
           view_index<=frozen&&!trigger_captured ? selected : 10'(history_frames-1'b1);
         end
         // Request acceptance and writer scheduling must not coincide: read_base is registered.
         if(!(frame_start&&frame_ready)) begin
           if(used>=8&&!protected_write) begin
             lane<=0;state<=FETCH;
             if(write_address[9:0]==0&&history_frames==11'(FRAMES)) history_frames<=history_frames-1'b1;
           end else if(frame_busy) state<=RREQ;
         end
       end
       FETCH: state<=LATCH;
       LATCH: begin
         payload[16*lane +:16]<=fifo_q;fifo_rd<=fifo_rd+1'b1;
         if(lane==7) state<=WREQ;else begin lane<=lane+1'b1;state<=FETCH;end
       end
       WREQ: if(req_ready) state<=WWAIT;
       WWAIT: if(rsp_valid) begin
         if(protocol_error) begin fault<=1;frame_busy<=0;state<=FAILED;end
         else begin
           state<=IDLE;write_address<=write_address+(RING_BITS)'(8);
           if(write_address[9:0]==1016) begin
             next_frame<=next_frame+1'b1;history_frames<=history_frames+1'b1;
           end
         end
       end
       RREQ: if(req_ready) state<=RWAIT;
       RWAIT: if(rsp_valid) begin
         if(protocol_error) begin fault<=1;frame_busy<=0;state<=FAILED;end
         else begin read_payload<=rsp_data;read_lane<=0;state<=EMIT;end
       end
       EMIT: if(sample_ready) begin
         if(read_lane==7) begin
           state<=IDLE;
           if(read_burst==127) frame_busy<=0;else read_burst<=read_burst+1'b1;
         end else read_lane<=read_lane+1'b1;
       end
       FAILED: state<=FAILED;
       default: state<=IDLE;
     endcase
   end
 end
endmodule
`default_nettype wire
