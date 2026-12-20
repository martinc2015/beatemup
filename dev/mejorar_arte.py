from PIL import Image, ImageDraw, ImageFilter, ImageEnhance
import random, math
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
AS = ROOT/'ninja'/'assets'
SC = AS/'scenery'
BASE = ROOT/'evidencias'/'ninjas'/'loop'/'baselines'
BASE.mkdir(parents=True, exist_ok=True)

def bl(name):
    p = SC/name if (SC/name).exists() else AS/name
    b = BASE/name
    if not b.exists(): b.write_bytes(p.read_bytes())
    return Image.open(b).convert('RGBA'), p

def save(img,p):
    img.save(p)

def paint_coast_panorama():
    im,p = bl('coast_panorama.webp')
    w,h = im.size
    d = ImageDraw.Draw(im,'RGBA')
    # distant ships masts and harbor structures
    for i,x in enumerate([120,220,420,760,980,1180]):
        base = h-38
        d.line([(x,base),(x,base-70-i*6)], fill=(30,35,45,120), width=2)
        d.line([(x,base-60-i*6),(x+28,base-48-i*4)], fill=(30,35,45,100), width=1)
    # warm window lights
    random.seed(10)
    for i in range(60):
        x=random.randint(0,w-1); y=random.randint(int(h*0.45), int(h*0.82))
        d.rectangle([x,y,x+2,y+3], fill=(255,210,120,35))
    # haze
    haze = Image.new('RGBA',(w,h),(120,150,170,0))
    hd=ImageDraw.Draw(haze,'RGBA')
    for y in range(int(h*0.35), int(h*0.7)):
        a=int(18*(1-abs(y-h*0.52)/(h*0.2)))
        hd.line([(0,y),(w,y)], fill=(180,200,210,max(0,a)))
    im = Image.alpha_composite(im,haze)
    im = ImageEnhance.Contrast(im).enhance(1.05)
    im = ImageEnhance.Color(im).enhance(1.03)
    save(im,p)

def paint_forest_panorama():
    im,p = bl('forest_panorama.webp')
    w,h = im.size
    d = ImageDraw.Draw(im,'RGBA')
    random.seed(20)
    # extra tree silhouettes
    for i in range(18):
        x = int(i*w/18 + random.randint(-20,20))
        base=h-20
        top=base-random.randint(90,170)
        d.line([(x,base),(x,top)], fill=(18,25,18,140), width=3)
        for j in range(7):
            y=top+j*18
            dx=random.randint(20,50)
            d.line([(x,y),(x-dx,y+random.randint(-8,12))], fill=(20,30,20,110), width=2)
            d.line([(x,y),(x+dx,y+random.randint(-8,12))], fill=(20,30,20,110), width=2)
    # green fog
    fog=Image.new('RGBA',(w,h),(40,70,40,0))
    fd=ImageDraw.Draw(fog,'RGBA')
    for y in range(int(h*0.45),h):
        a=int(22*((y-h*0.45)/(h*0.55)))
        fd.line([(0,y),(w,y)], fill=(60,90,55,max(0,min(40,a))))
    im=Image.alpha_composite(im,fog)
    save(ImageEnhance.Color(im).enhance(1.05),p)

def paint_storm_panorama():
    im,p = bl('storm_panorama.webp')
    w,h = im.size
    d = ImageDraw.Draw(im,'RGBA')
    random.seed(30)
    # lightning scars / clouds
    for i in range(10):
        x=random.randint(50,w-50); y=random.randint(10,int(h*0.35))
        pts=[(x,y)]
        for k in range(6):
            x+=random.randint(-20,20); y+=random.randint(10,28)
            pts.append((x,y))
        d.line(pts, fill=(180,210,255,45), width=2)
    # rain mist
    mist=Image.new('RGBA',(w,h),(80,100,130,0))
    md=ImageDraw.Draw(mist,'RGBA')
    for y in range(int(h*0.3),h):
        a=int(18*((y-h*0.3)/(h*0.7)))
        md.line([(0,y),(w,y)], fill=(110,130,160,max(0,min(35,a))))
    im=Image.alpha_composite(im,mist)
    save(ImageEnhance.Contrast(im).enhance(1.06),p)

def paint_sanctuary_panorama():
    im,p = bl('sanctuary_panorama.webp')
    w,h = im.size
    d = ImageDraw.Draw(im,'RGBA')
    random.seed(40)
    # temple pillars / banners
    for i,x in enumerate([100,300,520,740,960,1180]):
        base=h-25
        d.rectangle([x,base-120,x+18,base], fill=(35,25,45,110))
        d.rectangle([x-6,base-126,x+24,base-118], fill=(60,45,70,120))
        d.line([(x+9,base-118),(x+9,base-70)], fill=(180,120,220,35), width=1)
    # magical sparkles
    for i in range(120):
        x=random.randint(0,w-1); y=random.randint(0,int(h*0.8))
        r=random.choice([1,1,2])
        d.ellipse([x-r,y-r,x+r,y+r], fill=(220,190,255,random.randint(20,60)))
    im=ImageEnhance.Color(im).enhance(1.04)
    save(im,p)

def paint_floor(name, tint, cracks=False, grass=False, tiles=False):
    im,p = bl(name)
    w,h=im.size
    d=ImageDraw.Draw(im,'RGBA')
    random.seed(hash(name)%10000)
    for i in range(120):
        x=random.randint(0,w-1); y=random.randint(0,h-1)
        d.line([(x,y),(x+random.randint(10,50),y+random.randint(-2,2))], fill=tint, width=1)
    if cracks:
        for i in range(25):
            x=random.randint(0,w-1); y=random.randint(int(h*0.2),h-10)
            pts=[(x,y)]
            for k in range(4):
                x+=random.randint(-10,18); y+=random.randint(4,18)
                pts.append((x,y))
            d.line(pts, fill=(40,35,45,60), width=1)
    if grass:
        for i in range(80):
            x=random.randint(0,w-1); y=random.randint(int(h*0.3),h-1)
            d.line([(x,y),(x+random.randint(-2,2),y-random.randint(6,16))], fill=(90,140,70,50), width=1)
    if tiles:
        for i in range(20):
            x=random.randint(0,w-1); y=random.randint(int(h*0.2),h-5)
            d.rectangle([x,y,x+random.randint(20,50),y+random.randint(4,10)], outline=(210,190,170,25))
    save(ImageEnhance.Contrast(im).enhance(1.04),p)

if __name__=='__main__':
    paint_coast_panorama(); paint_forest_panorama(); paint_storm_panorama(); paint_sanctuary_panorama()
    paint_floor('coast_floor.webp',(220,190,140,18),cracks=True)
    paint_floor('forest_floor.webp',(120,170,90,18),grass=True)
    paint_floor('storm_floor.webp',(140,170,210,18),cracks=True,tiles=True)
    paint_floor('sanctuary_floor.webp',(210,180,220,18),tiles=True)
    print('ok')
