`default_nettype none
// 1024 real signed Q1.15 samples -> 513 natural-order complex/power bins.
// Single sys_clk domain. Frames cannot overlap. See docs/DSP.md for exact arithmetic.
module spectrum_core (
 input wire logic clk, rst,
 input wire logic sample_valid, sample_last,
 input wire logic signed [15:0] sample_data,
 output logic sample_ready, busy, error,
 output logic spectrum_valid, spectrum_last,
 input wire logic spectrum_ready,
 output logic [9:0] spectrum_bin,
 output logic signed [15:0] spectrum_re, spectrum_im,
 output logic [32:0] spectrum_power,
 output logic peak_valid,
 output logic [9:0] peak_bin,
 output logic [25:0] peak_hz,
 output logic [32:0] peak_power
);
 typedef enum logic [4:0] {LOAD, WINDOW_READ, WINDOW_MUL, WINDOW_WRITE,
   A_READ,A_LATCH,B_READ,B_LATCH,MULTIPLY,ROTATE,WRITE_A,WRITE_B,ADVANCE,
   OUT_READ,OUT_SQUARE,OUT_SUM,EMIT,FINISH,FAILED} state_t;
 state_t state;
 logic [9:0] index, base, offset, half_size, addr_a, addr_b, bin;
 logic [3:0] stage;
 logic [8:0] tw_index;
 logic signed [26:0] total;
 logic signed [15:0] mean;
 (* ram_style="block" *) logic signed [15:0] raw [0:1023];
 (* ram_style="block" *) logic [31:0] fft_mem [0:1023];
 (* rom_style="block" *) logic [15:0] hann [0:1023];
 (* rom_style="block" *) logic [31:0] twiddle [0:511];
 initial begin
   $readmemh("hann1024.mem",hann);
   $readmemh("twiddle1024.mem",twiddle);
 end
 logic signed [15:0] raw_q, hann_q;
 logic [31:0] fft_q, tw_q;
 logic fft_we, fft_re;
 logic [9:0] fft_addr;
 logic [31:0] fft_data;
 logic signed [15:0] ar,ai,br,bi;
 logic signed [16:0] centered;
 (* use_dsp="yes" *) logic signed [32:0] window_product;
 (* use_dsp="yes" *) logic signed [31:0] p0,p1,p2,p3;
 logic signed [32:0] tr,ti;
 logic signed [33:0] ar_ext,ai_ext,tr_ext,ti_ext;
 (* use_dsp="yes" *) logic signed [31:0] square_re,square_im;
 function automatic [9:0] reverse10(input logic [9:0] v);
   for (integer k=0;k<10;k=k+1) reverse10[k]=v[9-k];
 endfunction
 function automatic logic signed [15:0] sat16(input logic signed [33:0] v);
   if (v>34'sd32767) sat16=16'sh7fff;
   else if (v< -34'sd32768) sat16=16'sh8000;
   else sat16=v[15:0];
 endfunction
 assign half_size=10'd1 << stage;
 assign addr_a=base+offset;
 assign addr_b=addr_a+half_size;
 assign tw_index=9'(offset << (4'd9-stage));
 assign centered={raw_q[15],raw_q}-{mean[15],mean};
 assign ar_ext={{18{ar[15]}},ar};
 assign ai_ext={{18{ai[15]}},ai};
 assign tr_ext=$signed({tr[32],tr}) >>> 15;
 assign ti_ext=$signed({ti[32],ti}) >>> 15;
 assign sample_ready=state==LOAD && !rst;
 assign busy=(state!=LOAD || index!=0);
 assign error=state==FAILED;
 assign spectrum_valid=state==EMIT && !rst;
 assign spectrum_last=bin==10'd512;
 assign spectrum_bin=bin;
 // Synchronous single-port FFT BRAM; no reset on arrays or read registers.
 always_comb begin
   fft_we=0; fft_re=0; fft_addr=0; fft_data=0;
   case (state)
     WINDOW_WRITE: begin
       fft_we=1; fft_addr=reverse10(index);
       fft_data={sat16($signed({window_product[32],window_product}) >>> 15),16'b0};
     end
     A_READ: begin fft_re=1; fft_addr=addr_a; end
     B_READ: begin fft_re=1; fft_addr=addr_b; end
     WRITE_A: begin
       fft_we=1; fft_addr=addr_a;
       fft_data={sat16((ar_ext+tr_ext) >>> 1),sat16((ai_ext+ti_ext) >>> 1)};
     end
     WRITE_B: begin
       fft_we=1; fft_addr=addr_b;
       fft_data={sat16((ar_ext-tr_ext) >>> 1),sat16((ai_ext-ti_ext) >>> 1)};
     end
     OUT_READ: begin fft_re=1; fft_addr=bin; end
     default: begin end
   endcase
 end
 always_ff @(posedge clk) begin
   if (!rst) begin
     if (sample_valid && sample_ready) raw[index]<=sample_data;
     if (state==WINDOW_READ) begin raw_q<=raw[index]; hann_q<=$signed(hann[index]); end
     if (fft_we) fft_mem[fft_addr]<=fft_data;
     if (fft_re) fft_q<=fft_mem[fft_addr];
     if (state==A_READ) tw_q<=twiddle[tw_index];
   end
 end
 always_ff @(posedge clk) begin
   if (rst) begin
     state<=LOAD; index<=0; total<=0; mean<=0; stage<=0; base<=0; offset<=0; bin<=0;
     peak_valid<=0; peak_bin<=0; peak_hz<=0; peak_power<=0;
     spectrum_re<=0; spectrum_im<=0; spectrum_power<=0;
     window_product<=0; ar<=0; ai<=0; br<=0; bi<=0;
     p0<=0;p1<=0;p2<=0;p3<=0;tr<=0;ti<=0;square_re<=0;square_im<=0;
   end else begin
     peak_valid<=0;
     case (state)
       LOAD: if (sample_valid && sample_ready) begin
         if (index==0) begin peak_bin<=0; peak_power<=0; peak_hz<=0; end
         if (sample_last != (index==1023)) state<=FAILED;
         else if (index==1023) begin
           mean<=16'((total+$signed({{11{sample_data[15]}},sample_data})) >>> 10);
           index<=0; state<=WINDOW_READ;
         end else begin
           total<=total+{{11{sample_data[15]}},sample_data}; index<=index+1'b1;
         end
       end
       WINDOW_READ: state<=WINDOW_MUL;
       WINDOW_MUL: begin window_product<=centered*hann_q; state<=WINDOW_WRITE; end
       WINDOW_WRITE: if (index==1023) begin
         index<=0; stage<=0; base<=0; offset<=0; state<=A_READ;
       end else begin index<=index+1'b1; state<=WINDOW_READ; end
       A_READ: state<=A_LATCH;
       A_LATCH: begin ar<=$signed(fft_q[31:16]); ai<=$signed(fft_q[15:0]); state<=B_READ; end
       B_READ: state<=B_LATCH;
       B_LATCH: begin br<=$signed(fft_q[31:16]); bi<=$signed(fft_q[15:0]); state<=MULTIPLY; end
       MULTIPLY: begin
         p0<=br*$signed(tw_q[31:16]); p1<=bi*$signed(tw_q[15:0]);
         p2<=br*$signed(tw_q[15:0]); p3<=bi*$signed(tw_q[31:16]); state<=ROTATE;
       end
       ROTATE: begin
         tr<=$signed({p0[31],p0})-$signed({p1[31],p1});
         ti<=$signed({p2[31],p2})+$signed({p3[31],p3}); state<=WRITE_A;
       end
       WRITE_A: state<=WRITE_B;
       WRITE_B: state<=ADVANCE;
       ADVANCE: begin
         if (offset+1'b1 < half_size) offset<=offset+1'b1;
         else begin
           offset<=0;
           if ({1'b0,base}+({1'b0,half_size}<<1) < 11'd1024)
             base<=base+(half_size<<1);
           else begin
             base<=0;
             if (stage==9) begin bin<=0; state<=OUT_READ; end
             else stage<=stage+1'b1;
           end
         end
         if (!(stage==9 && offset==511)) state<=A_READ;
       end
       OUT_READ: state<=OUT_SQUARE;
       OUT_SQUARE: begin
         spectrum_re<=$signed(fft_q[31:16]); spectrum_im<=$signed(fft_q[15:0]);
         square_re<=$signed(fft_q[31:16])*$signed(fft_q[31:16]);
         square_im<=$signed(fft_q[15:0])*$signed(fft_q[15:0]); state<=OUT_SUM;
       end
       OUT_SUM: begin spectrum_power<={1'b0,square_re}+{1'b0,square_im}; state<=EMIT; end
       EMIT: if (spectrum_ready) begin
         if (bin!=0 && spectrum_power>peak_power) begin peak_power<=spectrum_power; peak_bin<=bin; end
         if (bin==512) state<=FINISH;
         else begin bin<=bin+1'b1; state<=OUT_READ; end
       end
       FINISH: begin
         peak_hz<=(26'(peak_bin)*26'd100000+26'd512)>>10;
         peak_valid<=1; total<=0; index<=0; state<=LOAD;
       end
       FAILED: state<=FAILED;
       default: state<=FAILED;
     endcase
   end
 end
endmodule
`default_nettype wire
