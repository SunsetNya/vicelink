"""Prepares the README images from the test pictures: rounded corners, a border and a small size.
Usage: python -I tools/readme_images.py out/tests   (needs Pillow)"""
import glob,os,sys
from PIL import Image,ImageDraw
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT=os.path.join(ROOT,'docs','img')
WIDTH,BORDER,SCALE=540,10,3   # the corners are drawn three times larger and then shrunk, so they come out smooth
PICTURES={'today':'today-1','map':'map-4-snapped','map-3d':'map-6-3d','goals':'goals-1','trophy':'trophy-1','mysteries':'mysteries-1','plan':'plan','companion':'guide-step'}
def mask(size,inset,radius):
    m=Image.new('L',(size[0]*SCALE,size[1]*SCALE),0)
    ImageDraw.Draw(m).rounded_rectangle((inset*SCALE,inset*SCALE,(size[0]-inset)*SCALE-1,(size[1]-inset)*SCALE-1),radius=radius*SCALE,fill=255)
    return m.resize(size,Image.LANCZOS)
found={os.path.basename(p)[:-4]:p for p in glob.glob(os.path.join(sys.argv[1],'**','*.png'),recursive=True)}
for name,picture in PICTURES.items():
    if picture not in found: print('missing',picture); continue
    photo=Image.open(found[picture]).convert('RGB'); height=round(photo.height*WIDTH/photo.width); size=(WIDTH+2*BORDER,height+2*BORDER)
    frame=Image.new('RGBA',size,(0,0,0,0)); frame.paste((30,36,48,255),(0,0),mask(size,0,84))
    screen=Image.new('RGBA',size,(0,0,0,0)); screen.paste(photo.resize((WIDTH,height),Image.LANCZOS),(BORDER,BORDER)); frame.paste(screen,(0,0),mask(size,BORDER,74))
    path=os.path.join(OUT,name+'.webp'); frame.save(path,quality=86,method=6); print(name,size,os.path.getsize(path)//1024,'KB')
