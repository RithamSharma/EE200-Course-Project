#!/usr/bin/env python3
"""Reproducible generic Yosys structural comparison; NOT mapped LUT utilization."""
import collections,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'results'
def main():
    result={}
    with tempfile.TemporaryDirectory() as tmp:
        for opt in (0,1):
            j=Path(tmp)/f'fft{opt}.json'
            command=f'read_verilog -sv rtl/fft64_iterative.sv; chparam -set OPT_BITREV {opt} fft64_iterative; hierarchy -top fft64_iterative; proc; opt; memory_collect; opt_clean; stat; write_json {j}'
            with (OUT/f'fft_structure_opt{opt}.log').open('w') as f:
                subprocess.run(['yosys','-Q','-p',command],cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
            cells=json.loads(j.read_text())['modules']['fft64_iterative']['cells']
            result[str(opt)]={'generic_cell_counts':dict(collections.Counter(c['type'] for c in cells.values())), 'local_memories':{name:{k:int(c['parameters'][k],2) for k in ('SIZE','WIDTH','RD_PORTS','WR_PORTS')} for name,c in cells.items() if c['type']=='$mem_v2' and name in ['mem_re','mem_im']}}
    (OUT/'fft_structure.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result,indent=2))
if __name__=='__main__': main()
