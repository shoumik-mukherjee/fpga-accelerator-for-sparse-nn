import sys,glob,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))  # usage: python scripts/cmp_saif.py <folder without the delays> <folder with them>
from sdf_vector_ports import saif
a,b=sys.argv[1:3]
for n in ("conv1","conv2","fc"):
    A,B=[saif("%s/img0_%s.saif"%(d,n)) for d in (a,b)]
    c=set(A)&set(B); dt=[k for k in c if A[k][5]!=B[k][5]]; df=[k for k in c if A[k]!=B[k] and "UNCONNECTED" not in k[1]]
    print("%-6s nets %d, only in one %d | toggles without %d with %d | nets with another toggle count %d, connected nets with any difference %d"%(n,len(c),len(set(A)^set(B)),sum(A[k][5] for k in c),sum(B[k][5] for k in c),len(dt),len(df)))
    for k in df[:4]: print("   ",k[1],A[k],B[k])
