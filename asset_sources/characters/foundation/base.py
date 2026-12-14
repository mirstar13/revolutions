"""Read only CC0 data from makehumancommunity/makehuman a8bc2d54ff0ac92e78ff71431b1023eda42bf482."""
from pathlib import Path
import numpy as np
from collections import defaultdict
import os,json

data=Path(os.environ.get("MH_DATA","/tmp/mh/makehuman/data"))
points=[]
groups=defaultdict(list)
for row in (data/'3dobjs/base.obj').read_text().splitlines():
    tokens=row.split()
    if not tokens: continue
    if tokens[0]=='v': points.append(list(map(float,tokens[1:4])))
    if tokens[0]=='g': group=tokens[1]
    if tokens[0]=='f': groups[group].append([int(t.split('/')[0])-1 for t in tokens[1:]])
v=np.array(points)
for name,amount in {
'macrodetails/caucasian-male-young':.56,'macrodetails/asian-male-young':.22,
'macrodetails/african-male-young':.12,'macrodetails/caucasian-male-old':.10,
'macrodetails/universal-male-young-maxmuscle-averageweight':.35,
'chin/chin-width-incr':.33,'nose/nose-hump-incr':.46,'nose/nose-point-down':.3,
}.items():
    t=np.loadtxt(data/'targets'/(name+'.target'))
    v[t[:,0].astype(int)]+=amount*t[:,1:]
v=v[:,[0,2,1]]
body=np.unique(groups['body'])
v[:,2]-=v[body,2].min()
v*=1.746/v[body,2].max()
j={k[6:]:v[np.unique(g)].mean(0) for k,g in groups.items() if k.startswith('joint-')}
weights=json.loads((data/'rigs/default_weights.mhw').read_text())['weights']
if __name__=='__main__':
    for k,p in j.items():
        if not k.startswith('r-') and 'toe' not in k and 'finger' not in k:print(k,p.round(3))
    print(v[body].min(0),v[body].max(0),len(body))

def align(a,b):
    a=a/np.linalg.norm(a)
    b=b/np.linalg.norm(b)
    x,y,z=np.cross(a,b)
    k=np.array([[0,-z,y],[z,0,-x],[-y,x,0]])
    return np.eye(3)+k+k@k/(1+a@b)

# Lower the A pose in two segments before fitting sleeves.
original=v.copy()
arm=np.zeros(len(v))
lower=np.zeros(len(v))
for key,values in weights.items():
    if key.startswith(('upperarm','lowerarm','wrist','metacarpal','finger')):
        for i,w in values:
            arm[i]+=w
            if not key.startswith('upperarm'): lower[i]+=w
for s,prefix in [(1,'l-'),(-1,'r-')]:
    a,b,c=[j[prefix+k] for k in ('shoulder','elbow','hand')]
    elbow=np.array([.258*s,0,1.135])
    wrist=np.array([.269*s,.009,.932])
    hi=(original-a)@align(b-a,elbow-a).T+a
    lo=(original-c)@align(c-b,wrist-elbow).T+wrist
    lo+=np.clip((lo[:,2]-.932)/.27,0,1)[:,None]*(elbow-(align(c-b,wrist-elbow)@(b-c)+wrist))
    side=original[:,0]*s>0
    v[side]+=((hi-original)*arm[:,None]+(lo-hi)*lower[:,None])[side]
v[:,0]-=np.sign(v[:,0])*.084*np.clip((.935-v[:,2])/.855,0,1)
# Settle the cranium back, fill out rib cage and let fingertips fall clear.
v[:,1]-=.033*np.clip((v[:,2]-1.405)/.123,0,1)
chest=np.exp(-((v[:,2]-1.235)/.18)**2)*(1-arm)
v[:,0]*=1+.088*chest
v[:,1]*=1+.155*chest
v[:,0]+=np.sign(v[:,0])*.045*arm*np.clip((.91-v[:,2])/.17,0,1)
