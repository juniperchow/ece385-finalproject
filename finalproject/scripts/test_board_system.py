#!/usr/bin/env python3
"""End-to-end custom board RTL with functional clock/native-UI substitutes.
Does not simulate Xilinx clock locking, DDR3 calibration/PHY, or HDMI serialization.
Run test_board.py first to generate the exact vendor port declarations.
"""
import os,re,shutil,subprocess
from pathlib import Path
root=Path(__file__).resolve().parents[1]
build=root/'build/board_checks'
source=(build/'ip_ports.sv').read_text()
def body(name,code):
    global source
    pattern=r'(module '+name+r'\b.*?;)(.*?)(endmodule)'
    source,n=re.subn(pattern,lambda m:m[1]+'\n'+code+'\n'+m[3],source,count=1,flags=re.S)
    assert n==1,name
body('mig_7series_0',(root/'tb/board_mig_model.svh').read_text())
body('clk_wiz_0', '''logic model_pixel=0;
always #6.734 model_pixel=~model_pixel;
assign clk_out1=model_pixel;assign clk_out2=clk_in1;assign locked=!reset;''')
body('PLLE2_ADV','assign CLKOUT0=CLKIN1;assign LOCKED=!RST;assign CLKFBOUT=CLKIN1;')
source='`timescale 1ns/1ps\n'+source
(build/'functional_ips.sv').write_text(source)
for name in ('hann1024.mem','twiddle1024.mem','font8x16.mem'):
    shutil.copyfile(root/'rtl/mem'/name,build/name)
# Independent expected peak for the single 9600-baud U captured by the top.
from dsp_model import fixed
bits=[0]+[(0x55>>bit)&1 for bit in range(8)]+[1]
samples=[16384 if bits[min(k*1000//10417,9)] else -16384 for k in range(1024)]
bins=fixed(samples)
peak=max(range(1,513),key=lambda k:bins[k][0]**2+bins[k][1]**2)
(build/'trigger_peak.mem').write_text(f'{(peak*100000+512)//1024:07x}\n')
modules=['history_recorder','recorder_ddr3','panel_controls','panel_text','panel_font',
         'ddr3_burst_bridge','spectrum_core','logic_spectrum','display_snapshot','ddr_ref_clock','vga_controller_720p']
sources=[build/'functional_ips.sv',*[root/f'rtl/{s}.sv' for s in modules],
         root/'finalproject.srcs/sources_1/new/toplevel.sv',root/'tb/tb_board_system.sv']
if shutil.which(os.environ.get('IVERILOG','iverilog')):
    subprocess.run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s','tb_board_system','-o',str(build/'system_sim.vvp'),*map(str,sources)],check=True)
    command=[os.environ.get('VVP','vvp'),str(build/'system_sim.vvp')]
else:
    subprocess.run([os.environ.get('VERILATOR','verilator'),'--binary','--timing','--language','1800-2012','-Wall',
                   '-Wno-TIMESCALEMOD','-Wno-BLKSEQ','-Wno-PROCASSINIT','-Wno-PINCONNECTEMPTY','-Wno-UNUSEDSIGNAL',
                   '-Wno-DECLFILENAME','-Wno-SYNCASYNCNET','--top-module','tb_board_system',
                   '--Mdir',str(build/'system_obj'),'-o',str(build/'system_sim_verilator'),*map(str,sources)],check=True)
    command=[str(build/'system_sim_verilator')]
subprocess.run(command,cwd=build,check=True)
