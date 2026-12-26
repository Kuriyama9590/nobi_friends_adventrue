"""Join archived scene-construction calls to the live 3D buffers; refuse a mismatched layout."""
from pathlib import Path
from collections import defaultdict,Counter
import json
import math
import re
import sys
import struct

from layout import Layout


def f32(x):
    return struct.unpack("<f",struct.pack("<f",x))[0]


SPLIT=set("Ground Horizon Neighbors House Market Garden Laneways Hall Music Shell Square Evening North".split())
OFFSETS={"District/Bell":(6,2.564,57.85),"District/Tram":(72,0,-4)}


def align(layout,archive):
    groups=defaultdict(list)
    for row in archive['hits']:
        path,shape,x,y,z,w,h,d,chain,tag=row
        if path.split('/',1)[1] in SPLIT and f32(f32(f32(w)**2)+f32(f32(h)**2)+f32(f32(d)**2))<400:
            path+=f'/C{math.floor(f32(x)/16)}_{math.floor(f32(z)/16)}'
        if tag==11 and path in ('District/LowerFront','District/UpperFront'):
            path+='/Glass'
        else:
            path+='/Batch'+str(shape)
        groups[path].append(row)
    linked={}
    mismatch=Counter()
    max_error=0.
    examples=[]
    for key,indices in layout.buckets.items():
        for i in indices:
            r=layout.rows[i]
            if r['phase']!='base':continue
            path=r["path"]
            rows=groups.pop(path,[])
            if len(rows)!=r['count']:
                mismatch["row count"]+=abs(len(rows)-r["count"])
                if len(examples)<5:examples.append((path,len(rows),r['count']))
                continue
            for j,row in enumerate(rows):
                uid=layout.start[i]+j
                x=layout.record(uid)
                off=OFFSETS.get(row[0],(0,0,0))
                err=max(max(abs(x[k*4+3]-(row[2+k]-off[k])) for k in range(3)),
                        max(abs(math.sqrt(x[k]**2+x[k+4]**2+x[k+8]**2)-abs(row[5+k])) for k in range(3)))
                max_error=max(max_error,err)
                if err>3e-5:
                    mismatch[path]+=1
                    if len(examples)<5:examples.append((path,j,round(err,5),row[2:8],[round(x[k*4+3],4) for k in range(3)]))
                linked[uid]=row[8]
    if groups or mismatch or len(linked)!=len(archive["hits"]):
        raise ValueError((len(linked),mismatch.most_common(7),examples,list(groups)[:5],max_error))
    return dict(layout=layout.digest,definitions=archive["definitions"],calls=linked,max_drift_m=max_error)


if __name__=='__main__':
    layout=Layout(sys.argv[1])
    calls=align(layout,json.loads(Path(sys.argv[2]).read_text(encoding='utf8')))
    with Path(sys.argv[3]).open('x',encoding='utf8') as f:json.dump(calls,f,ensure_ascii=False,separators=(',',':'))
    print(len(calls["calls"]),len(calls["definitions"]),calls['max_drift_m'])
