`timescale 1ns/1ps

module tb_vga_controller_720p;
    logic pixel_clk = 1'b0;
    logic reset = 1'b1;
    logic hsync, vsync, active_nblank;
    logic [10:0] drawX, drawY;

    always #6.734 pixel_clk = ~pixel_clk;

    vga_controller_720p dut (.*);

    integer frame_cycles;
    integer active_pixels;
    logic saw_hsync, saw_vsync;

    initial begin
        repeat (3) @(posedge pixel_clk);
        reset = 1'b0;

        frame_cycles = 0;
        active_pixels = 0;
        saw_hsync = 1'b0;
        saw_vsync = 1'b0;

        while (frame_cycles < (1650 * 750)) begin
            @(posedge pixel_clk);
            #1;
            frame_cycles = frame_cycles + 1;
            if (active_nblank) active_pixels = active_pixels + 1;
            if (!hsync) saw_hsync = 1'b1;
            if (!vsync) saw_vsync = 1'b1;
        end

        if (active_pixels != (1280 * 720))
            $fatal(1, "Active pixel count mismatch: %0d", active_pixels);
        if (!saw_hsync || !saw_vsync)
            $fatal(1, "Missing sync assertion");
        if ((drawX != 11'd0) || (drawY != 11'd0))
            $fatal(1, "Unexpected frame end coordinates");

        $display("PASS tb_vga_controller_720p");
        $finish;
    end
endmodule
