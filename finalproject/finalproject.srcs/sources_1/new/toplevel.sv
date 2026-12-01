`default_nettype none

module mb_hdmi_top (
    input  wire logic        Clk,
    input  wire logic        reset_rtl_0,
    input  wire logic        probe_async,
    output wire logic        hdmi_tmds_clk_n,
    output wire logic        hdmi_tmds_clk_p,
    output wire logic [2:0]  hdmi_tmds_data_n,
    output wire logic [2:0]  hdmi_tmds_data_p
);
    logic clk_pixel, clk_pixel_x5, locked;
    logic locked_sync1, locked_sync2;
    logic [10:0] drawX, drawY;
    logic hsync, vsync, vde;
    logic [3:0] red, green, blue;
    logic system_reset, pixel_reset;

    logic capture_busy, capture_done, capture_arm, capture_abort;
    logic capture_rd_en, capture_rd_valid;
    logic [9:0] capture_rd_addr;
    logic [15:0] capture_rd_data;
    logic [10:0] pixel_addr11;
    logic [9:0] pixel_rd_addr;
    logic [15:0] pixel_rd_data;

    clk_wiz_0 clk_wiz (
        .clk_out1(clk_pixel),
        .clk_out2(clk_pixel_x5),
        .reset(reset_rtl_0),
        .locked(locked),
        .clk_in1(Clk)
    );

    always_ff @(posedge Clk) begin
        locked_sync1 <= locked;
        locked_sync2 <= locked_sync1;
    end
    assign system_reset = reset_rtl_0 || !locked_sync2;
    assign pixel_reset = reset_rtl_0 || !locked;

    vga_controller_720p vga (
        .pixel_clk(clk_pixel),
        .reset(pixel_reset),
        .hsync(hsync),
        .vsync(vsync),
        .active_nblank(vde),
        .drawX(drawX),
        .drawY(drawY)
    );

    hdmi_tx_0 vga_to_hdmi (
        .pix_clk(clk_pixel),
        .pix_clkx5(clk_pixel_x5),
        .pix_clk_locked(locked),
        .rst(pixel_reset),
        .red(red),
        .green(green),
        .blue(blue),
        .hsync(hsync),
        .vsync(vsync),
        .vde(vde),
        .aux0_din(4'b0),
        .aux1_din(4'b0),
        .aux2_din(4'b0),
        .ade(1'b0),
        .TMDS_CLK_P(hdmi_tmds_clk_p),
        .TMDS_CLK_N(hdmi_tmds_clk_n),
        .TMDS_DATA_P(hdmi_tmds_data_p),
        .TMDS_DATA_N(hdmi_tmds_data_n)
    );

    capture_core capture (
        .clk(Clk),
        .rst(system_reset),
        .probe_async(probe_async),
        .arm(capture_arm),
        .abort_capture(capture_abort),
        .trigger_mode(2'd0),
        .busy(capture_busy),
        .armed(),
        .done(capture_done),
        .done_pulse(),
        .sample_count(),
        .rd_en(capture_rd_en),
        .rd_addr(capture_rd_addr),
        .rd_valid(capture_rd_valid),
        .rd_data(capture_rd_data)
    );
    assign capture_abort = 1'b0;

    frame_buffer_cdc frame_cdc (
        .sys_clk(Clk),
        .sys_rst(system_reset),
        .pixel_clk(clk_pixel),
        .pixel_rst(pixel_reset),
        .capture_done(capture_done),
        .arm(capture_arm),
        .capture_rd_en(capture_rd_en),
        .capture_rd_addr(capture_rd_addr),
        .capture_rd_valid(capture_rd_valid),
        .capture_rd_data(capture_rd_data),
        .pixel_rd_addr(pixel_rd_addr),
        .pixel_rd_data(pixel_rd_data)
    );

    always_comb begin
        if ((drawX >= 11'd128) && (drawX < 11'd1152))
            pixel_addr11 = drawX - 11'd128;
        else
            pixel_addr11 = 11'd0;
    end
    assign pixel_rd_addr = pixel_addr11[9:0];

    always_comb begin
        red = 4'h0;
        green = 4'h1;
        blue = 4'h2;
        if (vde) begin
            if ((drawX >= 11'd128) && (drawX < 11'd1152) &&
                (drawY >= 11'd180) && (drawY < 11'd540)) begin
                red = 4'h0;
                green = 4'h1;
                blue = 4'h2;
            end
            if ((drawX >= 11'd128) && (drawX < 11'd1152)) begin
                if (drawY == 11'd360) begin
                    red = 4'h2;
                    green = 4'h6;
                    blue = 4'h2;
                end
                if ((drawY >= 11'd270) && (drawY <= 11'd450) &&
                    (((drawX - 11'd128) % 11'd128) == 11'd0)) begin
                    red = 4'h3;
                    green = 4'h3;
                    blue = 4'h3;
                end
            end
            if ((drawX >= 11'd128) && (drawX < 11'd1152) &&
                (drawY >= 11'd270) && (drawY <= 11'd450)) begin
                if ((drawY >= ((pixel_rd_data[0] != 1'b0) ? 11'd297 : 11'd417)) &&
                    (drawY <= ((pixel_rd_data[0] != 1'b0) ? 11'd303 : 11'd423))) begin
                    red = 4'hf;
                    green = 4'hf;
                    blue = 4'hf;
                end
            end
        end
    end
endmodule

`default_nettype wire
