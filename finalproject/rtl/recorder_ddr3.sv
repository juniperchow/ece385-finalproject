`default_nettype none
module recorder_ddr3 #(parameter integer SAMPLE_DIV=1000,RING_BITS=20)(
 input wire logic sys_clk,ui_clk,arst,init_calib_complete,probe_async,freeze,
 input wire logic trigger_mode,trigger_rising,
 output wire logic trigger_armed,trigger_captured,trigger_edge_rising,
 input wire logic [9:0] play_index,
 input wire logic frame_start,
 output wire logic frame_ready,frame_busy,frozen,fault,
 output wire logic [31:0] sample_count,drop_count,
 output wire logic [10:0] history_frames,
 output wire logic [9:0] view_index,
 output wire logic sample_valid,sample_last,
 output wire logic [15:0] sample_data,
 input wire logic sample_ready,
 output wire logic [25:0] app_addr,
 output wire logic [2:0] app_cmd,
 output wire logic app_en,
 input wire logic app_rdy,
 output wire logic [63:0] app_wdf_data,
 output wire logic [7:0] app_wdf_mask,
 output wire logic app_wdf_wren, app_wdf_end,
 input wire logic app_wdf_rdy,
 input wire logic [63:0] app_rd_data,
 input wire logic app_rd_data_valid, app_rd_data_end
);
 (* ASYNC_REG="TRUE" *) logic [1:0] reset_pipe,cal_sync;
 always_ff @(posedge sys_clk or posedge arst)
   if(arst) reset_pipe<=2'b11;else reset_pipe<={reset_pipe[0],1'b0};
 always_ff @(posedge sys_clk)
   if(reset_pipe[1]) cal_sync<=0;else cal_sync<={cal_sync[0],init_calib_complete};
 wire req_valid,req_write,req_ready,rsp_valid,protocol_error;
 wire [25:0] req_addr;
 wire [127:0] req_data,rsp_data;
 history_recorder #(.SAMPLE_DIV(SAMPLE_DIV),.RING_BITS(RING_BITS)) history(
 .clk(sys_clk),.rst(reset_pipe[1]),.enable(cal_sync[1]),.probe_async(probe_async),
 .freeze(freeze),.play_index(play_index),.frame_start(frame_start),.frame_ready(frame_ready),
 .trigger_mode(trigger_mode),.trigger_rising(trigger_rising),.trigger_armed(trigger_armed),
 .trigger_captured(trigger_captured),.trigger_edge_rising(trigger_edge_rising),
 .frame_busy(frame_busy),.frozen(frozen),.fault(fault),.sample_count(sample_count),.drop_count(drop_count),
 .history_frames(history_frames),.view_index(view_index),.sample_valid(sample_valid),
 .sample_last(sample_last),.sample_data(sample_data),.sample_ready(sample_ready),
 .req_valid(req_valid),.req_write(req_write),.req_addr(req_addr),.req_data(req_data),
 .req_ready(req_ready),.rsp_valid(rsp_valid),.protocol_error(protocol_error),.rsp_data(rsp_data));
 ddr3_burst_bridge bridge(.*);
endmodule
`default_nettype wire
