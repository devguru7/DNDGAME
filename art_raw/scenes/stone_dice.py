"""Rasterize original polyhedra with discrete mineral tones and hard-edged sparks."""

from itertools import combinations, product
from math import atan2, cos, pi, sin, sqrt

from PIL import Image, ImageDraw

from interface_gallery import floor, sheet, show, timed
from tools.sprites import NEAREST, PREVIEW, read_ready, write_ready

INK="#14121c"
IVORY="#f0ece0"
GOLD="#f0c850"
BRASS="#b98a54"
MATERIALS={
    "d20":("#16324f","#2c5f8a","#50a0e6","#aadceb"),
    "d20_foe":("#4a2c22","#7a1f2b","#c4463e","#e8823a"),
    "d4":("#5a2f7a","#8a8f9c","#d278dc","#f0ece0"),
    "d6":("#4a2c22","#855c38","#b98a54","#e8c08a"),
    "d8":("#26242e","#5b6070","#8a8f9c","#c3c7cf"),
    "d10":("#26242e","#2f5d3a","#5ac878","#aadceb"),
    "d12":("#855c38","#b98a54","#e8c08a","#f4d7b0"),
}


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))


def cross(a,b):
    x,y,z=a
    u,v,w=b
    return y*w-z*v,z*u-x*w,x*v-y*u


def unit(point):
    length=sqrt(dot(point,point))
    return tuple(x/length for x in point)


def mean(points):
    return tuple(sum(numbers)/len(numbers) for numbers in zip(*points))


def hull(points):
    """Collect supporting planes, then order the corners of each polygon."""
    faces={}
    for i,j,k in combinations(range(len(points)),3):
        normal=cross(sub(points[j],points[i]),sub(points[k],points[i]))
        if dot(normal,normal)<1e-7:
            continue
        normal=unit(normal)
        offsets=[dot(normal,sub(p,points[i])) for p in points]
        if min(offsets)<-1e-5 and max(offsets)>1e-5:
            continue
        if max(offsets)>1e-5:
            normal=tuple(-x for x in normal)
        indices=tuple(i for i,dist in enumerate(offsets) if abs(dist)<1e-5)
        if indices in faces:
            continue
        center=mean([points[x] for x in indices])
        u=unit(sub(points[indices[0]],center))
        v=cross(normal,u)
        order=sorted(indices,key=lambda idx:atan2(dot(sub(points[idx],center),v),
                                                   dot(sub(points[idx],center),u)))
        faces[indices]=(order,normal)
    return tuple(faces.values())


def solids():
    phi=(1+sqrt(5))/2
    ico=list(dict.fromkeys(p for a,b in product((-1,1),repeat=2)
                          for p in ((0,a,b*phi),(b*phi,0,a),(a,b*phi,0))))
    dual=[unit(mean([ico[i] for i in ids])) for ids,_ in hull(ico)]
    ring_height=(1-cos(pi/5))/(1+cos(pi/5))
    trap=[(cos(i*pi/5),sin(i*pi/5),(-1)**i*ring_height) for i in range(10)]
    trap.extend([(0,0,1.0),(0,0,-1.0)])
    shapes={
        "d4":[(1,1,1),(-1,-1,1),(-1,1,-1),(1,-1,-1)],
        "d6":list(product((-1,1),repeat=3)),
        "d8":[p for a in (-1,1) for p in ((a,0,0),(0,a,0),(0,0,a))],
        "d10":trap,"d12":dual,"d20":ico,
    }
    for name,vertices in shapes.items():
        scale=max(sqrt(dot(p,p)) for p in vertices)
        points=[tuple(x/scale for x in p) for p in vertices]
        faces=hull(points)
        assert len(faces)==int(name[1:]),(name,len(faces))
        yield name,(points,faces)


def rotate(p,ax,ay,az):
    x,y,z=p
    y,z=cos(ax)*y-sin(ax)*z,sin(ax)*y+cos(ax)*z
    x,z=cos(ay)*x+sin(ay)*z,-sin(ay)*x+cos(ay)*z
    return cos(az)*x-sin(az)*y,sin(az)*x+cos(az)*y,z


def raster(mesh,material,index=0,count=1):
    points,faces=mesh
    _,front=faces[0]
    up=(0,1,0) if abs(front[1])<.87 else (1,0,0)
    u=unit(cross(up,front))
    v=cross(front,u)
    progress=index/(count-1) if count>1 else 1
    wobble=1-progress
    kind=len(faces)
    rest_x,rest_y={4:(.55,.70),6:(.45,.54)}.get(kind,(.38,.35))
    angles=(rest_x+wobble*4.9,rest_y+wobble*7.4,.17+wobble*5.4)
    bounce=(0,4,6,5,2,1,4,3,0,0)
    lift=bounce[round(progress*9)] if count>1 else 0
    x=24+round(-5*wobble)
    y=25-lift
    scale=15

    def transformed(p):
        return rotate((dot(p,u),dot(p,v),dot(p,front)),*angles)

    pts=[transformed(p) for p in points]
    coords=[(round(x+a*scale/(1-.10*c)),round(y-b*scale/(1-.10*c))) for a,b,c in pts]
    surfaces=[]
    for ids,normal in faces:
        cam=transformed(normal)
        if cam[2]>.01:
            surfaces.append((mean([pts[i] for i in ids])[2],ids,cam))
    im=Image.new("RGBA",(48,48))
    d=ImageDraw.Draw(im)
    d.ellipse((x-12+lift//3,39,x+12-lift//3,43),fill="#26242e")
    d.line((x-8,41,x+8,41),fill=INK)
    shadow,mid,bright,rim=material
    light=unit((-.60,.69,.64))
    visible=sorted(surfaces)
    for _,ids,normal in visible:
        face=[coords[i] for i in ids]
        lights=dot(normal,light)
        if kind in (4,6) and len(visible)>1 and normal[2]>.80:
            tone=mid
        else:
            tone=bright if lights>.58 else mid if lights>.04 else shadow
        d.polygon(face,fill=tone,outline=INK)
        for m,(a,b) in enumerate(zip(face,face[1:]+face[:1])):
            if abs(a[0]-b[0])+abs(a[1]-b[1])<5:
                continue
            adjacent=pts[ids[m]][2]+pts[ids[(m+1)%len(ids)]][2]
            if (a[1]+b[1])/2<y+8 and (lights>.03 or adjacent>.9):
                cut=tuple(round(a[k]*.72+b[k]*.28) for k in range(2))
                till=tuple(round(a[k]*.23+b[k]*.77) for k in range(2))
                side_glint=rim if lights>.42 else bright if kind in (4,6) else mid
                d.line((cut,till),fill=side_glint)
                if m%2 and lights>.46:
                    d.point(till,fill=IVORY)
        if kind in (4,6) and len(visible)>1:
            c=mean(face)
            top=min(face,key=lambda p:p[1])
            for fraction in (.64,.72):
                scuff=tuple(round(c[k]*fraction+top[k]*(1-fraction)) for k in range(2))
                d.point(scuff,fill=rim if lights>.3 else mid)
        if lights>.23:
            c=mean(face)
            t=face[0]
            for f in (.53,.62):
                at=tuple(round(c[k]*f+t[k]*(1-f)) for k in range(2))
                d.point(at,fill=mid if tone==bright else shadow)
    return im


def critical(frame,i,failed=False):
    im=frame.copy()
    d=ImageDraw.Draw(im)
    if failed:
        crack=[(20,13),(23,18),(21,22),(26,26),(24,32),(29,36)]
        d.line(crack[:min(6,i+3)],fill=INK,width=2)
        d.line([(23,18),(27,17),(30,13)],fill=INK)
        if i<=3:
            d.point((24,22),fill="#e8823a" if i==1 else BRASS)
        for j in range(max(0,i-2)):
            x,y=16+((j*7+i*3)%19),29+((i+j*4)%9)
            if im.getpixel((x,y))[3]:
                d.point((x,y),fill="#3a3a4a")
        if i>=4:
            for x in range(14,34):
                for y in range(12,37):
                    pixel=im.getpixel((x,y))
                    if pixel[3] and (x+2*y)%6<i-3 and pixel[:3]!=tuple(bytes.fromhex(INK[1:])):
                        d.point((x,y),fill="#3a3a4a")
    else:
        count=(6,11,13,11,8,6,4,2)[i]
        for j in range(count):
            a=2*pi*j/13
            r=(8+i*2)+(j%4)*2
            x,y=round(24+r*cos(a)),round(23+r*sin(a))
            if not (2<x<45 and 2<y<44):
                continue
            tone=IVORY if i<3 and j%3==0 else GOLD if i<5 else BRASS
            d.line((x,y,round(x+(2 if i<4 else 0)*cos(a)),round(y+(2 if i<4 else 0)*sin(a))),fill=tone)
            if i in (1,2) and j%4==0:
                d.line((x-1,y,x+1,y),fill=IVORY)
                d.line((x,y-1,x,y+1),fill=IVORY)
        if i<3:
            d.arc((9+i*2,9,37-i,34),210,320,fill=IVORY if i==1 else GOLD,width=1+i%2)
    return im


DIGITS=(
    "0110 1001 1001 1001 1001 1001 0110","0010 0110 0010 0010 0010 0010 0111",
    "0110 1001 0001 0010 0100 1000 1111","1110 0001 0001 0110 0001 0001 1110",
    "0010 0110 1010 1010 1111 0010 0010","1111 1000 1000 1110 0001 0001 1110",
    "0110 1000 1000 1110 1001 1001 0110","1111 0001 0010 0010 0100 0100 0100",
    "0110 1001 1001 0110 1001 1001 0110","0110 1001 1001 0111 0001 0001 0110",
    "0000 0000 0010 0111 0010 0000 0000","0000 0000 0000 1111 0000 0000 0000",
)


def digits():
    for glyph in DIGITS:
        im=Image.new("RGBA",(8,12))
        d=ImageDraw.Draw(im)
        pixels=[(x+2,y+2) for y,line in enumerate(glyph.split()) for x,bit in enumerate(line) if bit=="1"]
        for x,y in pixels:
            d.rectangle((x-1,y-1,x+1,y+1),fill=INK)
        for point in pixels:
            d.point(point,fill=IVORY)
        yield im


def main():
    meshes=dict(solids())
    table=[]
    small_rolls=[]
    for name,material in MATERIALS.items():
        base=name.removesuffix("_foe")
        foe="_foe" if name.endswith("_foe") else ""
        mesh=meshes[base]
        face=raster(mesh,material)
        write_ready(f"dice/{base}_face{foe}.png",[face])
        count=10 if base=="d20" else 6
        roll=[raster(mesh,material,i,count) for i in range(count)]
        ms=[52,44,42,46,55,58,62,72,88,125] if count==10 else [52,45,46,59,76,120]
        timed(f"dice/{base}_roll{foe}.png",roll,ms,write_ready)
        table.extend(((f"{base}{foe}",face.resize((96,96),NEAREST)),
                      (f"{base} roll{foe}",roll[1 if base in ("d4","d6") else 2].resize((96,96),NEAREST))))
        if base!="d20":
            small_rolls.append(roll+[face])
        else:
            for name,failed in (("crit",False),("fail",True)):
                frames=[critical(face,i,failed) for i in range(8)]
                fx_ms=[45,55,60,68,74,75,80,95]
                timed(f"dice/{base}_{name}{foe}.png",frames,fx_ms,write_ready)
                show(roll+frames,ms+fx_ms,f"i3_{name}{foe}",hero="fighter")
                table.append((f"{name}{foe}",frames[2].resize((96,96),NEAREST)))
    scene=floor((310,81))
    scene.alpha_composite(read_ready("heroes/fighter.png")[0][0],(7,26))
    gallery=[]
    for index in range(7):
        frame=scene.copy()
        for column,roll in enumerate(small_rolls):
            frame.alpha_composite(roll[index],(43+52*column,13))
        gallery.append(frame.resize((620,162),NEAREST))
    gallery[0].save(PREVIEW/"i3_small_rolls.gif",save_all=True,append_images=gallery[1:],
                    duration=[52,45,46,59,76,120,500],loop=0,disposal=2)
    glyphs=list(digits())
    write_ready("dice/digits.png",glyphs)
    numbers=Image.new("RGBA",(96,12))
    for i,glyph in enumerate(glyphs):
        numbers.alpha_composite(glyph,(i*8,0))
    table.append(("Цифры урона",numbers))
    sheet(table,"i3_dice","Костяные и каменные кубики",4,(136,119))


if __name__=="__main__":
    main()
