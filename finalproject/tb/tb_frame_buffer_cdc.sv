`timescale 1ns/1ps

module tb_frame_buffer_cdc;
    logic sys_clk = 1'b0;
    logic sys_rst = 1'b1;
    logic pixel_clk = 1'b0;
    logic pixel_rst = 1'b1;
    logic capture_done = 1'b0;
    logic arm, capture_rd_en, capture_rd_valid;
    logic [9:0] capture_rd_addr;
    logic [15:0] capture_rd_data;
    logic [9:0] pixel_rd_addr = 10'd1023;
    logic [15:0] pixel_rd_data;

    always #5 sys_clk = ~sys_clk;
    always #6.734 pixel_clk = ~pixel_clk;

    frame_buffer_cdc dut (.*);

    always_ff @(posedge sys_clk) begin
        capture_rd_valid <= capture_rd_en;
        capture_rd_data <= {6'd0, capture_rd_addr};
    end

    integer cycles;
    logic [0:0] publish_before;

    initial begin
        repeat (4) @(posedge sys_clk);
        sys_rst = 1'b0;
        pixel_rst = 1'b0;

        while (!arm) @(posedge sys_clk);
        capture_done = 1'b1;
        publish_before = dut.publish_toggle;

        cycles = 0;
        while (dut.publish_toggle == publish_before && cycles < 3000) begin
            @(posedge sys_clk);
            cycles = cycles + 1;
        end
        if (cycles >= 3000)
            $fatal(1, "Frame copy did not publish");

        capture_done = 1'b0;
        repeat (20) @(posedge pixel_clk);
        #1;
        if (pixel_rd_data != 16'd1023)
            $fatal(1, "Pixel frame read mismatch: %0d", pixel_rd_data);

        repeat (20) @(posedge sys_clk);
        $display("PASS tb_frame_buffer_cdc");
        $finish;
    end
endmodule
