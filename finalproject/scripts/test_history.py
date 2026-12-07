#!/usr/bin/env python3
"""Portable native-MIG FIFO model regression (not a DDR3 PHY model)."""
import argparse
import os
import shutil
import subprocess
from pathlib import Path
root = Path(__file__).resolve().parents[1]
build = root / 'build/history'
build.mkdir(parents=True, exist_ok=True)
sources = ['rtl/history_recorder.sv', 'rtl/ddr3_burst_bridge.sv', 'rtl/recorder_ddr3.sv', 'tb/tb_recorder_ddr3.sv']
def run(args):
    subprocess.run([str(a) for a in args], cwd=root, check=True)
parser=argparse.ArgumentParser()
parser.add_argument('--quick',action='store_true',help='Small ring plus DSP integration; omit million-sample and production-divider runs')
args=parser.parse_args()
configurations=((12,32),) if args.quick else ((12,32),(20,32),(12,1000))
for ring_bits, divisor in configurations:
    if shutil.which(os.environ.get('IVERILOG', 'iverilog')):
        run([os.environ.get('IVERILOG','iverilog'), '-g2012', '-s', 'tb_recorder_ddr3', f'-Ptb_recorder_ddr3.SAMPLE_DIV={divisor}', f'-Ptb_recorder_ddr3.RING_BITS={ring_bits}', '-o', build/'sim.vvp', *sources])
        run([os.environ.get('VVP','vvp'), build/'sim.vvp'])
    else:
        run([os.environ.get('VERILATOR','verilator'), '--binary', '--timing', '--language', '1800-2012',
             '-Wall', '-Wno-TIMESCALEMOD', '-Wno-PINCONNECTEMPTY', '-Wno-UNUSEDSIGNAL',
             '-Wno-BLKSEQ', '-Wno-PROCASSINIT', '-Wno-SYNCASYNCNET',
             '--top-module', 'tb_recorder_ddr3', f'-GSAMPLE_DIV={divisor}', f'-GRING_BITS={ring_bits}', '--Mdir', build/'obj', '-o', build/'sim_verilator', *sources])
        run([build/'sim_verilator'])

from dsp_model import roms
roms()
for name in ("hann1024.mem", "twiddle1024.mem"):
    shutil.copyfile(root/"rtl/mem"/name,build/name)
# Full capture -> native-MIG model -> digital adapter -> FFT connection.
chain_sources=['rtl/history_recorder.sv','rtl/ddr3_burst_bridge.sv','rtl/recorder_ddr3.sv',
               'rtl/spectrum_core.sv','rtl/logic_spectrum.sv','tb/tb_history_dsp.sv']
if shutil.which(os.environ.get('IVERILOG','iverilog')):
    run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s','tb_history_dsp','-o',build/'chain_sim.vvp',*chain_sources])
    chain_command=[os.environ.get('VVP','vvp'),build/'chain_sim.vvp']
else:
    run([os.environ.get('VERILATOR','verilator'),'--binary','--timing','--language','1800-2012','-Wall',
         '-Wno-TIMESCALEMOD','-Wno-UNUSEDSIGNAL','-Wno-BLKSEQ','-Wno-PINCONNECTEMPTY','-Wno-SYNCASYNCNET',
         '--top-module','tb_history_dsp','--Mdir',build/'chain_obj','-o',build/'chain_sim_verilator',*chain_sources])
    chain_command=[build/'chain_sim_verilator']
subprocess.run([str(a) for a in chain_command],cwd=build,check=True)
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
print('PASS: continuous recorder/DDR3/DSP chain matched Python for all 513 bins')
