`default_nettype none
// Capture + DDR3 native client + spectrum. Physical MIG and pixel consumer external.
module analyzer_dsp #(
 parameter integer SAMPLE_DIV=1000
)(
 input wire logic sys_clk,ui_clk,arst,init_calib_complete,probe_async,start,
 input wire logic [1:0] trigger_mode,
 output wire logic busy,error,done,
 output wire logic spectrum_valid,spectrum_last,
 input wire logic spectrum_ready,
 output wire logic [9:0] spectrum_bin,
 output wire logic signed [15:0] spectrum_re,spectrum_im,
 output wire logic [32:0] spectrum_power,
 output wire logic [9:0] peak_bin,
 output wire logic [25:0] peak_hz,
 output wire logic [32:0] peak_power,
 output wire logic [25:0] app_addr,
 output wire logic [2:0] app_cmd,
 output wire logic app_en,
 input wire logic app_rdy,
 output wire logic [63:0] app_wdf_data,
 output wire logic [7:0] app_wdf_mask,
 output wire logic app_wdf_wren,app_wdf_end,
 input wire logic app_wdf_rdy,
 input wire logic [63:0] app_rd_data,
 input wire logic app_rd_data_valid,app_rd_data_end
);
 (* ASYNC_REG="TRUE" *) logic [1:0] reset_pipe;
 always_ff @(posedge sys_clk or posedge arst)
   if(arst) reset_pipe<=2'b11;
   else reset_pipe<={reset_pipe[0],1'b0};
 wire dsp_rst=reset_pipe[1];
 wire cap_busy,cap_error,dsp_busy,dsp_error,valid,last,ready;
 wire [15:0] data;
 assign busy=cap_busy || dsp_busy || dsp_rst;
 assign error=cap_error || dsp_error;
 capture_ddr3 #(.SAMPLE_DIV(SAMPLE_DIV)) acquisition(
 .sys_clk(sys_clk),.ui_clk(ui_clk),.arst(arst),.init_calib_complete(init_calib_complete),
 .probe_async(probe_async),.start(start&&!busy),.trigger_mode(trigger_mode),
 .busy(cap_busy),.done(),.error(cap_error),
 .sample_valid(valid),.sample_last(last),.sample_data(data),.sample_ready(ready),
 .app_addr(app_addr),.app_cmd(app_cmd),.app_en(app_en),.app_rdy(app_rdy),
 .app_wdf_data(app_wdf_data),.app_wdf_mask(app_wdf_mask),.app_wdf_wren(app_wdf_wren),
 .app_wdf_end(app_wdf_end),.app_wdf_rdy(app_wdf_rdy),.app_rd_data(app_rd_data),
 .app_rd_data_valid(app_rd_data_valid),.app_rd_data_end(app_rd_data_end));
 logic_spectrum dsp(.clk(sys_clk),.rst(dsp_rst),.sample_valid(valid),.sample_last(last),
 .sample_data(data),.sample_ready(ready),.busy(dsp_busy),.error(dsp_error),
 .spectrum_valid(spectrum_valid),.spectrum_last(spectrum_last),.spectrum_ready(spectrum_ready),
 .spectrum_bin(spectrum_bin),.spectrum_re(spectrum_re),.spectrum_im(spectrum_im),
 .spectrum_power(spectrum_power),.peak_valid(done),.peak_bin(peak_bin),.peak_hz(peak_hz),.peak_power(peak_power));
endmodule
`default_nettype wire
