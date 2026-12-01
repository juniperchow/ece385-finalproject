#!/usr/bin/env python3
"""Portable native-MIG FIFO model regression (not a DDR3 PHY model)."""
import os
import shutil
import subprocess
from pathlib import Path
root = Path(__file__).resolve().parents[1]
build = root / 'build/ddr3'
build.mkdir(parents=True, exist_ok=True)
sources = ['rtl/capture_core.sv', 'rtl/ddr3_burst_bridge.sv', 'rtl/capture_ddr3.sv', 'tb/tb_capture_ddr3.sv']
def run(args):
    subprocess.run([str(a) for a in args], cwd=root, check=True)
for divisor in (8, 1000):
    if shutil.which(os.environ.get('IVERILOG', 'iverilog')):
        run([os.environ.get('IVERILOG','iverilog'), '-g2012', '-s', 'tb_capture_ddr3', f'-Ptb_capture_ddr3.SAMPLE_DIV={divisor}', '-o', build/'sim', *sources])
        run([os.environ.get('VVP','vvp'), build/'sim'])
    else:
        run([os.environ.get('VERILATOR','verilator'), '--binary', '--timing', '--language', '1800-2012',
             '-Wall', '-Wno-TIMESCALEMOD', '-Wno-PINCONNECTEMPTY', '-Wno-UNUSEDSIGNAL',
             '-Wno-BLKSEQ', '-Wno-PROCASSINIT', '-Wno-SYNCASYNCNET',
             '--top-module', 'tb_capture_ddr3', f'-GSAMPLE_DIV={divisor}', '--Mdir', build/'obj', '-o', build/'sim', *sources])
        run([build/'sim'])
