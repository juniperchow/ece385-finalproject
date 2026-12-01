`default_nettype none

// Copies a completed 1024-word capture frame into a dual-clock simple-DP BRAM.
// Frame ownership is transferred by one-bit toggles; frame payload words are not
// synchronized individually.
module frame_buffer_cdc (
    input  wire logic        sys_clk,
    input  wire logic        sys_rst,
    input  wire logic        pixel_clk,
    input  wire logic        pixel_rst,
    input  wire logic        capture_done,
    output      logic        arm,
    output      logic        capture_rd_en,
    output      logic [9:0]  capture_rd_addr,
    input  wire logic        capture_rd_valid,
    input  wire logic [15:0] capture_rd_data,
    input  wire logic [9:0]  pixel_rd_addr,
    output      logic [15:0] pixel_rd_data
);
    typedef enum logic [1:0] {SYS_IDLE, SYS_WAIT_DONE, SYS_COPY, SYS_WAIT_ACK} sys_state_t;
    sys_state_t sys_state;

    logic [9:0] copy_addr;
    logic publish_toggle;
    logic publish_sync1, publish_sync2;
    logic pixel_ack_toggle;
    logic ack_sync1, ack_sync2;

    (* ram_style = "block" *) logic [15:0] frame_bram [0:1023];

    always_ff @(posedge sys_clk) begin
        if (capture_rd_valid)
            frame_bram[copy_addr] <= capture_rd_data;
    end

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst)
            pixel_rd_data <= 16'd0;
        else
            pixel_rd_data <= frame_bram[pixel_rd_addr];
    end

    always_ff @(posedge sys_clk) begin
        if (sys_rst) begin
            sys_state <= SYS_IDLE;
            copy_addr <= 10'd0;
            publish_toggle <= 1'b0;
            arm <= 1'b0;
            capture_rd_en <= 1'b0;
            capture_rd_addr <= 10'd0;
        end else begin
            arm <= 1'b0;
            capture_rd_en <= 1'b0;
            case (sys_state)
                SYS_IDLE: begin
                    arm <= 1'b1;
                    sys_state <= SYS_WAIT_DONE;
                end
                SYS_WAIT_DONE: begin
                    if (capture_done) begin
                        copy_addr <= 10'd0;
                        capture_rd_addr <= 10'd0;
                        capture_rd_en <= 1'b1;
                        sys_state <= SYS_COPY;
                    end
                end
                SYS_COPY: begin
                    capture_rd_en <= 1'b1;
                    capture_rd_addr <= copy_addr;
                    if (capture_rd_valid) begin
                        if (copy_addr == 10'd1023) begin
                            publish_toggle <= ~publish_toggle;
                            sys_state <= SYS_WAIT_ACK;
                        end else begin
                            copy_addr <= copy_addr + 10'd1;
                        end
                    end
                end
                SYS_WAIT_ACK: begin
                    if (ack_sync2 == publish_toggle)
                        sys_state <= SYS_IDLE;
                end
                default: sys_state <= SYS_IDLE;
            endcase
        end
    end

    always_ff @(posedge sys_clk) begin
        ack_sync1 <= pixel_ack_toggle;
        ack_sync2 <= ack_sync1;
    end

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            publish_sync1 <= 1'b0;
            publish_sync2 <= 1'b0;
            pixel_ack_toggle <= 1'b0;
        end else begin
            publish_sync1 <= publish_toggle;
            publish_sync2 <= publish_sync1;
            if (publish_sync1 != publish_sync2)
                pixel_ack_toggle <= publish_sync1;
        end
    end
endmodule

`default_nettype wire
