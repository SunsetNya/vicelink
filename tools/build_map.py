"""Builds the vector map (GeoJSON in lon/lat, same projection as the tiles) and the app's places in English and Spanish.
Usage: python -I tools/build_map.py"""
import collections,csv,json,math,os,re,sys
sys.stdout.reconfigure(encoding='utf-8')
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT=os.path.join(ROOT,'app','Resources')
SOURCE=os.path.join(ROOT,'references','fbrito_gta6'); LISTING=os.path.join(ROOT,'references','clientswebynite-blip_gta6-leonida-data','data','map','places.csv')
def source(n): return json.load(open(os.path.join(SOURCE,f'public_data_{n}.json'),encoding='utf-8'))
WORLD,MARGIN=8192,3072
def lonlat(x,y): return [round((x+MARGIN)/WORLD*360-180,6),round(math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+MARGIN)/WORLD)))),6)]
def map_units(gx,gy): return (gx+16384)/32,(16384-gy)/32   # from game metres

# --- vector map
def simplify(p,tolerance):
    """Iterative Douglas-Peucker, in map units."""
    if len(p)<3: return p
    keep=[False]*len(p); keep[0]=keep[-1]=True; stack=[(0,len(p)-1)]
    while stack:
        a,b=stack.pop(); ax,ay=p[a]; bx,by=p[b]; dx,dy=bx-ax,by-ay; L=dx*dx+dy*dy; far,at=0,-1
        for i in range(a+1,b):
            px,py=p[i]
            if L==0: d=math.hypot(px-ax,py-ay)
            else:
                u=max(0,min(1,((px-ax)*dx+(py-ay)*dy)/L)); d=math.hypot(px-ax-u*dx,py-ay-u*dy)
            if d>far: far,at=d,i
        if far>tolerance: keep[at]=True; stack+=[(a,at),(at,b)]
    return [q for q,k in zip(p,keep) if k]
def ring(r,tolerance):
    s=simplify(r,tolerance) if len(r)>8 else r
    if len(s)<4: s=r
    return [lonlat(*q) for q in s]
def line(f,tolerance,/,**props): return feature('LineString',[lonlat(*q) for q in simplify(f['geometry']['coordinates'],tolerance)],**props)
def feature(shape,coordinates,/,**props): return {'type':'Feature','properties':props,'geometry':{'type':shape,'coordinates':coordinates}}
def save(n,features):
    p=os.path.join(OUT,'map',n+'.geojson')
    with open(p,'w',encoding='utf-8') as f: json.dump({'type':'FeatureCollection','features':features},f,separators=(',',':'))
    print(f'{n}: {len(features)} features, {os.path.getsize(p)/1e6:.2f} MB')
save('land',[feature('Polygon',[ring(r,.02) for r in rings]) for rings in source('land')])
save('ground',[feature(f['geometry']['type'],[ring(r,.015) for r in f['geometry']['coordinates']],layer=f['properties']['layer']) for f in source('surface')['features']])
save('roads',[line(f,.012,kind=f['properties']['kind']) for f in source('roads')['features']]+[line(f,.015,kind='rail') for f in source('rails')['features']])
districts=source('districts'); save('districts',[feature('MultiPolygon',[[ring(r,.05)] for r in d['rings']],name=d['name']) for d in districts])
named=source('labels'); known={l['name'] for l in named}
labels=[feature('Point',lonlat(l['x'],l['y']),name=l['name'],variant='district') for l in named]+[feature('Point',lonlat(r['x'],r['y']),name=r['ref'],variant='shield',kind=r['kind']) for r in source('routes')]
gtadb=json.load(open(os.path.join(ROOT,'research','gtadb','place_labels.json'),encoding='utf-8'))['labels']
for l in gtadb:
    # GTADB calls 'district' what is really a neighborhood here: 'district' is kept for the ten big ones, which get the largest lettering.
    if l['name'] not in known: labels.append(feature('Point',lonlat(*map_units(*l['point'])),name=l['name'],variant='neighborhood' if l['kind']=='district' else l['kind'],zoom=l['minZoom']))
save('labels',labels); print(collections.Counter(l['kind'] for l in gtadb))

# --- which district and neighborhood a point is in
def inside(x,y,r):
    c=False; j=len(r)-1
    for i in range(len(r)):
        xi,yi=r[i]; xj,yj=r[j]
        if (yi>y)!=(yj>y) and x<(xj-xi)*(y-yi)/(yj-yi)+xi: c=not c
        j=i
    return c
boxes=[(d['name'],[(min(p[0] for p in r),min(p[1] for p in r),max(p[0] for p in r),max(p[1] for p in r),r) for r in d['rings']]) for d in districts]
def district(x,y):
    for n,rings in boxes:
        if any(a<=x<=c and b<=y<=d and inside(x,y,r) for a,b,c,d,r in rings): return n
neighborhoods=[(l['name'],*map_units(*l['point']),l['kind']) for l in gtadb if l['kind']!='ocean']
def area(x,y):
    d=district(x,y); n=min(neighborhoods,key=lambda b:math.hypot(b[1]-x,b[2]-y)*(1 if b[3] in('neighborhood','district','locality','municipality','area') else 1.6))
    return d,(n[0] if math.hypot(n[1]-x,n[2]-y)<28 and n[0]!=d else None)

# --- cross-check against a second, independent listing
listing=list(csv.DictReader(open(LISTING,encoding='utf-8-sig'))); category_names={r['category']:r['categoryName'] for r in listing}
second=collections.defaultdict(list)
for r in listing:
    if r['source']=='gtavimap' and r['verification']=='game_files': x,y=map_units(float(r['x']),float(r['y'])); second[(int(x)//4,int(y)//4)].append((x,y,r['category'],r['categoryName']))
def nearby(x,y): return [(math.hypot(u[0]-x,u[1]-y),*u[2:]) for a in(-1,0,1) for b in(-1,0,1) for u in second.get((int(x)//4+a,int(y)//4+b),[])]
WORDS={'flamingo':'flamingo','scoop':'SCOOP','stunt':'Stunt','meteorite':'Meteorite','streetart':'Ahol','doubloon':'Doubloon','hoop':'Basketball','fishing':'Fishing','safe':'Safes','towatm':'Towable','waink':'WAiNK','bridge':'bridges','knife':'Knife','basejump':'BASE','bookswap':'Book swaps','mural':'1010','watch':'watches','magazine':'agazines','meditation':'Meditation','underwater':'Underwater','treasure':'dive sites','range':'Shooting','drone':'drone','race':'Race','arcade':'Arcade|Pool|Mini golf','smash':'Jewelry|Pawn','store':'Convenience|Liquor|Fast food','bank':'Banks','payday':'Payday','gang':'Illegal|compounds','vehicle':'Standout','event':'Random','transport':'Bus|Train|Ferry','fence':"Pay 'n'|Pawn|Contacts",'food':'Bars|Cafes|Street food|Fast','shop':'ATM|EV|Gas|Gun|Hair|Electronics|Tattoo|Liquor|Convenience|car washes|Mod shops','card':'|'.join(re.escape(n) for c,n in category_names.items() if c.startswith('cards-'))}
def confirmed(kind,x,y,radius=1.6): return kind in WORDS and any(d<radius and re.search(WORDS[kind],name) for d,_,name in nearby(x,y))
spanish=source('l10n-es'); locations=source('locations'); places=source('places')
pairs=collections.defaultdict(collections.Counter); total=collections.Counter(l['kind'] for l in locations)
for l in locations:
    near=min(nearby(l['x'],l['y']),key=lambda n:n[0],default=None)
    if near and near[0]*32<30: pairs[l['kind']][near[2]]+=1
print('\ncross-check with the second listing (less than 30 m apart):')
for k,v in pairs.items(): print(f'  {k:11} {total[k]:5} -> {v.most_common(4)}')

# --- places and categories, one file per language
# A few places reach us in Spanish only.
FIXES={'en':{'hidden-package-250':{'d':'Yellow box with weed'},'meteorite-300':{'n':'Mount Kalaga Meteorite','d':'Behind a chair'},'meteorite-306':{'n':'Saint Attaway Islands','d':'Near the water, on the sand'}},'es':{'meteorite-300':{'n':'Meteorito de Mount Kalaga'}}}
def place(l,lang):
    es=lang=='es'; name=spanish['names'].get(l['name'],l['name']) if es else l['name']; english=l.get('description'); own=spanish['items'].get(l['id'],{}).get('d') if es else english
    lo,la=lonlat(l['x'],l['y']); d,n=areas[l['id']]; o={'id':l['id'],'k':l['kind'],'x':l['x'],'y':l['y'],'lo':lo,'la':la,'n':name}
    if name!=l['name']: o['no']=l['name']
    if l.get('type'): o['t']=spanish['types'].get(l['type'],l['type']) if es else l['type']; o['ty']=l['type']
    if own: o['d']=own
    elif english: o['d']=english; o['ing']=1   # still untranslated
    if l.get('screenshot'): o['f']=l['screenshot']
    if d: o['z']=d
    if n: o['b']=n
    if l.get('edition'): o['ue']=1
    if l.get('real_life'): o['r']=l['real_life']
    if l.get('areas'): o['ar']=l['areas']
    if l['id'] in checked: o['c']=1
    o.update(FIXES[lang].get(l['id'],{}))
    return o
def write(n,data,**style):
    p=os.path.join(OUT,'data',n+'.json')
    with open(p,'w',encoding='utf-8') as f: json.dump(data,f,ensure_ascii=False,**style)
    return os.path.getsize(p)/1e6
every=locations+[p for p in places if not p.get('same_as')]
areas={l['id']:area(l['x'],l['y']) for l in every}; checked={l['id']:l['kind'] for l in every if confirmed(l['kind'],l['x'],l['y'])}; count=collections.Counter(checked.values()); print()
for lang in('en','es'):
    P=[place(l,lang) for l in every]; size=write('places.'+lang,P,separators=(',',':'))
    print(f"places.{lang}: {len(P)}, {size:.2f} MB; cross-checked {len(checked)}; untranslated {sum('ing' in o for o in P)}; with a photo {sum('f' in o for o in P)}; with an area {sum('b' in o or 'z' in o for o in P)}")
    # The group stays in English in both files: the app tells groups apart by it.
    write('categories.'+lang,[{'k':k['key'],'n':spanish['kinds'].get(k['key'],k['name']) if lang=='es' else k['name'],'g':k['group'],'color':k['colour'],'completion':bool(k.get('completion'))} for k in source('categories')['kinds']],indent=1)
print({k:f'{count[k]}/{total[k]}' for k in('flamingo','card','waink','stunt','hoop','bridge','knife','basejump','safe','underwater','meditation','magazine','vehicle')})
