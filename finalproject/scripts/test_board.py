#!/usr/bin/env python3
"""Test custom video logic and elaborate board wiring against generated IP port stubs.
Stubs validate wiring ONLY, never MIG behavior or vendor clock/HDMI implementation.
"""
import json,os,shutil,subprocess,re
from pathlib import Path
root=Path(__file__).resolve().parents[1];build=root/'build/board_checks';build.mkdir(parents=True,exist_ok=True)
def run(args): subprocess.run([str(a) for a in args],cwd=root,check=True)
verilator=os.environ.get('VERILATOR','verilator')
for top,src in [('tb_display_snapshot','display_snapshot'),('tb_vga_controller_720p','vga_controller_720p'),('tb_panel_text','panel_text'),('tb_panel_controls','panel_controls')]:
    sources=[f'rtl/{src}.sv',f'tb/{top}.sv']
    if shutil.which(os.environ.get('IVERILOG','iverilog')):
        run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s',top,'-o',build/(top+'.vvp'),*sources]);run([os.environ.get('VVP','vvp'),build/(top+'.vvp')])
    else:
        run([verilator,'--binary','--timing','--language','1800-2012','-Wall','-Wno-TIMESCALEMOD','-Wno-BLKSEQ','--top-module',top,
             '--Mdir',build/top,'-o',build/(top+'_sim'),*sources]);run([build/(top+'_sim')])
# Derive exact IP port widths from checked-in generated configurations.
text='/* verilator lint_off DECLFILENAME */\n/* verilator lint_off UNDRIVEN */\n/* verilator lint_off UNUSEDPARAM */\n/* verilator lint_off UNUSEDSIGNAL */\n'
for name in ('mig_7series_0','clk_wiz_0','hdmi_tx_0'):
    if name=='mig_7series_0':
        source=(root/'finalproject.gen/sources_1/ip/mig_7series_0/mig_7series_0/user_design/rtl/mig_7series_0.v').read_text()
        header=source[source.index('module mig_7series_0'):]
        header=header[:header.index(');')+2]
        header=re.sub(r'`ifdef SKIP_CALIB.*?`endif','',header,flags=re.S)
        text+=header+'\nendmodule\n'
        continue
    cfg=json.loads((root/f'finalproject.srcs/sources_1/ip/{name}/{name}.xci').read_text())
    ports=[]
    for name_,items in cfg['ip_inst']['boundary']['ports'].items():
        p=items[0];direction={'in':'input','out':'output','inout':'inout'}[p['direction']]
        size=f"[{p['size_left']}:{p['size_right']}] " if 'size_left' in p else ''
        ports.append(f'{direction} wire {size}{name_}')
    text+='module '+name+'('+','.join(ports)+'); endmodule\n'
text+='''module IBUF(input wire I,output wire O);assign O=I;endmodule
module BUFG(input wire I,output wire O);assign O=I;endmodule
module PLLE2_ADV #(parameter COMPENSATION="ZHOLD",parameter real CLKIN1_PERIOD=0.0,parameter integer DIVCLK_DIVIDE=1,CLKFBOUT_MULT=1,CLKOUT0_DIVIDE=1)
(input wire CLKIN1,CLKIN2,CLKINSEL,RST,PWRDWN,CLKFBIN,DCLK,DEN,DWE,
 input wire [6:0] DADDR,input wire [15:0] DI,output wire [15:0] DO,output wire DRDY,
 output wire CLKFBOUT,CLKOUT0,CLKOUT1,CLKOUT2,CLKOUT3,CLKOUT4,CLKOUT5,LOCKED);endmodule
'''
(build/'ip_ports.sv').write_text(text)
sources=['history_recorder','recorder_ddr3','panel_controls','panel_text','panel_font','ddr3_burst_bridge','spectrum_core','logic_spectrum',
         'display_snapshot','ddr_ref_clock','vga_controller_720p']
if shutil.which(verilator):
    run([verilator,'--lint-only','--language','1800-2012','-Wall','-Wno-PINCONNECTEMPTY','-Wno-UNUSEDSIGNAL','-Wno-DECLFILENAME','--top-module','mb_hdmi_top',
         build/'ip_ports.sv',*[f'rtl/{s}.sv' for s in sources],'finalproject.srcs/sources_1/new/toplevel.sv'])
else:
    run([os.environ.get('IVERILOG','iverilog'),'-g2012','-s','mb_hdmi_top','-o',build/'elaborated',
         build/'ip_ports.sv',*[f'rtl/{s}.sv' for s in sources],'finalproject.srcs/sources_1/new/toplevel.sv'])
print('PASS board top wiring against generated MIG HDL and clock/HDMI XCI ports; vendor behavior not simulated')
