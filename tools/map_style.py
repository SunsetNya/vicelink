"""Writes the map style (day and night) that the app and the web preview share, so that both show the same thing.
MAP/: folder with the GeoJSON files. TILES/: folder with the .pmtiles files. The app replaces both with its own paths at launch.
Usage: python -I tools/map_style.py"""
import json,os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT=os.path.join(ROOT,'app','Resources','map')
ROUTE='#35E0CB'   # the turquoise the game paints the way to your destination with
AREA='#FF6F75'
THEMES={'night':dict(sea='#09182c',building='#4a5a86',roof='#6277ab',border='#f5efe6',casing='#06262a'),
        'day':dict(sea='#1a78a8',building='#a99bcf',roof='#cbbfe6',border='#22405a',casing='#0b4a4a')}
def by_zoom(*stops): return ['interpolate',['linear'],['zoom'],*stops]
def width(*v): return ['interpolate',['exponential',1.6],['zoom'],*(x for stop in zip((4,8,11,13),v) for x in stop)]
def symbol(i,source,image,**layout): return {'id':i,'type':'symbol','source':source,'layout':{'icon-image':image,'icon-allow-overlap':True,'icon-ignore-placement':True,**layout}}
def geojson(n): return {'type':'geojson','data':f'MAP/{n}.geojson'}
def style(n):
    c=THEMES[n]; done=['boolean',['feature-state','done'],False]; empty={'type':'geojson','data':{'type':'FeatureCollection','features':[]}}; line={'line-cap':'round','line-join':'round'}
    layers=[
     {'id':'sea','type':'background','paint':{'background-color':c['sea']}},
     {'id':'tiles','type':'raster','source':'tiles','paint':{'raster-fade-duration':120,'raster-resampling':'linear'}},
     {'id':'district','type':'line','source':'districts','maxzoom':8,'paint':{'line-color':c['border'],'line-width':1.2,'line-dasharray':[3,4],'line-opacity':.35}},
     {'id':'areas','type':'fill','source':'areas','minzoom':4.8,'paint':{'fill-color':AREA,'fill-opacity':by_zoom(4.8,0,6.4,.16,8.4,.07)}},
     {'id':'areas-edge','type':'line','source':'areas','minzoom':5.6,'paint':{'line-color':AREA,'line-width':1.6,'line-dasharray':[3,2.5],'line-opacity':by_zoom(5.6,0,7,.75)}},
     {'id':'route-edge','type':'line','source':'route','layout':line,'paint':{'line-color':c['casing'],'line-width':width(4.6,8.5,15,30),'line-opacity':.8}},
     {'id':'route','type':'line','source':'route','layout':line,'paint':{'line-color':ROUTE,'line-width':width(2.8,5.5,10,22)}},
     # Only visible in the 3D view: the app switches this layer on and off.
     {'id':'buildings','type':'fill-extrusion','source':'buildings','minzoom':6.2,'layout':{'visibility':'none'},'paint':{'fill-extrusion-color':['interpolate',['linear'],['get','h'],0,c['building'],30000,c['roof']],'fill-extrusion-height':['get','h'],'fill-extrusion-base':['get','b'],'fill-extrusion-opacity':.94,'fill-extrusion-vertical-gradient':True}},
     {'id':'labels','type':'symbol','source':'labels','filter':['>=',['zoom'],['get','zoom']],'layout':{'icon-image':['get','image'],'icon-padding':6,'symbol-sort-key':['get','order']},'paint':{'icon-opacity':.92}},
     {'id':'dots','type':'circle','source':'places','maxzoom':7.2,'paint':{'circle-color':['get','color'],'circle-radius':by_zoom(3.5,1.6,7,4.6),'circle-stroke-color':'#0b1220','circle-stroke-width':by_zoom(4,.4,7,1.3),'circle-opacity':['case',done,.35,1]}},
     {**symbol('pins','places',['get','pin'],**{'icon-anchor':'bottom','icon-size':by_zoom(7.2,.72,9,1,11,1.15),'symbol-sort-key':['get','order']}),'minzoom':7.2,'paint':{'icon-opacity':['case',done,.42,1]}},
     {**symbol('seen','places','seen',**{'icon-offset':[11,-30]}),'minzoom':7.2,'paint':{'icon-opacity':['case',done,1,0]}},
     symbol('selected','selected',['get','pin'],**{'icon-anchor':'bottom','icon-size':1.5}),
     symbol('stops','stops',['get','image']),
     symbol('markers','markers',['get','image'],**{'icon-anchor':'bottom'}),
     symbol('destination','destination','destination',**{'icon-anchor':'bottom'}),
     symbol('me','me','me'),
    ]
    sources={k:empty for k in('labels','places','selected','stops','markers','destination','me','route','areas')}
    sources.update(districts=geojson('districts'),buildings=geojson('buildings'),tiles={'type':'raster','url':f'pmtiles://TILES/leonida-{n}.pmtiles','tileSize':512})
    return {'version':8,'name':f'Leonida by {n}','sources':sources,'layers':layers}
for n in THEMES:
    s=style(n); print(n,len(s['layers']),'layers')
    with open(os.path.join(OUT,f'style-{n}.json'),'w',encoding='utf-8') as f: json.dump(s,f,ensure_ascii=False,indent=1)
