`default_nettype none
// 100 MHz BUFG input -> 200 MHz MIG IDELAY reference.
// BUF_IN matches the explicit global input buffer in mb_hdmi_top.
// PLLE2_BASE does not expose COMPENSATION; use ADV with DRP disabled.
module ddr_ref_clock(input wire logic clk100,reset,
 output wire logic clk200,locked);
 wire fb,fb_buf,clk_raw;
 PLLE2_ADV #(.COMPENSATION("BUF_IN"),.CLKIN1_PERIOD(10.0),.DIVCLK_DIVIDE(1),
   .CLKFBOUT_MULT(10),.CLKOUT0_DIVIDE(5)) ref_pll(
   .CLKIN1(clk100),.CLKIN2(1'b0),.CLKINSEL(1'b1),.RST(reset),.PWRDWN(1'b0),.CLKFBIN(fb_buf),
   .CLKFBOUT(fb),.CLKOUT0(clk_raw),.CLKOUT1(),.CLKOUT2(),.CLKOUT3(),
   .CLKOUT4(),.CLKOUT5(),.LOCKED(locked),
   .DADDR(7'b0),.DCLK(1'b0),.DEN(1'b0),.DI(16'b0),.DWE(1'b0),.DO(),.DRDY());
 BUFG feedback_buf(.I(fb),.O(fb_buf));
 BUFG reference_buf(.I(clk_raw),.O(clk200));
endmodule
`default_nettype wire
