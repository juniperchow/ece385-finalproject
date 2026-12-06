`default_nettype none
module panel_font(input wire logic [6:0] character,input wire logic [3:0] row,
 input wire logic [2:0] column,output wire logic ink);
 (* rom_style="distributed" *) logic [7:0] font[0:2047];
 initial $readmemh("font8x16.mem",font);
 wire [7:0] pixels=font[{character,row}];
 assign ink=pixels[7-column];
endmodule
`default_nettype wire
