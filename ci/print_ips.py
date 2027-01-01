import json,sys
raw=open(sys.argv[1],encoding='utf-8',errors='replace').read(); head,body=raw.split('\n',1)
print('===',sys.argv[1]); print(head[:400]); d=json.loads(body)
for k in ('exception','termination','asi','lastExceptionBacktrace','faultingThread','vmSummary'):
    if k in d: print(k,':',json.dumps(d[k])[:1800] if k!='lastExceptionBacktrace' else '')
im=d['usedImages']
def show(fr,n=90):
    last=None;rep=0
    for i,f in enumerate(fr):
        name=im[f['imageIndex']].get('name','?'); sym=f.get('symbol','?'); line=f"{name} {sym} +{f.get('symbolLocation',0)} {f.get('sourceFile','')}:{f.get('sourceLine','')}"
        if i<n or i>len(fr)-60: print(i,line)
if 'lastExceptionBacktrace' in d: print('--- last exception'); show(d['lastExceptionBacktrace'])
t=d['threads'][d.get('faultingThread',0)]; print('--- faulting thread',d.get('faultingThread'),t.get('queue'),len(t['frames'])); show(t['frames'])
m=d['threads'][0]
if d.get('faultingThread',0)!=0: print('--- main thread'); show(m['frames'],50)
