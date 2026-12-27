"""Buildings with their height for the map's 3D view, made from the GTADB meshes (CC BY 4.0).
Slices each mesh at several heights and keeps the footprint of every section. Only buildings whose height was measured come out.
Usage: python tools/build_buildings.py   (needs shapely)"""
import json,math,os
from concurrent.futures import ProcessPoolExecutor
from shapely.geometry import MultiLineString,MultiPoint
from shapely.ops import polygonize,unary_union
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLD,MARGIN=8192,3072
def lonlat(gx,gy):
    x,y=(gx+16384)/32,(16384-gy)/32
    return [round((x+MARGIN)/WORLD*360-180,5),round(math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+MARGIN)/WORLD)))),5)]
def footprint(points,triangles,z):
    """Horizontal cut through the mesh: the area the building covers at that height."""
    cut=[]
    for a,b,c in triangles:
        q=[]
        for i,j in((a,b),(b,c),(c,a)):
            (x0,y0,z0),(x1,y1,z1)=points[i],points[j]
            if (z0-z)*(z1-z)<0: t=(z-z0)/(z1-z0); q.append((round(x0+(x1-x0)*t,2),round(y0+(y1-y0)*t,2)))
        if len(q)==2 and q[0]!=q[1]: cut.append(q)
    if len(cut)<3: return None
    lines=unary_union(MultiLineString(cut)); hull=MultiPoint([p for l in cut for p in l]).convex_hull
    area=unary_union([p.buffer(.05) for p in polygonize(lines)]) if lines.length else None
    # An open mesh closes no polygons: the outer outline of each piece is used instead.
    if area is None or area.is_empty or area.area<hull.area*.35:
        g=lines.buffer(1.5); area=unary_union([k.convex_hull for k in getattr(g,'geoms',[g])]).buffer(-1.4)
    area=area.buffer(.4).buffer(-.4).simplify(.5)
    return area if area.area>25 else None
def building(mesh):
    _,_,v,t=mesh[:4]; points=list(zip(v[::3],v[1::3],v[2::3])); triangles=[tuple(t[k:k+3]) for k in range(0,len(t),3)]
    low,high=min(p[2] for p in points),max(p[2] for p in points); step=max(2.5,(high-low)/36); sections=[]; z=low+step/2
    while z<high:
        area=footprint(points,triangles,z)
        if area is not None:
            last=sections[-1] if sections else None
            if last and abs(last[1]-(z-step/2))<.01 and last[2].intersection(area).area>.9*last[2].union(area).area: last[1]=z+step/2
            else: sections.append([z-step/2,z+step/2,area])
        z+=step
    features=[]; lat=lonlat(*points[0][:2])[1]; k=40075016.686/(WORLD*32)*math.cos(math.radians(lat))   # game metres to map metres
    for base,top,area in sections:
        for q in getattr(area,'geoms',[area]):
            if q.area<25: continue
            rings=[[lonlat(*p) for p in r.coords] for r in [q.exterior]+[h for h in q.interiors if h.length>30]]
            features.append({'type':'Feature','properties':{'b':round((base-low)*k),'h':round((min(top,high)-low)*k)},'geometry':{'type':'Polygon','coordinates':rings}})
    return features
if __name__=='__main__':
    meshes={}
    for n in('buildings','wireframes'):
        with open(os.path.join(ROOT,'research','gtadb',n+'.json'),encoding='utf-8') as f: meshes.update((m[0],m) for m in json.load(f)['meshes'])
    with ProcessPoolExecutor(6) as pool: built=list(pool.map(building,meshes.values()))
    features=[f for b in built for f in b]; path=os.path.join(ROOT,'app','Resources','map','buildings.geojson')
    with open(path,'w',encoding='utf-8') as f: json.dump({'type':'FeatureCollection','features':features},f,separators=(',',':'))
    print(f'{sum(map(bool,built))} of {len(meshes)} buildings, {len(features)} sections, {os.path.getsize(path)/1e6:.2f} MB')
