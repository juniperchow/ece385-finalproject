#!/usr/bin/env python3
import os
import shutil
import subprocess
from dsp_model import ROOT,roms,vectors,write_mem
roms(); cases=vectors()
build=ROOT/'build/dsp'
for name in ('hann1024.mem','twiddle1024.mem'):
    shutil.copyfile(ROOT/'rtl/mem'/name,build/name)
sources=['rtl/spectrum_core.sv','rtl/logic_spectrum.sv','tb/tb_spectrum_core.sv']
def run(args,cwd=ROOT): subprocess.run([str(a) for a in args],cwd=cwd,check=True)
for digital in (0,1):
    if shutil.which(os.environ.get('IVERILOG','iverilog')):
        run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s','tb_spectrum_core',
             f'-Ptb_spectrum_core.DIGITAL={digital}','-o',build/'sim',*sources])
        command=[os.environ.get('VVP','vvp'),build/'sim']
    else:
        run([os.environ.get('VERILATOR','verilator'),'--binary','--timing','--language','1800-2012','-Wall',
             '-Wno-TIMESCALEMOD','-Wno-UNUSEDSIGNAL','-Wno-BLKSEQ','--top-module','tb_spectrum_core',
             f'-GDIGITAL={digital}','--Mdir',build/'obj','-o',build/'sim',*sources])
        command=[build/'sim']
    for name,peak,hz,power in cases:
        if digital and name not in ('square25','constant_positive','constant_negative'): continue
        input_name=f'{name}_input.mem'
        if digital:
            bits=[int(v,16)==16384 for v in (build/input_name).read_text().split()]
            input_name=f'{name}_digital.mem'; write_mem(build/input_name,bits,16)
        run([*command,f'+input={input_name}',f'+expected={name}_expected.mem',
             f'+peak={peak}',f'+hz={hz}',f'+power={power}'],cwd=build)
print('PASS: 10 signed cases + 3 digital cases; repeat/reset/framing coverage')
# Full capture -> native-MIG model -> digital adapter -> FFT connection.
chain_sources=['rtl/capture_core.sv','rtl/ddr3_burst_bridge.sv','rtl/capture_ddr3.sv',
               'rtl/spectrum_core.sv','rtl/logic_spectrum.sv','rtl/analyzer_dsp.sv','tb/tb_analyzer_dsp.sv']
if shutil.which(os.environ.get('IVERILOG','iverilog')):
    run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s','tb_analyzer_dsp','-o',build/'chain_sim',*chain_sources])
    chain_command=[os.environ.get('VVP','vvp'),build/'chain_sim']
else:
    run([os.environ.get('VERILATOR','verilator'),'--binary','--timing','--language','1800-2012','-Wall',
         '-Wno-TIMESCALEMOD','-Wno-UNUSEDSIGNAL','-Wno-BLKSEQ','-Wno-PINCONNECTEMPTY','-Wno-SYNCASYNCNET',
         '--top-module','tb_analyzer_dsp','--Mdir',build/'chain_obj','-o',build/'chain_sim',*chain_sources])
    chain_command=[build/'chain_sim']
run(chain_command,cwd=build)
from dsp_model import fixed
trace=[line.split() for line in (build/'chain.txt').read_text().splitlines()]
samples=[16384 if int(row[1]) else -16384 for row in trace if row[0]=='S']
assert len(samples)==1024
reference=fixed(samples)
observed=[tuple(map(int,row[1:])) for row in trace if row[0]=='B']
assert observed==[(k,r,i,r*r+i*i) for k,(r,i) in enumerate(reference)]
powers=[r*r+i*i for r,i in reference]
peak=max(range(1,513),key=lambda k:powers[k])
assert [tuple(map(int,row[1:])) for row in trace if row[0]=='P']==[(peak,(peak*100000+512)//1024,powers[peak])]
print('PASS: complete capture/DDR3/DSP chain matched Python for all 513 bins')
