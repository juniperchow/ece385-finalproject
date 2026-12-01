`default_nettype none
// Complete frame: capture -> 128 DDR3 writes -> 128 DDR3 reads -> 1024 stream words.
// start is a one-cycle pulse accepted when busy=0. BASE_WORD_ADDR must be BL8 aligned.
module capture_ddr3 #(
 parameter integer SAMPLE_DIV=1000,
 parameter logic [25:0] BASE_WORD_ADDR=26'd0
)(
 input wire logic sys_clk, ui_clk, arst, init_calib_complete,
 input wire logic probe_async, start,
 input wire logic [1:0] trigger_mode,
 output logic busy, done, error,
 output logic sample_valid, sample_last,
 output logic [15:0] sample_data,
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
 generate if (BASE_WORD_ADDR[2:0] != 0 || BASE_WORD_ADDR > 26'h3fffc00) begin : g_bad_base
   BASE_must_be_aligned_and_frame_fit_in_DDR3 bad_base();
 end endgenerate
 (* ASYNC_REG="TRUE" *) logic [1:0] reset_pipe;
 always_ff @(posedge sys_clk or posedge arst)
   if (arst) reset_pipe <= 2'b11;
   else reset_pipe <= {reset_pipe[0],1'b0};
 wire rst = reset_pipe[1];
 typedef enum logic [3:0] {IDLE, ARM, WAIT_CAPTURE, FETCH, FETCH_WAIT,
                         WRITE_REQ, WRITE_WAIT, READ_REQ, READ_WAIT, EMIT, FAILED} state_t;
 state_t state;
 logic cap_done, cap_valid;
 logic [15:0] cap_data;
 logic [9:0] cap_addr;
 logic [6:0] burst;
 logic [2:0] lane;
 logic [1:0] mode;
 logic [127:0] packed_data;
 logic req_ready, rsp_valid, rsp_error;
 logic [127:0] rsp_data;
 wire [25:0] request_address = BASE_WORD_ADDR + {16'd0,burst,3'b000};
 capture_core #(.SAMPLE_DIV(SAMPLE_DIV)) capture (
   .clk(sys_clk),.rst(rst),.probe_async(probe_async),.arm(state==ARM),
   .abort_capture(1'b0),.trigger_mode(mode),.busy(),.armed(),.done(cap_done),
   .done_pulse(),.sample_count(),.rd_en(state==FETCH),.rd_addr(cap_addr),
   .rd_valid(cap_valid),.rd_data(cap_data)
 );
 ddr3_burst_bridge bridge (
   .sys_clk(sys_clk),.ui_clk(ui_clk),.arst(arst),.init_calib_complete(init_calib_complete),
   .req_valid(state==WRITE_REQ || state==READ_REQ),.req_write(state==WRITE_REQ),
   .req_addr(request_address),.req_data(packed_data),.req_ready(req_ready),
   .rsp_valid(rsp_valid),.rsp_data(rsp_data),.protocol_error(rsp_error),
   .app_addr(app_addr),.app_cmd(app_cmd),.app_en(app_en),.app_rdy(app_rdy),
   .app_wdf_data(app_wdf_data),.app_wdf_mask(app_wdf_mask),
   .app_wdf_wren(app_wdf_wren),.app_wdf_end(app_wdf_end),.app_wdf_rdy(app_wdf_rdy),
   .app_rd_data(app_rd_data),.app_rd_data_valid(app_rd_data_valid),.app_rd_data_end(app_rd_data_end)
 );
 assign busy = state != IDLE;
 assign error = state == FAILED;
 assign sample_valid = state == EMIT;
 assign sample_data = packed_data[16*lane +: 16];
 assign sample_last = state == EMIT && burst == 127 && lane == 7;
 always_ff @(posedge sys_clk) begin
   if (rst) begin
     state<=IDLE; done<=0; cap_addr<=0; burst<=0; lane<=0; packed_data<=0; mode<=0;
   end else begin
     done<=0;
     case (state)
       IDLE: if (start) begin state<=ARM; mode<=trigger_mode; cap_addr<=0; burst<=0; lane<=0; end
       ARM: state<=WAIT_CAPTURE;
       WAIT_CAPTURE: if (cap_done) state<=FETCH;
       FETCH: state<=FETCH_WAIT;
       FETCH_WAIT: if (cap_valid) begin
         packed_data[16*lane +: 16]<=cap_data;
         if (lane==7) begin lane<=0; state<=WRITE_REQ; end
         else begin lane<=lane+1'b1; cap_addr<=cap_addr+1'b1; state<=FETCH; end
       end
       WRITE_REQ: if (req_ready) state<=WRITE_WAIT;
       WRITE_WAIT: if (rsp_valid) begin
         if (rsp_error) state<=FAILED;
         else if (burst==127) begin burst<=0; state<=READ_REQ; end
         else begin burst<=burst+1'b1; cap_addr<=cap_addr+1'b1; state<=FETCH; end
       end
       READ_REQ: if (req_ready) state<=READ_WAIT;
       READ_WAIT: if (rsp_valid) begin
         if (rsp_error) state<=FAILED;
         else begin packed_data<=rsp_data; lane<=0; state<=EMIT; end
       end
       EMIT: if (sample_ready) begin
         if (lane==7) begin
           lane<=0;
           if (burst==127) begin done<=1; state<=IDLE; end
           else begin burst<=burst+1'b1; state<=READ_REQ; end
         end else lane<=lane+1'b1;
       end
       FAILED: state<=FAILED;
       default: state<=IDLE;
     endcase
   end
 end
endmodule
`default_nettype wire
