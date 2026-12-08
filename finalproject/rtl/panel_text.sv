`default_nettype none
// ASCII for a 64-column, four-row status panel. Values latched by the caller.
module panel_text(input wire logic clk,rst,load,output logic ready,
 input wire logic [7:0] index,
 input wire logic frozen,freeze_pending,fault,armed,triggered,rising,
 input wire logic [31:0] sample_count,drop_count,
 input wire logic [25:0] peak_hz,
 input wire logic [10:0] history_frames,
 input wire logic [9:0] view_index,
 output logic [7:0] character);
 // One double-dabble step per clock avoids a 32-stage combinational timing path.
 function automatic [39:0] step_bcd(input logic [39:0] value,input logic next_bit);
   logic [39:0] adjusted;
   adjusted=value;
   for(integer digit=0;digit<10;digit=digit+1)
     if(adjusted[digit*4 +:4]>=5) adjusted[digit*4 +:4]=adjusted[digit*4 +:4]+4'd3;
   return {adjusted[38:0],next_bit};
 endfunction
 logic [39:0] count_bcd,drop_bcd,peak_bcd,history_bcd,view_bcd;
 logic [31:0] count_shift,drop_shift,peak_shift,history_shift,view_shift;
 logic [4:0] step;
 logic busy;
 always_ff @(posedge clk) begin
   if(rst) begin
     count_bcd<=0;drop_bcd<=0;peak_bcd<=0;history_bcd<=0;view_bcd<=0;
     count_shift<=0;drop_shift<=0;peak_shift<=0;history_shift<=0;view_shift<=0;
     step<=0;busy<=0;ready<=0;
   end else if(load) begin
     count_bcd<=0;drop_bcd<=0;peak_bcd<=0;history_bcd<=0;view_bcd<=0;
     count_shift<=sample_count;drop_shift<=drop_count;peak_shift<={6'b0,peak_hz};
     history_shift<={21'b0,history_frames};view_shift<={22'b0,view_index};
     step<=0;busy<=1;ready<=0;
   end else if(busy) begin
     count_bcd<=step_bcd(count_bcd,count_shift[31]);count_shift<=count_shift<<1;
     drop_bcd<=step_bcd(drop_bcd,drop_shift[31]);drop_shift<=drop_shift<<1;
     peak_bcd<=step_bcd(peak_bcd,peak_shift[31]);peak_shift<=peak_shift<<1;
     history_bcd<=step_bcd(history_bcd,history_shift[31]);history_shift<=history_shift<<1;
     view_bcd<=step_bcd(view_bcd,view_shift[31]);view_shift<=view_shift<<1;
     if(step==31) begin busy<=0;ready<=1;end else step<=step+1'b1;
   end
 end
 wire [5:0] col=index[5:0];
 localparam logic [511:0] ROW0="LIVE  PEAK 00000 HZ   FS 100000 HZ   FFT 1024 SW11 ARM SW12 EDGE";
 localparam logic [511:0] ROW1="SAMPLES 0000000000  DROPPED 0000000000                          ";
 localparam logic [511:0] ROW2="HISTORY 0000 FRAMES   VIEW 0000   SW0 FREEZE SW10:1 SELECT      ";
 localparam logic [511:0] ROW3="0 HZ                                                       50KHZ";
 localparam logic [31:0] FAIL_WORD="FAIL",PLAY_WORD="PLAY",WAIT_WORD="WAIT",ARM_F="ARMF",ARM_R="ARMR",TRIG_WORD="TRIG";
 always_comb begin
   character=8'h20;
   case(index[7:6])
     2'd0: begin
       character=ROW0[(63-integer'(col))*8 +:8];
       if(col>=11&&col<16) character=8'h30+{4'b0,peak_bcd[(15-integer'(col))*4 +:4]};
       if(col<4) begin
         if(fault) character=FAIL_WORD[(3-integer'(col))*8 +:8];
         else if(armed) character=rising ? ARM_R[(3-integer'(col))*8 +:8] : ARM_F[(3-integer'(col))*8 +:8];
         else if(triggered) character=TRIG_WORD[(3-integer'(col))*8 +:8];
         else if(frozen) character=PLAY_WORD[(3-integer'(col))*8 +:8];
         else if(freeze_pending) character=WAIT_WORD[(3-integer'(col))*8 +:8];
       end
     end
     2'd1: begin
       character=ROW1[(63-integer'(col))*8 +:8];
       if(col>=8&&col<18) character=8'h30+{4'b0,count_bcd[(17-integer'(col))*4 +:4]};
       if(col>=28&&col<38) character=8'h30+{4'b0,drop_bcd[(37-integer'(col))*4 +:4]};
     end
     2'd2: begin
       character=ROW2[(63-integer'(col))*8 +:8];
       if(col>=8&&col<12) character=8'h30+{4'b0,history_bcd[(11-integer'(col))*4 +:4]};
       if(col>=27&&col<31) character=8'h30+{4'b0,view_bcd[(30-integer'(col))*4 +:4]};
     end
     2'd3: begin
       character=ROW3[(63-integer'(col))*8 +:8];
     end
   endcase
 end
endmodule
`default_nettype wire
