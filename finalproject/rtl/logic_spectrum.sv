`default_nettype none
// Connect capture_ddr3 sample_* directly here, sharing its 100 MHz system clock.
module logic_spectrum (
 input wire logic clk,rst,sample_valid,sample_last,
 input wire logic [15:0] sample_data,
 output wire logic sample_ready,busy,error,
 output wire logic spectrum_valid,spectrum_last,
 input wire logic spectrum_ready,
 output wire logic [9:0] spectrum_bin,
 output wire logic signed [15:0] spectrum_re,spectrum_im,
 output wire logic [32:0] spectrum_power,
 output wire logic peak_valid,
 output wire logic [9:0] peak_bin,
 output wire logic [25:0] peak_hz,
 output wire logic [32:0] peak_power
);
 wire signed [15:0] signed_sample=sample_data[0] ? 16'sd16384 : -16'sd16384;
 spectrum_core core(.clk(clk),.rst(rst),.sample_valid(sample_valid),.sample_last(sample_last),
 .sample_data(signed_sample),.sample_ready(sample_ready),.busy(busy),.error(error),
 .spectrum_valid(spectrum_valid),.spectrum_last(spectrum_last),.spectrum_ready(spectrum_ready),
 .spectrum_bin(spectrum_bin),.spectrum_re(spectrum_re),.spectrum_im(spectrum_im),
 .spectrum_power(spectrum_power),.peak_valid(peak_valid),.peak_bin(peak_bin),
 .peak_hz(peak_hz),.peak_power(peak_power));
endmodule
`default_nettype wire
