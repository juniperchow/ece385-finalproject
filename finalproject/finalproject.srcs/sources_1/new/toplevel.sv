`default_nettype none
// Physical Urbana top. DDR3/clock pins come from the checked-in MIG configuration.
module mb_hdmi_top(
 input wire logic Clk,reset_rtl_0,probe_async,sys_clk_p,sys_clk_n,
 input wire logic [12:0] SW,
 inout wire [15:0] ddr3_dq,
 inout wire [1:0] ddr3_dqs_n,ddr3_dqs_p,
 output wire [12:0] ddr3_addr,
 output wire [2:0] ddr3_ba,
 output wire ddr3_ras_n,ddr3_cas_n,ddr3_we_n,ddr3_reset_n,
 output wire [0:0] ddr3_ck_p,ddr3_ck_n,ddr3_cke,ddr3_odt,
 output wire [1:0] ddr3_dm,
 output wire hdmi_tmds_clk_n,hdmi_tmds_clk_p,
 output wire [2:0] hdmi_tmds_data_n,hdmi_tmds_data_p,
 output wire [3:0] LED
);
 // One physical input buffer. Only the video MMCM sees the direct I/O path;
 // fabric and the BUF_IN reference PLL share the global 100 MHz clock.
 wire clk_input,sys_clk100;
 IBUF system_input(.I(Clk),.O(clk_input));
 BUFG system_global(.I(clk_input),.O(sys_clk100));
 wire pixel_clk,pixel_x5,video_locked,ref200,ref_locked;
 wire ui_clk,ui_reset,calibrated;
 wire mig_reset=reset_rtl_0 || !ref_locked || !video_locked;
 wire system_arst=mig_reset || ui_reset;
 (* ASYNC_REG="TRUE" *) logic [1:0] sr,pr,cal_sync;
 always_ff @(posedge sys_clk100 or posedge system_arst)
   if(system_arst) sr<=2'b11;else sr<={sr[0],1'b0};
 always_ff @(posedge pixel_clk or posedge system_arst)
   if(system_arst) pr<=2'b11;else pr<={pr[0],1'b0};
 always_ff @(posedge sys_clk100) if(sr[1]) cal_sync<=0;else cal_sync<={cal_sync[0],calibrated};
 ddr_ref_clock reference_clock(.clk100(sys_clk100),.reset(reset_rtl_0),.clk200(ref200),.locked(ref_locked));
 clk_wiz_0 video_clock(.clk_in1(clk_input),.reset(reset_rtl_0),.locked(video_locked),
   .clk_out1(pixel_clk),.clk_out2(pixel_x5));
 wire [25:0] app_addr;
 wire [2:0] app_cmd;
 wire app_en,app_rdy,app_wdf_wren,app_wdf_end,app_wdf_rdy;
 wire [63:0] app_wdf_data,app_rd_data;
 wire [7:0] app_wdf_mask;
 wire app_rd_data_valid,app_rd_data_end;
 mig_7series_0 memory_controller(
   .sys_clk_p(sys_clk_p),.sys_clk_n(sys_clk_n),.clk_ref_i(ref200),.sys_rst(mig_reset),
   .ui_clk(ui_clk),.ui_clk_sync_rst(ui_reset),.init_calib_complete(calibrated),.device_temp(),
   .ddr3_dq(ddr3_dq),.ddr3_dqs_p(ddr3_dqs_p),.ddr3_dqs_n(ddr3_dqs_n),
   .ddr3_addr(ddr3_addr),.ddr3_ba(ddr3_ba),.ddr3_ras_n(ddr3_ras_n),
   .ddr3_cas_n(ddr3_cas_n),.ddr3_we_n(ddr3_we_n),.ddr3_reset_n(ddr3_reset_n),
   .ddr3_ck_p(ddr3_ck_p),.ddr3_ck_n(ddr3_ck_n),.ddr3_cke(ddr3_cke),.ddr3_dm(ddr3_dm),.ddr3_odt(ddr3_odt),
   .app_addr({1'b0,app_addr}),.app_cmd(app_cmd),.app_en(app_en),.app_rdy(app_rdy),
   .app_wdf_data(app_wdf_data),.app_wdf_mask(app_wdf_mask),.app_wdf_wren(app_wdf_wren),
   .app_wdf_end(app_wdf_end),.app_wdf_rdy(app_wdf_rdy),.app_rd_data(app_rd_data),
   .app_rd_data_valid(app_rd_data_valid),.app_rd_data_end(app_rd_data_end),
   .app_sr_req(1'b0),.app_ref_req(1'b0),.app_zq_req(1'b0),.app_sr_active(),.app_ref_ack(),.app_zq_ack());
 wire [12:0] switches;
 panel_controls controls(.clk(sys_clk100),.rst(sr[1]),.switches_async(SW),.switches(switches));
 wire start;
 logic publish;
 wire trigger_armed,trigger_captured,trigger_edge_rising;
 wire frame_ready,frozen;
 wire [31:0] recorded_samples,dropped_samples;
 wire [10:0] history_frames;
 wire [9:0] view_index;
 wire cap_busy,cap_error,valid,last,ready,dsp_busy,dsp_error,dsp_done;
 wire [15:0] data;
 wire spec_valid,spec_last;
 wire [9:0] spec_bin;
 wire [32:0] spec_power;
 (* mark_debug="true" *) wire [9:0] peak_bin;
 (* mark_debug="true" *) wire [25:0] peak_hz;
 wire snapshot_ready;
 recorder_ddr3 acquisition(
   .sys_clk(sys_clk100),.ui_clk(ui_clk),.arst(system_arst),.init_calib_complete(calibrated),
   .probe_async(probe_async),.frame_start(start),.frame_ready(frame_ready),.frame_busy(cap_busy),
   .trigger_mode(switches[11]),.trigger_rising(switches[12]),
   .trigger_armed(trigger_armed),.trigger_captured(trigger_captured),.trigger_edge_rising(trigger_edge_rising),
   .freeze(switches[0]),.play_index(switches[10:1]),.frozen(frozen),.fault(cap_error),
   .sample_count(recorded_samples),.drop_count(dropped_samples),.history_frames(history_frames),.view_index(view_index),
   .sample_valid(valid),.sample_last(last),.sample_data(data),.sample_ready(ready),
   .app_addr(app_addr),.app_cmd(app_cmd),.app_en(app_en),.app_rdy(app_rdy),
   .app_wdf_data(app_wdf_data),.app_wdf_mask(app_wdf_mask),.app_wdf_wren(app_wdf_wren),
   .app_wdf_end(app_wdf_end),.app_wdf_rdy(app_wdf_rdy),.app_rd_data(app_rd_data),
   .app_rd_data_valid(app_rd_data_valid),.app_rd_data_end(app_rd_data_end));
 logic_spectrum dsp(.clk(sys_clk100),.rst(sr[1]),.sample_valid(valid),.sample_last(last),.sample_data(data),
   .sample_ready(ready),.busy(dsp_busy),.error(dsp_error),.spectrum_valid(spec_valid),
   .spectrum_last(spec_last),.spectrum_ready(1'b1),.spectrum_bin(spec_bin),
   .spectrum_re(),.spectrum_im(),.spectrum_power(spec_power),.peak_valid(dsp_done),
   .peak_bin(peak_bin),.peak_hz(peak_hz),.peak_power());
 typedef enum logic [2:0] {IDLE,REQUEST,RUN,CLEAR,FORMAT,META,WAIT_PUBLISH,WAIT_DISPLAY} control_t;
 control_t control;
 // Hold the request until accepted: frame_ready may fall while writes are scheduled.
 assign start=control==REQUEST;
 logic [9:0] wave_index;
 logic [10:0] clear_index;
 logic [7:0] text_index;
 logic completion_led,view_frozen,view_triggered;
 logic [31:0] shown_count,shown_drop;
 logic [25:0] shown_peak;
 logic [10:0] shown_history;
 logic [9:0] shown_view;
 logic shown_frozen,shown_pending,shown_fault,shown_armed,shown_triggered,shown_rising;
 wire [7:0] text_character;
 logic text_load;
 wire text_ready;
 panel_text text_builder(.clk(sys_clk100),.rst(sr[1]),.load(text_load),.ready(text_ready),.index(text_index),.frozen(shown_frozen),.freeze_pending(shown_pending),
   .armed(shown_armed),.triggered(shown_triggered),.rising(shown_rising),
   .fault(shown_fault),.sample_count(shown_count),.drop_count(shown_drop),.peak_hz(shown_peak),
   .history_frames(shown_history),.view_index(shown_view),.character(text_character));
 always_ff @(posedge sys_clk100) begin
   if(sr[1]) begin
     control<=IDLE;publish<=0;text_load<=0;wave_index<=0;completion_led<=0;
     text_index<=0;clear_index<=0;view_frozen<=0;shown_count<=0;shown_drop<=0;
     shown_peak<=0;shown_history<=0;shown_view<=0;shown_frozen<=0;shown_pending<=0;shown_fault<=0;view_triggered<=0;shown_armed<=0;shown_triggered<=0;shown_rising<=0;
   end else begin
     publish<=0;text_load<=0;
     if(start&&frame_ready) begin view_frozen<=frozen;view_triggered<=trigger_captured&&frozen;end
     if(valid&&ready) wave_index<=wave_index+1'b1;
     if((control==RUN&&dsp_done)||((control==RUN||control==REQUEST||control==IDLE)&&(cap_error||dsp_error)&&snapshot_ready)
         ||(control==IDLE&&snapshot_ready&&trigger_armed&&history_frames==0)) begin
       shown_count<=recorded_samples;shown_drop<=dropped_samples;shown_peak<=peak_hz;
       shown_history<=history_frames;shown_view<=view_index;
       shown_frozen<=view_frozen;shown_pending<=(switches[0]&&!view_frozen)||(switches[11]&&!trigger_armed&&!trigger_captured);
       shown_armed<=trigger_armed;shown_rising<=trigger_edge_rising;
       shown_triggered<=view_triggered&&trigger_captured;
       shown_fault<=cap_error||dsp_error;text_index<=0;text_load<=1;
     end
     case(control)
       IDLE: if(snapshot_ready) begin
         if(cap_error||dsp_error||(trigger_armed&&history_frames==0)) begin clear_index<=0;control<=CLEAR;end
         else if(cal_sync[1]&&frame_ready&&!dsp_busy) begin
           wave_index<=0;control<=REQUEST;
         end
       end
       REQUEST: if(cap_error||dsp_error) begin clear_index<=0;control<=CLEAR;end
                else if(frame_ready) control<=RUN;
       RUN: if(cap_error||dsp_error) begin clear_index<=0;control<=CLEAR;end
            else if(dsp_done) begin completion_led<=~completion_led;control<=FORMAT;end
       CLEAR: if(clear_index==1536) control<=FORMAT;else clear_index<=clear_index+1'b1;
       FORMAT: if(!text_load&&text_ready) control<=META;
       META: if(text_index==255) begin publish<=1;control<=WAIT_PUBLISH;end
             else text_index<=text_index+1'b1;
       WAIT_PUBLISH: if(!snapshot_ready) control<=WAIT_DISPLAY;
       WAIT_DISPLAY: if(snapshot_ready) control<=IDLE;
       default: control<=IDLE;
     endcase
   end
 end
 // Approximate logarithmic power height: six pixels per most-significant-bit position.
 function automatic [8:0] bar_height(input logic [32:0] power_value);
   bar_height=0;
   for(integer b=0;b<33;b=b+1) if(power_value[b]) bar_height=9'((b+1)*6);
 endfunction
 wire cache_we=control==CLEAR||control==META||(valid&&ready)||spec_valid;
 wire [10:0] cache_waddr=control==CLEAR ? clear_index : control==META ? {3'b111,text_index} :
                          spec_valid ? {1'b1,spec_bin} : {1'b0,wave_index};
 wire [8:0] cache_wdata=control==CLEAR ? 9'b0 : control==META ? {1'b0,text_character} :
                         spec_valid ? bar_height(spec_power) : {8'b0,data[0]};
 wire [10:0] x,y;
 wire hs,vs,de;
 logic [10:0] xd,yd;
 logic hsd,vsd,ded;
 wire [10:0] horizontal=x-11'd128;
 wire text_area=(y>=16&&y<112)||(y>=672&&y<704);
 wire [10:0] text_y=y-11'd16;
 wire [1:0] text_row=y>=672 ? 2'd3 : text_y[6:5];
 wire [10:0] read_addr=text_area ? {3'b111,text_row,horizontal[9:4]} : y<360 ? {1'b0,horizontal[9:0]} : {1'b1,1'b0,horizontal[9:1]};
 wire [8:0] pixel_data;
 wire visible;
 display_snapshot snapshot(.sys_clk(sys_clk100),.pixel_clk(pixel_clk),.arst(system_arst),
   .wr_en(cache_we),.wr_addr(cache_waddr),.wr_data(cache_wdata),.publish(publish),.ready(snapshot_ready),
   .frame_boundary(x==0&&y==720),.rd_addr(read_addr),.rd_data(pixel_data),.visible(visible));
 vga_controller_720p timing(.pixel_clk(pixel_clk),.reset(pr[1]),.hsync(hs),.vsync(vs),
   .active_nblank(de),.drawX(x),.drawY(y));
 always_ff @(posedge pixel_clk) begin
   if(pr[1]) begin xd<=0;yd<=0;hsd<=1;vsd<=1;ded<=0;end
   else begin xd<=x;yd<=y;hsd<=hs;vsd<=vs;ded<=de;end
 end
 wire [10:0] delayed_horizontal=xd-11'd128;
 wire [10:0] delayed_text_y=yd>=672 ? yd-11'd672 : yd-11'd16;
 wire text_ink;
 panel_font glyph(.character(pixel_data[6:0]),.row(delayed_text_y[4:1]),
   .column(delayed_horizontal[3:1]),.ink(text_ink));
 logic [3:0] red,green,blue;
 always_comb begin
   red=0;green=0;blue=0;
   if(ded) begin
     blue=1;
     if(xd>=128&&xd<1152) begin
       if(yd==300||yd==650) begin red=3;green=3;blue=3;end
       if(visible&&yd>=112&&yd<360 && (pixel_data[0] ? (yd>=147&&yd<=153) : (yd>=247&&yd<=253)))
         begin red=0;green=15;blue=8;end
       if(visible&&((yd>=16&&yd<112)||(yd>=672&&yd<704))&&text_ink)
         begin red=15;green=15;blue=15;end
       if(visible&&yd>=400&&yd<650&&yd>=11'd650-{2'b0,pixel_data})
         begin red=3;green=8;blue=15;end
     end
   end
 end
 hdmi_tx_0 video_output(.pix_clk(pixel_clk),.pix_clkx5(pixel_x5),.pix_clk_locked(video_locked),
   .rst(pr[1]),.red(red),.green(green),.blue(blue),.hsync(hsd),.vsync(vsd),.vde(ded),
   .aux0_din(4'b0),.aux1_din(4'b0),.aux2_din(4'b0),.ade(1'b0),
   .TMDS_CLK_P(hdmi_tmds_clk_p),.TMDS_CLK_N(hdmi_tmds_clk_n),
   .TMDS_DATA_P(hdmi_tmds_data_p),.TMDS_DATA_N(hdmi_tmds_data_n));
 assign LED={completion_led,(cal_sync[1]&&!frozen&&!cap_error&&!trigger_armed),(cap_error||dsp_error),cal_sync[1]};
endmodule
`default_nettype wire
