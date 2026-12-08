#!/usr/bin/env python3
"""Single-shot trigger, native-MIG transport, and independent 9600-baud UART oracle."""
import os
import shutil
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[1]
build = root / "build/trigger"
build.mkdir(parents=True, exist_ok=True)
sources = ["rtl/history_recorder.sv", "rtl/ddr3_burst_bridge.sv",
           "rtl/recorder_ddr3.sv", "tb/tb_recorder_ddr3.sv"]

def run(args):
    subprocess.run(list(map(str, args)), cwd=root, check=True)

for divisor in (32, 1000):
    # Stimulus bit periods are integer system clocks. Sample zero is the
    # synchronized start-bit edge; subsequent samples are divisor clocks apart.
    bit_clocks = (divisor * 100000 + 4800) // 9600
    bits = [0] + [(0x55 >> bit) & 1 for bit in range(8)] + [1]
    expected = [bits[min(k * divisor // bit_clocks, 9)] for k in range(1024)]
    (build / "uart.mem").write_text("".join(f"{v:x}\n" for v in expected))
    if shutil.which(os.environ.get("IVERILOG", "iverilog")):
        run([os.environ.get("IVERILOG", "iverilog"), "-g2012", "-s", "tb_recorder_ddr3",
             "-Ptb_recorder_ddr3.RING_BITS=12", "-Ptb_recorder_ddr3.TRIGGER_TEST=1",
             f"-Ptb_recorder_ddr3.SAMPLE_DIV={divisor}", "-o", build / "sim.vvp", *sources])
        run([os.environ.get("VVP", "vvp"), build / "sim.vvp"])
    else:
        run([os.environ.get("VERILATOR", "verilator"), "--binary", "--timing",
             "--language", "1800-2012", "-Wall", "-Wno-TIMESCALEMOD", "-Wno-PINCONNECTEMPTY",
             "-Wno-UNUSEDSIGNAL", "-Wno-BLKSEQ", "-Wno-PROCASSINIT", "-Wno-SYNCASYNCNET",
             "--top-module", "tb_recorder_ddr3", "-GRING_BITS=12", "-GTRIGGER_TEST=1",
             f"-GSAMPLE_DIV={divisor}", "--Mdir", build / "obj", "-o", build / "sim_verilator", *sources])
        run([build / "sim_verilator"])
print("PASS: trigger capture at accelerated and production sample dividers")
