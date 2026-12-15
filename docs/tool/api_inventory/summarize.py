import re,sys,collections
def load(p):
    d=collections.OrderedDict(); cur=None
    for line in open(p):
        line=line.rstrip('\n')
        m=re.match(r'\[(core|flutter)\] (class|enum|function|typedef|variable|getter|extension type|extension) (\w+)',line)
        if m and not line.startswith('[core]   ') and not line.startswith('[flutter]   '):
            cur=m.group(3); d[cur]=[line]
        elif cur: d[cur].append(line)
    return d
old,new=load('old.txt'),load('new.txt')
rem=[k for k in old if k not in new]; add=[k for k in new if k not in old]
chg=[k for k in old if k in new and old[k]!=new[k]]
same=[k for k in old if k in new and old[k]==new[k]]
print("removed",len(rem),"added",len(add),"changed",len(chg),"unchanged",len(same),"old total",len(old),"new total",len(new))
open('removed.txt','w').write('\n'.join(rem)); open('added.txt','w').write('\n'.join(add)); open('changed.txt','w').write('\n'.join(chg))
# full diff file
out=[]
out.append("## Removed symbols\n"); out+= [f"- {k}" for k in rem]
out.append("\n## Added symbols\n"); out+= [f"- {k}" for k in add]
out.append("\n## Changed symbols (member-level)\n")
for k in chg:
    o,n=set(old[k]),set(new[k])
    out.append(f"### {k}")
    for l in old[k]:
        if l not in n: out.append(f"- {l.strip()}")
    for l in new[k]:
        if l not in o: out.append(f"+ {l.strip()}")
open('diff.md','w').write('\n'.join(out))
print(len(out),"lines")
