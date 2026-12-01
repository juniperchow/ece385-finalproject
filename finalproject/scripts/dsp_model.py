#!/usr/bin/env python3
"""Deterministic ROMs, exact integer model, and independent floating FFT checks."""
import cmath
import math
import random
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
N=1024

def sat(x): return max(-32768,min(32767,x))
def q(x): return sat(round(x*32768))
def coefficients():
    return ([q(.5-.5*math.cos(2*math.pi*n/(N-1))) for n in range(N)],
            [(q(math.cos(2*math.pi*k/N)),q(-math.sin(2*math.pi*k/N))) for k in range(N//2)])
def write_mem(path,values,width):
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_text(''.join(f'{v & ((1<<width)-1):0{width//4}x}\n' for v in values))
def roms():
    w,t=coefficients()
    write_mem(ROOT/'rtl/mem/hann1024.mem',w,16)
    write_mem(ROOT/'rtl/mem/twiddle1024.mem',[(a&65535)<<16 | (b&65535) for a,b in t],32)

def fixed(samples):
    w,tw=coefficients()
    mean=sum(samples)//N
    data=[(0,0)]*N
    for n,x in enumerate(samples):
        rev=int(f'{n:010b}'[::-1],2)
        data[rev]=(sat(((x-mean)*w[n])>>15),0)
    for stage in range(10):
        half=1<<stage
        for base in range(0,N,half*2):
            for j in range(half):
                ar,ai=data[base+j]; br,bi=data[base+j+half]
                wr,wi=tw[j*(N//(half*2))]
                tr=(br*wr-bi*wi)>>15; ti=(br*wi+bi*wr)>>15
                data[base+j]=(sat((ar+tr)>>1),sat((ai+ti)>>1))
                data[base+j+half]=(sat((ar-tr)>>1),sat((ai-ti)>>1))
    return data[:513]

def floating_fft(a):
    if len(a)==1: return a
    even=floating_fft(a[::2]); odd=floating_fft(a[1::2])
    rot=[cmath.exp(-2j*math.pi*k/len(a))*v for k,v in enumerate(odd)]
    return [x+y for x,y in zip(even,rot)]+[x-y for x,y in zip(even,rot)]

def vectors():
    rng=random.Random(385)
    cases={
      'zero':[0]*N,
      'constant_positive':[16384]*N,
      'constant_negative':[-16384]*N,
      'impulse':[12000 if n==377 else 0 for n in range(N)],
      'tone37':[round(12000*math.cos(2*math.pi*37*n/N)) for n in range(N)],
      'off_bin':[round(12000*math.sin(2*math.pi*37.4*n/N)) for n in range(N)],
      'two_tone':[round(3500*math.sin(2*math.pi*13*n/N)+11000*math.cos(2*math.pi*71*n/N)) for n in range(N)],
      'nyquist':[12000*(-1)**n for n in range(N)],
      'square25':[16384 if n%40<20 else -16384 for n in range(N)],
      'noise':[rng.randrange(-12000,12001) for _ in range(N)]}
    out=ROOT/'build/dsp'; out.mkdir(parents=True,exist_ok=True)
    rows=[]
    for name,samples in cases.items():
        result=fixed(samples)
        mean=sum(samples)/N
        reference=floating_fft([(v-mean)*(.5-.5*math.cos(2*math.pi*n/(N-1))) for n,v in enumerate(samples)])
        err=max(abs(complex(*v)-reference[k]/N) for k,v in enumerate(result))
        # Quantization/rounding error measured in integer output LSBs, independent float model.
        assert err<16, (name,err)
        power=[r*r+i*i for r,i in result]
        peak=max(range(1,513),key=lambda k:power[k]) if max(power[1:]) else 0
        if name in ('tone37','off_bin'): assert peak==37
        if name=='two_tone': assert peak==71
        if name=='nyquist': assert peak==512
        if name=='square25': assert peak==26
        if name.startswith('constant') or name=='zero': assert peak==0 and max(power)==0
        write_mem(out/f'{name}_input.mem',samples,16)
        # Real/imag 16 bits each, power 33 bits. Packed 68-bit file pads high bits.
        write_mem(out/f'{name}_expected.mem',[((r&65535)<<49)|((i&65535)<<33)|p for (r,i),p in zip(result,power)],68)
        rows.append((name,peak,(peak*100000+512)//1024,max(power[1:])))
        print(f'{name}: peak={peak}, max float error={err:.3f} LSB')
    return rows
if __name__=='__main__':
    roms(); vectors()
