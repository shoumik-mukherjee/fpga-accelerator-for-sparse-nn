# Static count per SDF: INTERCONNECT entries whose destination instance name holds an escaped slash (\/): xsim drops them.
import re,sys,os
from collections import Counter
CK={'C','CLK','CLKARDCLK','CLKBWRCLK'}
print('%-58s %7s %7s %6s | %6s %6s %6s | %6s %8s'%('sdf','wires','lost','lost%','clock','scalar','vector','other','cells \\/'))
for f in sys.argv[1:]:
    tot=0;c=Counter();cells=set();mx=0
    for l in open(f,encoding='utf-8',errors='replace'):
        m=re.match(r'\s*\(INTERCONNECT (\S+) (\S+) \(([\d.]+):([\d.]+):([\d.]+)\)',l)
        if not m: continue
        tot+=1; d=m.group(2)
        if '\\/' not in d: continue
        inst,_,pin=d.rpartition('/'); cells.add(inst)
        p=re.sub(r'\[\d+\]$','',pin)
        c['clock' if p in CK else 'vector' if p!=pin else 'scalar']+=1; mx=max(mx,float(m.group(5)))
    n=sum(c.values())
    print('%-58s %7d %7d %5.1f%% | %6d %6d %6d | %6d %8d  max %.0f ps'%(f[-58:],tot,n,100*n/max(tot,1),c['clock'],c['scalar'],c['vector'],tot-n,len(cells),mx))
