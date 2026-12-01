`default_nettype none

// 1280x720, 60 Hz timing (74.25 MHz pixel clock).
module vga_controller_720p (
    input  wire logic pixel_clk,
    input  wire logic reset,
    output      logic hsync,
    output      logic vsync,
    output      logic active_nblank,
    output      logic [10:0] drawX,
    output      logic [10:0] drawY
);
    localparam logic [10:0] H_ACTIVE = 11'd1280;
    localparam logic [10:0] H_FRONT  = 11'd110;
    localparam logic [10:0] H_SYNC   = 11'd40;
    localparam logic [10:0] H_BACK   = 11'd220;
    localparam logic [10:0] V_ACTIVE = 11'd720;
    localparam logic [10:0] V_FRONT  = 11'd5;
    localparam logic [10:0] V_SYNC   = 11'd5;
    localparam logic [10:0] V_BACK   = 11'd20;

    logic [10:0] hc;
    logic [10:0] vc;

    always_ff @(posedge pixel_clk) begin
        if (reset) begin
            hc <= 11'd0;
            vc <= 11'd0;
        end else if (hc == (H_ACTIVE + H_FRONT + H_SYNC + H_BACK - 11'd1)) begin
            hc <= 11'd0;
            if (vc == (V_ACTIVE + V_FRONT + V_SYNC + V_BACK - 11'd1))
                vc <= 11'd0;
            else
                vc <= vc + 11'd1;
        end else begin
            hc <= hc + 11'd1;
        end
    end

    assign hsync = !((hc >= (H_ACTIVE + H_FRONT)) &&
                     (hc < (H_ACTIVE + H_FRONT + H_SYNC)));
    assign vsync = !((vc >= (V_ACTIVE + V_FRONT)) &&
                     (vc < (V_ACTIVE + V_FRONT + V_SYNC)));
    assign active_nblank = (hc < H_ACTIVE) && (vc < V_ACTIVE);
    assign drawX = hc;
    assign drawY = vc;
endmodule

`default_nettype wire
