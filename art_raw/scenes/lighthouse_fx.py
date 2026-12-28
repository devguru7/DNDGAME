"""Opaque pixel silhouettes for combat sparks, magic, body auras and the shore."""

import argparse
from math import cos, pi, sin
from random import Random

from PIL import Image, ImageDraw

from interface_gallery import sheet, show, timed
from tools.sprites import (
    FX_BODY, FX_ELEMENTS, FX_GROUND, FX_STRIKES, FX_WORLD, NEAREST, spec, write_ready,
)

INK="#14121c"
IVORY="#f0ece0"
SLATE="#3a3a4a"
SMOKE="#5b6070"
SILVER="#8a8f9c"
LEATHER="#855c38"
BRASS="#b98a54"
GOLD="#f0c850"
PALETTE={
    "fire":("#7a1f2b","#c4463e","#e8823a",GOLD),
    "cold":("#16324f","#2c5f8a","#50a0e6","#aadceb"),
    "lightning":("#2c5f8a","#50a0e6","#aadceb",IVORY),
    "thunder":(SLATE,SMOKE,SILVER,"#c3c7cf"),
    "radiant":(LEATHER,BRASS,GOLD,IVORY),
    "necrotic":(SLATE,"#5a2f7a","#d278dc","#c3c7cf"),
    "poison":(SLATE,"#2f5d3a","#5ac878","#f0c850"),
    "acid":("#2f5d3a","#5ac878",GOLD,IVORY),
    "force":("#16324f","#2c5f8a","#50a0e6",IVORY),
    "psychic":("#5a2f7a","#c4463e","#d278dc",IVORY),
    "steel":(SLATE,SMOKE,"#c3c7cf",IVORY),
    "wood":("#4a2c22",LEATHER,BRASS,"#e8c08a"),
}


def point(cx,cy,r,angle,aspect=1):
    return round(cx+r*cos(angle)),round(cy+r*sin(angle)*aspect)


def diamond(d,x,y,r,color,width=1):
    d.polygon([(x-r*width,y),(x,y-r),(x+r*width,y),(x,y+r)],fill=color)


def cross(d,x,y,r,color):
    d.line((x-r,y,x+r,y),fill=color)
    d.line((x,y-r,x,y+r),fill=color)


def box(x,y,r,s=None):
    s=r if s is None else s
    return (x-r,y-s,x+r,y+s)


def segmented_ring(d,cx,cy,r,aspect,gaps,color,width=1,offset=0):
    for start,end in gaps:
        points=[point(cx,cy,r,offset+(start+(end-start)*k/12)*pi,aspect) for k in range(13)]
        d.line(points,fill=color,width=width)


def star(d,x,y,r,outer,inner,rays=4,rotation=0):
    points=[]
    for i in range(rays*2):
        angle=rotation+pi*i/rays
        points.append(point(x,y,r if i%2==0 else max(1,r//4),angle))
    d.polygon(points,fill=outer)
    if r>2:
        cross(d,x,y,max(1,r//3),inner)


def grains(d,cx,cy,r,step,colors,seed,n,aspect=1):
    rng=Random(seed)
    for i in range(n):
        angle=2*pi*i/n+rng.uniform(-.16,.16)
        distance=r*rng.uniform(.56,1.13)
        x,y=point(cx,cy,distance,angle,aspect)
        tone=colors[-1] if i%4==0 and step<3 else colors[-2] if step<4 else colors[1]
        if step<3 and i%3==0:
            d.line(((x,y),point(cx,cy,distance+max(1,r//8),angle,aspect)),fill=tone)
        else:
            d.point((x,y),fill=tone)


def strike(name,step):
    im=Image.new("RGBA",(32,32))
    d=ImageDraw.Draw(im)
    palette=PALETTE[{"heavy_hit":"fire","crit":"radiant","block":"force","parry":"radiant",
                     "wood_hit":"wood"}.get(name,"steel")]
    dark,mid,bright,white=palette
    center=16
    r=(6,10,12,12,12,10)[step]
    if name in ("block","parry"):
        arcs=((-0.42,.40),(.60,1.36),(1.53,1.63))
        if step<4:
            segmented_ring(d,center,16,r,.83,arcs,mid,3 if step<2 else 1)
            segmented_ring(d,center,16,r-1,.83,arcs,white if step<3 else bright)
        if name=="parry" and step<3:
            star(d,18,15,min(r,8),bright,white,4,pi/4)
            cross(d,18,15,5,IVORY)
        elif step<4:
            d.line([(13,10),(18,12),(19,16),(16,20),(13,18)],fill=bright)
    elif name=="miss":
        shift=step*2
        for j in range(3):
            x=4+shift+j
            y=23-j*5
            if step<4:
                d.line([(x,y),(x+4,y-2),(x+11,y-6)],fill=bright if j==1 else mid)
            else:
                d.point((x+8,y-4),fill=mid)
        return im
    elif name in ("heavy_hit","wood_hit"):
        if step<3:
            for i in range(5):
                x=9+i*3
                y=15+(i+step)%3
                d.polygon([(x-3,y+4),(x-1,y-1),(x+1,y-4),(x+2,y+1),(x+4,y+4)],fill=mid)
                d.line((x-1,y-1,x+1,y-4),fill=bright)
            d.line((11,18,21,18),fill=white)
        if name=="wood_hit":
            for j in range(max(2,7-step)):
                x,y=point(16,15,r,pi*(1.1+j*.24),.65)
                d.line((x-1,y+2,x+1,y-1),fill=bright if j%2==0 else mid)
    elif name=="arrow_hit":
        if step<4:
            d.line((8,19,16,15),fill=dark,width=3)
            d.polygon([(12,13),(21,12),(16,18),(16,15)],fill=white)
            if step<2:
                cross(d,21,12,3,bright)
    else:
        if step<4:
            star(d,16,15,r if name=="crit" else r-1,bright,white,5 if name=="crit" else 4,pi/6)
        if name=="crit" and step<3:
            star(d,16,15,r-2,white,IVORY,4,0)
            cross(d,16,15,4,white)
    grains(d,16,15,r,step,palette,len(name)*267, max(3,(9 if name=="parry" else 7)-step),.76)
    return im


def fire_shape(d,cx,cy,r,step,tone,seed=0):
    dark,mid,bright,white=tone
    rng=Random(seed)
    for i in range(max(4,10-step)):
        a=2*pi*i/10+step*.15
        distance=r*rng.uniform(.20,.72)
        x,y=point(cx,cy,distance,a,.8)
        w=max(1,round(r*(.35-.018*step)*rng.uniform(.52,1.1)))
        if step>3:
            if i%2==0:
                d.arc(box(x,y,w,max(1,w//2)),175,340,fill=mid)
            else:
                d.point((x,y),fill=bright if i%3==0 else dark)
            continue
        d.ellipse(box(x,y,w,max(1,w-1)),fill=dark)
        d.polygon([(x-w,y+1),(x-1,y-w),(x+1,y-w-2),(x+2,y-1),
                   (x+w,y),(x+w-1,y+2),(x,y+w)],fill=mid)
        d.line([(x-w+1,y),(x-1,y-w+1),(x+1,y-2)],fill=bright,width=2 if r>10 else 1)
        if i%3==0:
            d.line((x,y,x+max(1,w//2),y-w//2),fill=white)
    if step<3:
        star(d,cx,cy,max(2,r//4),bright,white,4,pi/4)


def crystals(d,cx,cy,r,step,tone):
    dark,mid,bright,white=tone
    for i,a in enumerate((-.25,-.70,-1.10,-1.68,-2.12,-2.68,2.55,1.01)):
        if step>=3 and (i+step)%3==0:
            continue
        reach=r*(.64+(i%3)*.15)
        x,y=point(cx,cy,reach,a)
        root=point(cx,cy, max(1,step-2)*r/8,a)
        wide=r/(6 if step<3 else 11)
        left=point(x,y,wide,a+pi*.7)
        right=point(x,y,wide,a-pi*.7)
        d.polygon([root,left,(x,y),right],fill=mid if i%2 else dark)
        d.line([root,(x,y)],fill=white if i%3==0 else bright)
        if step<3:
            d.line([left,(x,y)],fill=bright)


def branches(d,cx,cy,r,step,tone):
    rng=Random(140+step)
    dark,mid,bright,white=tone
    for i in range(max(2,7-step)):
        a=i*2*pi/7+.22
        path=[(cx,cy)]
        for j in range(1,5):
            x,y=point(cx,cy,r*j/4,a)
            skew=(j%2*2-1)*max(1,r//9)
            path.append(point(x,y,skew,a+pi/2))
        if step>2:
            path=path[1+(step>4):]
        d.line(path,fill=mid,width=3 if r>15 and step<3 else 1)
        if step<3:
            d.line(path,fill=white if i%2 else bright)
        if step<5:
            for j in (1,2):
                x,y=path[min(len(path)-1,j)]
                side=a+rng.choice((-.95,.80))
                d.line([(x,y),point(x,y,r*.19,side),point(x,y,r*.28,side-.30)],fill=bright)


def waves(d,cx,cy,r,step,tone,angular=False):
    dark,mid,bright,white=tone
    for i in range(2+(step<3)):
        reach=max(2,r*(1-i*.26))
        if angular:
            angles=[-.70+j*pi/3 for j in range(7)]
            for j,a in enumerate(angles[:-1]):
                if step<3 or (j+step+i)%3==0:
                    u=point(cx,cy,reach,a,.78)
                    v=point(cx,cy,reach,angles[j+1],.78)
                    d.line((u,v),fill=dark,width=3)
                    d.line((u,v),fill=white if i==0 and step<3 else bright if i<2 else mid)
                    if step<3 and j%2==0:
                        diamond(d,*u,2,bright)
        else:
            parts=((-0.7,.22),(.38,.72),(.85,1.18),(1.30,1.41))
            band=bright if i==0 and step<3 else mid
            segmented_ring(d,cx,cy,reach,.78,parts,band,width=2 if step<3 else 1,offset=.07*i)
            if step<3:
                segmented_ring(d,cx,cy,reach-1,.78,parts[:2],white if i==0 else bright,offset=.07*i)


def wisps(d,cx,cy,r,step,tone,mode):
    dark,mid,bright,white=tone
    if mode=="poison" and step<4:
        cap=max(3,round(.52*r))
        d.ellipse(box(cx-1,cy,cap,max(2,cap-1)),fill=dark,outline=bright,width=2)
        d.arc(box(cx-1,cy,cap-1,max(1,cap-2)),192,292,fill=white,width=1)
        d.point((cx+1,cy+1),fill=bright)
    elif mode=="acid" and step<4:
        reach=max(4,round(.7*r))
        d.polygon([(cx-reach,cy+2),(cx-3,cy),(cx-3,cy-4),(cx,cy-2),
                   (cx+3,cy-reach),(cx+5,cy-1),(cx+reach,cy+1),
                   (cx+4,cy+3),(cx+1,cy+3),(cx-1,cy+5)],fill=mid)
        d.line([(cx-reach+1,cy+1),(cx-2,cy),(cx+1,cy-1),(cx+3,cy-reach+1)],fill=white)
        d.line((cx+2,cy,cx+reach-1,cy+1),fill=bright)
    if mode=="necrotic" and step<3:
        d.arc(box(cx,cy,max(3,r//2)),42,304,fill=bright,width=2)
        d.arc(box(cx,cy,max(2,r//3)),168,278,fill=white)
    for i in range(max(3,7-step)):
        a=2*pi*i/7-step*.12
        x,y=point(cx,cy,r*(.24+((i*3+step)%6)*.11),a,.82)
        scale=max(1,round(r*(.12+(i%3)*.045)))
        if mode=="poison":
            d.ellipse(box(x,y,scale,scale-1 if scale>1 else 1),
                      fill=dark if step<3 else None,outline=mid if step>2 else bright)
            d.point((x-1,y-1),fill=white if step<3 and i%2 else bright)
        elif mode=="acid":
            tip=point(x,y,scale*1.45,a)
            d.polygon([tip,(x+scale,y-1),(x,y+scale),(x-scale,y)],
                      fill=mid if step<4 else dark)
            d.line([(x-scale+1,y),(x,y-1),tip],fill=bright if i%3 else white)
        else:
            bend=1 if i%2 else -1
            path=[point(x,y,scale*j/2,a+j*.38*bend,.72) for j in range(5)]
            d.line(path,fill=dark,width=3)
            d.line(path[:-1],fill=mid,width=2 if scale>2 else 1)
            d.point(path[0],fill=bright if step>2 else white)
            if step<4:
                d.line(path[1:3],fill=bright)


def mind(d,cx,cy,r,step,tone):
    dark,mid,bright,white=tone
    for i in range(4):
        path=[]
        for j in range(11):
            x=round(cx-r*.94+j*r*.18)
            y=round(cy+sin(j*.92+step*.55+i*.78)*r*(.20+.05*i)+i*2-3)
            path.append((x,y))
        d.line(path[step//2:11-step//2],fill=dark,width=3)
        d.line(path[1:10],fill=bright if i%2 else mid)
    if step<4:
        d.line([(cx-r//3,cy),(cx,cy-r//5),(cx+r//3,cy),
                (cx,cy+r//5),(cx-r//3,cy)],fill=white)
        d.point((cx,cy),fill=white)


def element_shape(d,name,cx,cy,r,step):
    tone=PALETTE[name]
    if name=="fire":
        fire_shape(d,cx,cy,r,step,tone,91)
    elif name=="cold":
        crystals(d,cx,cy,r,step,tone)
    elif name=="lightning":
        branches(d,cx,cy,r,step,tone)
    elif name in ("thunder","force"):
        waves(d,cx,cy,r,step,tone,name=="force")
    elif name in ("necrotic","poison","acid"):
        wisps(d,cx,cy,r,step,tone,name)
    elif name=="psychic":
        mind(d,cx,cy,r,step,tone)
    else:
        if step<4:
            star(d,cx,cy,r,tone[2],tone[3],6,pi/6)
            star(d,cx,cy,max(2,r//2),tone[3],IVORY,4,0)
        for j in range(6):
            q=point(cx,cy,r*.77,j*pi/3+pi/5)
            diamond(d,*q,max(1,r//8-step//3),tone[2] if step<5 else tone[1])


def bolt(d,name,step):
    dark,mid,bright,white=PALETTE[name]
    z=(7,8,9,8)[step]
    if name=="lightning":
        path=[(3,9),(8,6+step%2),(11,9),(17,4+step%2),(20,8),(28,6)]
        d.line(path,fill=mid,width=3)
        d.line(path,fill=white)
        d.line((18,6,16,10,13,11),fill=bright)
        d.line((9,8,6,12),fill=bright)
    elif name=="cold":
        d.polygon([(5,8),(17,4),(24,4),(29,7),(24,11),(16,12)],fill=mid)
        d.line((6,8,22,6,29,7),fill=white)
        d.line((13,9,19,12,23,10),fill=bright)
        d.point((9,11),fill=bright)
    elif name in ("thunder","force"):
        for i in range(3):
            x=9+i*7
            corners=[(x-3,3+i%2),(x+3,6),(x+3,9),(x-3,12-i%2)]
            if name=="thunder":
                d.arc((x-5,2+i%2,x+5,13-i%2),-70,70,fill=bright,width=2)
                d.point((x+4,6),fill=white)
            else:
                d.line(corners,fill=mid,width=3)
                d.line(corners,fill=white if i==2 else bright)
    elif name=="radiant":
        d.polygon([(3,8),(19,5),(25,2),(25,5),(29,7),(26,10),(25,13),(20,10)],fill=bright)
        d.line((4,8,27,7),fill=white)
        star(d,24,7,4,white,IVORY)
    elif name=="psychic":
        for phase in (0,1.4):
            path=[(i,round(8+3*sin(i*.46+phase+step))) for i in range(3,28)]
            d.line(path,fill=mid,width=2)
            d.line(path,fill=bright if phase else white)
        d.point((27,8),fill=white)
    else:
        for i in range(5):
            x=6+i*4
            y=8+((i+step)%3)-1
            w=max(1,i)
            if name=="poison":
                d.ellipse(box(x,y,w,max(1,w-1)),outline=bright,fill=dark)
                d.point((x,y-1),fill=white)
            elif name=="necrotic":
                d.line([(x-4,y+2),(x-1,y-2),(x+1,y-2),(x+w,y)],fill=bright,width=2)
                d.point((x+w,y),fill=white)
            else:
                d.polygon([(x-w-2,y+1),(x-1,y-w),(x+w,y-2),(x+w,y+2),(x,y+w)],fill=mid)
                d.line([(x-w,y+1),(x,y-2),(x+w,y-1)],fill=bright)
        d.ellipse(box(24,z,3,2),fill=white)
    d.point((2+step,9-step%3),fill=mid)


def elements(name,mode,im,step,count):
    d=ImageDraw.Draw(im)
    if mode=="bolt":
        bolt(d,name,step)
        return
    center=im.width//2
    upper=(9,13,16,19,22,24,26,27)[step]/27
    r=max(5,round((center-5)*upper)) if mode=="burst" else (6,9,10,11,11,10)[step]
    tone=PALETTE[name]
    if step<count-1:
        element_shape(d,name,center,center,r,step)
    grains(d,center,center,r,step,tone,15+len(name)*191,max(4,14-step*2) if mode=="burst" else max(3,8-step),.92)


def compile_set(entries):
    results={}
    for name,render,ms in entries:
        path=f"fx/{name}.png"
        settings=spec(path)
        frames=[render(step,settings) for step in range(settings.count)]
        timed(path,frames,ms,write_ready)
        results[name]=(frames,ms)
    return results


def contact(results,filename,heading,columns,cell,doubled=True):
    entries=[]
    for name,(frames,_) in results.items():
        im=frames[min(2,len(frames)-1)]
        if doubled:
            im=im.resize((im.width*2,im.height*2),NEAREST)
        entries.append((name,im))
    sheet(entries,filename,heading,columns,cell)


def strikes():
    ms=[40,45,55,60,65,70]
    result=compile_set((name,lambda i,s,n=name:strike(n,i),ms) for name in FX_STRIKES)
    contact(result,"i4_strikes","Сталь, тяжёлый удар и парирование",4,(116,93))
    for name in ("steel_hit","heavy_hit","parry"):
        show(*result[name],f"i4_{name}",hero="fighter")


def elemental():
    result={}
    for mode in ("bolt","hit","burst"):
        times={"bolt":[45,45,55,65],"hit":[40,46,55,60,65,72],
               "burst":[38,49,55,63,65,72,76,86]}[mode]
        def render(i,settings,n):
            im=Image.new("RGBA",settings.size)
            elements(n,mode,im,i,settings.count)
            return im
        entries=((f"{name}_{mode}",lambda i,s,n=name:render(i,s,n),times) for name in FX_ELEMENTS)
        result.update(compile_set(entries))
    contact(result,"i4_elements","Десять стихий · снаряды, попадания и взрывы",5,(150,125),doubled=False)
    for name in ("fire","cold","lightning","thunder","radiant","necrotic","poison","acid","force","psychic"):
        show(*result[f"{name}_burst"],f"i4_{name}_burst")


def fireball(step,settings):
    im=Image.new("RGBA",settings.size)
    d=ImageDraw.Draw(im)
    c=96
    radius=(19,38,56,65,70,73,75,77,78,80)[step]
    tone=PALETTE["fire"]
    rng=Random(552+step)
    if step<=2:
        d.ellipse(box(c,c,radius,round(radius*.84)),fill=tone[0])
        for i in range(19):
            a=i*pi*2/19
            x,y=point(c,c,radius*rng.uniform(.30,.79),a,.83)
            r=round(radius*rng.uniform(.13,.32))
            fire_shape(d,x,y,r,step,tone,77+i*7)
        r=(11,24,19)[step]
        d.ellipse(box(c,c,r,round(r*.82)),fill=tone[2])
        star(d,c,c,r+5,tone[3],IVORY,5,pi/8)
        d.ellipse(box(c,c,r//2,max(3,r//3)),fill=IVORY)
    else:
        if step<=6:
            segments=((-0.78,-0.32),(-0.23,.11),(.19,.54),(.63,1.01),(1.11,1.20))
            glow=tone[2] if step in (3,4) else tone[1]
            segmented_ring(d,c,c,radius*.91,.84,segments,tone[0],width=5,offset=.04*step)
            segmented_ring(d,c,c,radius*.91,.84,segments,glow,width=2,offset=.04*step)
            if step<5:
                segmented_ring(d,c,c,radius*.90,.84,segments[:3],tone[3],offset=.04*step)
        for i in range(18-step):
            a=2*pi*i/18+step*.08
            x,y=point(c,c,radius*rng.uniform(.57,1.03),a,.86)
            r=max(3,round(radius*(.23-step*.016)*rng.uniform(.6,1.2)))
            shade=SMOKE if i%3==0 else SLATE
            d.arc(box(x,y,r,max(2,r-3)),165,398,fill=shade,width=3 if step<7 else 1)
            if step<6:
                for j in range(2):
                    u,v=point(x,y,r//2,j*pi*.61+a)
                    d.arc(box(u,v,max(2,r-5)),184,322,fill=tone[j],width=2)
                d.point((x-r//3,y+r//2),fill=tone[2])
        d.rectangle((c-22,c-20,c+22,c+20),fill=(0,0,0,0))
    grains(d,c,c,radius,step,tone,965,33-step*2,.84)
    if step>=3:
        d.rectangle((c-22,c-20,c+22,c+20),fill=(0,0,0,0))
    return im


def aura(name,step,settings):
    im=Image.new("RGBA",settings.size)
    d=ImageDraw.Draw(im)
    data={
        "heal":"radiant","shield":"force","bless":"radiant","curse":"necrotic",
        "haste":"cold","poison":"poison","stun":"radiant","sleep":"psychic",
        "burning":"fire","concentration":"lightning","concentration_break":"lightning",
    }
    tone=PALETTE[data[name]]
    dark,mid,bright,white=tone
    c=24
    intensity=(.75,1,1,.75,.51,.28)[step]
    if name=="shield":
        r=(12,18,19,18,19,20)[step]
        if step<5:
            waves(d,c,c,r,step,tone,angular=True)
        for i in range(5):
            x,y=point(c,c,r,i*pi*.42,.8)
            d.point((x,y),fill=bright)
    elif name in ("curse","poison","burning"):
        for i in range(6-max(0,step-2)):
            a=2*pi*i/6+.1*step
            x,y=point(c,c, (15+step%2),a,.83)
            if name=="burning":
                y+=3
                fire_shape(d,x,y,(4,6,6,5,4,2)[step],step,tone,35+i*21)
            elif name=="poison":
                y-=step
                r=(2,4,4,3,2,1)[step]
                d.ellipse(box(x,y,r),outline=bright if step<4 else mid,
                          fill=dark if step<3 else None)
                d.point((x-1,y-1),fill=white if step<=2 else bright)
            elif step<4:
                path=[point(x,y,k*1.4,a+k*.42) for k in range(5)]
                d.line(path,fill=mid,width=3)
                d.line(path[1:-1],fill=bright)
            else:
                d.point((x,y),fill=bright)
    elif name in ("haste","concentration","concentration_break"):
        if name=="haste":
            for i in range(5-max(0,step-2)):
                y=12+6*i-step
                x=7+((i+step)%3)*3
                length=max(3,round((6+2*i)*intensity))
                d.line((x,y,x+length,y-2),fill=bright)
                d.point((x+length,y-2),fill=white)
        else:
            for side in (1,-1):
                path=[]
                for i in range(11):
                    reach=18 if name=="concentration" else 13+step
                    angle=.18+side*(.25+i*.12+step*.12)
                    path.append(point(c,c,reach,angle,.9))
                if name=="concentration_break":
                    start=step//2
                    path=path[start:len(path)-start]
                d.line(path,fill=mid,width=3 if step in (1,2) else 1)
                d.line(path,fill=white if step<3 else bright)
                if name=="concentration_break" and step<4:
                    star(d,*path[-1],3,bright,white)
    elif name in ("stun","sleep"):
        for i in range(4-max(0,step-3)):
            x=10+i*8+(step%3)
            y=9+((i+step)%3)*2
            if name=="stun":
                star(d,x,y,round(4*intensity)+1,bright,white)
            else:
                d.arc(box(x,y,max(2,round(4*intensity))),80,300,fill=bright,width=2)
                d.point((x+1,y-2),fill=white)
    else:
        for i in range(6-max(0,step-2)):
            a=2*pi*i/6+.13*step
            x,y=point(c,c,16,a,.68)
            y-=step//2
            if name=="heal":
                cross(d,x,y,max(1,round(4*intensity)),bright)
                d.point((x,y),fill=white)
            else:
                diamond(d,x,y,max(1,round(4*intensity)),bright)
                d.point((x,y-1),fill=white)
        if step<4:
            segmented_ring(d,c,c+7,17,.32,((.12,.85),(1.14,1.5)),mid)
    return im


def body_set():
    times=[40,49,62,63,75,89]
    body=compile_set((name,lambda step,s,n=name:aura(n,step,s),times) for name in FX_BODY)
    fire=compile_set([("fireball",fireball,[35,45,65,72,68,70,76,84,93,115])])
    ball,ms=fire["fireball"]
    assert sum(ms[:3])==145
    assert all(frame.crop((74,76,119,117)).getbbox() is None for frame in ball[3:])
    contact(body,"i4_body","Эффекты на герое",4,(115,123))
    contact(fire,"i4_fireball","Огненный шар · 192×192",1,(218,218),doubled=False)
    show(ball,ms,"i4_fireball",size=(220,206),center=(108,99),scale=2,hero_at=(92,83))
    show(*body["concentration_break"],"i4_concentration_break",hero_at=(80,36))
    show(*body["heal"],"i4_heal",hero_at=(80,36))


def ground(name,step,settings):
    """Use modular coordinates for every mark that intersects a tile edge."""
    im=Image.new("RGBA",settings.size)
    d=ImageDraw.Draw(im)

    def wrapped(points,fill,width=1):
        for dx in (-32,0,32):
            for dy in (-32,0,32):
                d.line([(x+dx,y+dy) for x,y in points],fill=fill,width=width)

    def speck(x,y,fill):
        d.point((x%32,y%32),fill=fill)

    if name=="fog":
        for band in range(4):
            height=band*8+step
            for x in range(32):
                y=height+round(sin((x+3*step)*pi/8+band*.53)*2)
                if (x+band*5+step)%16<12:
                    for dy in range(3+(x//4)%2):
                        speck(x,y+dy,SLATE if dy>0 else SMOKE)
                if (x+3*band+step)%9==0:
                    speck(x,y-1,SMOKE)
    elif name=="web":
        for cx,cy in ((0,0),(16,16),(0,32),(32,0),(32,32)):
            reach=10+step%2
            verts=[point(cx,cy,reach,i*pi/4,.9) for i in range(8)]
            for i,p in enumerate(verts):
                wrapped([(cx,cy),p],SILVER if i%3==0 else SMOKE)
            for ring in (.46,.82):
                line=[point(cx,cy,reach*ring,i*pi/4,.9) for i in range(9)]
                wrapped(line,SILVER if ring<.5 else SMOKE)
    elif name=="grease":
        for offset in (0,16):
            vertices=[(-4,offset+3),(4,offset+2),(8,offset+4),(15,offset+5),
                      (21,offset+2),(28,offset+3),(36,offset+3)]
            for j in range(5):
                wrapped([(x,y+j) for x,y in vertices],INK if j>1 else SLATE)
            for i in range(5):
                x=(i*7+step*2+offset//2)%32
                wrapped([(x,offset+5),(x+2,offset+5)],SMOKE if i%3 else LEATHER)
    elif name in ("ice","silence"):
        for i in range(4):
            x=(4+11*i+step)%32
            y=(6+7*i)%32
            if name=="ice":
                p=[(x-4,y),(x,y-4),(x+5,y-1),(x+2,y+3),(x-4,y)]
                wrapped(p,"#2c5f8a",2)
                wrapped([(x-4,y),(x,y-4),(x+5,y-1)],"#50a0e6")
                speck(x,y-5,"#aadceb")
            else:
                points=[point(x,y,5,i*pi/8,.56) for i in range(17)]
                wrapped(points[:6],SLATE)
                wrapped(points[8:14],"#5a2f7a")
                speck(x,y,SMOKE)
    elif name in ("thorns","roots"):
        for band in range(2):
            walk=[(x,band*16+4+round(3*sin(x*pi/8+band*.7))) for x in range(33)]
            wrapped(walk,"#4a2c22",3)
            wrapped(walk,LEATHER if name=="roots" else "#2f5d3a")
            for x,y in walk[step%2::5]:
                rate=-1 if x%2 else 1
                wrapped([(x+2,y+rate*5),(x,y),(x+1,y-rate*2)],
                        BRASS if name=="roots" else "#5ac878")
                if name=="thorns":
                    speck(x+2,y+rate*5,LEATHER)
    else:
        tone=PALETTE["fire"]
        for i,(x,y) in enumerate(((1,5),(13,15),(25,25),(30,31),(9,29))):
            flame=Image.new("RGBA",(17,17))
            fire_shape(ImageDraw.Draw(flame),8,8,4+i%2,step%3,tone,i*12+6)
            for dx in (-32,0,32):
                for dy in (-32,0,32):
                    im.alpha_composite(flame,(x-8+dx,y-8+dy))
    return im


def ground_set():
    times=[85,92,95,105]
    result=compile_set((name,lambda i,s,n=name:ground(n,i,s),times) for name in FX_GROUND)
    contact(result,"i4_ground","Эффекты пола · четыре кадра",4,(98,96))
    from interface_gallery import floor
    board=Image.new("RGBA",(384,208),INK)
    for index,(name,(frames,_)) in enumerate(result.items()):
        patch=floor((96,96))
        for y in (0,32,64):
            for x in (0,32,64):
                patch.alpha_composite(frames[1],(x,y))
        x=index%4*96
        y=index//4*104
        board.alpha_composite(patch,(x,y))
    from tools.sprites import PREVIEW
    board.resize((768,416),NEAREST).save(PREVIEW/"i4_ground_repeat.png")
    show(*result["fire"],"i4_floor_fire",hero="fighter",hero_at=(80,36))


def world(name,step,settings):
    im=Image.new("RGBA",settings.size)
    d=ImageDraw.Draw(im)
    c=im.width//2
    r=(5,8,10,11,12,12,13,14)[step]
    if name in ("dust","step","death"):
        for i in range(max(3,10-step)):
            a=2*pi*i/11+.10*step
            x,y=point(c,c+3,r*(.46+(i%4)*.13),a,.45 if name!="death" else .80)
            h=max(1,(4 if name=="death" else 3)-step//2)
            if step<4:
                d.ellipse(box(x,y,h,max(1,h-1)),fill=SLATE if name=="death" else LEATHER)
                d.arc(box(x,y,h,max(1,h-1)),194,299,fill=SMOKE if name=="death" else BRASS)
            else:
                d.point((x,y-step//2),fill=SMOKE if name=="death" else LEATHER)
        if name=="step" and step<3:
            d.ellipse((c-5,c+2,c+2,c+5),fill="#4a2c22",outline=LEATHER)
            d.point((c-4,c+3),fill=BRASS)
        if name=="death" and step<=2:
            d.arc(box(c,c,7+step,4+step),170,365,fill=SILVER,width=2)
    elif name in ("water_splash","sea_foam"):
        gaps=((-0.76,-.20),(-.1,.26),(.37,.63),(.72,1.12))
        color="#50a0e6" if name=="water_splash" else "#aadceb"
        segmented_ring(d,c,c+4,r,.46,gaps,color,width=2 if step<3 else 1)
        if step<4 and name=="water_splash":
            for i in range(5):
                x=8+i*4
                y=c+4-(4+(i%3)*3)*(step+1)//2
                d.line((x,max(2,y),x-1,c+3),fill=color)
                d.point((x,max(2,y)),fill=IVORY)
        else:
            grains(d,c,c+4,r,step,PALETTE["cold"],32,9-step,.38)
    elif name in ("torch_sparks","embers"):
        for i in range(9-step):
            x=c-8+(i*5+step)%16
            y=c+7-((i*3)%12)-step
            if i%2==0 and step<3:
                cross(d,x,y,1,GOLD if name=="torch_sparks" else "#e8823a")
            else:
                d.point((x,y),fill="#e8823a" if step<4 else BRASS)
    else:
        tone=PALETTE["force" if name=="teleport" else "radiant"]
        segmented_ring(d,c,c+8,r+4,.36,((-.88,.12),(.22,.74),(.84,1.05)),
                       tone[-1] if step<4 else tone[1],width=2 if step<3 else 1)
        for i in range(max(3,9-step)):
            x=c-13+((i*7+step*2)%27)
            height=max(2,13+(i%4)*3-step*2)
            y=c+5-i%4
            if i%3==0 or name=="teleport":
                d.line((x,y-height,x,y),fill=tone[-2] if i%2 else tone[1])
            diamond(d,x,y-height,max(1,3-step//2),tone[-1] if step<4 else tone[2])
    return im


def world_set():
    short=[40,50,55,60,68,75]
    large=[40,45,53,56,62,70,75,90]
    result=compile_set(
        (name,lambda i,s,n=name:world(n,i,s),large if name in ("death","summon","teleport") else short)
        for name in FX_WORLD
    )
    contact(result,"i4_world","Следы, брызги и магия мира",3,(122,125))
    for name in ("water_splash","summon","teleport"):
        show(*result[name],f"i4_{name}")


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("stage",choices=("strikes","elements","body","ground","world"))
    stage=parser.parse_args().stage
    stages={"strikes":"strikes","elements":"elemental","body":"body_set",
            "ground":"ground_set","world":"world_set"}
    globals()[stages[stage]]()


if __name__=="__main__":
    main()
