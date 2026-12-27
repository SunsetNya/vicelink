"""Builds the road graph the phone uses to work out routes. Output: app/Resources/map/graph.bin
Format (little endian): 'GRF1', u32 nodes, u32 edges; nodes: f32 x, f32 y; directed edges in CSR: u32 start[n+1], then u32 target, f32 seconds and f32 metres, one array each.
Usage: python -I tools/build_road_graph.py"""
import array,collections,heapq,json,math,os,struct,sys
sys.stdout.reconfigure(encoding='utf-8')
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def source(n): return json.load(open(os.path.join(ROOT,'references','fbrito_gta6',f'public_data_{n}.json'),encoding='utf-8'))
SPEED={'highway':38,'main':25,'street':18,'minor':14}  # rough m/s
def simplify(p,tolerance):
    keep=[False]*len(p); keep[0]=keep[-1]=True; stack=[(0,len(p)-1)]
    while stack:
        a,b=stack.pop(); ax,ay=p[a]; dx,dy=p[b][0]-ax,p[b][1]-ay; L=dx*dx+dy*dy; far,at=0,-1
        for i in range(a+1,b):
            u=max(0,min(1,((p[i][0]-ax)*dx+(p[i][1]-ay)*dy)/L)) if L else 0; d=math.hypot(p[i][0]-ax-u*dx,p[i][1]-ay-u*dy)
            if d>far: far,at=d,i
        if far>tolerance: keep[at]=True; stack+=[(a,at),(at,b)]
    return [q for q,k in zip(p,keep) if k]
roads=[(simplify([tuple(q) for q in f['geometry']['coordinates']],.03),f['properties']['kind']) for f in source('roads')['features']]; roads=[r for r in roads if len(r[0])>1]

# Segments go into a grid so that loose ends can be joined to the road they touch.
CELL=2.0; grid=collections.defaultdict(list)
for i,(p,k) in enumerate(roads):
    for j in range(len(p)-1):
        (x0,y0),(x1,y1)=p[j],p[j+1]
        for gx in range(int(min(x0,x1)//CELL),int(max(x0,x1)//CELL)+1):
            for gy in range(int(min(y0,y1)//CELL),int(max(y0,y1)//CELL)+1): grid[(gx,gy)].append((i,j))
def nearest_segment(x,y,own,radius):
    best=None; tried=set()
    for a in(-1,0,1):
        for b in(-1,0,1):
            for i,j in grid.get((int(x//CELL)+a,int(y//CELL)+b),[]):
                if i==own or (i,j) in tried: continue
                tried.add((i,j)); (x0,y0),(x1,y1)=roads[i][0][j],roads[i][0][j+1]; dx,dy=x1-x0,y1-y0; L=dx*dx+dy*dy; u=max(0,min(1,((x-x0)*dx+(y-y0)*dy)/L)) if L else 0; qx,qy=x0+u*dx,y0+u*dy; d=math.hypot(qx-x,qy-y)
                if d<=radius and (best is None or d<best[0]): best=(d,i,j,u,qx,qy)
    return best
RADIUS=float(os.environ.get('RADIUS','0.55')); cuts=collections.defaultdict(list); joins=[]
for i,(p,k) in enumerate(roads):
    for end in(0,-1):
        s=nearest_segment(*p[end],i,RADIUS)
        if s: _,j,at,u,qx,qy=s; cuts[j].append((at,u,qx,qy)); joins.append((i,end,qx,qy))
ids={}; nodes=[]
def node(x,y):
    c=(round(x,2),round(y,2))
    if c not in ids: ids[c]=len(nodes); nodes.append((x,y))
    return ids[c]
edges=collections.defaultdict(dict)
def edge(a,b,kind):
    if a==b: return
    d=math.dist(nodes[a],nodes[b])*32; t=d/SPEED[kind]
    if b not in edges[a] or edges[a][b][0]>t: edges[a][b]=edges[b][a]=(t,d)
for i,(p,k) in enumerate(roads):
    todo=sorted(cuts.get(i,[])); q=[]; c=0
    for j in range(len(p)):
        q.append(p[j])
        while c<len(todo) and todo[c][0]==j: q.append(todo[c][2:]); c+=1
    n=[node(*z) for z in q]
    for a,b in zip(n,n[1:]): edge(a,b,k)
for i,end,x,y in joins: edge(node(*roads[i][0][end]),node(x,y),'street')

# Loose pieces are joined to their neighbour when they are close (covered bridges, ramps).
def components():
    owner=[-1]*len(nodes); groups=[]
    for s in range(len(nodes)):
        if owner[s]>=0: continue
        stack=[s]; owner[s]=len(groups); c=[]
        while stack:
            u=stack.pop(); c.append(u)
            for w in edges[u]:
                if owner[w]<0: owner[w]=len(groups); stack.append(w)
        groups.append(c)
    return owner,groups
owner,groups=components(); print('nodes',len(nodes),'edges',sum(len(e) for e in edges.values()),'components',len(groups),'largest',f'{max(map(len,groups))/len(nodes):.1%}')
for radius in(1.0,1.9,3.2):
    owner,groups=components(); main=max(range(len(groups)),key=lambda c:len(groups[c])); near=collections.defaultdict(list)
    for u,(x,y) in enumerate(nodes): near[(int(x//4),int(y//4))].append(u)
    for c,group in enumerate(groups):
        if c==main: continue
        best=None
        for u in group:
            for a in(-1,0,1):
                for b in(-1,0,1):
                    for w in near.get((int(nodes[u][0]//4)+a,int(nodes[u][1]//4)+b),[]):
                        if owner[w]!=c:
                            d=math.dist(nodes[u],nodes[w])
                            if d<radius and (best is None or d<best[0]): best=(d,u,w)
        if best: edge(best[1],best[2],'minor')
owner,groups=components(); groups.sort(key=len,reverse=True); print('after joining: components',len(groups),'largest',f'{len(groups[0])/len(nodes):.1%}','next',[(len(c),tuple(round(z) for z in nodes[c[0]])) for c in groups[1:8]])

# Only the largest component is written.
used=sorted(groups[0]); index={u:i for i,u in enumerate(used)}
start=array.array('I',[0]); target=array.array('I'); seconds=array.array('f'); metres=array.array('f')
for u in used:
    for w,(t,d) in edges[u].items(): target.append(index[w]); seconds.append(t); metres.append(d)
    start.append(len(target))
path=os.path.join(ROOT,'app','Resources','map','graph.bin')
with open(path,'wb') as f:
    f.write(b'GRF1'+struct.pack('<II',len(used),len(target)))
    for z in(array.array('f',[c for u in used for c in nodes[u]]),start,target,seconds,metres): f.write(z.tobytes())
print('graph.bin',f'{os.path.getsize(path)/1e6:.2f} MB')

# A few known drives, to see at a glance that the times make sense.
def route(a,b):
    na,nb=(min(range(len(used)),key=lambda i:math.dist(nodes[used[i]],p)) for p in(a,b)); cost={na:0}; back={}; queue=[(0,na)]
    while queue:
        d,u=heapq.heappop(queue)
        if u==nb: break
        if d>cost[u]: continue
        for e in range(start[u],start[u+1]):
            w=target[e]; z=d+seconds[e]
            if z<cost.get(w,1e18): cost[w]=z; back[w]=(u,metres[e]); heapq.heappush(queue,(z,w))
    if nb not in cost: return None
    u=nb; total=0; points=[nodes[used[u]]]
    while u!=na: u,m=back[u]; total+=m; points.append(nodes[used[u]])
    return cost[nb],total,points
towns={l['name']:(l['x'],l['y']) for l in source('labels')}; tests=[]
for a,b in(('Vice Beach','Key Lento'),('Vice City','Port Gellhorn'),('Vice Beach','Vice City'),('Hamlet','Ambrosia')):
    if a in towns and b in towns:
        r=route(towns[a],towns[b]); straight=math.dist(towns[a],towns[b])*32; tests.append(r[2] if r else [])
        print(a,'->',b,f'{r[0]/60:.1f} min, {r[1]/1000:.1f} km (straight line {straight/1000:.1f} km, x{r[1]/straight:.2f})' if r else 'NO ROUTE')
with open(os.path.join(ROOT,'research','test_routes.json'),'w') as f: json.dump(tests,f)
