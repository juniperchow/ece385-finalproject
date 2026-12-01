`default_nettype none
// One outstanding BL8 transaction; bundled payload remains stable through ack.
// arst MUST reset both this bridge and MIG (never reset one endpoint alone).
module ddr3_burst_bridge (
 input wire logic sys_clk, ui_clk, arst, init_calib_complete,
 input wire logic req_valid, req_write,
 input wire logic [25:0] req_addr,
 input wire logic [127:0] req_data,
 output logic req_ready, rsp_valid,
 output logic [127:0] rsp_data,
 output logic protocol_error,
 output logic [25:0] app_addr,
 output logic [2:0] app_cmd,
 output logic app_en,
 input wire logic app_rdy,
 output logic [63:0] app_wdf_data,
 output logic [7:0] app_wdf_mask,
 output logic app_wdf_wren, app_wdf_end,
 input wire logic app_wdf_rdy,
 input wire logic [63:0] app_rd_data,
 input wire logic app_rd_data_valid, app_rd_data_end
);
 (* ASYNC_REG="TRUE" *) logic [1:0] sys_reset_pipe, ui_reset_pipe;
 always_ff @(posedge sys_clk or posedge arst)
   if (arst) sys_reset_pipe <= 2'b11;
   else sys_reset_pipe <= {sys_reset_pipe[0],1'b0};
 always_ff @(posedge ui_clk or posedge arst)
   if (arst) ui_reset_pipe <= 2'b11;
   else ui_reset_pipe <= {ui_reset_pipe[0],1'b0};
 logic request_toggle, ack_toggle, pending;
 (* ASYNC_REG="TRUE", SHREG_EXTRACT="NO" *) logic [1:0] request_sync, ack_sync;
 logic write_hold;
 logic [25:0] addr_hold;
 logic [127:0] data_hold, result_hold;
 logic error_hold;
 assign req_ready = !pending && !sys_reset_pipe[1];
 always_ff @(posedge sys_clk) begin
   if (sys_reset_pipe[1]) begin
     request_toggle <= 0; ack_sync <= 0; pending <= 0;
     rsp_valid <= 0; rsp_data <= 0; protocol_error <= 0;
     write_hold <= 0; addr_hold <= 0; data_hold <= 0;
   end else begin
     ack_sync <= {ack_sync[0],ack_toggle};
     rsp_valid <= 0;
     if (req_valid && req_ready) begin
       write_hold <= req_write; addr_hold <= req_addr; data_hold <= req_data;
       request_toggle <= ~request_toggle; pending <= 1;
     end
     if (pending && ack_sync[1] == request_toggle) begin
       rsp_data <= result_hold; protocol_error <= error_hold;
       rsp_valid <= 1; pending <= 0;
     end
   end
 end
 typedef enum logic [2:0] {IDLE, W0, W1, WCMD, RCMD, R0, R1, ACK} state_t;
 state_t state;
 logic [25:0] address;
 logic [127:0] payload;
 assign app_addr = address;
 assign app_cmd = (state == RCMD) ? 3'b001 : 3'b000;
 assign app_en = !ui_reset_pipe[1] && init_calib_complete &&
                 ((state == WCMD) || (state == RCMD));
 assign app_wdf_wren = !ui_reset_pipe[1] && init_calib_complete &&
                       ((state == W0) || (state == W1));
 assign app_wdf_data = (state == W1) ? payload[127:64] : payload[63:0];
 assign app_wdf_end = (state == W1);
 assign app_wdf_mask = 8'b0;
 always_ff @(posedge ui_clk) begin
   if (ui_reset_pipe[1]) begin
     request_sync <= 0; ack_toggle <= 0; state <= IDLE;
     result_hold <= 0; error_hold <= 0; address <= 0; payload <= 0;
   end else begin
     request_sync <= {request_sync[0],request_toggle};
     case (state)
       IDLE: if (init_calib_complete && request_sync[1] != ack_toggle) begin
         address <= addr_hold; payload <= data_hold; result_hold <= 0;
         error_hold <= (addr_hold[2:0] != 0);
         if (addr_hold[2:0] != 0) state <= ACK;
         else if (write_hold) state <= W0;
         else state <= RCMD;
       end
       // Queue both write-data beats BEFORE command: no late-data deadline.
       W0: if (app_wdf_wren && app_wdf_rdy) state <= W1;
       W1: if (app_wdf_wren && app_wdf_rdy) state <= WCMD;
       WCMD: if (app_en && app_rdy) state <= ACK;
       RCMD: if (app_en && app_rdy) state <= R0;
       R0: if (app_rd_data_valid) begin
         result_hold[63:0] <= app_rd_data;
         if (app_rd_data_end) begin error_hold <= 1; state <= ACK; end
         else state <= R1;
       end
       R1: if (app_rd_data_valid) begin
         result_hold[127:64] <= app_rd_data;
         error_hold <= !app_rd_data_end; state <= ACK;
       end
       ACK: begin ack_toggle <= request_sync[1]; state <= IDLE; end
       default: state <= IDLE;
     endcase
   end
 end
endmodule
`default_nettype wire
