"""Finds places on the map. Usage:
  python -I tools/find_place.py "ocean view" [--kind food] [--n 15]
  python -I tools/find_place.py --near 571.2,480.1 [--kind easteregg]
  python -I tools/find_place.py --game 896,6336      (game coordinates in metres -> map units and what is nearby)
  python -I tools/find_place.py --id easter-egg-012
  python -I tools/find_place.py --kinds
Names, types and descriptions can be searched in English or Spanish."""
import argparse,json,math,os,sys,unicodedata
DATA=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'app','Resources','data')
def load(n): return json.load(open(os.path.join(DATA,n+'.json'),encoding='utf-8'))
def plain(s): return ''.join(c for c in unicodedata.normalize('NFD',s.lower()) if unicodedata.category(c)!='Mn')
sys.stdout.reconfigure(encoding='utf-8')
a=argparse.ArgumentParser(); a.add_argument('text',nargs='?'); a.add_argument('--kind'); a.add_argument('--near'); a.add_argument('--game'); a.add_argument('--id'); a.add_argument('--kinds',action='store_true'); a.add_argument('--n',type=int,default=15); o=a.parse_args()
places=load('places.en'); spanish={l['id']:l for l in load('places.es')}
def area(l): return ', '.join(filter(None,(l.get('b'),l.get('z'))))
def matches(l,words):
    text=plain(' '.join([l['id'],area(l)]+[v.get(k) or '' for v in(l,spanish[l['id']]) for k in('n','t','d')])); return all(w in text for w in words)
def show(l,d=None):
    print(f"{l['id']} | {l['k']} | {l['n']} | {l.get('t','')} | x={l['x']} y={l['y']} (game {round(l['x']*32-16384)},{round(16384-l['y']*32)}) | {area(l)}"+(f' | {d*32:.0f} m away' if d is not None else '')+(f"\n      {l['d']}" if l.get('d') else ''))
if o.kinds:
    for k in load('categories.en'): print(k['k'],'|',k['n'],'|',sum(l['k']==k['k'] for l in places))
elif o.id:
    for l in places:
        if l['id']==o.id: show(l)
else:
    at=None; found=[l for l in places if not o.kind or l['k']==o.kind]
    if o.game: gx,gy=map(float,o.game.split(',')); at=((gx+16384)/32,(16384-gy)/32); print(f'map units: x={at[0]:.2f} y={at[1]:.2f}')
    if o.near: at=tuple(map(float,o.near.split(',')))
    if o.text: words=plain(o.text).split(); found=[l for l in found if matches(l,words)]
    def distance(l): return math.hypot(l['x']-at[0],l['y']-at[1]) if at else None
    if at: found.sort(key=distance)
    print(len(found),'results')
    for l in found[:o.n]: show(l,distance(l))
