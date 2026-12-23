"""Every figurine of the game, generated without downloads. Python 3.10+, standard library only.

    python3 tools/figures/build.py            writes game/assets/figures/*.glb

Units are metres. The modeller works in x-right / y-back / z-up, the export is Godot's
X-right / Y-up / -Z-forward. The three warriors come from the owner's review kit
(warrior/build.py); here their limbs are split at the elbows, knees and ankles, and the
rest of the cast is carved with the same tools. view/look.gd finds the joints by name.
"""
from pathlib import Path
from math import sin, cos, sqrt, pi
from functools import lru_cache
import json, struct, sys

TAU=2*pi
ROOT=Path(__file__).resolve().parents[2]/"game/assets/figures"
# joint: (parent, pivot)
JOINTS={"Hips":(None,(0,0,.8)),"Torso":("Hips",(0,0,.95)),"Head":("Torso",(0,0,1.45)),"Cape":("Torso",(0,.2,1.36)),
    "SkirtFront":("Hips",(0,0,.84)),"SkirtBack":("Hips",(0,0,.84)),"Stowed":("Hips",(0,0,.88)),"BackItem":("Torso",(0,.22,1.2)),"Lens":("Head",(0,-.2,1.66))}
for _name,_s in (("Left",-1),("Right",1)):
    JOINTS[_name+"Arm"]=("Torso",(.36*_s,0,1.38))
    JOINTS[_name+"Forearm"]=(_name+"Arm",(.388*_s,-.02,1.13))
    JOINTS[_name+"Item"]=(_name+"Forearm",(.41*_s,-.126,.887))
    JOINTS[_name+"Leg"]=("Hips",(.14*_s,0,.76))
    JOINTS[_name+"Shin"]=(_name+"Leg",(.14*_s,0,.43))
    JOINTS[_name+"Foot"]=(_name+"Shin",(.14*_s,0,.11))
# The wizard's open book: the left cover lies on the palm, the right one ("Leaf") closes over
# it, a loose page turns between them and carries the rune of the spell being prepared.
JOINTS["OffItem"]=("LeftForearm",(-.41,-.126,.887)) # the second blade of a ranger; the bow shares the hand
JOINTS["Leaf"]=("LeftItem",(-.41,-.18,.965))
JOINTS["Page"]=("LeftItem",(-.41,-.18,.967))
JOINTS["Rune"]=("Page",(-.325,-.18,.974))
JOINTS["Tail"]=("Hips",(0,.17,.86)); JOINTS["Tail2"]=("Tail",(0,.4,.59)); JOINTS["Tail3"]=("Tail2",(0,.59,.333)) # tieflings
JOINTS["Jaw"]=("Head",(0,-.03,1.54)) # dragonborn
PIVOTS={name:item[1] for name,item in JOINTS.items()}
PEOPLE=JOINTS
STEEL='9bb1bc'; DARK='3b4959'; BLUE='547184'; LIGHT='d2e3df'; INK='152133'; BLACK='0b1421'
BRASS='d69c42'; EDGE='ffd680'; OXIDE='865125'; WOOD='653727'; TAN='ad6137'; HIDE='3b2525'; SHOE='35252b'
BONE='f0d8a9'; EYE='82ffff'; PINE='14585c'; IRON='2c3238'; RUST='6d4a38'
SKIN='d9a27c'; ROSY='c98a6b'; WHITE='f3efe4'; GREY='9a9894'
EMBER='ff9a3c'; LAMP='ffd27a'; FROST='a8ecff'; AMBER='ffc04a'
METALS={STEEL,BLUE,LIGHT,DARK,EDGE,BRASS,OXIDE,IRON,RUST}
RINGS='d69c43' # the metal of a braid: not the brass of the outfit, for the marks below
METALS.add(RINGS)
GLOWS={EYE,EMBER,LAMP,FROST,AMBER,'8ff5d8','b07bff'}
PALETTES=[('163e71','206398','76bdd3','e2bc74'),('6e1c24','b63f2c','e57037','efd199'),('126064','e7d6a8','fff2cf','54c3b5')]
def use(name):
    global part
    part=name
def side(s,name):use(("Left" if s<0 else "Right")+name)
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def unit(a):return mul(a,1/max(sqrt(dot(a,a)),1e-9))
def god(a):return (a[0],a[2],a[1])
@lru_cache(None)
def color(s):
    # glTF asks for linear values, but the game's Compatibility renderer shows vertex colours
    # as they are written: linear ones came out dark and oversaturated.
    return tuple(int(s[n:n+2],16)/255 for n in (0,2,4))
def face(points,c,reverse=False):
    if reverse: points=list(reversed(points))
    n=unit(cross(sub(points[1],points[0]),sub(points[2],points[0])))
    if dot(n,n)<.5:return
    bucket=objects[part].setdefault(2 if c in GLOWS else int(c in METALS),[{},[]])
    seq=[]
    for p in points:
        v=god(sub(p,PIVOTS[part]))+god(n)+color(c)
        seq.append(bucket[0].setdefault(v,len(bucket[0])))
    # reflect for Y-up and reverse winding
    for j in range(1,len(seq)-1):
        bucket[1].extend((seq[0],seq[j+1],seq[j]))
def surface(rows,shade):
    n=len(rows[0])
    for j in range(len(rows)-1):
        a,b=rows[j:j+2]
        col=shade if isinstance(shade,str) else shade[min(j,len(shade)-1)]
        for i in range(n):
            k=(i+1)%n
            face([a[i],a[k],b[k],b[i]],col)
    face(rows[0],shade if isinstance(shade,str) else shade[0],True)
    face(rows[-1],shade if isinstance(shade,str) else shade[-1])
def stack(x,y,profile,shade,n=12):
    rows=[]
    for item in profile:
        z,w,d,*off=item
        ox,oy=off if off else (0,0)
        rows.append([(x+ox+w*sin(TAU*(i+.5)/n),y+oy-d*cos(TAU*(i+.5)/n),z) for i in range(n)])
    surface(rows,shade)
def rod(a,b,r,c,n=8,end=None):
    axis=unit(sub(b,a))
    ref=(1,0,0) if abs(axis[0])<.92 else (0,1,0)
    v=unit(cross(axis,ref))
    u=cross(v,axis)
    rows=[]
    for p,radius in [(a,r),(b,r if end is None else end)]:
        rows.append([add(p,add(mul(u,radius*cos(TAU*i/n)),mul(v,radius*sin(TAU*i/n)))) for i in range(n)])
    surface(rows,c)
def box(x,y,z,w,d,h,c):
    a,b=w*.5,d*.5
    surface([[(x-a,y-b,t),(x+a,y-b,t),(x+a,y+b,t),(x-a,y+b,t)] for t in [z-h*.5,z+h*.5]],c)
def strip(points,r,c,n=6):
    for a,b in zip(points,points[1:]):rod(a,b,r,c,n)
def front(points,c,y,thickness=.013):
    # Polygon viewed from -Y, with counterclockwise (x,z) outline.
    q=points
    if sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(q,q[1:]+q[:1]))<0:
        q=list(reversed(q))
    surface([[(x,t,z) for x,z in q] for t in [y+thickness,y]],c)
def gem(x,y,z,w,h,c):
    front([(x-w,z),(x,z-h),(x+w,z),(x,z+h)],c,y,.012)

def leg(s):
    x=s*.14
    side(s,"Leg")
    stack(x,0,[(.4,.098,.1),(.49,.111,.115),(.64,.122,.124),(.765,.104,.108),(.8,.07,.07)],INK if style!=1 else HIDE,10)
    side(s,"Shin")
    stack(x,0,[(.29,.085,.086),(.43,.1,.102),(.47,.085,.085)],INK if style!=1 else HIDE,10)
    stack(x,-.006,[(.12,.1,.104),(.16,.102,.106),(.32,.104,.106)],[HIDE,WOOD if style==1 else HIDE],10)
    stack(x,0,[(.117,.116,.125),(.156,.113,.12),(.21,.1,.113),(.33,.113,.12),(.37,.107,.113)],[OXIDE,DARK if style!=1 else WOOD,BLUE if style!=1 else TAN,BRASS if style==0 else HIDE],10)
    stack(x,-.015,[(.365,.085,.113),(.416,.115,.13),(.456,.111,.122),(.487,.085,.101)],[DARK,STEEL if style!=1 else BLUE,BLUE],8)
    if style!=1:gem(x,-.142,.419,.018,.028,BRASS)
    else:box(x,-.117,.29,.081,.015,.027,BRASS)
    foot(s,SHOE,WOOD if style==1 else HIDE)
def foot(s,sole,upper):
    x=s*.14
    side(s,"Foot")
    stack(x,-.044,[(.002,.112,.17),(.032,.118,.18),(.086,.114,.175),(.127,.108,.15,0,.006),(.17,.09,.1,0,.04)],[sole,upper,sole,upper],10)
def arm(s):
    x=.358*s
    side(s,"Arm")
    stack(x,0,[(1.08,.088,.093,s*.034,-.02),(1.167,.097,.103,s*.027,0),(1.33,.111,.125),(1.392,.112,.122)],[HIDE,cloth,base],10)
    for j in [0,1]:
        z=1.222+j*.076
        stack(x,0,[(z,.137,.146),(z+.029,.143,.153),(z+.114,.115,.14)],[BRASS if style!=1 else OXIDE,BLUE if style!=1 else DARK],10)
    cap=STEEL if style==0 else (base if s<0 else BLUE) if style==1 else cloth
    stack(x,0,[(1.348,.158,.167),(1.379,.17,.174),(1.465,.131,.142),(1.501,.066,.08)],[BRASS,cap,cap],10)
    for p in [-1,1]:
        rod((x+p*.073,-.129,1.396),(x+p*.073,-.162,1.396),.011,BRASS,6)
    side(s,"Forearm")
    stack(x,0,[(.859,.072,.083,s*.05,-.096),(1.016,.083,.091,s*.044,-.061),(1.13,.09,.096,s*.03,-.02),(1.17,.06,.065,s*.028,-.01)],[WOOD,HIDE,cloth],10)
    stack(x,0,[(.946,.083,.096,s*.049,-.074),(.964,.09,.102,s*.049,-.07),(1.076,.102,.111,s*.039,-.026),(1.094,.105,.118,s*.038,-.02),(1.115,.09,.1,s*.032,-.016)],[BRASS,DARK if style!=1 else WOOD,BRASS,BLUE],10)
    hand(s,SHOE,HIDE,WOOD)
    for i in range(3):
        box(x+s*.081,-.135-i*.022,.882,.109,.017,.066,WOOD if style==1 else DARK)
    if s<0:shield()
    else:sword()
def hand(s,a,b,c):
    stack(.41*s,-.111,[(.803,.06,.077),(.834,.077,.093),(.905,.084,.095),(.963,.066,.08)],[a,b,c],9)
def head():
    use('Head')
    # Neck, face opening, carved cheek plates and three separate helmet profiles.
    stack(0,0,[(1.365,.136,.115),(1.562,.133,.126)],HIDE)
    stack(0,-.01,[(1.453,.117,.107),(1.528,.189,.184),(1.694,.20,.201),(1.788,.165,.158)],[DARK,BLACK,INK],12)
    for s in [-1,1]:
        box(s*.078,-.201,1.623,.054,.014,.013,EYE)
        front([(s*.025,1.592),(s*.19,1.61),(s*.181,1.514),(s*.08,1.469),(s*.034,1.498)],BLUE if style==0 else (DARK if style==1 else STEEL),-.211)
        for j in range(3):
            x=s*(.071+j*.036)
            rod((x,-.215,1.517+j*.009),(x,-.216,1.561+j*.007),.006,INK,5)
        rod((s*.179,-.212,1.58),(s*.183,-.227,1.58),.012,BRASS,8)
        stack(s*.198,.0,[(1.492,.033,.087),(1.57,.045,.126),(1.71,.034,.113)],DARK,8)
    front([(-.037,1.708),(.037,1.708),(.018,1.549),(0,1.52),(-.018,1.549)],BRASS,-.229,.031)
    if style==0:
        stack(0,0,[(1.648,.226,.232),(1.685,.23,.239),(1.713,.221,.233),(1.796,.19,.193),(1.863,.11,.117),(1.875,.046,.061)],[BRASS,OXIDE,BLUE,STEEL,BLUE],16)
        strip([(0,-.245,1.68),(0,-.209,1.786),(0,-.111,1.868),(0,.015,1.889),(0,.142,1.839),(0,.219,1.715)],.016,BRASS)
        stack(0,.034,[(1.865,.032,.05),(1.96,.052,.135,0,.055),(1.988,.046,.127,0,.111),(2.002,.009,.023,0,.141)],[base,cloth,accent],8)
        strip([(0,.16,1.962),(0,.288,1.909),(0,.361,1.784)],.037,cloth)
    elif style==1:
        stack(0,.018,[(1.633,.275,.268),(1.655,.281,.278),(1.695,.212,.221),(1.764,.199,.204),(1.835,.135,.137),(1.864,.05,.082)],[OXIDE,BRASS,DARK,BLUE,DARK],12)
        strip([(0,-.203,1.706),(0,-.122,1.831),(0,.035,1.877),(0,.166,1.821),(0,.237,1.68)],.023,OXIDE,6)
        for i in [-2,-1,0,1,2]:
            a=.41*i
            rod((.203*sin(a),-.206*cos(a),1.712),(.22*sin(a),-.222*cos(a),1.712),.012,EDGE)
        stack(0,.013,[(1.452,.195,.184),(1.479,.216,.192),(1.499,.21,.168)],[base,cloth])
    else:
        stack(0,0,[(1.644,.235,.244),(1.67,.244,.248),(1.815,.22,.222),(1.842,.221,.224),(1.9,.112,.116),(1.914,.025,.044)],[BRASS,cloth,BRASS,STEEL,BLUE],10)
        for i in [-1,0,1]:
            a=.626*i
            rod((.217*sin(a),-.223*cos(a),1.671),(.207*sin(a),-.209*cos(a),1.826),.014,BRASS)
        gem(0,-.238,1.749,.036,.059,BRASS)
        gem(0,-.248,1.749,.018,.032,PINE)
        stack(0,0,[(1.9,.044,.047),(1.951,.036,.041),(1.994,.012,.013)],BRASS,8)
def body():
    use('Hips')
    stack(0,0,[(.655,.285,.218),(.697,.292,.223),(.838,.242,.167),(.97,.23,.165)],[accent if style!=1 else TAN,base,cloth])
    stack(0,0,[(.736,.268,.21),(.772,.277,.214),(.927,.232,.181)],[OXIDE,BLUE if style==0 else base],12)
    # Split tabard with a lined hem.
    for s in [-1,1]:
        f=.146 if style!=1 else .097
        front([(s*.012,.9),(s*f,.921),(s*(f+.025),.648),(s*.078,.558),(s*.019,.601)],cloth,-.223)
        strip([(s*.021,-.232,.62),(s*.079,-.232,.579),(s*(f+.022),-.232,.659)],.009,trim)
        if style==0:strip([(s*.06,-.231,.803),(s*.06,-.231,.654)],.007,accent)
    use('Torso')
    stack(0,0,[(.92,.236,.17),(1.08,.247,.182),(1.3,.322,.20),(1.382,.291,.17),(1.447,.162,.14)],[cloth,cloth,base,DARK])
    stack(0,0,[(.913,.238,.177),(.972,.254,.188),(1.003,.257,.192),(1.23,.305,.206),(1.324,.316,.203),(1.38,.265,.182)],[base,DARK,BLUE if style==0 else (WOOD if style==1 else cloth),STEEL if style==0 else cloth,base],12)
    if style==0:
        for i in range(4):
            z=1.017+i*.042
            for j in range(-3,4):
                x=(j+.36*(i%2))*.057
                y=-.20+.05*(abs(x)/.21)**2
                strip([(x-.024,y,z),(x,y-.005,z-.017),(x+.024,y,z)],.007,DARK if i%2 else STEEL,5)
        stack(0,0,[(1.211,.314,.222),(1.247,.323,.22),(1.339,.32,.213),(1.402,.204,.183)],[BRASS,base,cloth])
        gem(0,-.219,1.305,.074,.082,BRASS)
        gem(0,-.234,1.307,.042,.056,PINE)
    elif style==1:
        for s in [-1,1]:
            strip([(s*.219,-.108,1.384),(s*.117,-.198,1.27),(-s*.02,-.217,1.155),(-s*.136,-.168,1.024),(-s*.195,-.125,.932)],.039,HIDE,6)
        rod((0,-.215,1.178),(0,-.264,1.178),.058,BRASS,8)
        rod((0,-.261,1.178),(0,-.273,1.178),.038,base,8)
        # The short mantle stays on the shield side.
        stack(-.142,.055,[(1.21,.23,.196),(1.258,.251,.219),(1.371,.238,.227),(1.465,.13,.157,.061,0)],[TAN,base,cloth],10)
        use('Cape')
        front([(-.365,1.317),(-.299,.84),(-.083,.945),(.015,1.321)],base,.233,.022)
        use('Torso')
        strip([(-.204,-.155,1.315),(-.064,-.19,1.34),(.108,-.185,1.409)],.032,cloth)
    else:
        stack(0,.04,[(1.267,.328,.215),(1.309,.359,.226),(1.386,.35,.22),(1.461,.213,.19),(1.507,.219,.192)],[BRASS,base,PINE,BRASS])
        front([(-.111,1.384),(.111,1.384),(.077,1.11),(0,1.052),(-.077,1.11)],base,-.218)
        for i in [-1,0,1]:
            box(i*.032,-.236,1.215,.016,.016,.106 if i==0 else .066,EDGE)
        rod((.186,-.157,1.352),(.186,-.192,1.352),.038,BRASS)
        use('Cape')
        front([(-.275,1.36),(-.253,.672),(.253,.672),(.275,1.36)],base,.22,.03)
    use('Hips')
    stack(0,-.01,[(.819,.265,.192),(.844,.282,.211),(.93 if style==2 else .909,.28,.206),(.946 if style==2 else .924,.268,.199)],[OXIDE if style!=1 else WOOD,HIDE,WOOD],12)
    box(0,-.231,.879,.158,.034,.098,BRASS)
    box(0,-.251,.879,.111,.013,.056,HIDE)
    box(.023,-.26,.88,.064,.012,.013,EDGE)
    for s in [-1,1]:
        box(.175*s,-.168,.884,.047,.023,.089,WOOD)
        rod((s*.181,-.178,.879),(s*.181,-.191,.879),.011,BRASS)
    if style==1:
        rod((-.236,.115,.853),(-.315,.497,.365),.047,WOOD,8,.025)
        rod((-.31,.458,.413),(-.323,.514,.358),.035,BRASS)
    head()

def shield():
    use('LeftItem')
    # A canted planked shield, boss, two waves, studs and a real handle.
    a=-.48
    center=(-.499,-.26,.991)
    across=(cos(a),sin(a),0)
    forward=(sin(a),-cos(a),0)
    def at(x,z,d=0):
        return add(add(add(center,mul(across,x)),mul(forward,d)),(0,0,z))
    def disk(d1,d2,r,c,n=32,end=None):
        rod(at(0,0,d1),at(0,0,d2),r,c,n,end)
    disk(-.042,.027,.344,WOOD)
    disk(-.004,.022,.367,OXIDE)
    disk(.022,.034,.367,BRASS if style!=1 else STEEL,32,.356)
    disk(.034,.038,.326,OXIDE if style!=1 else DARK)
    disk(.038,.043,.315,base)
    disk(.043,.045,.289,cloth if style!=2 else '1e7c7e')
    for j in range(-2,3):
        x=.098*j+.028
        z=sqrt(.286**2-x*x)
        rod(at(x,z,.045),at(x,-z,.045),.0027,base,4)
    for i in range(12):
        ang=TAU*(i+.5)/12
        x,z=.341*cos(ang),.341*sin(ang)
        rod(at(x,z,.032),at(x,z,.043),.011,EDGE if style!=1 else LIGHT,7,.007)
    if style==2:
        for x in (-.034,0,.034):
            rod(at(x,.323,.035),at(x,.352,.035),.006,DARK,6)
    for j in [0,1]:
        def wave(i,top):
            t=i/15
            x=(t-.5)*(.492 if j==0 else .406)
            z=.049*sin(TAU*(t-.08))-.09-j*.076 + (.05 if top else 0)*sin(pi*t)**.5
            return at(x,z,.052)
        for i in range(15):
            q=[wave(i,0),wave(i+1,0),wave(i+1,1),wave(i,1)]
            if i==0:q=q[:3]
            if i==14:q=[q[0],q[1],q[3]]
            face(q,BONE if j==0 else trim)
    for i in range(7):
        t=pi*(i+.5)/7
        def ray(r):return at(r*cos(t),.065+r*sin(t),.051)
        rod(ray(.079),ray(.176 if i%2 else .145),.009,EDGE,5,.005)
    rod(at(0,.065,.045),at(0,.065,.069),.066,BRASS,12,.054)
    rod(at(0,.065,.069),at(0,.065,.082),.046,EDGE,12,.028)
    strip([at(0,-.199,-.04),at(0,-.152,-.177),at(0,-.016,-.177),at(0,.036,-.041)],.022,HIDE)
    strip([at(-.112,.073,-.036),at(-.064,.076,-.207),at(.059,.076,-.208),at(.099,.077,-.042)],.024,WOOD)
def sword():
    use('RightItem')
    grip=(.41,-.126,.887)
    axis=unit((.26,-1,.055 if style!=1 else -.16))
    u=unit(cross((0,0,1),axis))
    v=cross(axis,u)
    def at(d,x=0,z=0):
        return add(add(add(grip,mul(axis,d)),mul(u,x)),mul(v,z))
    rod(at(-.156),at(.142),.025,HIDE)
    rod(at(-.203),at(-.157),.041,BRASS,8,.03)
    rod(at(.077),at(.14),.032,OXIDE,8)
    w=[.135,.172,.126][style]
    strip([at(.15,-w),at(.118,-.057),at(.121,.048),at(.155,w)],.021,BRASS,8)
    rod(at(.105),at(.176),.048,BRASS,8,.041)
    if style==1:
        strip([at(.15,w),at(-.025,w*.85),at(-.152,.058),at(-.17)],.014,BRASS)
    # Diamond cross-section. Wrap in the same order as a ring orthogonal to axis.
    rows=[]
    for t,width in [(.172,.049),(.219,.052),(.781,.032),(.938,.001)]:
        k=.057*max(0,(t-.25)*1.45)**2 if style==1 else 0
        rows.append([at(t,k+width),at(t,k,width*.32),at(t,k-width),at(t,k,-width*.32)])
    for j in range(3):
        for i in range(4):
            a,b=rows[j],rows[j+1]
            k=(i+1)%4
            face([a[i],a[k],b[k],b[i]],[LIGHT,STEEL,BLUE,STEEL][i])
    rod(at(.189,0,.017),at(.628,0,.013),.0045,BLUE,5)

# --- the rest of the cast ------------------------------------------------------

def ring(x,y,z,w,d,a0,a1,n):
    return [(x+w*sin(a0+(a1-a0)*i/n),y-d*cos(a0+(a1-a0)*i/n),z) for i in range(n+1)]
def shell(x,y,profile,opens,shade,n=14,thick=.018,lining=None):
    """Cloth open at the front: opens[j] is half of the opening of row j, in degrees."""
    outer,inner=[],[]
    for (z,w,d,*off),gap in zip(profile,opens):
        ox,oy=off if off else (0,0)
        g=gap*pi/180
        outer.append(ring(x+ox,y+oy,z,w,d,g,TAU-g,n))
        inner.append(ring(x+ox,y+oy,z,max(w-thick,.004),max(d-thick,.004),g,TAU-g,n))
    lining=lining or shade
    for j in range(len(outer)-1):
        col=shade if isinstance(shade,str) else shade[min(j,len(shade)-1)]
        ins=lining if isinstance(lining,str) else lining[min(j,len(lining)-1)]
        a,b,c,d=outer[j],outer[j+1],inner[j],inner[j+1]
        for i in range(n):
            face([a[i],a[i+1],b[i+1],b[i]],col)
            face([c[i],c[i+1],d[i+1],d[i]],ins,True)
        face([c[0],a[0],b[0],d[0]],ins)
        face([a[n],c[n],d[n],b[n]],ins)
    for i in range(n):
        face([inner[0][i],inner[0][i+1],outer[0][i+1],outer[0][i]],col,False)
        face([outer[-1][i],outer[-1][i+1],inner[-1][i+1],inner[-1][i]],col)
def half(profile,front_side,shade,n=9):
    """A closed half of a skirt; the two halves overlap at the hips and swing apart."""
    a0,a1=(-1.8,1.8) if front_side else (pi-1.8,pi+1.8)
    surface([ring(0,oy[0] if oy else 0,z,w,d,a0,a1,n) for z,w,d,*oy in profile],shade)
def skirt(profile,shade):
    use('SkirtFront'); half(profile,True,shade)
    use('SkirtBack'); half(profile,False,shade)
def lerp(a,b,t):return add(a,mul(sub(b,a),t))
def frame(grip,axis,up=(0,0,1)):
    axis=unit(axis)
    u=unit(cross(up,axis)); v=cross(axis,u)
    return lambda d,x=0,z=0:add(add(add(grip,mul(axis,d)),mul(u,x)),mul(v,z))
HAND=(.41,-.126,.887)
HAND_L=(-.41,-.126,.887)

# What the game may repaint for another species: the skin everywhere, the hair on the head.
# The mark travels in the alpha of the vertex colour, which the opaque materials ignore.
SKIN_TAG,SHADE_TAG,HAIR_TAG=.8,.6,.4
CLOTH_TAG,INK_TAG,HORN_TAG,BROW_TAG,BEARD_TAG,IRIS_TAG=.9,.7,.5,.3,.2,.1
marks={}
hairs={}
def near(c,k):
    """The same colour for the eye, another one for the marks above."""
    blue=int(c[4:],16)
    return c[:4]+'%02x'%(blue+k if blue+k<256 else blue-k)
def beards(kind,c):
    if kind=="long":
        stack(0,-.02,[(1.24,.012,.012,0,-.17),(1.34,.06,.04,0,-.165),(1.46,.1,.07,0,-.12),(1.54,.128,.1,0,-.07),(1.585,.13,.09,0,-.05)],c,10)
        strip([(-.085,-.175,1.558),(0,-.196,1.568),(.085,-.175,1.558)],.021,c,6)
    elif kind=="short":
        stack(0,-.01,[(1.455,.05,.05,0,-.09),(1.5,.112,.1,0,-.05),(1.56,.14,.12,0,-.035)],c,10)
    elif kind=="moustache":
        for s in (-1,1):strip([(0,-.19,1.57),(s*.05,-.186,1.56),(s*.105,-.165,1.585)],.018,c,6)
def human(skin,hair,beard=None,brows=None,blush=ROSY,at='Head'):
    use(at)
    locks=near(brows or hair,1) if brows or hair else INK
    whiskers=near(brows or hair,2) if brows or hair else INK
    iris=near(INK,1)
    if hair:hairs[color(hair)]=HAIR_TAG
    elif brows:hairs[color(brows)]=HAIR_TAG # a topknot or a crest of the same colour
    hairs[color(locks)]=BROW_TAG; hairs[color(whiskers)]=BEARD_TAG; hairs[color(iris)]=IRIS_TAG
    marks.setdefault(color(blush),SHADE_TAG); marks[color(skin)]=SKIN_TAG
    stack(0,0,[(1.36,.105,.1),(1.5,.09,.095)],skin,10)
    stack(0,-.01,[(1.475,.07,.08,0,-.03),(1.515,.12,.13,0,-.018),(1.6,.15,.163),(1.7,.155,.17),(1.77,.13,.145),(1.815,.06,.07)],skin,14)
    rod((0,-.16,1.655),(0,-.205,1.588),.013,blush,6,.027)
    for s in (-1,1):
        box(s*.06,-.168,1.643,.046,.02,.024,WHITE)
        box(s*.057,-.176,1.643,.02,.018,.026,iris)
        strip([(s*.022,-.182,1.672),(s*.062,-.18,1.688),(s*.108,-.158,1.676)],.011,locks,5)
        rod((s*.145,0,1.632),(s*.17,.012,1.636),.033,blush,8,.024)
    strip([(-.036,-.162,1.545),(0,-.168,1.539),(.036,-.162,1.545)],.007,'7d4136',5)
    if hair:
        stack(0,.0,[(1.48,.13,.12,0,.055),(1.56,.166,.15,0,.045),(1.7,.176,.168,0,.026),(1.79,.155,.16,0,.008),(1.85,.07,.08)],hair,14)
    beards(beard,whiskers)
def hood(outer,inner,peak=.06):
    use('Head')
    shell(0,0,[(1.40,.215,.2,0,.0),(1.5,.205,.215,0,.012),(1.62,.21,.226,0,.012),(1.74,.2,.222,0,.012),(1.84,.15,.18,0,.02),(1.92,.05,.09,0,.05+peak)],[36,42,48,44,26,2],outer,16,.03,inner)
def mantle(c1,c2,edge):
    use('Torso')
    stack(0,.01,[(1.235,.335,.225),(1.27,.35,.24),(1.37,.315,.215),(1.45,.19,.165),(1.475,.14,.13)],[edge,c1,c2,c1],14)
def sleeves(s,sleeve,cuff,wide,glove,pad=None):
    x=.358*s
    side(s,'Arm')
    stack(x,0,[(1.07,.085,.09,s*.034,-.02),(1.2,.098,.105,s*.02,0),(1.34,.112,.12),(1.42,.1,.11),(1.455,.045,.055)],sleeve,10)
    if pad:
        stack(x,0,[(1.31,.142,.15),(1.345,.15,.158),(1.43,.118,.13),(1.475,.05,.065)],[pad[0],pad[1],pad[1]],10)
    side(s,'Forearm')
    if wide:
        stack(x,0,[(.915,.125,.15,s*.05,-.075),(.94,.128,.152,s*.049,-.07),(1.05,.1,.115,s*.04,-.035),(1.15,.086,.092,s*.03,-.01)],[cuff,sleeve],10)
    else:
        stack(x,0,[(.9,.07,.078,s*.05,-.09),(1.02,.08,.088,s*.044,-.06),(1.15,.085,.09,s*.03,-.01)],sleeve,10)
        stack(x,0,[(.935,.084,.094,s*.049,-.078),(.955,.09,.1,s*.049,-.072),(1.06,.1,.107,s*.041,-.032),(1.08,.092,.1,s*.039,-.028)],[BRASS if cuff in METALS else cuff,cuff],10)
    hand(s,glove,glove,cuff)
def legs(s,cloth_,boot,sole,cuff=None,knee=None):
    x=s*.14
    side(s,'Leg')
    stack(x,0,[(.4,.095,.098),(.52,.112,.116),(.68,.125,.13),(.77,.11,.11),(.8,.07,.07)],cloth_,10)
    side(s,'Shin')
    stack(x,0,[(.3,.09,.092),(.42,.1,.102),(.475,.085,.085)],cloth_,10)
    stack(x,-.004,[(.11,.098,.102),(.2,.096,.1),(.33,.108,.112),(.36,.114,.118),(.375,.1,.104)],[boot,boot,cuff or boot],10)
    if knee:stack(x,-.02,[(.38,.08,.1),(.43,.106,.118),(.485,.08,.09)],[knee,knee],8)
    foot(s,sole,boot)
def trunk(c1,c2,under=None):
    use('Hips')
    stack(0,0,[(.7,.235,.17),(.85,.24,.172),(.97,.232,.166)],under or c2,12)
    use('Torso')
    stack(0,0,[(.92,.236,.17),(1.06,.25,.18),(1.24,.31,.2),(1.36,.3,.18),(1.45,.15,.13)],[c1,c1,c2,c1],12)
def belt(c,buckle=BRASS,z=.88):
    use('Hips')
    stack(0,-.004,[(z-.042,.262,.196),(z-.03,.27,.205),(z+.03,.268,.203),(z+.042,.255,.19)],[c],12)
    box(0,-.215,z,.09,.03,.085,buckle)
    box(0,-.232,z,.05,.012,.045,HIDE)
def robe(c1,c2,edge):
    skirt([(.2,.34,.3),(.235,.345,.305),(.45,.31,.265),(.7,.272,.215),(.87,.246,.178)],[edge,c1,c1,c1])
    use('SkirtFront')
    front([(-.075,.83),(.075,.83),(.095,.27),(0,.2),(-.095,.27)],c2,-.322,.09)
    use('Hips')
def cape(c1,lining,low=.36):
    use('Cape')
    shell(0,-.01,[(low,.36,.33),(low+.03,.362,.332),(.8,.335,.285),(1.15,.345,.25),(1.37,.25,.2),(1.43,.17,.155)],[122,122,116,104,90,80],c1,12,.02,lining)
def bow(center,u,v,wood,grip=HIDE,size=1.0):
    """u runs along the limbs, v points from the target to the archer."""
    pts=[]
    for i in range(-6,7):
        t=i/6
        pts.append(add(add(center,mul(u,t*.56*size)),mul(v,(.19*t*t-.05*abs(t)**6)*(.6+.4*size))))
    for i,(a,b) in enumerate(zip(pts,pts[1:])):
        k=abs(i-5.5)/6
        rod(a,b,.021-.011*k,wood,6)
    rod(lerp(pts[6],pts[5],.6),lerp(pts[6],pts[7],.6),.029,grip,8)
    rod(pts[0],pts[-1],.0045,BONE,4)
def quiver(a,b,c,feather):
    axis=unit(sub(b,a))
    rod(a,b,.055,c,9,.068)
    rod(add(b,mul(axis,-.05)),b,.074,BRASS,9)
    at=frame(b,axis,(0,1,0))
    for i,(x,z) in enumerate(((-.028,.02),(.025,.025),(0,-.026),(.035,-.012),(-.034,-.016))):
        k=.1+.02*(i%3)
        rod(at(-.02,x,z),at(k,x,z),.005,BONE,4)
        for w in (0,1):
            q=[at(k-.075,x,z),at(k-.075,x+(.019 if w else 0),z+(0 if w else .019)),at(k,x+(.012 if w else 0),z+(0 if w else .012)),at(k,x,z)]
            face(q,feather);face(q,feather,True)
def blade(grip,axis,length,width,hilt=BRASS,wrap=HIDE):
    at=frame(grip,axis)
    rod(at(-.09),at(.085),.021,wrap)
    rod(at(-.125),at(-.09),.03,hilt,8,.024)
    strip([at(.09,-.1),at(.1,0),at(.09,.1)],.016,hilt,6)
    rows=[]
    for t,w in ((.1,width),(length*.72,width*.85),(length,.002)):
        rows.append([at(t,w),at(t,0,w*.34),at(t,-w),at(t,0,-w*.34)])
    for j in range(2):
        for i in range(4):
            k=(i+1)%4
            face([rows[j][i],rows[j][k],rows[j+1][k],rows[j+1][i]],[LIGHT,STEEL,BLUE,STEEL][i])
def mace(grip,axis,wrap=HIDE,gold=BRASS):
    at=frame(grip,axis)
    rod(at(-.12),at(.42),.019,WOOD)
    rod(at(-.06),at(.07),.024,wrap)
    rod(at(-.14),at(-.11),.03,gold,8)
    rod(at(.36),at(.4),.034,gold,8)
    rod(at(.4),at(.58),.05,STEEL,8,.044)
    rod(at(.58),at(.63),.034,gold,8,.006)
    for i in range(6):
        a=TAU*i/6
        def p(d,r):return at(d,r*cos(a),r*sin(a))
        def q(d,r):return at(d,r*cos(a)-.009*sin(a),r*sin(a)+.009*cos(a))
        ring_=[(.41,.04),(.45,.092),(.53,.092),(.575,.04)]
        for e in range(4):
            f=(e+1)%4
            face([p(*ring_[e]),q(*ring_[e]),q(*ring_[f]),p(*ring_[f])],BLUE)
        face([p(*r) for r in ring_],LIGHT,True); face([q(*r) for r in ring_],LIGHT)
def chain(points,r,c):
    for a,b in zip(points,points[1:]):
        length=sqrt(dot(sub(b,a),sub(b,a)))
        steps=max(1,int(length/(r*3.4)))
        for i in range(steps):
            p,q=lerp(a,b,i/steps),lerp(a,b,(i+1.25)/steps)
            at=frame(p,sub(q,p),(0,1,0) if abs(unit(sub(q,p))[2])>.9 else (0,0,1))
            l=sqrt(dot(sub(q,p),sub(q,p)))
            wide=(r,.34*r) if i%2 else (.34*r,r)
            surface([[at(d,wide[0]*x,wide[1]*z) for x,z in ((-1,-1),(1,-1),(1,1),(-1,1))] for d in (0,l)],c)
def lantern(x,y,z,k=1.0,c=LAMP):
    stack(x,y,[(z-.1*k,.05*k,.05*k),(z-.08*k,.062*k,.062*k),(z-.07*k,.05*k,.05*k)],BRASS,8)
    stack(x,y,[(z-.07*k,.042*k,.042*k),(z,.05*k,.05*k),(z+.07*k,.036*k,.036*k)],c,8)
    stack(x,y,[(z+.07*k,.056*k,.056*k),(z+.09*k,.05*k,.05*k),(z+.13*k,.012*k,.012*k)],BRASS,8)
    for i in range(4):
        a=TAU*(i+.5)/4
        rod((x+.053*k*sin(a),y-.053*k*cos(a),z-.07*k),(x+.05*k*sin(a),y-.05*k*cos(a),z+.075*k),.007*k,BRASS,5)
def star(x,z,y,r,c,points=5):
    for i in range(points):
        a=TAU*i/points
        front([(x+r*sin(a),z+r*cos(a)),(x+r*.36*sin(a-pi/points),z+r*.36*cos(a-pi/points)),(x,z),(x+r*.36*sin(a+pi/points),z+r*.36*cos(a+pi/points))],c,y,.008)

def slab(x0,x1,z0,z1,y0,y1,c,lift=0.0):
    """A board or a block of pages; lift raises the outer edge."""
    surface([[(x0,y,z0),(x1,y,z0+lift),(x1,y,z1+lift),(x0,y,z1)] for y in (y1,y0)],c)
def book(style):
    """0: folded star charts, 1: the journal of storms bound in brass, 2: a worn sea atlas."""
    X,Y,Z=PIVOTS['Leaf']
    long_,wide=[(.17,.155),(.135,.165),(.125,.195)][style]
    cover,inner,line=[('16264f','22386f','f3e2a8'),('3a2030','efe0bd','4a3b6a'),('6b3a26','ecd9ac','2c6f7c')][style]
    for joint,s in (('LeftItem',-1),('Leaf',1)):
        use(joint)
        def b(x0,x1,z0,z1,y0,y1,c,lift=0.0):
            a,d=X+s*x0,X+s*x1
            if s>0:slab(a,d,Z+z0,Z+z1,Y+y0,Y+y1,c,lift)
            else:surface([[(d,y,Z+z0+lift),(a,y,Z+z0),(a,y,Z+z1),(d,y,Z+z1+lift)] for y in (Y+y1,Y+y0)],c)
        def mark(x,y,w,h,c):b(x-w*.5,x+w*.5,-.002,.0012,y-h*.5,y+h*.5,c)
        if style==0: # four stiff panels folded like a fan, brass along the edges
            half=wide*.5
            for i in range(2):
                up=.022
                b(half*i,half*(i+1),-.026 if i==0 else -.026+up,-.004-up if i==0 else -.004,-long_,long_,inner,up if i==0 else -up)
                b(half*i,half*(i+1),-.034 if i==0 else -.034+up,-.026 if i==0 else -.026+up,-long_-.006,long_+.006,cover,up if i==0 else -up)
            b(wide-.004,wide+.007,-.034,-.002,-long_-.006,long_+.006,EDGE)
            dots=[(.035,-.1),(.06,-.03),(.045,.06),(.105,.1),(.12,-.06),(.1,.02)]
            for i,(x,y) in enumerate(dots):
                z=Z-.004-abs(x/half-1)*.022+.003
                r=.011 if i%3 else .017
                face([(X+s*(x-r),Y+y,z),(X+s*x,Y+y-r,z),(X+s*(x+r),Y+y,z),(X+s*x,Y+y+r,z)],line,s<0)
            strip([(X+s*x,Y+y,Z-.004-abs(x/half-1)*.022+.002) for x,y in (dots if s>0 else dots[:4])],.0022,'8fb0e0',4)
        else:
            thick=.036 if style==1 else .026
            b(0,wide+.012,-thick-.009,-thick,-long_-.012,long_+.012,cover)
            b(.004,wide,-thick,-.002,-long_,long_,BONE)
            b(.012,wide-.004,-.003,0,-long_+.004,long_-.004,inner)
            if style==2: # loose sheets, a coast and soundings
                b(.05,wide+.02,-.016,-.012,-long_-.02,-long_+.09,WHITE)
                b(.03,wide+.012,-.022,-.018,long_-.1,long_+.022,'dcc48e')
                mark(.1,.0,.13,.2,'9cc7bf' if s>0 else 'e3cd98')
                for x,y,w,h in ((.06,-.055,.05,.05),(.1,-.02,.07,.045),(.135,.035,.05,.06),(.085,.06,.04,.03)):
                    b(x-w*.5,x+w*.5,-.002,.0024,y-h*.5,y+h*.5,'c79a55' if s>0 else line)
                for y in (-.095,.095):mark(.1,y,.12,.006,'7a2f2a')
            else: # lines of weather, a drawn lightning and brass corners
                for i in range(6):
                    if s<0 or i in (0,5):mark(.09,-.1+.04*i,.12 if i%2 else .095,.008,line)
                if s>0:
                    for a,c in (((.075,-.075),(.105,-.02)),((.105,-.02),(.075,-.01)),((.075,-.01),(.115,.07))):
                        rod((X+a[0],Y+a[1],Z+.002),(X+c[0],Y+c[1],Z+.002),.006,'c96a2a',4)
                for y in (-1,1):
                    b(wide-.03,wide+.018,-thick-.014,-thick+.004,y*(long_-.012)-.025,y*(long_-.012)+.025,BRASS)
                b(wide+.008,wide+.02,-thick-.012,-.004,-.02,.02,BRASS)
    use('LeftItem') # the back of the binding rests in the hand
    rod((X,Y-long_-.01,Z-.034),(X,Y+long_+.01,Z-.034),.017,cover if style!=1 else BRASS,8)
    if style==2:strip([(X+.01,Y+long_,Z-.004),(X+.02,Y+long_+.05,Z-.03),(X+.015,Y+long_+.06,Z-.1)],.007,'7a2f2a',4)
    use('Page')
    slab(X,X+wide-.012,PIVOTS['Page'][2]-.001,PIVOTS['Page'][2]+.0016,Y-long_+.008,Y+long_-.008,inner if style==0 else 'f7ecd0')
    use('Rune') # unlit: a ring with a tongue of flame inside
    x,y,z=PIVOTS['Rune']
    for side_,c in ((0,EMBER),(-.014,EMBER)): # on both faces of the page
        ring_=[(x+.052*cos(TAU*i/14),y+.052*sin(TAU*i/14),z+side_) for i in range(15)]
        strip(ring_,.0045,c,4)
        strip([(x-.022,y+.03,z+side_),(x+.012,y+.008,z+side_),(x-.012,y-.008,z+side_),(x+.018,y-.036,z+side_)],.0055,AMBER,4)

def wizard(style):
    c1,c2,edge,deep=[('27428f','4a6fc4','e6c36b','16264f'),('3d2f63','6a55a0','8fd8e8','221a3d'),('6b4a2c','a8794a','e8d2a0','3b2818')][style]
    trunk(c1,c2,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,TAN)
        sleeves(s,c1,edge,True,TAN if style==2 else deep)
    robe(c1,c2,edge)
    belt(WOOD,BRASS)
    use('Hips')
    # A satchel for the book and two phials make the belt worth looking at.
    box(-.285,.02,.78,.07,.2,.19,TAN)
    box(-.29,.02,.84,.078,.206,.075,WOOD)
    box(-.332,.02,.81,.008,.03,.04,EDGE)
    for i,c in ((0,FROST),(1,EMBER)):
        stack(.2+.07*i,-.16+.06*i,[(.74,.024,.024),(.8,.026,.026),(.815,.012,.012),(.84,.013,.013)],[c,c,WOOD],7)
    mantle(c1 if style!=1 else deep,c2,edge)
    use('Torso')
    front([(-.06,1.37),(.06,1.37),(.05,1.0),(0,.95),(-.05,1.0)],c2,-.228,.05)
    star(0,1.3,-.245,.05,EDGE)
    for i in range(-3,4):
        a=.36*i
        if i:gem(.33*sin(a),-.244*cos(a)-.004,1.29,.014,.02,EDGE)
    human(SKIN,GREY if style==0 else ('2a2430' if style==1 else '8a4a26'),"long" if style==0 else (None if style==1 else "short"),WHITE if style==0 else None)
    use('Head')
    if style==0: # wide hat, crooked point
        stack(0,0,[(1.735,.36,.36),(1.752,.365,.365),(1.778,.19,.2)],[deep,c1],18)
        stack(0,0,[(1.77,.19,.2),(1.8,.186,.196),(1.83,.18,.19)],edge,14)
        stack(0,0,[(1.825,.176,.186),(1.95,.122,.132,.0,.015),(2.06,.07,.078,.02,.055),(2.14,.032,.034,.06,.11),(2.165,.008,.008,.11,.15)],[c1,c1,c2,c2],12)
        star(0,1.9,-.156,.045,EDGE)
    elif style==1: # tall collar and a circlet with a storm stone
        shell(0,.02,[(1.40,.18,.16),(1.56,.245,.235),(1.68,.285,.275)],[70,62,66],c1,12,.02,c2)
        stack(0,-.004,[(1.72,.174,.184),(1.752,.176,.186)],EDGE,14)
        gem(0,-.198,1.737,.024,.036,FROST)
        for s in (-1,1):strip([(s*.05,-.186,1.75),(s*.075,-.17,1.83),(s*.09,-.15,1.86)],.009,EDGE,5)
    else: # hood of the map keeper and round glasses
        hood(c1,deep)
        for s in (-1,1):
            strip([(s*.06+.036*cos(TAU*i/10),-.188,1.643+.036*sin(TAU*i/10)) for i in range(11)],.0055,BRASS,4)
        strip([(-.024,-.19,1.648),(.024,-.19,1.648)],.005,BRASS,4)
        use('BackItem') # rolled charts
        for i,z in enumerate((1.12,1.2,1.27)):
            rod((-.34+.03*i,.27,z),(.34-.02*i,.27,z+.08),.036,BONE,8)
            rod((-.03,.27,z+.036),(.03,.27,z+.043),.04,'7a2f2a',8)
    book(style)
    use('RightItem')
    x,y,_=HAND
    if style==0:
        strip([(x,y,.03),(x+.006,y,.5),(x-.008,y,.95),(x+.006,y,1.4),(x,y,1.72)],.021,WOOD,7)
    else:
        rod((x,y,.03),(x,y,1.72),.02,WOOD if style==2 else DARK,8)
    rod((x,y,.0),(x,y,.07),.027,BRASS,8)
    rod((x,y,.8),(x,y,.97),.026,HIDE,8)
    for i in range(4):
        a=TAU*(i+.5)/4
        strip([(x,y,1.66),(x+.075*sin(a),y+.075*cos(a),1.76),(x+.078*sin(a),y+.078*cos(a),1.86),(x+.035*sin(a),y+.035*cos(a),1.95)],.012,BRASS if style!=2 else WOOD,5)
    stack(x,y,[(1.735,.008,.008),(1.83,.052,.052),(1.95,.006,.006)],[FROST],6)

def rogue(style):
    c1,c2,edge,deep=[('3a2c4e','5b4675','b98f4a','1c1628'),('4c3a26','8a3530','d9b26a','241a12'),('2f4038','6d7a4a','c9b27c','18211d')][style]
    trunk(deep,c1,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,WOOD if style!=2 else TAN,WOOD)
        sleeves(s,c1,HIDE,False,HIDE,(edge,WOOD) if s<0 or style==1 else None)
    skirt([(.5,.29,.245),(.53,.292,.247),(.72,.268,.21),(.88,.245,.178)],[edge,c1,c1])
    use('Torso')
    # laced leather over the shirt
    stack(0,0,[(.95,.243,.178),(1.1,.262,.192),(1.27,.318,.208),(1.35,.3,.19)],[WOOD,WOOD,HIDE],12)
    for i in range(4):
        z=1.02+i*.07
        strip([(-.035,-.196-.008*i,z),(.035,-.2-.008*i,z+.035)],.007,BONE,4)
        strip([(.035,-.196-.008*i,z),(-.035,-.2-.008*i,z+.035)],.007,BONE,4)
    strip([(.27,-.1,1.36),(.13,-.2,1.24),(-.06,-.215,1.09),(-.2,-.15,.97)],.028,HIDE,6)
    for i in range(3):
        k=.25+.2*i
        p=lerp((.13,-.225,1.24),(-.2,-.17,.97),k)
        rod(p,add(p,(.0,-.004,.085)),.011,STEEL,5,.002)
    belt(HIDE,edge)
    use('Hips')
    for x,y,w in ((-.21,-.13,.09),(.235,-.1,.075),(.13,.17,.1)):
        box(x,y,.82,w,.07,.1,WOOD); box(x,y-.002,.855,w+.008,.076,.035,TAN)
    human(SKIN,'20181c' if style==0 else ('5a3320' if style==1 else 'a8753c'),"short" if style==1 else None)
    use('Head')
    if style==0: # hood and half mask
        hood(c1,deep)
        stack(0,-.012,[(1.46,.09,.1,0,-.03),(1.52,.13,.142,0,-.014),(1.59,.158,.174),(1.606,.158,.172)],[c2],14)
    elif style==1: # headscarf with a tail, a gold ring in the ear
        stack(0,.0,[(1.7,.182,.19,0,.004),(1.735,.184,.192,0,.004),(1.81,.155,.165,0,.01),(1.86,.06,.07,0,.015)],[edge,c2,c2],14)
        strip([(.05,.18,1.72),(.09,.24,1.6),(.07,.25,1.47)],.03,c2,6)
        strip([(.03,.19,1.72),(-.01,.25,1.62),(.0,.27,1.53)],.026,c2,6)
        strip([(-.172+.0*i,.01+.022*cos(TAU*i/8),1.595+.022*sin(TAU*i/8)) for i in range(9)],.006,EDGE,4)
    else: # peaked cap with a feather and a scarf
        stack(0,.0,[(1.715,.185,.195),(1.745,.19,.2),(1.82,.165,.175,0,.01),(1.86,.07,.09,0,.02)],[edge,c1,c1],14)
        front([(-.12,1.735),(.12,1.735),(.09,1.7),(-.09,1.7)],c1,-.3,.14)
        strip([(.17,-.02,1.76),(.21,.06,1.86),(.2,.17,1.95)],.018,BONE,5)
        stack(0,.005,[(1.40,.17,.15),(1.44,.19,.175),(1.51,.17,.16)],[c2,c2],12)
    cape(c1 if style!=1 else c2,deep,.62)
    use('Torso')
    quiver((-.12,.27,1.0),(.17,.24,1.44),WOOD,c2 if style!=0 else BONE)
    use('LeftItem')
    bow(HAND_L,(0,1,0),(0,0,1),TAN if style!=0 else WOOD)
    use('BackItem')
    bow((.02,.33,1.2),unit((.62,0,.78)),(0,-.6,0),TAN if style!=0 else WOOD)
    use('RightItem')
    blade(HAND,(.12,-1,.1),.62,.034,edge)
    use('Stowed')
    rod((-.25,-.06,.88),(-.31,.42,.6),.034,HIDE,8,.018)
    rod((-.302,.36,.635),(-.312,.44,.588),.024,BRASS,8)
    rod((-.246,-.09,.898),(-.236,-.2,.95),.02,WOOD,8)
    rod((-.236,-.2,.95),(-.232,-.23,.964),.03,edge,8)

def priest(style):
    c1,c2,edge,deep=[('ece0c0','c9a24e','d69c42','6e5836'),('2c6f7c','d9e6df','d69c42','173f49'),('8a6a48','d8c49a','9a6b3a','4a3826')][style]
    trunk(c1,c1,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,TAN,STEEL)
        sleeves(s,c1,STEEL,False,TAN,(BRASS,STEEL if style!=2 else WOOD))
    robe(c1,c2,edge)
    use('SkirtFront')
    lantern(0,-.335,.52,.55)
    use('Torso')
    stack(0,0,[(.95,.248,.184),(1.1,.268,.2),(1.27,.325,.215),(1.36,.315,.2),(1.42,.2,.17)],[STEEL if style!=2 else WOOD,STEEL if style!=2 else WOOD,LIGHT if style!=2 else TAN,BRASS],14)
    # the seven rays of the lighthouse
    rod((0,-.2,1.2),(0,-.228,1.2),.05,BRASS,12)
    rod((0,-.226,1.2),(0,-.236,1.2),.034,LAMP,10)
    for i in range(7):
        a=pi*(i/6-.5)
        rod((.062*sin(a),-.216,1.2+.062*cos(a)),((.12 if i%2 else .15)*sin(a),-.212,1.2+(.12 if i%2 else .15)*cos(a)),.009,EDGE,5,.004)
    mantle(c2,c1,edge) if style==0 else None
    if style!=0:
        shell(0,.01,[(1.22,.345,.24),(1.26,.352,.248),(1.38,.31,.21),(1.47,.17,.15)],[28,28,30,34],[edge,c2,c2],14,.02,deep)
    belt(WOOD,BRASS)
    use('Hips')
    lantern(.31,-.03,.76,1.0)
    strip([(.29,-.02,.89),(.31,-.03,.87)],.012,BRASS,5)
    human(ROSY if style==1 else SKIN,'4a3524' if style==0 else ('d8d2c2' if style==1 else '2b2320'),"short" if style==2 else None)
    use('Head')
    if style==0: # steel cap with a halo of rays
        stack(0,0,[(1.70,.18,.19),(1.735,.186,.196),(1.82,.15,.16),(1.87,.05,.06)],[BRASS,STEEL,LIGHT],14)
        for i in range(-3,4):
            a=.38*i
            rod((.18*sin(a),.03,1.72+.16*cos(a)),(.29*sin(a),.045,1.72+.27*cos(a)),.012,EDGE,5,.005)
        strip([(.2*sin(.13*i),.035,1.72+.2*cos(.13*i)) for i in range(-10,11)],.011,BRASS,6)
    elif style==1:
        hood(c1,c2,.03)
        stack(0,-.004,[(1.71,.165,.178),(1.732,.166,.18)],EDGE,14)
    else:
        stack(0,0,[(1.725,.33,.33),(1.742,.335,.335),(1.77,.19,.2),(1.84,.165,.175),(1.865,.07,.08)],[deep,c1,edge,c1],16)
    if style!=2:cape(c2 if style==0 else deep,c1,.34)
    use('LeftItem')
    a=-.48; center=(-.5,-.26,.97)
    across=(cos(a),sin(a),0); fwd=(sin(a),-cos(a),0)
    def at(x,z,d):return add(add(add(center,mul(across,x)),mul(fwd,d)),(0,0,z))
    def board(k,d1,d2,c):
        q=[(-.0,-.42),(.16,-.24),(.26,.02),(.27,.27),(.14,.33),(0,.35),(-.14,.33),(-.27,.27),(-.26,.02),(-.16,-.24)]
        surface([[at(x*k,z*k,d) for x,z in q] for d in (d1,d2)],c)
    board(1,-.02,.02,WOOD); board(1.03,.0,.026,BRASS); board(.92,.02,.034,STEEL); board(.83,.03,.04,c1 if style!=0 else c2)
    rod(at(0,.06,.036),at(0,.06,.052),.075,BRASS,14); rod(at(0,.06,.05),at(0,.06,.064),.05,LAMP,12)
    for i in range(8):
        b=TAU*i/8
        rod(at(.09*sin(b),.06+.09*cos(b),.044),at((.19 if i%2 else .15)*sin(b),.06+(.19 if i%2 else .15)*cos(b),.044),.01,EDGE,5,.004)
    strip([at(-.1,.05,-.02),at(-.05,.05,-.17),at(.05,.05,-.17),at(.1,.05,-.02)],.022,HIDE)
    use('RightItem'); mace(HAND,(.08,-1,.12))
    use('Stowed'); mace((-.27,.06,.86),(-.12,.3,-1))

def guard(style):
    c1,c2,edge=('3f4844','59645d',RUST)
    trunk(INK,c1,INK)
    for s in (-1,1):
        legs(s,INK,IRON,SHOE,RUST,IRON)
        sleeves(s,INK,IRON,False,SHOE,(RUST,IRON))
        side(s,'Arm')
        x=.37*s
        stack(x,0,[(1.335,.19,.2),(1.37,.2,.21),(1.47,.15,.17),(1.52,.06,.08)],[RUST,DARK,IRON],10)
        rod((x+s*.08,0,1.48),(x+s*.15,0,1.6),.03,RUST,6,.004)
    skirt([(.48,.3,.25),(.52,.302,.252),(.7,.28,.22),(.88,.255,.185)],[RUST,c1,c1])
    use('Torso')
    stack(0,0,[(.94,.262,.195),(1.05,.285,.22),(1.24,.345,.245),(1.35,.34,.225),(1.44,.2,.17)],[DARK,IRON,DARK,IRON],14)
    front([(-.18,1.33),(.18,1.33),(.12,1.06),(0,1.0),(-.12,1.06)],DARK,-.262,.05)
    chain([(-.3,-.12,1.4),(-.16,-.25,1.3),(.06,-.282,1.16),(.24,-.2,1.0)],.018,BLUE)
    chain([(.3,-.12,1.4),(.16,-.26,1.3),(-.06,-.29,1.16),(-.24,-.2,1.0)],.018,BLUE)
    chain([(-.3,.12,1.4),(0,.26,1.2),(.26,.16,1.0)],.018,BLUE)
    rod((0,-.27,1.215),(0,-.31,1.215),.062,RUST,8)
    belt(HIDE,RUST)
    use('Hips')
    chain([(.2,-.18,.88),(.25,-.17,.72),(.26,-.13,.56)],.022,BLUE)
    use('Head')
    stack(0,0,[(1.36,.13,.12),(1.5,.13,.12)],INK,10)
    stack(0,-.006,[(1.45,.17,.175),(1.5,.195,.205),(1.62,.2,.215),(1.74,.19,.2),(1.82,.13,.14),(1.85,.04,.05)],[RUST,DARK,DARK,IRON,IRON],12)
    for s in (-1,1):
        box(s*.07,-.212,1.645,.075,.02,.02,EMBER)
        front([(s*.012,1.62),(s*.15,1.615),(s*.13,1.49),(s*.03,1.455)],IRON,-.226,.03)
        for j in range(3):box(s*(.045+j*.03),-.23,1.54,.01,.012,.055,INK)
    strip([(0,-.226,1.7),(0,-.2,1.79),(0,-.06,1.87),(0,.12,1.84)],.024,RUST,6)
    front([(-.18,1.70),(.18,1.70),(.17,1.665),(-.17,1.665)],RUST,-.232,.05)
    use('RightItem') # the chain maul
    at=frame(HAND,(.05,-1,.03))
    rod(at(-.22),at(.86),.026,WOOD,8); rod(at(-.07),at(.09),.032,HIDE,8); rod(at(-.26),at(-.2),.04,RUST,8)
    surface([[at(d,x*w,z*w) for x,z in ((-1,-.72),(-.72,-1),(.72,-1),(1,-.72),(1,.72),(.72,1),(-.72,1),(-1,.72))] for d,w in ((.68,.1),(.71,.135),(.97,.135),(1.0,.1))],[RUST,IRON,RUST])
    for i in range(4):
        b=TAU*i/4
        rod(at(.84,.13*cos(b),.13*sin(b)),at(.84,.19*cos(b),.19*sin(b)),.032,DARK,6,.006)

def lookout(style):
    c1,c2,edge,deep=('35502f','6a7a3c','9a6b3a','1b2a1a')
    trunk(deep,c1,deep)
    for s in (-1,1):
        legs(s,'3a3226',HIDE,SHOE,WOOD,WOOD)
        sleeves(s,c1,HIDE,False,HIDE,(edge,WOOD) if s>0 else None)
    skirt([(.52,.285,.24),(.55,.288,.242),(.74,.264,.205),(.88,.244,.178)],[edge,c1,c1])
    use('Torso')
    stack(0,0,[(.95,.243,.178),(1.1,.262,.192),(1.27,.315,.206),(1.35,.295,.19)],[HIDE,HIDE,WOOD],12)
    strip([(-.27,-.1,1.36),(-.13,-.2,1.24),(.06,-.215,1.09),(.2,-.15,.97)],.028,WOOD,6)
    belt(WOOD,RUST)
    use('Hips') # spyglass
    rod((.24,-.15,.84),(.29,.1,.78),.03,BRASS,8,.04); rod((.29,.1,.78),(.295,.12,.776),.046,OXIDE,8)
    human(ROSY,None,None,'2a2018')
    use('Head')
    stack(0,-.012,[(1.44,.12,.125,0,-.02),(1.52,.15,.16,0,-.01),(1.59,.163,.18),(1.61,.158,.172)],['8a3a2a'],14)
    stack(0,.0,[(1.68,.166,.178),(1.76,.15,.16),(1.82,.06,.07)],deep,12)
    for s in (-1,1):box(s*.06,-.182,1.643,.042,.012,.02,AMBER)
    hood(c1,deep,.1)
    cape(c1,deep,.7)
    use('Torso')
    quiver((.12,.27,1.0),(-.17,.24,1.44),HIDE,'8a3a2a')
    use('LeftItem'); bow(HAND_L,(0,1,0),(0,0,1),'4a3a24')

def keeper(style):
    c1,c2,edge,deep=('1d4a50','2e6a70',BRASS,'0f2a2f')
    trunk(deep,c1,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,BRASS,OXIDE)
        sleeves(s,c1,OXIDE,False,HIDE,(BRASS,OXIDE))
        side(s,'Arm')
        stack(.375*s,0,[(1.33,.18,.19),(1.365,.19,.2),(1.46,.145,.16),(1.5,.06,.08)],[BRASS,OXIDE,BRASS],12)
    skirt([(.26,.35,.31),(.3,.355,.315),(.5,.32,.275),(.72,.28,.22),(.88,.25,.182)],[BRASS,c1,c1,c1])
    use('Torso')
    stack(0,0,[(.95,.25,.185),(1.08,.275,.21),(1.25,.34,.24),(1.36,.33,.215),(1.43,.21,.18)],[c1,c2,c1,OXIDE],14)
    # a ribbed cage with the stolen light behind it
    stack(0,-.2,[(1.03,.05,.03),(1.1,.09,.055),(1.22,.09,.055),(1.29,.05,.03)],LAMP,10)
    for i in range(-2,3):strip([(i*.036,-.235,1.0),(i*.055,-.282,1.16),(i*.036,-.235,1.32)],.011,BRASS,6)
    for z,w in ((1.0,.12),(1.32,.12)):strip([(-w,-.215,z),(0,-.25,z),(w,-.215,z)],.017,BRASS,6)
    chain([(-.33,-.1,1.42),(-.2,-.23,1.3),(-.16,-.25,1.1),(-.24,-.18,.95)],.018,BLUE)
    belt(OXIDE,BRASS)
    use('Hips')
    chain([(-.24,-.2,.88),(-.29,-.24,.7),(-.31,-.24,.5)],.018,BLUE)
    use('Head')
    stack(0,0,[(1.36,.17,.16),(1.42,.2,.19),(1.47,.18,.175)],[BRASS,OXIDE],14)
    stack(0,0,[(1.44,.16,.16),(1.53,.205,.21),(1.66,.225,.23),(1.79,.18,.19),(1.86,.08,.09)],[OXIDE,DARK,DARK,OXIDE],14)
    rod((0,-.17,1.66),(0,-.245,1.66),.15,BRASS,16,.14)
    for s in (-1,1):
        rod((s*.2,0,1.66),(s*.25,0,1.66),.075,BRASS,12); rod((s*.245,0,1.66),(s*.262,0,1.66),.05,EMBER,10)
    for i in range(5):
        a=TAU*i/5
        rod((.1*sin(a),.1*cos(a),1.82),(.11*sin(a),.11*cos(a),1.95),.012,BRASS,5)
    stack(0,0,[(1.84,.07,.07),(1.94,.075,.075)],LAMP,10)
    stack(0,0,[(1.94,.13,.13),(1.965,.13,.13),(2.03,.03,.03),(2.08,.008,.008)],[OXIDE,BRASS],12)
    use('Lens')
    rod((0,-.235,1.66),(0,-.262,1.66),.115,FROST,14,.09)
    cape(deep,c1,.3)
    use('RightItem') # the anchor
    at=frame(HAND,(.03,-1,.02))
    rod(at(-.25),at(.92),.03,DARK,8); rod(at(-.06),at(.09),.036,HIDE,8)
    strip([at(-.25+.055*(1-cos(TAU*i/8)) -.11,.055*sin(TAU*i/8)) for i in range(9)],.016,OXIDE,6)
    rod(at(.02,-.16),at(.02,.16),.022,OXIDE,8)
    arc=[at(.98-.32*(i/5)**2,.3*i/5) for i in range(-5,6)]
    strip(arc,.042,DARK,8)
    for s in (-1,1):
        tip=at(.66,s*.3)
        surface([[add(tip,p) for p in ((-.055,.06,-.02),(.055,.06,-.02),(.055,.06,.02),(-.055,.06,.02))],[add(tip,(s*.03+p[0],.17,p[1])) for p in ((-.004,-.004),(.004,-.004),(.004,.004),(-.004,.004))]],OXIDE)
    chain([at(-.3),at(-.42,.06,-.12),at(-.5,.08,-.3)],.024,BLUE)

def plate(at,points,t,c,x=0):
    """A flat convex piece in the plane of a haft: points are (along, across)."""
    surface([[at(d,x+k*t,z) for d,z in points] for k in (-1,1)],c)
def axe(grip,axis,length,style,butt=.34,haft=WOOD,wrap=HIDE):
    """A two-handed axe; the edge looks down the stroke."""
    at=frame(grip,axis)
    rod(at(-butt),at(length),.021,haft)
    for d in (-.05,-.27 if butt>.3 else -.05):rod(at(d-.07),at(d+.07),.027,wrap)
    rod(at(-butt-.05),at(-butt+.01),.032,IRON,8,.026)
    m=length-.12
    rod(at(m-.08),at(m+.1),.036,IRON,8)
    def bit(s,k):
        plate(at,[(m-.055,s*.02),(m+.055,s*.02),(m+.15*k,s*.2*k),(m,s*.25*k),(m-.17*k,s*.2*k)][::int(s)],.015,STEEL)
        plate(at,[(m+.15*k,s*.2*k),(m+.17*k,s*.235*k),(m,s*.295*k),(m-.2*k,s*.235*k),(m-.17*k,s*.2*k),(m,s*.25*k)][::int(s)],.007,LIGHT)
    bit(-1,1.0 if style!=2 else 1.18)
    if style==1:bit(1,1.0)
    elif style==0: # a boat hook behind the blade
        rod(at(m,0,.02),at(m+.02,0,.15),.02,STEEL,6,.014);rod(at(m+.02,0,.15),at(m-.09,0,.2),.014,LIGHT,6,.002)
    else: # half of a small anchor
        rod(at(m,0,.02),at(m+.02,0,.13),.026,IRON,8);rod(at(m+.02,0,.13),at(m+.14,0,.17),.026,IRON,8,.006)
    if style!=1:rod(at(length),at(length+.09),.017,STEEL,6,.002)
def hatchet(top,lean):
    at=frame(top,(lean,.12,-1),(0,1,0))
    rod(at(-.06),at(.34),.014,WOOD,6)
    plate(at,[(-.03,.01),(.04,.01),(.075,.1),(.01,.125),(-.05,.1)],.01,STEEL)
def tuft(x,y,z,w,d,h,c,n=9,lean=.02):
    """A ragged row of fur: teeth all around, hanging down."""
    for i in range(n):
        a=TAU*(i+.5)/n
        b=TAU/n*.62
        top=[(x+w*sin(a+k*b),y-d*cos(a+k*b),z) for k in (-1,1)]
        low=(x+(w+lean)*sin(a),y-(d+lean)*cos(a),z-h*(1 if i%2 else .72))
        face([top[0],low,top[1]],c); face([top[0],low,top[1]],c,True)
def barbarian(style):
    skin=[SKIN,'e0b392','b97f58'][style]
    c1,c2,edge,deep=[('5a4632','8b6b45','c9a26a','2b2018'),('b9c1bf','8c9aa3','6f8791','36414b'),('7c2b26','a8482f','d6a15a','2a1f22')][style]
    ink=['27506a','3f6f8c','7c2b26'][style]
    use('Hips')
    stack(0,0,[(.7,.24,.175),(.85,.245,.178),(.97,.238,.17)],deep,12)
    use('Torso') # broad and bare: no armour is the point of the class
    stack(0,0,[(.92,.238,.172),(1.05,.25,.182),(1.2,.305,.205),(1.33,.345,.212),(1.42,.27,.17),(1.47,.14,.13)],skin,14)
    for s in (-1,1):
        front([(s*.03,1.31),(s*.2,1.33),(s*.215,1.24),(s*.13,1.19),(s*.03,1.21)],skin,-.222,.05)
        strip([(s*.05,-.196,1.15),(s*.05,-.19,1.0)],.006,ROSY,4)
        # sea signs in ink over the chest and shoulders
        strip([(s*.08,-.226,1.3),(s*.15,-.226,1.27),(s*.1,-.226,1.235),(s*.19,-.224,1.225)],.009,ink,4)
    for s in (-1,1):
        legs(s,deep,HIDE if style!=1 else c2,SHOE,c1,None)
        side(s,'Shin'); tuft(s*.14,-.004,.375,.114,.118,.11,c1 if style!=0 else c2,9)
        sleeves(s,skin,HIDE if style!=2 else IRON,False,skin)
        side(s,'Arm')
        stack(.358*s,0,[(1.17,.112,.12,s*.022,0),(1.28,.126,.132,s*.008,0),(1.36,.128,.134),(1.44,.1,.11)],skin,10)
        for j in range(2):
            z=1.2+.045*j
            stack(.358*s,0,[(z,.121,.128,s*.018,0),(z+.016,.123,.13,s*.016,0)],ink,10)
    skirt([(.5,.3,.25),(.54,.302,.252),(.72,.274,.216),(.89,.248,.182)],[c1,c2 if style!=1 else c1,c1])
    for name,a in (('SkirtFront',0),('SkirtBack',1)):
        use(name)
        for i in range(5):
            t=(-1.3+.65*i)+(pi if a else 0)
            top=[(.3*sin(t+k*.3),-.25*cos(t+k*.3),.52) for k in (-1,1)]
            low=(.315*sin(t),-.265*cos(t),.41+.03*(i%2))
            face([top[0],low,top[1]],c1);face([top[0],low,top[1]],c1,True)
    belt(HIDE,edge)
    use('Hips')
    stack(0,-.004,[(.93,.262,.198),(.95,.27,.206),(1.0,.262,.196)],[c2],12)
    if style==0: # the whaler: a coil of line over the shoulder, a bone hook, a shaved head and a braid
        use('Torso')
        for k in range(3):
            y=.012*k
            strip([(-.2-.012*k,-.235-y,1.0),(-.02,-.25-y,1.17+.02*k),(.2+.01*k,-.18-y,1.36+.015*k),(.24,.0,1.45+.015*k),(.16,.19+y,1.32),(-.06,.23+y,1.12+.02*k),(-.24-.01*k,.12,.99),(-.2-.012*k,-.235-y,1.0)],.017,[BONE,'d8c08c',BONE][k],6)
        human(skin,None,"long",'8a5a2c')
        use('Head')
        stack(0,.0,[(1.74,.135,.15,0,.005),(1.8,.115,.13,0,.01),(1.83,.05,.06,0,.02)],'8a5a2c',12)
        strip([(0,.09,1.83),(0,.2,1.8),(0,.25,1.66),(.02,.25,1.5),(.02,.24,1.36)],.034,'8a5a2c',7)
        for z in (1.66,1.5):rod((.01,.25,z-.012),(.01,.25,z+.012),.041,edge,8)
        strip([(.0,-.18,1.36),(.03,-.225,1.31),(-.02,-.24,1.27),(-.045,-.235,1.31)],.011,BONE,5)
    elif style==1: # the ice drifter: white fur and a bear's head for a hood
        use('Torso')
        stack(0,.02,[(1.3,.37,.255),(1.36,.385,.27),(1.45,.27,.215),(1.5,.17,.16)],[c1,c1,c2],14)
        tuft(0,.02,1.32,.37,.255,.13,c1,17,.035)
        human(skin,'d9c08a',"short",'b89b62')
        hood(c1,deep,.02)
        use('Head')
        for s in (-1,1):
            stack(s*.135,.03,[(1.83,.05,.03),(1.89,.055,.032),(1.925,.03,.02)],[c2,c1],8)
            box(s*.075,-.2,1.79,.03,.02,.02,INK)
        stack(0,-.2,[(1.735,.07,.07),(1.77,.075,.075),(1.81,.045,.05,0,.02)],c1,10)
        box(0,-.272,1.782,.045,.02,.03,INK)
        for s in (-1,1):rod((s*.045,-.245,1.735),(s*.045,-.25,1.69),.011,BONE,5,.002)
        cape(c1,c2,.5)
    else: # the wavebreaker: a plank from a broken hull on the shoulder, chains and a crest of hair
        use('LeftArm')
        for i in range(3):
            z=1.33+.06*i
            stack(-.358,0,[(z,.17-.022*i,.175-.022*i),(z+.05,.155-.03*i,.16-.03*i)],[[WOOD,TAN,WOOD][i]],8)
        for p in (-1,1):rod((-.358+p*.08,-.15,1.36),(-.358+p*.08,-.19,1.36),.014,IRON,6)
        use('Torso')
        chain([(-.24,-.16,1.37),(-.05,-.255,1.2),(.17,-.225,1.06),(.24,-.1,.98)],.026,IRON)
        chain([(.24,-.1,.98),(.2,.14,1.05),(-.05,.225,1.2),(-.24,.13,1.38)],.026,IRON)
        human(skin,None,"short",'9c3a1e')
        use('Head')
        rows=[(-.12,1.79,.10),(-.03,1.84,.145),(.07,1.83,.15),(.155,1.74,.13),(.19,1.62,.1),(.18,1.5,.07)]
        for (y,z,h),(y2,z2,h2) in zip(rows,rows[1:]):
            a=unit((0,y*1.1,z-1.62)); b=unit((0,y2*1.1,z2-1.62))
            surface([[(-.026,y,z-.03),(.026,y,z-.03),(.026,y2,z2-.03),(-.026,y2,z2-.03)],
                [(-.008,y+a[1]*h,z+a[2]*h),(.008,y+a[1]*h,z+a[2]*h),(.008,y2+b[1]*h2,z2+b[2]*h2),(-.008,y2+b[1]*h2,z2+b[2]*h2)]],'9c3a1e')
        strip([(.06,-.176,1.7),(.075,-.178,1.62),(.07,-.165,1.55)],.008,'8f4a35',4)
        for s in (-1,1):strip([(s*.17,.01+.02*cos(TAU*i/8),1.6+.02*sin(TAU*i/8)) for i in range(9)],.007,EDGE,4)
    use('RightItem')
    axe(HAND,(.1,-1,.12),.82,style)
    use('Stowed')
    hatchet((-.27,-.02,.9),-.12)

def strings(at,a,b,z,n=4,w=.022,c=BONE):
    for i in range(n):
        x=(i-(n-1)/2)*w
        rod(at(a,x*.55,z),at(b,x,z),.0028,c,4)
def soundbox(at,rows,ribs,board,front_z=0.0,n=10):
    """Bowl at the back, flat board in front. rows: (along, half width, depth)."""
    ringed=[[at(d,w*cos(pi*i/n),front_z-t*sin(pi*i/n)) for i in range(n+1)] for d,w,t in rows]
    for j,(a,b) in enumerate(zip(ringed,ringed[1:])):
        for i in range(n):face([a[i],a[i+1],b[i+1],b[i]],ribs[i%len(ribs)],True)
        face([a[0],a[-1],b[-1],b[0]],board)
    face(ringed[0],ribs[0]);face(ringed[-1],ribs[0],True)
def disc(at,d,z,r,c,n=12,x=0):
    face([at(d+r*cos(TAU*i/n),x+r*sin(TAU*i/n),z) for i in range(n)],c,True)
    face([at(d+r*cos(TAU*i/n),x+r*sin(TAU*i/n),z) for i in range(n)],c)
def instrument(style):
    """The left hand holds the neck, the right one reaches the strings before the belt."""
    use('LeftItem')
    if style==2: # a small harp with a carved prow
        at=frame(add(HAND_L,(.03,0,.0)),(1,.12,-.2),(0,-1,0))
        post=[at(.0,.0),at(-.01,.2),at(.02,.36)]
        strip(post,.021,WOOD,7)
        neck=[at(.02,.36),at(.13,.33),at(.25,.27),at(.37,.29),at(.45,.25)]
        strip(neck,.02,WOOD,7)
        rod(at(.02,.36),at(-.05,.44),.022,BRASS,7,.006)
        box_=[at(.0,-.02),at(.2,-.03),at(.36,.04),at(.45,.25)]
        for a,b,r in zip(box_,box_[1:],(.036,.042,.036)):rod(a,b,r,TAN,8)
        for i in range(8):
            t=(i+.6)/8.2
            top=add(lerp(at(.02,.36),at(.45,.25),t),(0,0,-.03 if .2<t<.8 else 0))
            low=lerp(at(.02,-.0),at(.36,.05),t) if t<.86 else at(.41,.15)
            rod(top,low,.003,BONE,4)
            rod(add(top,(0,-.02,0)),add(top,(0,-.032,0)),.007,BRASS,5)
        return
    at=frame(HAND_L,(1,.1,-.24),(0,-1,0))
    if style==0: # a round lute with its pegbox bent back
        soundbox(at,[(.2,.028,.03),(.27,.075,.07),(.36,.125,.105),(.45,.145,.12),(.53,.12,.1),(.585,.06,.05),(.6,.02,.02)],['8a4b2a','c98a4a'],'e2b878')
        disc(at,.41,.004,.042,HIDE);disc(at,.41,.006,.026,BRASS);disc(at,.41,.008,.012,HIDE)
        surface([[at(d,x,z) for x,z in ((-w,-.004),(w,-.004),(w,-.026),(-w,-.026))] for d,w in ((-.17,.02),(.23,.026))],WOOD)
        rod(at(-.17,0,-.012),at(-.23,.0,-.13),.024,HIDE,6,.018)
        for i in range(3):
            for s in (-1,1):rod(at(-.182-i*.016,s*.018,-.036-i*.032),at(-.182-i*.016,s*.05,-.036-i*.032),.006,BONE,5)
        rod(at(.54,-.05,.006),at(.54,.05,.006),.009,HIDE,5)
        strings(at,-.17,.54,.012)
    else: # a long-necked cittern: waisted, flat, bright
        soundbox(at,[(.27,.03,.045),(.31,.085,.055),(.37,.095,.055),(.42,.07,.055),(.48,.115,.055),(.55,.125,.055),(.6,.1,.055),(.625,.04,.045)],['6d2430','a8443f'],'ecd3a0',0,6)
        disc(at,.42,.004,.034,'6d2430');disc(at,.42,.006,.022,EDGE)
        surface([[at(d,x,z) for x,z in ((-w,.004),(w,.004),(w,-.024),(-w,-.024))] for d,w in ((-.3,.017),(.3,.021))],HIDE)
        for i in range(6):rod(at(-.24+i*.08,-.018,.006),at(-.24+i*.08,.018,.006),.003,BRASS,4)
        surface([[at(d,x,z) for x,z in ((-w,.006),(w,.006),(w,-.02),(-w,-.02))] for d,w in ((-.41,.024),(-.38,.035),(-.3,.02))],'a8443f')
        for i in range(3):
            for s in (-1,1):rod(at(-.32-i*.03,s*.02,-.008),at(-.32-i*.03,s*.055,-.008),.006,EDGE,5)
        rod(at(.555,-.045,.006),at(.555,.045,.006),.008,HIDE,5)
        strings(at,-.3,.555,.013)
def bard(style):
    c1,c2,edge,deep=[('2f6f5e','d9a441','f0d48a','1f3f3a'),('7a2338','cdb488','e2b455','35202c'),('44566b','8b9aa6','b98a4e','2a333f')][style]
    trunk(c1,c1,deep)
    for s in (-1,1):
        # one leg and one sleeve of the other colour: seen from afar, a player and not a soldier
        odd=style!=2 and s<0
        legs(s,c2 if odd and style==0 else deep,HIDE,SHOE,TAN if style!=2 else c2)
        sleeves(s,c2 if odd else c1,edge if style!=2 else HIDE,style==1,ROSY if style==1 else SKIN)
        if style!=2:
            side(s,'Arm')
            for j in range(3):
                a=TAU*j/3+.5
                x=.365*s
                rod((x+.125*sin(a),-.13*cos(a),1.36),(x+.115*sin(a),-.12*cos(a),1.16),.02,c1 if odd else c2,6,.012)
            stack(.358*s,0,[(1.3,.135,.143),(1.37,.15,.158),(1.44,.12,.13),(1.475,.05,.065)],c2 if odd else c1,10)
    skirt([(.58,.285,.238),(.61,.288,.24),(.75,.264,.206),(.89,.245,.18)] if style!=2 else [(.46,.31,.262),(.5,.313,.264),(.7,.275,.216),(.89,.247,.18)],[edge,c1,c1])
    use('Torso')
    if style==0: # laced doublet, a scarf, a hat with a long feather
        front([(-.05,1.36),(.05,1.36),(.035,.97),(-.035,.97)],WHITE,-.214,.03)
        for j in range(5):
            z=1.02+j*.07
            strip([(-.05,-.222,z),(.05,-.222,z+.035)],.006,edge,4);strip([(.05,-.222,z),(-.05,-.222,z+.035)],.006,edge,4)
        stack(0,.0,[(1.4,.17,.165),(1.44,.185,.175),(1.48,.14,.14)],c2,12)
        strip([(.12,-.13,1.42),(.17,-.2,1.3),(.15,-.215,1.16)],.034,c2,6)
        human(SKIN,'6b3f22',"moustache",'4d2c18')
        use('Head')
        stack(.02,.0,[(1.735,.3,.27,0,.02),(1.75,.305,.275,0,.02),(1.765,.2,.2,0,.01)],[c1,edge],16)
        stack(.02,.01,[(1.75,.185,.195),(1.83,.18,.185,.01,.0),(1.885,.13,.14,.03,.02),(1.9,.05,.06,.04,.03)],[edge,c1,c1],14)
        q=[(.16,-.05,1.79),(.25,.08,1.95),(.27,.25,2.02),(.24,.42,1.96),(.2,.54,1.84)]
        strip(q,.009,BONE,5)
        for i,(a,b) in enumerate(zip(q,q[1:])):
            for k in (0,.5):
                p=lerp(a,b,k); w=(.035,.06,.07,.05)[i]
                r=lerp(a,b,min(1,k+.62))
                for sgn in (-1,1):
                    tri=[p,add(r,(sgn*w,0,-.01)),r]
                    face(tri,'e8643c' if k else 'f08a4e');face(tri,'e8643c' if k else 'f08a4e',True)
        # Seen from behind it is still a musician: a strap, a flute and rolled songs.
        use('Torso')
        for s in (-1,1):front([(s*.03,1.38),(s*.12,1.38),(s*.1,.96),(s*.035,.96)],c2,.216,.03)
        strip([(.2,-.14,1.42),(.235,.05,1.46),(.13,.2,1.36),(-.06,.236,1.16),(-.23,.17,.97),(-.255,.02,.93)],.026,HIDE,6)
        use('BackItem')
        rod((-.17,.265,1.44),(.21,.275,1.0),.024,WOOD,8,.03)
        for k in (.0,.93):
            p,q=lerp((-.17,.265,1.44),(.21,.275,1.0),k),lerp((-.17,.265,1.44),(.21,.275,1.0),k+.07)
            rod(p,q,.034,BRASS,8)
        for i in range(5):
            p=lerp((-.17,.265,1.44),(.21,.275,1.0),.3+i*.11)
            rod(add(p,(0,.02,0)),add(p,(0,.032,0)),.009,HIDE,6)
        for i,(x,z) in enumerate(((.12,1.31),(.17,1.27),(.075,1.35))):
            rod((x,.25+i*.012,z),(x+.13,.25+i*.012,z+.17),.027,BONE,8)
            rod((x+.052,.25+i*.012,z+.068),(x+.07,.25+i*.012,z+.091),.031,['b2432f',edge,c1][i],8)
    elif style==1: # the herald: a stiff tabard with the guild's bell, a pennant on the back
        for y,rev in ((-.236,False),(.236,True)):
            front([(-.24,1.36),(0,1.36),(0,.95),(-.255,.95)],c1,y,.02)
            front([(0,1.36),(.24,1.36),(.255,.95),(0,.95)],c2,y,.02)
        for s in (-1,1):front([(s*.24,1.36),(s*.2,1.36),(s*.215,.95),(s*.255,.95)],c1,-.248,.014)
        stack(0,-.25,[(1.1,.075,.016),(1.12,.07,.018),(1.2,.05,.02),(1.24,.02,.014)],BRASS,10)
        rod((0,-.26,1.1),(0,-.26,1.075),.014,EDGE,6)
        strip([(-.13,-.252,1.3),(0,-.258,1.285),(.13,-.252,1.3)],.01,edge,5)
        stack(0,0,[(1.42,.2,.18),(1.455,.215,.195),(1.485,.15,.145)],WHITE,14)
        use('SkirtFront');front([(-.19,.93),(0,.93),(0,.44),(-.21,.5)],c2,-.272,.02);front([(0,.93),(.19,.93),(.21,.5),(0,.44)],c1,-.272,.02)
        strip([(-.21,-.282,.5),(0,-.282,.44),(.21,-.282,.5)],.011,edge,5);gem(0,-.29,.68,.045,.06,edge)
        human(ROSY,'2a1d18',"short",'2a1d18')
        use('Head') # a soft beret with a badge
        stack(0,0,[(1.72,.182,.19),(1.76,.19,.198)],edge,14)
        stack(-.03,.03,[(1.755,.2,.21),(1.79,.27,.265,-.03,.02),(1.835,.25,.25,-.05,.03),(1.875,.12,.13,-.07,.04)],[c1,c1,c1],14)
        gem(.09,-.205,1.75,.022,.03,EDGE)
        use('BackItem')
        rod((.2,.22,.72),(.2,.27,2.3),.014,WOOD,7);rod((.2,.27,2.3),(.2,.272,2.38),.024,BRASS,7,.003)
        rod((.2,.265,2.24),(-.16,.275,2.24),.009,WOOD,6)
        for y in (.262,.284):front([(.19,2.235),(-.15,2.235),(-.15,1.76),(.02,1.86),(.19,1.76)],c1,y,.008)
        star(.02,2.06,.29,.07,edge);star(.02,2.06,.25,.07,edge)
    else: # the skald: sealskin, a grey braid and a silver torc
        stack(0,.01,[(1.27,.345,.235),(1.31,.355,.245),(1.4,.28,.21),(1.46,.17,.155)],[c2,c2,deep],14)
        tuft(0,.01,1.29,.345,.235,.09,c2,17,.025)
        strip([(.12*sin(TAU*i/12)*1.15,-.13*cos(TAU*i/12)*1.15,1.445-.012*cos(TAU*i/12)) for i in range(1,12)],.015,LIGHT,6)
        for i in range(3):strip([(-.16+.1*i,-.205,1.2),(-.11+.1*i,-.21,1.14),(-.06+.1*i,-.205,1.2)],.007,edge,4)
        human(SKIN,'b9b4a8',"long",'a39d90')
        use('Head')
        for z in (1.4,1.32):rod((0,-.205,z-.012),(0,-.205,z+.012),.05,edge,8)
        stack(0,0,[(1.69,.182,.19),(1.72,.186,.194)],HIDE,14)
        gem(0,-.2,1.705,.016,.02,FROST)
        for s in (-1,1):strip([(s*.155,-.02,1.66),(s*.19,-.04,1.52),(s*.185,-.07,1.36),(s*.17,-.09,1.26)],.026,'b9b4a8',6)
        cape(deep,c2,.42)
        for z,w,d,r,c in ((.455,.357,.325,.008,LIGHT),(.53,.352,.316,.006,edge),(.6,.347,.308,.006,LIGHT)):
            strip([(w*sin(1.95*k/9),-.012+d*cos(1.95*k/9),z) for k in range(-9,10)],r,c,5)
        for k in range(-3,4): # a wave between the bands
            a=.42*k
            strip([(.351*sin(a+j*.07),-.01+.315*cos(a+j*.07),.565+.018*sin(j*pi/2+pi/4)) for j in range(-3,4)],.006,FROST,4)
    belt(HIDE,BRASS)
    use('Hips')
    box(.27,.03,.79,.07,.17,.15,TAN) # a case for strings and songs
    rod((-.26,-.06,.9),(-.29,-.02,.62),.02,HIDE,7,.012) # the dagger in its sheath
    rod((-.26,-.06,.9),(-.25,-.075,.99),.014,BRASS,6)
    instrument(style)

def mechanic(style):
    c1,c2,edge,deep=('7a6448','a88a5c',BRASS,'3c3124')
    trunk(c2,c2,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,WOOD)
        sleeves(s,c2,HIDE,False,TAN)
    use('Torso')
    front([(-.17,1.33),(.17,1.33),(.2,.97),(-.2,.97)],WOOD,-.226,.05)
    for s in (-1,1):
        strip([(s*.15,-.2,1.32),(s*.17,-.1,1.43),(s*.14,.12,1.4)],.02,HIDE,5)
        rod((s*.15,-.215,1.31),(s*.15,-.24,1.31),.018,BRASS,8)
    box(0,-.236,1.12,.16,.02,.12,TAN)
    rod((.03,-.25,1.12),(.03,-.25,1.24),.009,STEEL,6); rod((-.03,-.25,1.12),(-.03,-.25,1.21),.011,WOOD,6)
    use('SkirtFront')
    front([(-.2,.92),(.2,.92),(.23,.45),(-.23,.45)],WOOD,-.232,.03)
    belt(HIDE,BRASS)
    human(ROSY,'c9c2b4',"moustache")
    use('Head')
    stack(0,.0,[(1.72,.182,.192),(1.75,.188,.198),(1.82,.17,.18,0,.01),(1.855,.08,.1,0,.02)],[deep,c1,c1],14)
    front([(-.12,1.745),(.12,1.745),(.1,1.715),(-.1,1.715)],deep,-.28,.12)
    for s in (-1,1):
        rod((s*.062,-.18,1.775),(s*.062,-.225,1.775),.043,BRASS,10); rod((s*.062,-.222,1.775),(s*.062,-.23,1.775),.031,FROST,10)
    use('RightItem')
    at=frame(HAND,(.05,-1,.05))
    rod(at(-.16),at(.3),.018,STEEL,8)
    for s in (-1,1):strip([at(.29),at(.34,s*.05),at(.42,s*.045)],.016,STEEL,6)

def warrior(n):
    global style,base,cloth,accent,trim
    style=n
    base,cloth,accent,trim=PALETTES[n]
    body()
    for s in (-1,1):
        leg(s)
        arm(s)

# --- the monk -----------------------------------------------------------------------

def fist(s,skin,wrap):
    """Knuckles, a thumb across them and strips of cloth: the hands are the weapon here."""
    x=.41*s
    stack(x,-.112,[(.8,.05,.062),(.825,.07,.082),(.885,.074,.086),(.93,.06,.07)],skin,9)
    for i in range(4):rod((x-.045+.03*i,-.18,.868),(x-.045+.03*i,-.196,.83),.018,skin,6,.015)
    rod((x-s*.062,-.15,.885),(x+s*.012,-.205,.85),.019,skin,6)
    for i in range(6):
        z=.905+.034*i
        stack(x-s*(.004+.005*i),-.105+.013*i,[(z,.071+.003*i,.082+.003*i),(z+.012,.076+.003*i,.087+.003*i),(z+.026,.073+.003*i,.084+.003*i)],wrap if i%2 else mix(wrap,HIDE,.22),9)
def mix(a,b,k):return ''.join('%02x'%round(int(a[i:i+2],16)*(1-k)+int(b[i:i+2],16)*k) for i in (0,2,4))
def trousers(s,c,band,shoe):
    """Wide cloth gathered below the knee, so a raised leg reads from afar."""
    x=s*.14
    side(s,'Leg'); stack(x,0,[(.4,.125,.13),(.52,.138,.145),(.68,.132,.14),(.78,.11,.115),(.8,.07,.07)],c,10)
    side(s,'Shin')
    stack(x,0,[(.2,.09,.095),(.24,.128,.135),(.36,.14,.146),(.47,.105,.11)],c,10)
    for i in range(4):
        z=.115+.026*i
        stack(x,-.003,[(z,.079,.085),(z+.012,.084,.09),(z+.022,.08,.086)],band if i%2 else mix(band,HIDE,.2),9)
    side(s,'Foot') # a light shoe, no heel
    stack(x,-.05,[(.002,.094,.158),(.028,.098,.163),(.075,.088,.145,0,.004),(.115,.076,.09,0,.045),(.14,.07,.076,0,.05)],[SHOE,shoe,shoe,band],10)
def monk(style):
    c1,c2,edge,deep=[('7f8b8f','c9c1a4','596a73','39454c'),('9c3b2c','d08a45','f0d49a','33302e'),('eef0ea','c4d2d6','28323d','4b5b66')][style]
    skin=[SKIN,'b97f58','e0b392'][style]
    wrap=['d8cfb4','efe4c8','3a4753'][style]
    for s in (-1,1):trousers(s,deep if style!=2 else c2,wrap,HIDE if style!=2 else edge)
    if style==1: # a bare chest under an open vest
        use('Hips'); stack(0,0,[(.7,.235,.17),(.85,.24,.172),(.97,.232,.166)],deep,12)
        use('Torso')
        stack(0,0,[(.92,.23,.166),(1.05,.238,.172),(1.2,.285,.192),(1.33,.315,.196),(1.42,.25,.16),(1.47,.13,.12)],skin,14)
        for s in (-1,1):front([(s*.025,1.31),(s*.17,1.325),(s*.185,1.25),(s*.11,1.2),(s*.025,1.215)],skin,-.206,.045)
        for z in (1.02,1.09):strip([(-.07,-.178,z),(.07,-.178,z)],.005,ROSY,4)
        shell(0,.0,[(.93,.262,.192),(1.08,.27,.198),(1.24,.325,.216),(1.36,.33,.212),(1.44,.2,.165)],[42,40,36,34,52],[edge,c1,c1,c1],16,.022,deep)
        strip([(-.02,-.21,1.3),(-.02,-.212,1.24),(.03,-.212,1.21),(.06,-.21,1.25)],.009,'27506a',4) # an anchor in ink
    else:
        trunk(c1,c1,deep)
        use('Torso') # one side of the jacket over the other
        for z,w in ((1.42,.12),(1.34,.1),(1.26,.085),(1.18,.07),(1.1,.055),(1.02,.04)):pass
        strip([(.14,-.13,1.44),(.09,-.2,1.33),(-.02,-.216,1.2),(-.12,-.192,1.06),(-.19,-.155,.95)],.026,edge,6)
        strip([(-.14,-.13,1.44),(-.09,-.2,1.35),(-.03,-.214,1.27)],.024,edge,6)
    for s in (-1,1):
        x=.358*s
        side(s,'Arm')
        if style==1:
            stack(x,0,[(1.07,.08,.085,s*.034,-.02),(1.2,.098,.104,s*.02,0),(1.32,.116,.122),(1.42,.098,.108),(1.455,.045,.055)],skin,10)
            stack(x,0,[(1.21,.102,.108,s*.018,0),(1.228,.105,.111,s*.016,0)],'27506a',10)
        else:
            stack(x,0,[(1.08,.1,.106,s*.034,-.02),(1.2,.112,.12,s*.02,0),(1.34,.122,.13),(1.42,.106,.116),(1.455,.045,.055)],[edge,c1,c1,c1],10)
        side(s,'Forearm')
        stack(x,0,[(1.0,.07,.078,s*.044,-.066),(1.09,.077,.083,s*.038,-.03),(1.16,.08,.085,s*.03,-.01)],skin if style!=2 else c1,10)
        fist(s,skin,wrap)
        if style==2: # the wing: long feathers along the arm
            for i in range(6):
                t=i/5
                a=(x+s*(.055-.02*t),.02-.12*(1-t)+.035,.93+.21*t); drop=.3-.13*t
                tip=(x+s*(.13-.03*t),a[1]+.17-.05*t,a[2]-drop)
                q=[add(a,(0,-.02,.018)),add(tip,(0,-.03,.05)),tip,add(a,(0,.03,-.018))]
                face(q,c1 if i%2 else c2);face(q,c1 if i%2 else c2,True)
                r=[add(tip,(0,-.03,.05)),add(tip,(s*.004,.012,-.035)),tip]
                face(r,edge);face(r,edge,True)
    low=[.44,.6,.5][style]
    skirt([(low,.29,.245),(low+.03,.292,.247),(.72,.268,.21),(.89,.246,.18)],[edge,c1 if style!=1 else c2,c1 if style!=1 else c2])
    belt(['8a6a44',c1,edge][style],['8a6a44',edge,c2][style])
    use('SkirtFront') # the tails of the sash swing with the step
    for dx,drop in ((.05,.33),(.105,.27)):
        q=[(dx-.03,-.225,.86),(dx+.03,-.225,.86),(dx+.045,-.285,.86-drop),(dx-.02,-.29,.84-drop)]
        face(q,['8a6a44',c1,edge][style]);face(q,['8a6a44',c1,edge][style],True)
    use('Stowed') # three throwing daggers at the hip
    for i in range(3):
        y=-.09+.055*i
        rod((-.262,y,.9),(-.285,y+.01,.76),.018,HIDE,6,.008); rod((-.262,y,.9),(-.257,y-.003,.93),.022,BRASS,6)
        rod((-.257,y-.003,.93),(-.247,y-.008,1.0),.011,WOOD if style!=2 else c2,6); rod((-.247,y-.008,1.0),(-.245,y-.009,1.015),.015,BRASS,6)
    if style==0: # a hood that keeps the face in the dark, a scarf over the mouth, heavy beads
        use('Torso')
        for i in range(19):
            a=TAU*i/19
            p=(.2*sin(a),-.2-.03*cos(a)+.06*(1-cos(a))*.0,1.27-.175*cos(a))
            if p[2]>1.4:continue
            y=-.232+.07*(max(0,p[2]-1.24)/.16)**2
            stack(p[0],y,[(p[2]-.027,.011,.011),(p[2],.028,.028),(p[2]+.027,.011,.011)],['6b4327','8a5a34'][i%2],7)
        stack(0,-.245,[(1.0,.006,.006),(1.03,.022,.016),(1.075,.03,.02)],edge,7)
        human(skin,None,None,'4b3220')
        use('Head')
        stack(0,-.012,[(1.43,.13,.13,0,.02),(1.5,.15,.16,0,.0),(1.585,.163,.176),(1.6,.158,.17)],edge,14)
        hood(c1,deep,.12)
        use('Torso'); stack(0,.02,[(1.34,.29,.2),(1.4,.27,.2),(1.47,.2,.175),(1.5,.16,.15)],[c1,c1,deep],14)
        use('BackItem') # a walking staff left at rest
        rod((-.26,.27,.72),(.24,.27,1.86),.02,WOOD,7,.023); rod((-.26,.27,.72),(-.27,.27,.7),.028,BRASS,7); rod((.24,.27,1.86),(.25,.27,1.89),.028,BRASS,7)
    elif style==1: # a mooring rope as a belt, a red headband, a knot of hair
        use('Hips')
        for k in range(2):strip([(.276*sin(TAU*i/14),-.212*cos(TAU*i/14),.925+.032*k+.01*(i%2)) for i in range(15)],.019,['c9a66b','b08d55'][k],6)
        strip([(-.2,-.17,.93),(-.225,-.2,.78),(-.2,-.215,.64)],.018,'c9a66b',6); stack(-.2,-.215,[(.56,.024,.024),(.64,.02,.02)],'b08d55',7)
        human(skin,None,'moustache','2a2020')
        use('Head')
        stack(0,.0,[(1.76,.13,.148),(1.81,.105,.12),(1.84,.05,.06)],'2a2020',12)
        rod((0,.03,1.83),(0,.07,1.9),.03,c1,8); stack(0,.09,[(1.89,.03,.03),(1.94,.062,.062),(1.99,.045,.045),(2.02,.012,.012)],'2a2020',9)
        stack(0,-.008,[(1.695,.163,.178),(1.71,.169,.183),(1.745,.158,.172)],c1,14)
        for dx in (-.03,.035):
            q=[(dx-.022,.17,1.735),(dx+.022,.17,1.735),(dx*2.6+.02,.27,1.46-dx),(dx*2.6-.026,.275,1.45-dx)]
            face(q,c1);face(q,c1,True)
        for s in (-1,1):strip([(s*.17,.01+.02*cos(TAU*i/8),1.6+.02*sin(TAU*i/8)) for i in range(9)],.007,EDGE,4)
    else: # the white heron: a peaked cap like a beak, black plumes, a collar of feathers
        use('Torso')
        stack(0,.012,[(1.32,.31,.205),(1.39,.28,.2),(1.46,.19,.165)],[c1,c2],14)
        for i in range(17):
            a=TAU*(i+.5)/17
            p=[(k*sin(a+d),-.68*k*cos(a+d),z) for k,d,z in ((.3,-.16,1.37),(.36,0,1.22),(.3,.16,1.37))]
            face(p,c1 if i%2 else c2);face(p,c1 if i%2 else c2,True)
            q=[lerp(p[0],p[1],.72),p[1],lerp(p[2],p[1],.72)]
            q=[mul(v,1.004)[:2]+(v[2],) for v in q]; face(q,edge);face(q,edge,True)
        human(skin,None,None,'28323d')
        use('Head')
        for s in (-1,1):strip([(s*.055,-.176,1.612),(s*.1,-.165,1.6),(s*.15,-.09,1.585)],.007,'b8423a',4) # paint along the eyes
        stack(0,.004,[(1.5,.13,.13,0,.05),(1.6,.166,.15,0,.035),(1.7,.176,.17,0,.02),(1.8,.15,.155,0,.01),(1.86,.07,.08)],c1,14)
        stack(0,-.002,[(1.695,.176,.186),(1.72,.18,.19),(1.745,.176,.186)],edge,14)
        surface([[(-w,y,z),(w,y,z),(w*.7,y+.01,z+.035),(-w*.7,y+.01,z+.035)] for w,y,z in ((.004,-.42,1.665),(.045,-.31,1.69),(.12,-.15,1.735))],['e2a53a',c1])
        for i,(dx,h,back) in enumerate(((-.035,.06,.34),(0,.12,.42),(.035,.05,.31))):
            strip([(dx*.5,.03,1.85),(dx,.14,1.93+h*.5),(dx*1.6,.14+back*.55,1.95+h*.3),(dx*2.2,.14+back,1.86-h*.2)],.013,edge,5)
        use('Cape') # two long tails of the sash, like folded wings
        for s in (-1,1):
            q=[(s*.03,.2,1.36),(s*.24,.19,1.33),(s*.27,.3,.74),(s*.2,.33,.6),(s*.07,.31,.72)]
            face(q,c2);face(q,c2,True)
            r=[(s*.27,.301,.74),(s*.2,.331,.6),(s*.07,.311,.72),(s*.08,.296,.8),(s*.26,.286,.82)]
            r=[add(v,(0,.004,0)) for v in r]; face(r,edge);face(r,edge,True)

# --- the paladin ------------------------------------------------------------------

def panel(center,a):
    """A shield's own plane: across, up and towards the foe."""
    across=(cos(a),sin(a),0); fwd=(sin(a),-cos(a),0)
    def at(x,z,d):return add(add(add(center,mul(across,x)),mul(fwd,d)),(0,0,z))
    return at
def oathblade(style):
    """A knight's sword: a wide straight guard and a pommel with the sign of the oath."""
    axis=unit((.2,-1,.03))
    at=frame(HAND,axis)
    rod(at(-.1),at(.1),.022,HIDE)
    rod(at(-.155),at(-.1),.036,BRASS,10,.026); rod(at(-.165),at(-.155),.02,[LAMP,FROST,EMBER][style],8)
    w=[.16,.13,.15][style]
    strip([at(.125,-w),at(.105,-w*.4),at(.105,w*.4),at(.125,w)],.018,[EDGE,STEEL,BRASS][style],8)
    for s in (-1,1):rod(at(.115,s*w),at(.14,s*(w+.02)),.024,[EDGE,STEEL,BRASS][style],8,.012)
    rows=[]
    for t,width in ((.12,.044),(.2,.046),(.84,.031),(.98,.001)):
        rows.append([at(t,width),at(t,0,width*.34),at(t,-width),at(t,0,-width*.34)])
    for j in range(3):
        for i in range(4):
            k=(i+1)%4
            face([rows[j][i],rows[j][k],rows[j+1][k],rows[j+1][i]],[WHITE,LIGHT,STEEL,LIGHT][i])
    for d in (.017,-.017):rod(at(.16,0,d),at(.7,0,d*.75),.006,EDGE,5,.003)
def paladin(style):
    c1,c2,edge,deep,metal=[('f1ead8','e58b5f','ffd680','8e4a4e','d2e3df'),('1f6a70','dfe6d4','c9a66b','153c46','9bb1bc'),('23262e','e9e4d6','b98a3c','14161c','6f7f8a')][style]
    skin=[SKIN,'c08a63',SKIN][style]
    trunk(metal,metal,deep)
    for s in (-1,1):
        legs(s,deep,metal,SHOE,edge if style!=1 else metal,metal if style!=2 else None)
        x=.358*s
        sleeves(s,deep if style!=1 else metal,metal,False,HIDE if style!=0 else metal,None)
        side(s,'Arm')
        if style==0: # layered golden pauldrons
            for j,(z,w) in enumerate(((1.3,.15),(1.36,.158),(1.42,.14))):
                stack(x+s*.01,0,[(z-.03,w,w*1.06),(z+.01,w*.97,w*1.03),(z+.05,w*.6,w*.66)],[edge,WHITE,metal],12)
        elif style==1: # mail to the elbow, a knot of rope on the shoulder
            stack(x,0,[(1.18,.118,.126,s*.022,0),(1.2,.122,.13,s*.02,0),(1.36,.132,.14),(1.45,.09,.1),(1.475,.04,.05)],[DARK,metal,DARK,metal],12)
            strip([(x+.135*cos(TAU*i/10),.14*sin(TAU*i/10),1.36+.012*(i%2)) for i in range(11)],.02,edge,6)
        else: # plain round plates, each with a wax seal and its ribbons
            stack(x+s*.008,0,[(1.27,.13,.14),(1.33,.152,.162),(1.42,.128,.138),(1.475,.05,.06)],[c1,metal,metal,metal],12)
            rod((x+s*.02,-.15,1.37),(x+s*.02,-.172,1.365),.034,'a52b24',10,.03)
            for dx in (-.018,.014):
                q=[(x+s*.02+dx-.012,-.168,1.35),(x+s*.02+dx+.012,-.168,1.35),(x+s*.02+dx*1.7+.012,-.178,1.18+dx),(x+s*.02+dx*1.7-.012,-.178,1.18+dx)]
                face(q,BONE);face(q,BONE,True)
    use('Hips') # tassets over a long surcoat
    skirt([([.42,.5,.26][style],[.29,.3,.31][style],[.238,.255,.265][style]),([.45,.53,.29][style],[.293,.303,.313][style],[.241,.258,.268][style]),(.7,.27,.215),(.88,.246,.18)],[edge,c1 if style!=0 else c2,c1 if style!=0 else c2])
    if style!=1:
        use('Hips')
        for s in (-1,1):
            stack(s*.15,-.03,[(.66,.11,.165),(.69,.125,.185),(.86,.12,.17)],[edge,metal,metal],10)
    use('SkirtFront')
    front([(-.085,.85),(.085,.85),(.1,[.42,.5,.3][style]),(0,[.35,.44,.22][style]),(-.1,[.42,.5,.3][style])],c2 if style!=0 else c1,-.262,.03)
    if style==2:
        box(0,-.285,.6,.05,.012,.26,edge)
        front([(0,.86),(.035,.79),(0,.745),(-.035,.79)],EMBER,-.288,.012)
    belt([deep,WOOD,HIDE][style],BRASS)
    use('Torso')
    if style==0: # a breastplate with a ridge and the sun half risen
        stack(0,0,[(.94,.246,.182),(1.08,.262,.2),(1.26,.32,.216),(1.35,.305,.19),(1.42,.19,.15)],[edge,WHITE,WHITE,edge],16)
        front([(-.012,1.35),(.012,1.35),(.01,.97),(-.01,.97)],metal,-.222,.03)
        rod((0,-.22,1.2),(0,-.245,1.2),.058,edge,14); rod((0,-.244,1.2),(0,-.254,1.2),.04,LAMP,12)
        for i in range(9):
            a=pi*(i/8-.5)
            rod((.07*sin(a),-.232,1.2+.07*cos(a)),((.17 if i%2==0 else .13)*sin(a),-.222,1.2+(.15 if i%2==0 else .115)*cos(a)),.01,edge,5,.004)
        stack(0,.0,[(1.42,.17,.155),(1.46,.15,.142),(1.52,.142,.14)],[edge,metal],14)
    elif style==1: # a surcoat with waves over mail
        stack(0,0,[(.93,.25,.186),(1.08,.262,.198),(1.26,.318,.216),(1.36,.306,.2),(1.42,.19,.165)],[c1,c1,c1,metal],14)
        for j in range(3):
            strip([(-.2+.05*i,-.21+.055*(abs(-.2+.05*i)/.2)**2,1.05+j*.075+.016*(1 if i%2 else -1)) for i in range(9)],.012,[c2,edge,c2][j],5)
        for s in (-1,1):strip([(s*.2,-.13,1.4),(s*.12,-.2,1.31)],.02,edge,6)
        for s in (-1,1): # a net of floats at the hip instead of tassets
            use('Hips'); strip([(s*.24,-.12,.87),(s*.275,-.03,.76),(s*.25,.08,.86)],.012,edge,5)
            stack(s*.275,-.03,[(.69,.02,.02),(.72,.045,.045),(.76,.045,.045),(.79,.02,.02)],['e07a4a','e07a4a',c2],8); use('Torso')
    else: # black plate under a white scapular, a chained book of names
        stack(0,0,[(.94,.246,.184),(1.08,.26,.2),(1.26,.318,.218),(1.36,.31,.204),(1.42,.2,.17)],[c1,metal,c1,metal],14)
        front([(-.105,1.39),(.105,1.39),(.09,.94),(-.09,.94)],c2,-.226,.02)
        box(0,-.246,1.09,.056,.014,.2,edge); front([(0,1.35),(.042,1.265),(0,1.205),(-.042,1.265)],EMBER,-.25,.014)
        for s in (-1,1):chain([(s*.18,-.14,1.38),(s*.2,-.2,1.2),(s*.19,-.19,1.0)],.012,IRON)
        use('Stowed')
        box(-.265,-.06,.76,.05,.13,.17,'5b2620'); box(-.265,-.06,.76,.036,.138,.15,BONE); box(-.292,-.06,.76,.008,.03,.05,BRASS)
        chain([(-.25,-.08,.88),(-.265,-.07,.85)],.01,IRON); use('Torso')
    if style==0:
        human(skin,'6b3f26',None,'5a3320')
        use('Head') # an open helm with two wings spread to the sky
        stack(0,.006,[(1.5,.15,.13,0,.05),(1.6,.176,.16,0,.036),(1.69,.184,.186,0,.01),(1.76,.18,.186),(1.83,.135,.145),(1.875,.05,.06)],[metal,WHITE,edge,WHITE,WHITE],16)
        front([(-.026,1.79),(.026,1.79),(.02,1.66),(0,1.61),(-.02,1.66)],edge,-.196,.024)
        gem(0,-.2,1.765,.034,.05,LAMP)
        for s in (-1,1):
            rod((s*.17,-.01,1.7),(s*.2,-.01,1.7),.05,edge,10)
            for i in range(5):
                t=i/4
                root=(s*.19,-.02+.03*i,1.7+.012*i)
                tip=(s*(.29+.13*t),.03+.12*t,2.13-.3*t*t-.02*i)
                mid=lerp(root,tip,.55)
                q=[add(root,(-s*.014,-.022,.012)),add(mid,(-s*.026,-.036,.014)),tip,add(mid,(s*.028,.026,-.026)),add(root,(s*.012,.02,-.014))]
                face(q,WHITE if i%2==0 else c2);face(q,WHITE if i%2==0 else c2,True)
                r=[lerp(q[1],tip,.6),tip,lerp(q[3],tip,.6)]
                r=[add(v,(s*.003,0,0)) for v in r]; face(r,edge);face(r,edge,True)
        cape(c2,deep,.3)
    elif style==1:
        human(skin,None,'long','8d9188')
        use('Head') # a coif of mail, a pointed helm with a nose guard
        stack(0,.012,[(1.36,.215,.19),(1.42,.19,.18),(1.5,.15,.135,0,.05),(1.62,.17,.15,0,.045),(1.72,.17,.17,0,.02)],[DARK,metal,DARK,metal],14)
        stack(0,0,[(1.695,.19,.2),(1.72,.196,.206),(1.745,.186,.196),(1.86,.12,.13),(1.96,.045,.05),(2.0,.008,.01)],[BRASS,BRASS,c1,metal,BRASS],14)
        front([(-.02,1.74),(.02,1.74),(.016,1.6),(-.016,1.6)],BRASS,-.206,.02)
        for s in (-1,1):strip([(s*.19,-.02,1.72),(s*.13,-.1,1.86),(s*.04,-.03,1.965)],.012,BRASS,5)
        use('BackItem') # a coil of mooring line
        for k in range(2):strip([(.17*cos(TAU*i/12),.25+.02*k,1.2+.17*sin(TAU*i/12)) for i in range(13)],.022,['c9a66b','b08d55'][k],6)
        cape(deep,c1,.72)
    else:
        use('Head') # a closed helm: nothing but a slit of darkness, and candles that never go out
        stack(0,0,[(1.36,.12,.115),(1.48,.12,.12)],BLACK,10)
        stack(0,0,[(1.42,.165,.17),(1.45,.18,.188),(1.6,.19,.202),(1.74,.186,.196),(1.8,.178,.186),(1.825,.12,.13)],[edge,metal,metal,edge,metal],12)
        box(0,-.19,1.65,.27,.044,.05,edge); box(0,-.196,1.65,.22,.04,.022,BLACK); box(0,-.198,1.53,.022,.03,.19,edge)
        for s in (-1,1):
            for j in range(3):rod((s*(.05+.03*j),-.196,1.54-.012*j),(s*(.05+.03*j),-.212,1.54-.012*j),.007,BLACK,6)
        for i in range(5):
            a=pi*(i/4-.5)*1.15
            x,y,h=.15*sin(a),-.03-.1*cos(a)+.05,[.09,.13,.17,.13,.09][i]
            rod((x,y,1.8),(x,y,1.83),.034,edge,8,.028)
            rod((x,y,1.83),(x,y,1.83+h),.018,BONE,8,.016)
            strip([(x+.015,y-.012,1.83+h),(x+.019,y-.014,1.8+h*.6)],.007,BONE,4)
            stack(x,y,[(1.835+h,.006,.006),(1.852+h,.013,.013),(1.9+h,.002,.002)],[EMBER,LAMP],6)
        cape(c1,'6b1f1c',.3)
    use('LeftItem')
    if style==0: # a kite shield under a rising sun
        at=panel((-.5,-.26,.93),-.46)
        out=[(0,-.58),(.12,-.36),(.23,-.08),(.27,.18),(.23,.33),(.12,.41),(0,.43),(-.12,.41),(-.23,.33),(-.27,.18),(-.23,-.08),(-.12,-.36)]
        def board(k,d1,d2,c):surface([[at(x*k,.0+z*k,d) for x,z in out] for d in (d1,d2)],c)
        board(1,-.02,.02,WOOD);board(1.03,0,.026,edge);board(.93,.02,.034,WHITE);board(.86,.03,.038,c2)
        rod(at(0,.06,.036),at(0,.06,.058),.085,edge,16);rod(at(0,.06,.056),at(0,.06,.066),.06,LAMP,14)
        for i in range(12):
            b=TAU*i/12
            rod(at(.1*sin(b),.06+.1*cos(b),.046),at((.23 if i%2==0 else .16)*sin(b)*.92,.06+(.27 if i%2==0 else .17)*cos(b),.044),.012,edge,5,.004)
        rod(at(0,-.2,.042),at(0,-.46,.042),.012,edge,6,.006)
        
    elif style==1: # a door of a shield, as tall as the chest, bent around the bearer
        at0=panel((-.5,-.27,.9),-.4)
        def at(x,z,d):return at0(x,z,d-.9*x*x)
        def sheet(w,lo,hi,d1,d2,c):
            n=8
            for i in range(n):
                a,b=-w+2*w*i/n,-w+2*w*(i+1)/n
                face([at(a,lo,d2),at(b,lo,d2),at(b,hi,d2),at(a,hi,d2)],c);face([at(a,lo,d1),at(b,lo,d1),at(b,hi,d1),at(a,hi,d1)],WOOD,True)
                for z,up in ((hi,True),(lo,False)):face([at(a,z,d1),at(b,z,d1),at(b,z,d2),at(a,z,d2)],c,up)
            for x,flip in ((w,False),(-w,True)):face([at(x,lo,d1),at(x,hi,d1),at(x,hi,d2),at(x,lo,d2)],c,flip)
        sheet(.315,-.58,.52,-.02,.018,metal); sheet(.285,-.55,.49,.016,.028,c1); sheet(.285,-.55,-.5,.02,.034,edge); sheet(.285,.44,.49,.02,.034,edge)
        strip([at(0,.3,.05),at(0,-.36,.05)],.024,c2,8) # the anchor
        strip([at(-.2,-.16,.05),at(-.15,-.31,.05),at(0,-.4,.05),at(.15,-.31,.05),at(.2,-.16,.05)],.022,c2,8)
        for s in (-1,1):rod(at(s*.2,-.18,.05),at(s*.215,-.09,.05),.04,c2,6,.004)
        strip([at(-.13,.2,.05),at(.13,.2,.05)],.02,c2,8)
        strip([at(.055*cos(TAU*i/10),.355+.055*sin(TAU*i/10),.05) for i in range(11)],.013,c2,6)
        for x in (-.25,.25):
            for z in (-.46,-.15,.15,.42):rod(at(x,z,.026),at(x,z,.044),.016,BRASS,7,.01)
    else: # a small shield, black, with one flame
        at=panel((-.5,-.26,.97),-.48)
        out=[(0,-.36),(.13,-.22),(.225,-.02),(.24,.27),(0,.27),(-.24,.27),(-.225,-.02),(-.13,-.22)]
        def board(k,d1,d2,c):surface([[at(x*k,z*k,d) for x,z in out] for d in (d1,d2)],c)
        board(1,-.02,.02,WOOD);board(1.04,0,.026,metal);board(.92,.02,.034,c1)
        box_=[(-.05,-.2),(.05,-.2),(.05,-.02),(-.05,-.02)]
        surface([[at(x,z,d) for x,z in box_] for d in (.034,.05)],BONE)
        flame=[(0,-.02),(.062,.05),(.05,.12),(.012,.2),(-.03,.12),(-.062,.05)]
        surface([[at(x,z,d) for x,z in flame] for d in (.036,.05)],EMBER)
        surface([[at(x*.55,z*.6+.012,d) for x,z in flame] for d in (.05,.058)],LAMP)
    strip([at(-.1,.05,-.02),at(-.05,.05,-.17),at(.05,.05,-.17),at(.1,.05,-.02)],.022,HIDE)
    use('RightItem'); oathblade(style)

# --- the ranger and the hound -------------------------------------------------------

def scimitar(grip,axis,length,hilt=BRASS,wrap=HIDE):
    """A light curved blade: the edge below, the point rising."""
    at=frame(grip,axis)
    rod(at(-.08),at(.075),.02,wrap)
    rod(at(-.11),at(-.08),.028,hilt,8,.02)
    strip([at(.08,0,-.07),at(.09),at(.08,0,.06)],.014,hilt,6)
    strip([at(.08,0,-.07),at(.02,0,-.075),at(-.06,0,-.045)],.009,hilt,5)
    rows=[]
    for i in range(7):
        t=i/6; d=.09+(length-.09)*t; lift=.17*t*t; w=.03+.022*sin(pi*min(1,t*1.25))
        if i==6:w=.002
        rows.append([at(d,.009*(1-t*.6),lift),at(d,0,lift+w*.55),at(d,-.009*(1-t*.6),lift),at(d,0,lift-w)])
    for j in range(6):
        for i in range(4):
            k=(i+1)%4
            face([rows[j][i],rows[j][k],rows[j+1][k],rows[j+1][i]],[STEEL,BLUE,LIGHT,LIGHT][i])
def quill(a,b,w,c,tip=None,out=(0,-1,0)):
    """One long feather lying from a to b; out is where its face looks."""
    along=sub(b,a); across=unit(cross(along,out))
    p=[lerp(a,b,t) for t in (0,.3,.72,1)]
    l=[add(p[0],mul(across,w*.35)),add(p[1],mul(across,w)),add(p[2],mul(across,w*.9)),p[3]]
    r=[add(p[0],mul(across,-w*.35)),add(p[1],mul(across,-w)),add(p[2],mul(across,-w*.9)),p[3]]
    lift=mul(unit(out),w*.28)
    for i in range(3):
        shade=tip if tip and i==2 else c
        m0,m1=add(p[i],lift),add(p[i+1],lift if i<2 else (0,0,0))
        for q in ([l[i],l[i+1],m1,m0],[m0,m1,r[i+1],r[i]]):
            face(q,shade);face(q,shade,True)
def ranger(style):
    skin=[SKIN,'b97f58','e6bf9c'][style]
    c1,c2,edge,deep=[('4a5b3c','77623d','b9974f','202b22'),('d1b684','94754a','f3e7c6','57422b'),('dfe7e6','7c97a6','f8f4e9','31424e')][style]
    dash=['a8512f','2f7f83','c0793a'][style]
    trunk(c1,c1,deep)
    for s in (-1,1):
        legs(s,deep,HIDE if style!=2 else 'b9a88c',SHOE,c2 if style!=2 else edge,HIDE if style==0 else None)
        sleeves(s,c1,HIDE if style!=2 else c2,False,HIDE if style!=1 else skin,(edge,c2) if s<0 and style==0 else None)
        side(s,'Forearm') # bracers laced over the sleeve
        for j in range(3):strip([(.358*s+.045*s+.092*sin(a),-.05-.09*cos(a)-.012*j,.985+.03*j) for a in (-1.1,-.4,.4,1.1)],.006,edge,4)
    # a coat split in front, long behind: it streams on the run
    skirt([(.36 if style==0 else .47,.325,.28),(.4 if style==0 else .5,.33,.285),(.68,.28,.222),(.88,.247,.18)],[edge,c1,c1])
    use('SkirtFront'); front([(-.035,.84),(.035,.84),(.075,.5),(0,.43),(-.075,.5)],deep,-.312,.05)
    use('Torso')
    stack(0,0,[(.95,.247,.181),(1.1,.266,.196),(1.27,.322,.212),(1.36,.305,.194)],[HIDE if style!=2 else c2,c2 if style!=2 else c1,c2 if style!=2 else c1],12)
    # the strap of the quiver and the knots that count the days on the trail
    strip([(.28,-.09,1.37),(.13,-.215,1.24),(-.07,-.222,1.08),(-.22,-.15,.96)],.03,HIDE,6)
    for i in range(4):
        p=lerp((.13,-.238,1.24),(-.18,-.2,.99),.1+.26*i); gem(p[0],p[1],p[2],.018,.018,dash if i%2 else edge)
    belt(HIDE,edge)
    use('Hips')
    for x,y,w in ((-.235,-.09,.075),(.16,.18,.12)):
        box(x,y,.8,w,.075,.1,c2 if style!=2 else 'b9a88c'); box(x,y-.004,.84,w+.01,.08,.03,HIDE)
    human(skin,['4a2f1c','2a2019','d8c49a'][style],"short" if style==0 else None)
    if style==0: # a deep hood, a scarf over the mouth, a cloak on one shoulder
        hood(c1,deep,.08)
        use('Head')
        stack(0,-.012,[(1.40,.16,.16,0,-.02),(1.47,.15,.155,0,-.018),(1.545,.152,.168,0,-.008),(1.56,.15,.166,0,-.006)],[dash,dash,'8a3f24'],14)
        front([(-.12,1.79),(0,1.75),(.12,1.79),(.0,1.86)],c2,-.215,.05)
        cape(c1,deep,.34)
        use('Torso')
        for j,(z,w,d) in enumerate(((1.24,.37,.262),(1.33,.352,.248),(1.41,.27,.21))): # leaves of oiled leather, row over row
            n=16-2*j
            for i in range(n):
                a=TAU*(i+.5*(j%2))/n
                if cos(a)>.93 and j<2:continue
                p=(w*sin(a)*.93,-d*cos(a)*.93,z+.055); q=(w*1.05*sin(a),-d*1.05*cos(a),z-.07)
                quill(p,q,.052,[c1,c2,'5f7046'][(i+j)%3],None,(sin(a),-cos(a),.25))
    elif style==1: # a mantle of heron feathers, a wound cloth and eye-glasses against the sand
        use('Head')
        stack(0,0,[(1.665,.178,.186,0,.004),(1.7,.196,.204,0,.004),(1.78,.198,.206,0,.008),(1.86,.14,.15,0,.014),(1.9,.05,.06,0,.02)],[dash,edge,edge,c1],14)
        strip([(-.17,-.07,1.74),(0,-.215,1.79),(.18,-.04,1.72)],.026,c1,6)
        strip([(.19,-.02,1.76),(0,-.19,1.7),(-.19,0,1.72)],.022,c1,6)
        for s in (-1,1):
            rod((s*.066,-.2,1.735),(s*.066,-.236,1.742),.05,BRASS,10,.046); rod((s*.066,-.236,1.742),(s*.066,-.242,1.743),.036,FROST,10)
            strip([(s*.11,-.2,1.735),(s*.17,-.08,1.73),(s*.19,.03,1.73)],.012,HIDE,4)
        strip([(.1,.17,1.74),(.14,.25,1.6),(.12,.27,1.42),(.16,.27,1.26)],.038,dash,6)
        stack(0,.005,[(1.385,.175,.155),(1.44,.195,.18),(1.505,.165,.16)],[dash,dash],12)
        use('Torso')
        for j,(z,w,d,long) in enumerate(((1.36,.3,.215,.34),(1.4,.27,.195,.24),(1.44,.2,.16,.16))):
            n=18-2*j
            for i in range(n):
                a=TAU*(i+.5*(j%2))/n
                if cos(a)>.8 and j==0:continue
                p=(w*sin(a),-d*cos(a),z); q=((w+.13)*sin(a),-(d+.09)*cos(a)+.02,z-long*(.85+.15*(i%2)))
                quill(p,q,.045,[('8f9aa2','2f3a44'),('c3c9c8','5a6670'),('f3efe4',None)][j][0],[('8f9aa2','2f3a44'),('c3c9c8','5a6670'),('f3efe4',None)][j][1],(sin(a),-cos(a),.4))
        use('Cape')
        for i in range(7): # the tail feathers down the back
            x=(i-3)*.075; quill((x*.7,.2,1.3),(x*1.35,.33,.62+.045*abs(i-3)),.055,'8f9aa2' if i%2 else 'c3c9c8','2f3a44',(0,1,.1))
    else: # a parka with a ruff of fur and slit glasses carved of bone
        hood(c1,deep,.0)
        use('Head')
        for i in range(17):
            a=-2.45+4.9*i/16
            p=(.19*sin(a),-.185,1.655+.2*cos(a)); q=(.275*sin(a),-.215-.03*(i%2),1.655+.285*cos(a))
            quill(p,q,.045,edge if i%2 else 'cfc4ae',None,(0,-1,.1))
        strip([(-.16,-.13,1.65),(0,-.2,1.65),(.16,-.13,1.65)],.034,BONE,6)
        for s in (-1,1):box(s*.062,-.224,1.65,.07,.02,.012,INK)
        strip([(-.15,-.12,1.655),(-.19,.03,1.67),(0,.2,1.69),(.19,.03,1.67),(.15,-.12,1.655)],.01,HIDE,4)
        use('Torso')
        stack(0,.01,[(1.36,.3,.215),(1.43,.24,.195),(1.49,.18,.17)],[edge,'cfc4ae'],14)
        tuft(0,.0,1.41,.27,.2,.09,edge,17,.03)
        for z in (1.02,1.12,1.22):rod((-.03,-.215-.01*(z>1.1),z),(.05,-.215-.01*(z>1.1),z+.004),.014,BONE,6,.008)
        use('SkirtFront'); tuft(0,0,.485,.327,.282,.075,edge,15,.012)
        use('SkirtBack'); tuft(0,0,.485,.327,.282,.075,edge,15,.012)
        for s in (-1,1):
            side(s,'Shin'); tuft(s*.14,-.004,.385,.114,.118,.09,edge,9)
            side(s,'Forearm'); tuft(.358*s+.045*s,-.055,1.09,.1,.107,.05,edge,9,.01)
        use('Hips')
        for i in range(3):rod((.2+.03*i,-.17,.86),(.21+.035*i,-.2,.72+.02*(i%2)),.012,BONE,5,.004) # hooks of walrus ivory
    wood=['6a4426','b08a54','8a6f5a'][style]
    use('Torso')
    quiver((-.15,.29,.93),(.17,.25,1.47),HIDE if style!=2 else c2,[dash,WHITE,'8fb4c4'][style])
    use('LeftItem'); bow(HAND_L,(0,1,0),(0,0,1),wood,dash,1.42)
    use('BackItem'); bow((.03,.36,1.16),unit((.55,0,.83)),(0,-.55,0),wood,dash,1.42)
    use('RightItem'); scimitar(HAND,(.1,-1,.06),.7,edge)
    use('OffItem'); blade(HAND_L,(-.12,-1,.1),.56,.032,edge)
    use('Stowed')
    for s,l in ((-1,.46),(1,.54)):
        rod((s*.262,-.05,.9),(s*.315,.05+l*.74,.9-l*.62),.036,HIDE if style!=2 else c2,8,.018)
        rod((s*.262,-.05,.9),(s*.258,-.085,.93),.043,edge,8)
        rod((s*.258,-.085,.93),(s*.246,-.19,1.0),.02,WOOD,8)
        rod((s*.246,-.19,1.0),(s*.243,-.215,1.017),.029,edge,8)
def hound(style):
    """A mastiff in its owner's colours: short coat, hanging ears, a broad jaw."""
    top,mid,low=[('8a5a32','b27a45','e6c48c'),('c39a5e','e0c08a','f6ead0'),('59636b','a9b6ba','f2f2ec')][style]
    dash=['a8512f','2f7f83','c0793a'][style]
    mask=['3a261c','7a5836','2b333a'][style]
    use('Torso')
    limb([(0,-.27,.55,.05,.07),(0,-.215,.535,.12,.15),(0,-.07,.5,.142,.175),(0,.07,.52,.126,.145),(0,.12,.53,.108,.125)],top,mid,low,12)
    use('Hips')
    limb([(0,.03,.525,.112,.128),(0,.18,.55,.112,.118),(0,.3,.55,.115,.125),(0,.375,.54,.075,.09),(0,.41,.54,.03,.035)],top,mid,low,12)
    use('Head')
    limb([(0,-.15,.57,.105,.13),(0,-.25,.645,.092,.112),(0,-.33,.7,.085,.09)],top,mid,low,12)
    limb([(0,-.27,.72,.055,.045),(0,-.32,.735,.096,.086),(0,-.395,.735,.1,.085),(0,-.455,.715,.074,.066)],top,mid,low,12)
    for s in (-1,1): # ears folded over: that is a dog and not a wolf
        a=(s*.07,-.335,.805); b=(s*.125,-.35,.79); c=(s*.142,-.375,.69); d=(s*.108,-.4,.655); e=(s*.092,-.33,.72)
        for q in ([a,b,c,e],[e,c,d]):
            face(q,mask);face(q,mask,True)
        strip([a,b,c,d],.013,mask,5)
    eyes_(.05,-.462,.752,.014,.012,INK)
    for s in (-1,1):rod((s*.05,-.455,.778),(s*.052,-.468,.78),.012,low if style!=1 else mask,5)
    use('Snout')
    limb([(0,-.42,.7,.066,.056),(0,-.52,.688,.055,.046),(0,-.58,.686,.05,.043),(0,-.6,.688,.034,.03)],mask,mask,mask,10)
    limb([(0,-.575,.722,.026,.016),(0,-.612,.712,.024,.018)],INK,n=8)
    for s in (-1,1):limb([(s*.034,-.5,.672,.018,.026),(s*.036,-.565,.652,.018,.026),(s*.03,-.59,.66,.01,.014)],mask,n=6) # the heavy lips
    use('Jaw'); limb([(0,-.4,.668,.045,.024),(0,-.52,.65,.034,.016),(0,-.57,.65,.022,.01)],'b0565a',low,low,8)
    use('Tail'); limb([(0,.36,.565,.03,.03),(0,.44,.58,.024,.024),(0,.52,.63,.02,.02)],top,mid,low,8)
    use('TailTip'); limb([(0,.5,.615,.02,.02),(0,.57,.69,.016,.016),(0,.6,.78,.012,.012),(0,.595,.81,.003,.003)],top,mid,low,8)
    paws('hound',((.058,.038,.028,.042),(.07,.044,.028,.04)),mid,low,.3)
    # the owner's scarf and a bell, so that it is never taken for a wolf
    axis=unit((0,.78,-.62)); v=cross((1,0,0),axis); n=16
    use('Head')
    def at(a,r=0,along=0):return ((.108+r)*sin(a),-.2+v[1]*(.128+r)*cos(a)+axis[1]*along,.6+v[2]*(.128+r)*cos(a)+axis[2]*along)
    strip([at(TAU*i/n) for i in range(n+1)],.026,dash,6)
    strip([at(TAU*i/n,.004,.03) for i in range(n+1)],.018,dash,6)
    c=at(pi,.02,.02)
    if style==1:
        for i in range(3):quill(at(pi+.25*(i-1),.01,0),add(at(pi+.35*(i-1),.045,0),(0,.0,-.13)),.022,'c3c9c8','2f3a44',(0,-1,0))
    elif style==2:
        for i in range(-2,3):
            p=at(pi+.35*i,.012); rod(p,add(p,(.006*i,-.004,-.06)),.011,BONE,5,.003)
    else:
        for s in (-1,1):quill(at(pi,.01,0),add(c,(s*.05,-.012,-.12)),.028,dash,None,(0,-1,0))
    stack(c[0],c[1]-.012,[(c[2]-.045,.01,.01),(c[2]-.035,.03,.03),(c[2]-.005,.026,.026),(c[2]+.008,.01,.01)],BRASS,8)

# --- the druid and the beasts a druid turns into ---------------------------------

def limb(points,top,side_=None,belly=None,n=10):
    """A body along the spine or a leg: ellipses (x,y,z,w,h) square to a path in the y-z plane."""
    side_=side_ or top; belly=belly or side_
    rows=[]
    for i,(x,y,z,w,h) in enumerate(points):
        a,b=points[max(0,i-1)],points[min(len(points)-1,i+1)]
        d=unit((0,b[1]-a[1],b[2]-a[2])); v=cross((1,0,0),d)
        rows.append([(x+w*sin(TAU*(k+.5)/n),y+v[1]*h*cos(TAU*(k+.5)/n),z+v[2]*h*cos(TAU*(k+.5)/n)) for k in range(n)])
    lying=abs(points[-1][1]-points[0][1])>=abs(points[-1][2]-points[0][2])
    flip=points[-1][1]<points[0][1]
    for j in range(len(rows)-1):
        a,b=rows[j],rows[j+1]
        for i in range(n):
            up=cos(TAU*(i+1)/n)*(-1 if flip else 1)
            c=side_ if not lying else top if up>.45 else belly if up<-.45 else side_
            face([a[i],a[(i+1)%n],b[(i+1)%n],b[i]],c)
    face(rows[0],side_,True); face(rows[-1],side_)
def spikes(y,z,w,h,length,lean,c,n=11,axis=(0,1,0),x=0):
    """Fur standing off a body: teeth around an ellipse, their tips swept along the axis."""
    v=cross((1,0,0),axis)
    def at(a,r,along):return (x+(w+r)*sin(a),y+v[1]*(h+r)*cos(a)+axis[1]*along,z+v[2]*(h+r)*cos(a)+axis[2]*along)
    for i in range(n):
        a,b=TAU*(i+.5)/n,TAU/n*.6
        q=[at(a-b,0,0),at(a,lean,length*(1 if i%2 else .74)),at(a+b,0,0)]
        face(q,c); face(q,c,True)

def shell_shield(at,c1,c2):
    rows=[]
    for d,k in ((-.015,1),(.035,.97),(.06,.5)):
        ring_=[]
        for i in range(17):
            a=pi*(i/16-.5)*1.32
            r=(.33+(.022 if i%2 else -.004))*k
            ring_.append(at(r*sin(a),-.2+r*1.28*cos(a),d))
        ring_+=[at(-.075*k,-.27*k-.02,d),at(.075*k,-.27*k-.02,d)][::-1]
        rows.append(ring_[::-1])
    surface(rows,[c1,c1])
    for i in range(1,16,2):
        a=pi*(i/16-.5)*1.32
        rod(at(.05*sin(a),-.2+.06*cos(a),.07),at(.33*sin(a),-.2+.42*cos(a),.036),.011,c2,5,.016)
    rod(at(0,-.2,.05),at(0,-.2,.085),.05,BONE,10,.03)
def druid(style):
    c1,c2,edge,deep=[('1f6e5e','4a9c7c','dfe8b8','123f3d'),('6f4d32','a37c4c','e9d7ac','34261b'),('51612f','83323c','cdb780','272d19')][style]
    leaf,glow=[('3f9a5c',FROST),('8a9a4a',LAMP),('6d8a35',EMBER)][style]
    trunk(c1,c1,deep)
    for s in (-1,1):
        legs(s,deep,HIDE,SHOE,TAN if style else leaf)
        sleeves(s,c1,edge,True,ROSY if style==2 else SKIN)
    robe(c1,c2,edge)
    belt(WOOD if style else '2f5d4a',BONE)
    use('Hips')
    for i,(x,y,c) in enumerate(((-.27,-.03,TAN),(.27,-.05,WOOD),(.2,-.16,leaf))): # pouches of seeds
        stack(x,y,[(.7,.03,.03),(.735,.055,.055),(.79,.05,.05),(.815,.022,.022),(.835,.032,.032)],[c,c,HIDE,c],8)
    use('Torso')
    if style==0: # strands of kelp over the shoulders, a shell on the chest
        stack(0,.01,[(1.30,.325,.215),(1.38,.30,.2),(1.46,.17,.155)],[deep,c2],14)
        for i in range(18):
            a=TAU*(i+.5)/18
            if abs(a-pi)>2.7:continue
            low=1.0-.09*(i%3)
            q=[(k*sin(a),-.0-k*.68*cos(a),z) for k,z in ((.17,1.47),(.335,1.38),(.36,1.24),(.345,1.12),(.355,low))]
            strip(q,.019 if i%2 else .025,leaf if i%2 else '2c7a55',5)
            for j in (2,3):face([q[j],add(q[j],(.05*cos(a),.05*sin(a),-.05)),add(q[j],(0,0,-.09))],leaf);face([q[j],add(q[j],(.05*cos(a),.05*sin(a),-.05)),add(q[j],(0,0,-.09))],leaf,True)
        for j in range(7):
            a=pi*(j/6-.5)*1.1
            rod((0,-.225,1.17),(.085*sin(a),-.23,1.17+.1*cos(a)),.012,WHITE,5,.017)
        human(SKIN,'5b7f6a',None,'3c5a4a')
        use('Head') # wet hair to the shoulders under a crown of coral
        for s in (-1,1):strip([(s*.15,.03,1.72),(s*.185,.03,1.56),(s*.17,.0,1.38),(s*.19,-.04,1.27)],.036,'5b7f6a',6)
        stack(0,.05,[(1.22,.05,.04,0,.12),(1.4,.15,.09,0,.08),(1.62,.17,.12,0,.05)],'4c6e5b',10)
        stack(0,-.002,[(1.715,.178,.186),(1.75,.18,.19)],'d9785f',14)
        for i in range(-3,4):
            a=.47*i
            p,q=(.178*sin(a),-.186*cos(a),1.74),(.2*sin(a+.08),-.21*cos(a+.08),1.87-.012*abs(i))
            rod(p,q,.014,'d9785f',5,.007)
            rod(lerp(p,q,.5),add(q,(.045*cos(a),.045*sin(a),-.02)),.008,'e8957c',5,.005)
    elif style==1: # a hood of hide under a pair of antlers, heavy fur on the shoulders
        for z,w,d,c in ((1.24,.34,.235,'5a3f28'),(1.33,.325,.225,'7d5b38'),(1.42,.25,.19,'a58458')):
            stack(0,.01,[(z-.02,w,d),(z+.05,w-.03,d-.03),(z+.09,w*.62,d*.68)],c,14)
            tuft(0,.01,z+.01,w,d,.13,c,17,.035)
        for i in range(-3,4):
            a=.3*i
            rod((.27*sin(a),-.215*cos(a)-.02,1.25),(.27*sin(a),-.225*cos(a)-.03,1.17-.02*(3-abs(i))),.014,BONE,6,.004)
        human(ROSY,'4b3220',None,'3a2616')
        hood('7d5b38','2b1d12',.02)
        use('Head')
        for s in (-1,1):
            p=[(s*.1,-.03,1.86),(s*.2,.0,1.98),(s*.31,.03,2.1),(s*.33,.02,2.25),(s*.26,-.01,2.38)]
            strip(p,.02,BONE,6)
            rod(p[1],(s*.17,-.13,2.09),.015,BONE,6,.005)
            rod(p[2],(s*.44,-.03,2.17),.016,BONE,6,.005)
            rod(p[3],(s*.43,-.02,2.36),.014,BONE,6,.004)
            rod(p[4],(s*.22,-.02,2.45),.017,BONE,6,.003)
            rod((s*.1,-.03,1.83),(s*.105,-.03,1.88),.03,'c9b083',8)
        cape('5a3f28','2b1d12',.4)
        for i in range(-4,5):
            a=.36*i
            q=[(.36*sin(a+k*.13),.32*cos(a+k*.13)-.01,.42) for k in (-1,1)]
            tip=(.39*sin(a),.35*cos(a)-.01,.27 if i%2 else .31)
            face([q[0],tip,q[1]],'7d5b38'); face([q[0],tip,q[1]],'7d5b38',True)
    else: # a wide wicker hat, a scarf the colour of berries, a basket full of herbs
        stack(0,.0,[(1.34,.24,.19),(1.42,.21,.185),(1.49,.15,.145)],c2,12)
        strip([(.1,-.16,1.42),(.15,-.22,1.28),(.12,-.235,1.12)],.036,c2,6)
        for s in (-1,1):strip([(s*.15,-.19,1.4),(s*.2,-.2,1.2),(s*.21,-.1,1.04),(s*.16,.2,1.02)],.018,HIDE,5)
        human(ROSY,'2d2320',None,'2d2320')
        use('Head')
        for s in (-1,1):strip([(s*.15,.0,1.6),(s*.175,-.05,1.48),(s*.16,-.1,1.36)],.024,'2d2320',6)
        stack(0,0,[(1.74,.4,.4,0,.03),(1.755,.41,.41,0,.03),(1.8,.24,.24),(1.88,.15,.16),(1.95,.02,.02)],['8a6a3c','c9a465','b08c50','c9a465'],18)
        for i in range(9): # a briar around the crown
            a,b=TAU*i/9,TAU*(i+1)/9
            p,q=(.205*sin(a),-.205*cos(a),1.835+.012*(i%2)),(.205*sin(b),-.205*cos(b),1.835+.012*((i+1)%2))
            rod(p,q,.013,'4a3a22',5); rod(p,add(p,(.035*sin(a),-.035*cos(a),.04)),.007,'4a3a22',4,.001)
            if i%2:stack(.232*sin(a),-.232*cos(a),[(1.815,.012,.012),(1.835,.024,.024),(1.855,.01,.01)],'c93a34',7)
        use('BackItem')
        stack(0,.31,[(.94,.13,.09),(.96,.15,.105),(1.12,.175,.125),(1.27,.19,.135),(1.3,.2,.145)],['8a6a3c','a5834a','c9a465','8a6a3c'],12)
        for i in range(9):
            a=TAU*i/9; x,y=.11*sin(a),.31+.07*cos(a); h=1.5+.05*(i%3)
            strip([(x*.7,.31+.05*cos(a),1.26),(x,y,1.4),(x*1.5,y+.03*cos(a),h)],.009,'4f6b2a',4)
            for j,z in enumerate((1.36,1.43,h)):
                q=[(x*(1+.25*j),y,z),(x*(1+.25*j)+.05*cos(a),y+.03,z+.035),(x*(1.1+.25*j),y,z+.09)]
                col=[leaf,'8fae4a','c9d06a'][(i+j)%3]
                face(q,col);face(q,col,True)
    use('Stowed') # the sickle: it cuts a rope as well as a herb
    rod((-.25,.05,.87),(-.29,.1,.72),.019,WOOD,7)
    strip([(-.25,.05,.87),(-.235,.0,.97),(-.25,-.09,1.03),(-.275,-.18,1.0),(-.285,-.22,.93)],.012,STEEL,4)
    use('LeftItem')
    a=-.48; center=(-.5,-.26,.97)
    across=(cos(a),sin(a),0); fwd=(sin(a),-cos(a),0)
    def at(x,z,d):return add(add(add(center,mul(across,x)),mul(fwd,d)),(0,0,z))
    if style==0:shell_shield(at,'efd3bd','d9947c')
    elif style==1: # a slice of an old tree with its rings
        rod(at(0,0,-.02),at(0,0,.03),.31,'4a321f',18)
        for r,c in ((.285,'b98a52'),(.235,'8f6437'),(.215,'c79a60'),(.15,'8f6437'),(.13,'c79a60'),(.06,'8f6437')):rod(at(0,0,.0),at(0,0,.033+.0012*(.3-r)*60),r,c,18)
        for i in range(5):
            b=TAU*i/5
            strip([at(.31*sin(b),.31*cos(b),.02),at(.33*sin(b+.15),.33*cos(b+.15),.05),at(.29*sin(b+.35),.29*cos(b+.35),.05)],.016,leaf,5)
    else: # woven wicker
        q=[(-.2,-.3),(.2,-.3),(.28,-.02),(.25,.28),(0,.36),(-.25,.28),(-.28,-.02)]
        surface([[at(x,z,d) for x,z in q] for d in (-.015,.02)],'8a6a3c')
        for j in range(8):
            z=-.27+j*.08; w=.2+.08*min(1,(z+.3)/.28) if z<-.02 else .28-.03*(z+.02)/.3 if z<.28 else .16
            strip([at(-w,z,.02),at(-w*.5,z+.012*(-1)**j,.036),at(0,z-.012*(-1)**j,.026),at(w*.5,z+.012*(-1)**j,.036),at(w,z,.02)],.02,'c9a465' if j%2 else 'a5834a',5)
        strip([at(x*1.02,z*1.02,.01) for x,z in q+q[:1]],.024,'5d4526',6)
    strip([at(-.1,.05,-.02),at(-.05,.05,-.17),at(.05,.05,-.17),at(.1,.05,-.02)],.022,HIDE)
    use('RightItem')
    x,y,_=HAND
    wood=['8c9a86','6a4a2c','4a3a22'][style]
    strip([(x,y,.02),(x+.014,y+.006,.4),(x-.01,y,.8),(x+.012,y-.006,1.2),(x-.006,y,1.55),(x+.03,y,1.72)],.022,wood,7)
    if style==0: # driftwood held apart by coral
        for i in range(4):
            b=TAU*i/4+.4
            strip([(x+.02,y,1.66),(x+.09*sin(b),y+.09*cos(b),1.78),(x+.08*sin(b+.3),y+.08*cos(b+.3),1.93)],.012,'d9785f',5)
            rod((x+.09*sin(b),y+.09*cos(b),1.78),(x+.14*sin(b),y+.14*cos(b),1.86),.008,'e8957c',5,.004)
    elif style==1: # a crook with feathers and bones
        strip([(x+.03,y,1.72),(x+.1,y,1.84),(x+.09,y,1.97),(x-.02,y,2.02),(x-.1,y,1.95),(x-.08,y,1.85)],.02,wood,7)
        for i,(dx,l,c) in enumerate(((-.03,.2,WHITE),(.03,.26,'8a5a34'),(0,.17,BONE))):
            p=(x+dx,y-.03,1.6); rod(p,add(p,(dx*.4,-.02,-l*.35)),.004,HIDE,4)
            r=add(p,(dx*.4,-.02,-l*.35)); t=add(r,(0,-.01,-l*.65))
            q=[r,add(lerp(r,t,.5),(.022,0,0)),t,add(lerp(r,t,.5),(-.022,0,0))]
            face(q,c);face(q,c,True)
    else: # a briar that is still in fruit
        strip([(x+.03,y,1.72),(x-.05,y+.02,1.8),(x-.03,y-.03,1.92),(x+.06,y-.02,1.97),(x+.1,y+.02,1.88)],.017,wood,6)
        for i in range(9):
            z=.5+i*.13; b=2.4*i
            rod((x,y,z),(x+.055*sin(b),y+.055*cos(b),z+.03),.009,wood,4,.001)
        for dx,z in ((-.06,1.83),(.07,1.98),(.1,1.86)):stack(x+dx,y-.02,[(z-.02,.01,.01),(z,.022,.022),(z+.02,.008,.008)],'c93a34',7)
    stack(x+.01,y,[(1.76,.008,.008),(1.84,.046,.046),(1.92,.006,.006)],[glow],6)
    rod((x,y,.8),(x+.003,y,.97),.028,HIDE,8)

# pivots of the legs as (y,z): shoulder or hip, elbow or knee, wrist or hock
BEASTS={
    "wolf":{"x":(.105,.095),"front":[(-.17,.57),(-.115,.36),(-.17,.13)],"hind":[(.31,.6),(.23,.39),(.39,.2)],"head":(-.22,.68),"jaw":(-.5,.79),"tail":(.43,.64),"tip":(.6,.52),"mid":(.07,.6)},
    "bear":{"x":(.165,.165),"front":[(-.26,.72),(-.21,.42),(-.27,.13)],"hind":[(.36,.7),(.27,.43),(.4,.16)],"head":(-.32,.84),"jaw":(-.6,.92),"tail":(.55,.76),"tip":(.6,.72),"mid":(.05,.74)},
    "cat":{"x":(.038,.036),"front":[(-.095,.185),(-.08,.11),(-.1,.035)],"hind":[(.115,.195),(.082,.125),(.142,.065)],"head":(-.12,.22),"jaw":(-.205,.275),"tail":(.17,.21),"tip":(.25,.27),"mid":(.0,.2)},
    "hound":{"x":(.098,.088),"front":[(-.16,.48),(-.11,.3),(-.155,.11)],"hind":[(.275,.51),(.2,.33),(.335,.165)],"head":(-.2,.58),"jaw":(-.42,.68),"tail":(.375,.555),"tip":(.51,.62),"mid":(.06,.52)},
    "rat":{"x":(.04,.042),"front":[(-.09,.105),(-.078,.063),(-.1,.02)],"hind":[(.1,.11),(.065,.068),(.135,.03)],"head":(-.11,.125),"jaw":(-.21,.12),"tail":(.165,.1),"tip":(.33,.05),"mid":(.0,.12)},
    "steed":{"x":(.135,.13),"front":[(-.43,1.0),(-.418,.56),(-.43,.16)],"hind":[(.45,1.06),(.37,.75),(.53,.5)],"head":(-.5,1.2),"jaw":(-.9,1.5),"tail":(.63,1.15),"tip":(.755,.85),"mid":(.04,1.06)}}
def beast_joints(kind):
    b=BEASTS[kind]
    out={"Hips":(None,(0,)+b["mid"]),"Torso":("Hips",(0,)+b["mid"]),"Head":("Torso",(0,)+b["head"]),"Snout":("Head",(0,)+b["head"]),"Jaw":("Snout",(0,)+b["jaw"]),"Tail":("Hips",(0,)+b["tail"]),"TailTip":("Tail",(0,)+b["tip"])}
    for name,s in (("Left",-1),("Right",1)):
        for parent,parts,points,x in (("Torso",("Arm","Forearm","Hand"),b["front"],b["x"][0]),("Hips",("Leg","Shin","Foot"),b["hind"],b["x"][1])):
            up=parent
            for part_,(y,z) in zip(parts,points):
                out[name+part_]=(up,(s*x,y,z)); up=name+part_
    return out
def paws(kind,radii,skin,sock,claw):
    """radii: thigh, knee, ankle and paw, for the front and the hind pair."""
    b=BEASTS[kind]
    for s in (-1,1):
        for parts,points,x,r in ((("Arm","Forearm","Hand"),b["front"],b["x"][0],radii[0]),(("Leg","Shin","Foot"),b["hind"],b["x"][1],radii[1])):
            (ay,az),(by,bz),(cy,cz)=points
            x*=s
            side(s,parts[0]); limb([(x*.8,ay+(ay-by)*.18,az+(az-bz)*.32,r[0]*.55,r[0]*.8),(x,ay,az,r[0],r[0]*1.3),(x,(ay+by)/2,(az+bz)/2,r[0]*.82,r[0]),(x,by,bz,r[1],r[1]*1.1),(x,by,bz-r[1]*.6,r[1]*.6,r[1]*.6)],skin)
            side(s,parts[1]); limb([(x,by+(by-cy)*.05,bz+r[1]*.4,r[1]*.75,r[1]*.8),(x,by,bz-r[1]*.3,r[1],r[1]*1.1),(x,cy,cz,r[2],r[2]*1.05),(x,cy,cz-r[2]*.4,r[2]*.7,r[2]*.7)],skin if parts[0]=="Leg" else sock)
            side(s,parts[2]); toe=cy-r[3]*(1.2 if parts[0]=="Arm" else 2.0)
            limb([(x,cy,cz+r[2]*.3,r[2]*.9,r[2]*.95),(x,(cy+toe)/2+r[3]*.35,r[3]*.9,r[2]*.95,r[2]),(x,(cy+toe)/2+r[3]*.35,r[3]*.3,r[2]*.8,r[2]*.8)],sock)
            stack(x,toe+r[3]*.45,[(0,r[3]*.9,r[3]*1.25),(r[3]*.4,r[3],r[3]*1.4),(r[3]*.85,r[3]*.8,r[3]*1.05),(r[3]*1.05,r[3]*.4,r[3]*.5)],sock,9)
            for k in (-1,0,1):
                q=(x+k*r[3]*.55,toe-r[3]*(.75 if k else .95),r[3]*.4)
                rod(q,add(q,(0,-r[3]*claw,-r[3]*.3)),r[3]*.14,INK if kind!="bear" else BONE,4,.001)
def token(style,y,z,w,h,axis,k):
    """What tells a druid's beast from any other: the same thing the druid wears."""
    v=cross((1,0,0),axis); n=14
    def at(a,r=0,along=0):return ((w+r)*sin(a),y+v[1]*(h+r)*cos(a)+axis[1]*along,z+v[2]*(h+r)*cos(a)+axis[2]*along)
    if style==0: # strands of kelp and a shell
        strip([at(TAU*i/n) for i in range(n+1)],.012*k,'2c7a55',5)
        for i in range(7):
            a=pi+.5*(i-3)
            strip([at(a),at(a+.1,.02*k,.05*k),add(at(a,.012*k,.08*k),(0,0,-.09*k*(1.4-abs(i-3)*.2)))],.011*k,'3f9a5c' if i%2 else '2c7a55',4)
        c=at(pi,.02*k)
        for j in range(5):rod(c,add(c,(.034*k*(j-2),-.012*k,-.05*k)),.008*k,WHITE,4,.011*k)
    elif style==1: # a string of bones
        strip([at(TAU*i/n) for i in range(n+1)],.008*k,HIDE,5)
        for i in range(-3,4):
            p=at(pi+.42*i,.006*k); rod(p,add(p,(.012*k*i,0,-.075*k*(1.3-abs(i)*.18))),.013*k,BONE,5,.004*k)
        c=at(pi,.012*k); rod(add(c,(0,-.006*k,-.02*k)),add(c,(0,-.022*k,-.02*k)),.026*k,'c9b083',8)
    else: # a briar with its fruit
        strip([at(TAU*i/n,.006*k*(i%2)) for i in range(n+1)],.011*k,'5d4526',5)
        for i in range(n):
            a=TAU*i/n; rod(at(a),at(a,.036*k,.012*k*(-1)**i),.007*k,'5d4526',4,.001)
            if i%3==0:
                p=at(a,.02*k); stack(p[0],p[1],[(p[2]-.018*k,.008*k,.008*k),(p[2],.019*k,.019*k),(p[2]+.016*k,.006*k,.006*k)],'c93a34',6)
def fur(style):return ['29514c 5f877c c3d2b8','4a301d 8f6038 dfc193','231d2a 4c3c4c 8d6a68','2b3350 55648f c6d2ee'][style].split() # the fourth is a spirit
def eyes_(x,y,z,w,h,c):
    for s in (-1,1):gem(s*x,y,z,w,h,c)
def wolf(style):
    top,mid,low=fur(style)
    use('Torso')
    limb([(0,-.29,.63,.06,.09),(0,-.23,.61,.13,.17),(0,-.07,.58,.155,.2),(0,.08,.6,.14,.165),(0,.13,.61,.12,.145)],top,mid,low,12)
    spikes(-.12,.6,.15,.19,.16,.03,top,13); spikes(-.03,.6,.14,.175,.15,.02,mid,13)
    use('Hips')
    limb([(0,.04,.605,.125,.15),(0,.2,.63,.13,.145),(0,.34,.63,.125,.14),(0,.43,.62,.08,.1),(0,.47,.62,.03,.04)],top,mid,low,12)
    spikes(.18,.63,.125,.14,.13,.012,top,11)
    axis=unit((0,.78,-.62))
    use('Head')
    limb([(0,-.16,.655,.12,.15),(0,-.3,.75,.115,.135),(0,-.41,.83,.1,.1)],top,mid,low,12)
    spikes(-.3,.75,.115,.135,.17,.055,mid,13,axis); spikes(-.23,.7,.12,.145,.17,.05,top,13,axis)
    limb([(0,-.33,.84,.06,.05),(0,-.39,.855,.105,.095),(0,-.47,.85,.105,.09),(0,-.545,.825,.07,.062)],top,mid,low,12)
    for s in (-1,1):
        rod((s*.066,-.395,.925),(s*.082,-.385,1.045),.042,top,4,.002); rod((s*.066,-.41,.93),(s*.08,-.402,1.015),.026,low,4,.002)
        front([(s*.1,.87),(s*.155,.80),(s*.1,.765),(s*.07,.8)],mid,-.455,.05)
    eyes_(.058,-.545,.862,.017,.013,AMBER)
    use('Snout')
    limb([(0,-.51,.815,.06,.05),(0,-.63,.8,.044,.037),(0,-.7,.798,.034,.03),(0,-.715,.8,.02,.018)],top,mid,low,10)
    limb([(0,-.685,.822,.022,.014),(0,-.725,.815,.02,.016)],INK,n=8)
    for s in (-1,1):
        rod((s*.024,-.68,.775),(s*.022,-.682,.742),.007,WHITE,5,.001)
        for j in range(3):rod((s*.035,-.62+j*.03,.778),(s*.034,-.62+j*.03,.762),.005,WHITE,4,.001)
    use('Jaw'); limb([(0,-.47,.785,.05,.028),(0,-.6,.768,.034,.018),(0,-.68,.768,.02,.01)],'7a3a3a',mid,low,8)
    for s in (-1,1):rod((s*.018,-.665,.775),(s*.017,-.667,.8),.006,WHITE,5,.001)
    use('Tail'); limb([(0,.41,.645,.035,.035),(0,.5,.6,.05,.05),(0,.61,.51,.058,.06)],top,mid,mid,9)
    use('TailTip'); limb([(0,.58,.535,.055,.057),(0,.7,.42,.052,.054),(0,.78,.33,.03,.03),(0,.82,.28,.005,.005)],top,mid,low,9)
    paws('wolf',((.062,.042,.03,.045),(.078,.05,.03,.043)),mid,low,.5)
    use('Head'); token(style,-.265,.725,.128,.152,axis,1.0)
def bear(style):
    top,mid,low=fur(style)
    muzzle=[('c9b48c'),('c99a62'),('a98a78')][style]
    use('Torso')
    limb([(0,-.4,.78,.09,.12),(0,-.33,.77,.2,.24),(0,-.14,.755,.24,.285),(0,.05,.755,.25,.275),(0,.12,.755,.23,.25)],top,mid,mid,14)
    spikes(-.18,.76,.23,.275,.17,.02,top,17); spikes(-.02,.76,.24,.275,.16,.012,mid,17)
    use('Hips')
    limb([(0,.0,.755,.235,.255),(0,.2,.755,.255,.28),(0,.39,.73,.235,.26),(0,.53,.7,.15,.17),(0,.58,.7,.05,.06)],top,mid,mid,14)
    spikes(.2,.755,.25,.275,.16,.012,top,17); spikes(.34,.735,.235,.26,.14,.012,mid,15)
    axis=unit((0,.85,-.52))
    use('Head')
    limb([(0,-.24,.83,.19,.21),(0,-.38,.91,.175,.18),(0,-.48,.96,.14,.14)],top,mid,mid,14)
    spikes(-.36,.9,.175,.185,.16,.03,mid,15,axis)
    limb([(0,-.4,.99,.08,.07),(0,-.45,1.0,.15,.135),(0,-.55,.985,.148,.13),(0,-.625,.95,.1,.09)],top,mid,mid,12)
    for s in (-1,1):
        limb([(s*.115,-.47,1.09,.02,.02),(s*.12,-.465,1.115,.052,.026),(s*.122,-.46,1.15,.045,.022),(s*.122,-.46,1.172,.015,.01)],top,n=8)
        limb([(s*.12,-.49,1.105,.012,.012),(s*.12,-.487,1.12,.032,.012),(s*.121,-.485,1.145,.026,.01)],muzzle,n=8)
    eyes_(.068,-.63,1.0,.015,.013,AMBER)
    use('Snout')
    limb([(0,-.58,.925,.085,.072),(0,-.7,.905,.066,.053),(0,-.75,.905,.05,.042),(0,-.765,.907,.025,.022)],muzzle,muzzle,muzzle,10)
    limb([(0,-.73,.937,.032,.018),(0,-.775,.928,.03,.022)],INK,n=8)
    for s in (-1,1):rod((s*.034,-.72,.872),(s*.032,-.722,.83),.01,WHITE,5,.001)
    use('Jaw'); limb([(0,-.56,.9,.07,.035),(0,-.68,.872,.05,.022),(0,-.74,.87,.03,.012)],'7a3a3a',muzzle,muzzle,8)
    use('Tail'); limb([(0,.53,.77,.045,.045),(0,.6,.73,.05,.05),(0,.64,.69,.01,.01)],top,n=8)
    use('TailTip'); limb([(0,.59,.735,.03,.03),(0,.62,.71,.02,.02)],top,n=6)
    paws('bear',((.115,.088,.075,.088),(.135,.095,.075,.085)),mid,top,1.0)
    use('Head'); token(style,-.35,.895,.185,.195,axis,1.45)
def cat(style):
    top,mid,low=fur(style)
    use('Torso')
    limb([(0,-.15,.205,.025,.035),(0,-.125,.2,.048,.062),(0,-.04,.195,.058,.07),(0,.02,.2,.054,.064)],top,mid,low,10)
    use('Hips')
    limb([(0,-.02,.198,.053,.063),(0,.07,.205,.058,.066),(0,.14,.202,.05,.056),(0,.175,.202,.018,.022)],top,mid,low,10)
    for y,w,h in ((-.06,.0585,.0705),(.0,.057,.067),(.07,.0595,.0675),(.12,.054,.0605)): # stripes across the back
        for s in (-1,1):strip([(s*w*sin(b),y+.006*b,.2+h*cos(b)) for b in (.1,.6,1.1,1.6)],.0055,INK if style!=1 else '3a2314',4)
    use('Head')
    limb([(0,-.09,.215,.045,.05),(0,-.145,.255,.042,.043),(0,-.165,.28,.035,.03)],top,mid,low,10)
    limb([(0,-.135,.3,.025,.025),(0,-.155,.303,.058,.052),(0,-.19,.302,.06,.052),(0,-.218,.29,.036,.034)],top,mid,low,12)
    for s in (-1,1):
        rod((s*.036,-.165,.342),(s*.046,-.16,.395),.024,top,4,.001); rod((s*.036,-.172,.345),(s*.045,-.169,.382),.014,'c98a6b',4,.001)
        for j in range(3):rod((s*.02,-.236,.28-.004*j),(s*.085,-.23,.29-.012*j),.0012,WHITE,3)
    eyes_(.026,-.217,.308,.0115,.0105,EYE if style!=1 else AMBER)
    use('Snout'); limb([(0,-.205,.281,.03,.022),(0,-.235,.277,.02,.014),(0,-.243,.278,.008,.006)],low,n=8)
    gem(0,-.243,.286,.006,.005,'c98a6b')
    use('Jaw'); limb([(0,-.2,.268,.02,.01),(0,-.232,.264,.012,.006)],low,n=7)
    use('Tail'); limb([(0,.165,.212,.014,.014),(0,.21,.225,.015,.015),(0,.255,.275,.0155,.0155)],top,mid,mid,7)
    use('TailTip'); limb([(0,.245,.262,.0155,.0155),(0,.275,.34,.0155,.0155),(0,.262,.415,.014,.014),(0,.235,.445,.004,.004)],top,mid,mid,7)
    paws('cat',((.026,.018,.0135,.0185),(.033,.021,.0135,.018)),mid,low,.35)
    use('Head')
    if style<3:token(style,-.128,.24,.05,.054,unit((0,.8,-.6)),.42)
    else:
        strip([(.052*sin(TAU*i/12),-.128+.034*cos(TAU*i/12),.235+.05*cos(TAU*i/12)) for i in range(13)],.0075,'3a5fb0',5); charm((0,-.178,.185),.75)

# --- those who come when called ---------------------------------------------------

def charm(at,k=1.0):
    """The star every familiar wears: a spirit in the shape of a beast."""
    x,y,z=at
    for a in range(4):
        b=a*pi/2; rod((x,y,z),(x+.03*k*sin(b),y-.004*k,z+.03*k*cos(b)),.009*k,EYE,4,.001)
    rod((x,y,z),(x,y-.012*k,z),.011*k,EYE,6)
def bird_joints(kind):
    out={"Hips":(None,(0,0,.17)),"Torso":("Hips",(0,0,.17)),"Head":("Torso",(0,-.02,.33)),"Folded":("Torso",(0,0,.2)),"Tail":("Hips",(0,.06,.12))}
    for name,s in (("Left",-1),("Right",1)):
        out[name+"Wing"]=("Torso",(s*.075,.02,.3)); out[name+"Tip"]=(name+"Wing",(s*.3,.02,.31)); out[name+"Foot"]=("Hips",(s*.04,0,.07))
    return out
def pinion(root,tip,chord,c1,c2,n,s):
    """A row of feathers from the leading edge down; seen from both sides."""
    for i in range(n):
        t=(i+.5)/n; a=lerp(root,tip,i/n); b=lerp(root,tip,(i+1)/n); long=chord[0]*(1-t)+chord[1]*t
        lean=s*.12*t*long
        q=[a,b,(b[0]+lean,b[1]+.004*(i%2),b[2]-long*(.93 if i%2 else 1.0)),((a[0]+b[0])/2+lean,a[1]+.004,(a[2]+b[2])/2-long*1.09),(a[0]+lean,a[1]+.004*(i%2),a[2]-long*(.93 if i%2 else 1.0))]
        c=c1 if i%2 else c2; face(q,c); face(q,c,True)
def bird(style):
    """owl, raven, hawk: upright at rest; in flight the whole body leans forward."""
    back,wing,breast,mark,beak=[('8a6a48','b08a5c','efe0c2','6b4c30','e0b050'),('1b2230','2b3850','2a3244','3d5272','3a3f4a'),('6b4630','8a5e3e','f0e2c8','5a3826','e8b13c')][style]
    slim=[1.0,.86,.86][style]
    use('Torso')
    stack(0,0,[(.07,.03,.03,0,.02),(.12,.075*slim,.07*slim,0,.006),(.2,.1*slim,.09*slim),(.28,.092*slim,.085*slim,0,-.004),(.34,.06*slim,.062*slim,0,-.012)],[breast,breast,breast,back],12)
    stack(0,.018,[(.09,.04,.03,0,.03),(.2,.098*slim,.088*slim),(.3,.09*slim,.082*slim),(.35,.05*slim,.05*slim)],back,12) # the back is darker than the breast
    use('Hips'); stack(0,.012,[(.075,.03,.03,0,.02),(.11,.06*slim,.06*slim),(.16,.075*slim,.072*slim)],breast,10)
    use('Torso')
    if style!=1:
        for j in range(4):
            for i in range(-2,3):
                a=i*.42+(j%2)*.2; w=.1*slim
                gem(w*sin(a),-.0885*slim*cos(a)-.006,.15+j*.038,.009,.012 if style==0 else .006,mark)
    use('Folded')
    for s in (-1,1):
        for (y0,z0,y1,z1,w,c) in ((-.02,.31,.04,.14,.05,back),(.0,.29,.075,.09,.045,wing),(.03,.25,.1,.05,.03,mark)):
            limb([(s*.085*slim,y0,z0,.012,w*.4),(s*.1*slim,(y0*2+y1)/3,(z0*2+z1)/3,.018,w),(s*.088*slim,(y0+y1*2)/3,(z0+z1*2)/3,.016,w*.9),(s*.055*slim,y1,z1,.006,.012)],c,n=8)
    for s in (-1,1):
        name="Left" if s<0 else "Right"; long=[.3,.34,.36][style]
        use(name+'Wing')
        root,elbow=(s*.06,.02,.33),(s*.3,.018,.345)
        rod(root,elbow,.02,back,6,.016)
        pinion(root,elbow,(.17,.2),wing,mark,5,s); pinion(add(root,(0,.008,0)),add(elbow,(0,.008,0)),(.08,.09),back,wing,5,s)
        use(name+'Tip')
        tip=(s*(.3+long),.016,.29); rod(elbow,tip,.015,back,6,.004)
        pinion(elbow,tip,(.2,.1),mark,wing,6,s); pinion(add(elbow,(0,.008,0)),add(tip,(0,.008,0)),(.09,.03),back,wing,6,s)
    use('Tail')
    for i in range(-2,3):
        a=i*.13; q=[(i*.012-.012,.055,.13),(i*.012+.012,.055,.13),(.17*sin(a)+.02,.13+.01*abs(i),-.01),(.17*sin(a)-.02,.13+.01*abs(i),-.01)]
        face(q,wing if i%2 else mark); face(q,wing if i%2 else mark,True)
    for s in (-1,1):
        side(s,'Foot')
        rod((s*.04,0,.1),(s*.04,-.008,.02),.02 if style==0 else .011,breast if style==0 else beak,6,.01)
        for a in (-.6,0,.6,pi):rod((s*.04,-.008,.014),(s*.04+.045*sin(a),-.008-.045*cos(a),.006),.008,beak,5,.003)
    use('Head')
    if style==0:
        stack(0,-.012,[(.31,.05,.05),(.34,.088,.08),(.4,.105,.088),(.45,.088,.078),(.475,.03,.03)],back,14)
        for s in (-1,1):
            rod((s*.043,-.088,.402),(s*.045,-.106,.402),.05,breast,12,.044); rod((s*.043,-.104,.405),(s*.043,-.111,.405),.026,EYE,10); rod((s*.041,-.109,.405),(s*.041,-.114,.405),.012,INK,8)
            rod((s*.06,-.02,.455),(s*.085,-.015,.525),.024,mark,4,.002)
        rod((0,-.1,.392),(0,-.122,.362),.013,beak,5,.002)
    else:
        stack(0,-.015,[(.31,.045,.048),(.35,.062,.064),(.4,.066,.07),(.435,.05,.056),(.45,.02,.022)],back if style==1 else mark,12)
        if style==2:stack(0,-.02,[(.325,.05,.055),(.355,.06,.064),(.372,.055,.062)],breast,12)
        for s in (-1,1):rod((s*.05,-.052,.402),(s*.064,-.058,.403),.013,EYE,8)
        if style==1:limb([(0,-.075,.395,.022,.022),(0,-.12,.392,.016,.02),(0,-.165,.378,.004,.006)],beak,n=6)
        else:
            limb([(0,-.075,.395,.02,.02),(0,-.105,.392,.014,.017),(0,-.125,.372,.004,.008)],beak,n=6); rod((0,-.07,.395),(0,-.085,.395),.024,'e8b13c',6,.02)
    use('Torso'); charm((0,-.098*slim-.012,.292),1.25)
def owl(style):bird(0)
def raven(style):bird(1)
def hawk(style):bird(2)
def rat(style):
    top,mid,low=('4d4a5e','6f6b82','c9c2d2')
    use('Torso'); limb([(0,-.13,.13,.02,.028),(0,-.1,.125,.046,.056),(0,-.02,.122,.054,.064),(0,.03,.122,.05,.06)],top,mid,low,10)
    use('Hips'); limb([(0,-.01,.122,.052,.062),(0,.07,.125,.06,.07),(0,.14,.118,.048,.054),(0,.175,.108,.014,.018)],top,mid,low,10)
    use('Head'); limb([(0,-.1,.13,.042,.046),(0,-.16,.14,.044,.045),(0,-.2,.134,.034,.034)],top,mid,low,10)
    for s in (-1,1):
        rod((s*.032,-.148,.17),(s*.05,-.14,.196),.026,mid,8,.022); rod((s*.034,-.152,.172),(s*.05,-.147,.194),.018,'c98a8a',8,.014)
        rod((s*.03,-.19,.152),(s*.037,-.2,.154),.009,EYE,6)
        for j in range(3):rod((s*.012,-.252,.122),(s*.07,-.245,.132-.012*j),.0014,WHITE,3)
    use('Snout'); limb([(0,-.19,.13,.032,.03),(0,-.235,.122,.018,.018),(0,-.26,.12,.007,.008)],mid,mid,low,8); rod((0,-.255,.121),(0,-.268,.122),.009,'d99a9a',6,.005)
    use('Jaw'); limb([(0,-.19,.112,.02,.01),(0,-.24,.106,.01,.006)],low,n=7)
    use('Tail'); limb([(0,.16,.105,.013,.013),(0,.24,.075,.011,.011),(0,.34,.05,.0095,.0095)],'c98a8a',n=6)
    use('TailTip'); limb([(0,.33,.052,.0095,.0095),(0,.43,.035,.007,.007),(0,.53,.05,.002,.002)],'c98a8a',n=6)
    paws('rat',((.03,.017,.011,.014),(.038,.02,.012,.016)),mid,'c98a8a',.4)
    use('Head'); strip([(.045*sin(TAU*i/10),-.115,.13+.05*cos(TAU*i/10)) for i in range(11)],.007,'3a5fb0',5); charm((0,-.125,.078),.7)
def wrap(y0,y1,z,w,h,reach,c,edge,n=10):
    """Cloth over a back: from one side of the barrel to the other."""
    at=lambda y,a,r:((w+r)*sin(a),y,z+(h+r)*cos(a))
    for i in range(n):
        a,b=-reach+2*reach*i/n,-reach+2*reach*(i+1)/n
        face([at(y0,a,.018),at(y0,b,.018),at(y1,b,.018),at(y1,a,.018)],c,True)
        face([at(y0,a,.018),at(y0,b,.018),at(y1,b,.018),at(y1,a,.018)],c)
    line=[at(y0,-reach+2*reach*i/n,.02) for i in range(n+1)]+[at(y1,reach-2*reach*i/n,.02) for i in range(n+1)]
    strip(line+line[:1],.014,edge,5)
def steed(style):
    """celestial, fey, fiend: a horse of light, an elk of the thicket, a horse of cinders."""
    top,mid,low=[('f6eed8','fbf6ea','d8cdb4'),('5c3d28','845d3b','cfae82'),('17151d','25212b','3a3038')][style]
    sock=['e9d9ae','3b281c','120f14'][style]; hoof=[BRASS,INK,'0d0b10'][style]
    cloth_,edge=[('2f62a8',BRASS),('2f6b45','c9d879'),('7c1d22',RUST)][style]
    use('Torso')
    limb([(0,-.68,1.13,.08,.12),(0,-.6,1.11,.18,.23),(0,-.42,1.08,.235,.285),(0,-.12,1.04,.25,.29),(0,.08,1.04,.24,.28)],top,mid,low,14)
    use('Hips')
    limb([(0,-.02,1.04,.238,.278),(0,.2,1.06,.24,.27),(0,.42,1.09,.235,.255),(0,.58,1.08,.17,.2),(0,.665,1.1,.06,.08)],top,mid,low,14)
    use('Head')
    limb([(0,-.46,1.14,.15,.21),(0,-.6,1.36,.115,.17),(0,-.71,1.56,.085,.13),(0,-.775,1.69,.07,.09)],top,mid,low,12)
    limb([(0,-.72,1.72,.04,.05),(0,-.79,1.7,.083,.095),(0,-.9,1.59,.076,.1),(0,-1.02,1.44,.056,.072)],top,mid,low,12)
    for s in (-1,1):
        rod((s*.045,-.755,1.76),(s*(.07 if style!=1 else .12),-.75,1.9 if style!=1 else 1.84),.034,top,5,.002)
        rod((s*.066,-.85,1.655),(s*.09,-.857,1.66),.022,[INK,INK,EMBER][style],8,.016)
        if style==0:rod((s*.088,-.852,1.667),(s*.094,-.857,1.668),.007,WHITE,5)
    use('Snout')
    limb([(0,-1.0,1.46,.056,.073),(0,-1.09,1.36,.053,.06),(0,-1.125,1.32,.046,.05),(0,-1.145,1.3,.02,.024)],mid if style else 'e8c9b4',sock if style==1 else mid,mid,10)
    for s in (-1,1):rod((s*.03,-1.135,1.345),(s*.036,-1.15,1.348),.012,INK if style<2 else EMBER,6,.008)
    use('Jaw'); limb([(0,-.93,1.47,.045,.03),(0,-1.04,1.345,.034,.024),(0,-1.09,1.29,.02,.014)],low,n=8)
    use('Head') # mane, antlers or horns
    for i in range(10):
        t=i/9; p=(0,-.42-.36*t+.09*(1-t),1.36+.41*t)
        if style==0:
            for s in (-1,1):rod(p,add(p,(s*(.09+.03*(i%2)),.05,-.2-.04*(i%3))),.036,'ffe3a0' if (i+s)%3 else LAMP,5,.004)
        elif style==2:
            rod(p,add(p,(.03*(-1)**i,.13,.17+.05*(i%3))),.04,EMBER if i%2 else 'ff5a2a',5,.002); rod(p,add(p,(-.04*(-1)**i,.09,.09)),.034,'ffd27a',5,.002)
    if style==0:rod((0,-.84,1.76),(0,-.93,1.64),.03,'ffe3a0',5,.004); gem(0,-.905,1.66,.02,.028,LAMP)
    if style==1:
        spikes(-.5,1.24,.15,.2,.16,.02,'3b281c',13,unit((0,.55,-.83)))
        for s in (-1,1):
            beam=[(s*.045,-.76,1.77),(s*.17,-.7,1.88),(s*.33,-.68,1.98),(s*.43,-.78,2.08)]
            strip(beam,.024,'d8c39a',6); rod(beam[3],(s*.45,-.9,2.15),.021,'d8c39a',6,.003)
            for a,b in ((beam[0],(s*.09,-.93,1.9)),(beam[1],(s*.2,-.88,2.02)),(beam[2],(s*.36,-.56,2.14)),(beam[3],(s*.56,-.74,2.14))):
                rod(a,b,.019,'d8c39a',6,.003); gem(b[0],b[1],b[2],.012,.016,'8ff5d8')
            for (x,y,z) in ((s*.17,-.68,1.86),(s*.27,-.7,1.93),(s*.4,-.76,2.03)):
                for a in (-.7,.2,1.1):quill((x,y,z),(x+.06*sin(a),y+.02,z-.09*cos(a)),.018,'5fae57','8fd07a')
    if style==2:
        for s in (-1,1):
            curl=[(s*(.055+.12*sin(.5*i)),-.77+.13*(1-cos(.75*i)),1.76+.1*sin(.8*i)-.012*i) for i in range(7)]
            for i,(a,b) in enumerate(zip(curl,curl[1:])):rod(a,b,.036-.005*i,'8d7a66' if i%2 else '6b5a4c',7,.031-.005*i)
    use('Tail')
    if style==1:limb([(0,.62,1.14,.04,.04),(0,.7,1.08,.05,.05),(0,.73,1.0,.012,.012)],top,low,low,8); use('TailTip'); limb([(0,.7,1.04,.03,.03),(0,.74,.96,.006,.006)],low,n=6)
    else:
        c=['ffe3a0',None,'ff5a2a'][style]
        limb([(0,.62,1.16,.03,.03),(0,.7,1.12,.05,.05),(0,.75,.95,.06,.065),(0,.76,.83,.055,.06)],c,n=8)
        use('TailTip'); limb([(0,.755,.88,.055,.06),(0,.78,.7,.05,.055),(0,.8,.52,.035,.04),(0,.82,.4,.006,.006)],[LAMP,None,EMBER][style],n=8)
    for s in (-1,1): # front legs bend at the knee, hind ones at the hock
        x=s*.135
        side(s,'Arm'); limb([(x*.8,-.4,1.17,.07,.13),(x,-.43,1.0,.09,.135),(x,-.42,.78,.062,.08),(x,-.415,.57,.05,.057),(x,-.415,.51,.03,.034)],mid,n=10)
        side(s,'Forearm'); limb([(x,-.415,.6,.036,.042),(x,-.418,.56,.049,.058),(x,-.425,.38,.036,.04),(x,-.43,.19,.043,.05),(x,-.43,.14,.03,.034)],mid if style!=1 else sock,sock,sock,9)
        side(s,'Hand'); hooves(x,-.43,-.47,sock,hoof,style)
        x=s*.13
        side(s,'Leg'); limb([(x*.6,.4,1.24,.08,.15),(x,.45,1.06,.115,.18),(x,.4,.88,.09,.135),(x,.37,.75,.066,.085),(x,.36,.68,.03,.04)],mid,n=10)
        side(s,'Shin'); limb([(x,.355,.79,.045,.065),(x,.38,.74,.06,.075),(x,.47,.61,.045,.055),(x,.53,.51,.044,.058),(x,.54,.46,.028,.034)],mid,n=9)
        side(s,'Foot'); limb([(x,.535,.55,.03,.042),(x,.53,.49,.045,.055),(x,.522,.34,.036,.04),(x,.515,.18,.044,.05),(x,.51,.13,.03,.034)],mid if style!=1 else sock,sock,sock,9); hooves(x,.51,.475,sock,hoof,style)
    use('Torso') # the saddle keeps clear of the withers
    wrap(-.36,.07,1.045,.247,.287,1.75,cloth_,edge)
    limb([(0,-.3,1.35,.05,.03),(0,-.27,1.43,.065,.035),(0,-.2,1.37,.12,.035),(0,-.05,1.355,.15,.035)],HIDE,WOOD,HIDE,10)
    use('Hips'); limb([(0,-.06,1.355,.15,.035),(0,.06,1.37,.155,.04),(0,.14,1.44,.12,.035),(0,.16,1.46,.05,.02)],HIDE,WOOD,HIDE,10)
    use('Torso')
    for s in (-1,1):
        strip([(s*.2,-.1,1.29),(s*.285,-.11,1.05),(s*.29,-.11,.92)],.014,HIDE,5)
        strip([(s*.29+.055*sin(TAU*i/8),-.11,.875+.055*cos(TAU*i/8)) for i in range(9)],.011,BRASS if style!=2 else RUST,5)
    use('Head') # the bridle
    loop=[(.083*sin(TAU*i/12),-.935-.05*cos(TAU*i/12),1.545-.09*cos(TAU*i/12)) for i in range(13)]
    strip(loop,.011,HIDE,5)
    for s in (-1,1):
        strip([(s*.08,-.935,1.545),(s*.087,-.8,1.7),(s*.03,-.75,1.78)],.01,HIDE,5); rod((s*.078,-.93,1.545),(s*.094,-.93,1.545),.018,edge if edge in METALS else BRASS,8)
        strip([(s*.088,-.93,1.54),(s*.14,-.62,1.44),(s*.1,-.34,1.47)],.009,HIDE,5)
def hooves(x,y,toe,sock,hoof,style):
    limb([(x,y,.19,.036,.042),(x,(y+toe)/2,.11,.037,.042),(x,toe+.004,.06,.03,.034)],sock,n=8)
    if style!=2: # feathered fetlocks
        for a in (-1.2,-.4,.4,1.2):rod((x+.03*sin(a),y+.03*cos(a),.16),(x+.055*sin(a),y+.06*cos(a),.06),.02,sock,4,.003)
    stack(x,toe,[(.0,.062,.074,0,-.006),(.05,.054,.064),(.085,.046,.052,0,.006)],[EMBER if style==2 else hoof,hoof],9)
def deadhead(skin,hair):
    """Sunken sockets with a cold light, no lips, a jaw that does not close."""
    use('Head')
    stack(0,0,[(1.36,.095,.09),(1.5,.08,.085)],skin,10)
    stack(0,-.01,[(1.54,.115,.125,0,-.02),(1.6,.142,.158),(1.7,.152,.168),(1.77,.13,.145),(1.815,.06,.07)],skin,14)
    stack(0,-.02,[(1.43,.055,.06,0,-.035),(1.455,.095,.1,0,-.03),(1.49,.1,.1,0,-.018)],[skin,'5c6b52'],12)
    front([(-.07,1.545),(.07,1.545),(.06,1.49),(-.06,1.49)],BLACK,-.142,.03)
    for i in range(-2,3):
        box(i*.024,-.157,1.543,.016,.014,.022,BONE); box(i*.024,-.152,1.494,.016,.014,.018,BONE)
    for s in (-1,1):
        front([(s*.02,1.668),(s*.105,1.672),(s*.095,1.612),(s*.035,1.606)],BLACK,-.164,.018)
        rod((s*.06,-.172,1.638),(s*.06,-.184,1.638),.014,'8ff5d8',7)
        strip([(s*.018,-.18,1.675),(s*.11,-.162,1.682)],.012,'5c6b52',5)
        rod((s*.145,0,1.632),(s*.168,.012,1.63),.03,skin,7,.018)
    gem(0,-.178,1.598,.016,.02,BLACK)
    for i in range(9): # what is left of the hair
        a=pi*.35+i*pi*1.3/8; rod((.14*sin(a),-.14*cos(a),1.74),(.19*sin(a),-.17*cos(a),1.56-.04*(i%3)),.022,hair,4,.003)
def claws(s,skin):
    side(s,'Forearm')
    stack(.41*s,-.111,[(.84,.045,.05),(.89,.06,.055),(.95,.05,.052)],skin,8)
    for i in range(4):
        x=.41*s+(i-1.5)*.027; rod((x,-.13,.86),(x+(i-1.5)*.006,-.165,.79),.014,skin,5,.01); rod((x+(i-1.5)*.006,-.165,.79),(x+(i-1.5)*.008,-.19,.76),.009,BONE,5,.001)
def zombie_guard(style):
    skin='7f9176'; c1,c2,edge=('343b38','4a5450','7a5238')
    trunk(INK,c1,INK)
    for s in (-1,1):
        legs(s,INK,'262b30',SHOE,edge,'3a4147' if s>0 else None)
        sleeves(s,INK,'2f353a',False,skin,(edge,'3a4147') if s>0 else None); claws(s,skin)
        if s<0: # the arm that lost its plates
            side(s,'Arm'); stack(-.358,0,[(1.1,.1,.106,-.03,-.015),(1.25,.108,.115,-.015,0),(1.36,.12,.13)],skin,10)
    skirt([(.5,.29,.24),(.54,.295,.245),(.72,.272,.212),(.88,.25,.18)],[edge,c1,c1])
    use('Torso')
    stack(0,0,[(.94,.255,.19),(1.05,.275,.21),(1.24,.33,.235),(1.35,.325,.215),(1.44,.19,.16)],[DARK,'3a4147','2f353a','3a4147'],14)
    front([(-.02,1.32),(.17,1.3),(.1,1.07),(.02,1.12)],skin,-.24,.03) # the hole that killed him
    for i in range(3):strip([(.0+.012*i,-.262,1.28-.06*i),(.09,-.268,1.262-.06*i),(.14,-.25,1.28-.06*i)],.011,BONE,5)
    chain([(-.3,-.12,1.4),(-.16,-.25,1.3),(-.04,-.27,1.18),(-.05,-.28,.98)],.018,BLUE); chain([(-.3,.12,1.4),(0,.26,1.2),(.26,.16,1.0)],.018,BLUE)
    belt(HIDE,RUST)
    use('Hips'); chain([(.2,-.18,.88),(.25,-.17,.72),(.26,-.13,.46)],.022,BLUE)
    deadhead(skin,'2a2a2c')
def zombie_lookout(style):
    skin='8a9a78'; c1,edge,deep=('3f4c34','7a5a38','20281c')
    trunk(deep,c1,deep)
    for s in (-1,1):
        legs(s,'2f2a22',HIDE,SHOE,WOOD if s>0 else None)
        sleeves(s,c1,HIDE,False,skin,(edge,WOOD) if s>0 else None); claws(s,skin)
    skirt([(.54,.28,.23),(.6,.282,.232),(.74,.262,.202),(.88,.242,.176)],[edge,c1,c1])
    use('Torso')
    stack(0,0,[(.95,.243,.178),(1.1,.262,.192),(1.27,.315,.206),(1.35,.295,.19)],[HIDE,HIDE,WOOD],12)
    front([(-.16,1.3),(-.03,1.33),(-.05,1.16),(-.13,1.12)],skin,-.222,.03)
    for i in range(3):strip([(-.155+.01*i,-.243,1.28-.05*i),(-.1,-.25,1.262-.05*i),(-.05,-.243,1.275-.05*i)],.01,BONE,5)
    rod((.12,-.2,1.2),(.2,-.52,1.32),.011,WOOD,6) # the arrow is still there
    for a in (0,2.1,4.2):quill((.185,-.46,1.297),(.205+.03*sin(a),-.53,1.32+.03*cos(a)),.014,'8a3a2a')
    belt(WOOD,RUST); cape(c1,deep,.85)
    use('Torso'); shell(0,.02,[(1.36,.2,.18,0,.03),(1.43,.21,.2,0,.05),(1.5,.17,.17,0,.09)],[50,60,75],c1,12,.03,deep) # the hood has slid down
    deadhead(skin,'5a4630')
def skeleton(style):
    """Bones the sea gave back, green with age, with a sailor's bow and a short sword."""
    b1,b2,moss=('e6d5ac','b9a67e','5f7f58')
    use('Hips')
    stack(0,0,[(.8,.07,.06),(.84,.15,.09),(.9,.165,.095),(.93,.09,.07)],[b2,b1,b2],10)
    for s in (-1,1):limb([(s*.08,-.05,.93,.05,.03),(s*.11,.0,.95,.06,.035),(s*.09,.06,.92,.045,.03)],b1,n=8)
    rod((0,.02,.88),(0,.03,1.02),.038,b2,7,.034)
    skirt([(.6,.2,.17),(.66,.21,.175),(.8,.225,.17),(.88,.21,.155)],['4a5a60','3d4c55','3d4c55']) # rags
    belt(HIDE,RUST,.86)
    use('Torso')
    for i in range(6):rod((0,.055,.97+i*.075),(0,.05,1.03+i*.075),.036,b1 if i%2 else b2,7,.03)
    for i in range(5): # ribs
        z=1.09+i*.062; w=.15+.05*sin(pi*(i+1)/6); d=.125+.03*sin(pi*(i+1)/6)
        for s in (-1,1):strip([(s*w*sin(a),.05-.05+d*(-cos(a)),z-.045*sin(a*.5+.2)) for a in (.18,.7,1.3,1.9,2.5,2.95)],.0155,b1 if i%2 else b2,6)
    rod((0,-.15,1.36),(0,-.142,1.1),.028,b1,6,.014)
    for s in (-1,1):
        rod((0,-.13,1.385),(s*.33,-.01,1.41),.019,b1,6); limb([(s*.12,.09,1.38,.05,.02),(s*.14,.115,1.28,.055,.02),(s*.13,.11,1.18,.012,.01)],b2,n=7)
        strip([(s*.05,-.166,1.24),(s*.09,-.16,1.2)],.014,moss,5)
    rod((0,.02,1.42),(0,.0,1.52),.03,b2,7)
    use('Head')
    stack(0,.0,[(1.545,.07,.08,0,-.02),(1.59,.115,.13),(1.68,.142,.158),(1.76,.128,.14),(1.81,.06,.07)],[b1,b1,b1],14)
    front([(-.07,1.6),(.07,1.6),(.058,1.53),(-.058,1.53)],b1,-.128,.03)
    for i in range(-2,3):box(i*.022,-.162,1.527,.015,.012,.022,'f3ead0')
    stack(0,-.035,[(1.452,.05,.05,0,-.04),(1.475,.075,.085),(1.5,.08,.085)],b2,10)
    for i in range(-2,3):box(i*.021,-.128,1.5,.014,.012,.018,'f3ead0')
    for s in (-1,1):
        front([(s*.018,1.685),(s*.1,1.69),(s*.092,1.62),(s*.03,1.612)],BLACK,-.155,.016)
        rod((s*.058,-.166,1.648),(s*.058,-.178,1.648),.013,'8ff5d8',7)
    gem(0,-.158,1.6,.015,.02,BLACK)
    strip([(-.146,-.02,1.735),(-.09,-.135,1.74),(0,-.168,1.745),(.09,-.135,1.74),(.146,-.02,1.735)],.022,'8a3a2a',6); rod((.13,.07,1.73),(.2,.14,1.6),.03,'8a3a2a',5,.008) # a sailor's kerchief
    for s in (-1,1):
        x=.358*s
        side(s,'Arm'); rod((x,0,1.38),(x+s*.03,-.02,1.14),.028,b1,7,.022); stack(x,0,[(1.35,.03,.03),(1.39,.05,.05),(1.42,.03,.03)],b2,8)
        side(s,'Forearm')
        for d in (-.022,.022):rod((x+s*.03+d,-.02,1.14),(.41*s+d*.7,-.1,.92),.016,b1,6,.013)
        stack(x+s*.03,-.02,[(1.105,.02,.02),(1.135,.038,.038),(1.165,.02,.02)],b2,7)
        stack(.41*s,-.112,[(.87,.03,.022),(.9,.045,.026),(.925,.03,.024)],b2,7)
        for i in range(4):
            q=.41*s+(i-1.5)*.02; rod((q,-.12,.88),(q,-.15,.83),.0095,b1,5,.008); rod((q,-.15,.83),(q,-.13,.8),.008,b1,5,.005)
        x=.14*s
        side(s,'Leg'); rod((x,0,.78),(x,-.005,.45),.034,b1,7,.028); stack(x*.9,0,[(.74,.03,.03),(.78,.05,.048),(.81,.03,.03)],b2,8)
        side(s,'Shin'); stack(x,-.012,[(.4,.03,.03),(.435,.05,.05),(.47,.03,.03)],b2,8); rod((x,0,.42),(x,0,.12),.028,b1,7,.02); rod((x+s*.03,.01,.4),(x+s*.022,.01,.13),.012,b2,5)
        side(s,'Foot'); stack(x,-.03,[(.004,.045,.09),(.03,.05,.1),(.07,.035,.06,0,.02),(.12,.025,.028,0,.03)],b2,8)
        for i in range(3):rod((x+(i-1)*.026,-.1,.022),(x+(i-1)*.034,-.165,.014),.012,b1,5,.006)
    use('LeftItem'); bow(HAND_L,(0,1,0),(0,0,1),'4a4a34',HIDE,.86)
    use('RightItem'); blade(HAND,(0,-1,.04),.5,.024,RUST)
    use('BackItem'); quiver((.1,.2,1.02),(-.12,.18,1.4),HIDE,'5f7f58')

# --- the sorcerer -----------------------------------------------------------------

def palm(s,skin,ring,claw=None):
    """An open hand with spread fingers: whatever it casts gathers over it."""
    use(("Left" if s<0 else "Right")+"Forearm")
    x=.41*s
    stack(x,-.112,[(.83,.052,.036),(.865,.06,.04),(.92,.05,.044),(.955,.046,.048)],skin,9)
    for i in range(4): # the palm looks forward, so it looks up when the forearm is level
        dx=(-.045+.03*i)
        a=(x+dx,-.118,.842); b=(x+dx*1.55,-.136,.79); c=(x+dx*1.75,-.176,.752-.006*(1-abs(i-1.5)))
        rod(a,b,.0155,skin,6,.0135); rod(b,c,.0135,skin,6,.009)
        if claw:rod(c,add(c,(0,-.02,-.022)),.009,claw,5,.001)
    a=(x-s*.05,-.12,.9); b=(x-s*.085,-.155,.862); c=(x-s*.08,-.19,.83)
    rod(a,b,.018,skin,6,.015); rod(b,c,.015,skin,6,.01)
    if claw:rod(c,add(c,(0,-.018,-.022)),.009,claw,5,.001)
    use(("Left" if s<0 else "Right")+"Item") # a ring that stays with the magic of the hand
    strip([(x-.015+.02*cos(TAU*i/8),-.126+.02*sin(TAU*i/8),.812) for i in range(9)],.0055,ring,4)
def scales(cells,c1,c2):
    """Overlapping lozenges: the dragon in the blood shows through the skin."""
    for i,(a,out,w,h) in enumerate(cells):
        u=unit(cross(out,(0,0,1))); v=unit(cross(u,out)); lift=mul(out,.012)
        q=[add(a,mul(u,-w)),add(a,mul(v,h)),add(a,mul(u,w)),add(a,mul(v,-h))]
        mid=add(a,lift)
        for j in range(4):
            face([q[j],q[(j+1)%4],mid],c1 if j<2 else c2);face([q[j],q[(j+1)%4],mid],c1 if j<2 else c2,True)
def sheet(rows,c,back=None):
    """Loose cloth as a grid of points, seen from both sides."""
    for a,b in zip(rows,rows[1:]):
        for i in range(len(a)-1):
            for tri in ([a[i],a[i+1],b[i+1]],[a[i],b[i+1],b[i]]):
                face(tri,c);face(tri,back or c,True)
def sorcerer(style):
    c1,c2,edge,deep=[('1f7d86','f0ead8','ff7f66','0d3b48'),('8c2f22','e0893a','ffd680','2a2024'),('8f86a6','d9d5e6','b9e0d8','3a3350')][style]
    skin=['c99a7c','a86a48','d8d3dc'][style]
    scale=[('2fa39c','8fe0cf'),('c4481f','ff9a3c'),('8f86a6','b9e0d8')][style]
    claw=[None,None,'3a3350'][style]
    trunk(c1 if style!=1 else deep,c1 if style!=1 else deep,deep)
    for s in (-1,1):
        x=.358*s
        legs(s,deep if style!=0 else c2,['6b4a3a',HIDE,deep][style],SHOE,[edge,BRASS,c2][style])
        side(s,'Arm')
        if style==0: # puffed at the shoulder, bound under it
            stack(x,0,[(1.08,.082,.088,s*.034,-.02),(1.16,.088,.094,s*.026,-.01),(1.2,.135,.145,s*.02,0),(1.33,.158,.165),(1.43,.12,.13),(1.47,.05,.06)],[c2,edge,c2,c2,c2],10)
        elif style==1: # bare arms under a lamplighter's shoulder glass
            stack(x,0,[(1.07,.076,.08,s*.034,-.02),(1.2,.092,.098,s*.02,0),(1.32,.108,.114),(1.42,.095,.105),(1.455,.045,.055)],skin,10)
        else:
            stack(x,0,[(1.07,.085,.09,s*.034,-.02),(1.2,.1,.108,s*.02,0),(1.34,.112,.12),(1.42,.1,.11),(1.455,.045,.055)],c1,10)
        side(s,'Forearm')
        stack(x,0,[(.93,.05,.052,s*.05,-.106),(1.0,.062,.068,s*.045,-.07),(1.09,.073,.079,s*.038,-.03),(1.16,.078,.083,s*.03,-.01)],skin,10)
        cells=[]
        for row in range(4 if style!=1 else 5): # scales climb the outside of the forearm
            for col in range(3):
                z=.965+.045*row; t=(z-.93)/.23
                a=(col-1)*.62+(.31 if row%2 else 0)
                out=(s*cos(a),sin(a),0)
                y=-.106+.096*t
                cells.append(((x+s*(.05-.02*t)+out[0]*(.056+.024*t),y+out[1]*(.058+.026*t),z),out,.023,.034))
        scales(cells,*scale)
        palm(s,skin,edge if style!=0 else BRASS,claw)
    use('Head')
    if style==0: # the child of the tide: a coat like a breaking wave, wet hair combed back by the wind
        skirt([(.5,.312,.25),(.53,.314,.252),(.72,.292,.218),(.89,.25,.182)],[edge,c1,c1])
        belt(BONE,edge)
        use('Torso')
        shell(0,.0,[(.93,.268,.2),(1.08,.276,.206),(1.24,.33,.222),(1.36,.33,.216),(1.44,.21,.17)],[34,26,30,36,50],[c1,c1,c1,c2],16,.022,c2)
        stack(0,-.002,[(.95,.238,.174),(1.1,.252,.184),(1.24,.3,.2),(1.36,.28,.18)],c2,14)
        for s in (-1,1):strip([(s*.06,-.21,1.38),(s*.1,-.226,1.24),(s*.075,-.21,1.08),(s*.08,-.2,.95)],.014,edge,5)
        use('Cape') # two tails that curl up at the ends like surf
        for s in (-1,1):
            rows=[]
            for i in range(9):
                t=i/8
                z=1.0-.78*t+(.16*(max(0,t-.72)/.28)**2); y=.17+.2*t+.24*t*t
                w=.1+.17*t
                rows.append([(s*(.05+.05*t),y,z),(s*(.05+.05*t+w*.5),y-.02+.03*t,z-.02*t),(s*(.05+.05*t+w),y-.09*(1-t)-.02,z+.015)])
            sheet(rows[:-2],c1,deep); sheet(rows[-3:-1],c2,c2); sheet(rows[-2:],edge,edge)
        use('Torso') # half a shell over the left shoulder
        for i in range(6):
            a=-.95+.38*i
            tip=(-.4-.13*cos(a),.0+.17*sin(a),1.34-.02*abs(a)); root=(-.27,0,1.5)
            b=(-.4-.13*cos(a+.38),.0+.17*sin(a+.38),1.34-.02*abs(a+.38)); m=lerp(tip,b,.5); m=add(m,(-.018,0,.012))
            for tri in ([root,tip,m],[root,m,b]):face(tri,edge if i%2 else BONE);face(tri,BONE,True)
        human(skin,None,None,'14505c')
        use('Head')
        stack(0,.0,[(1.5,.13,.12,0,.055),(1.58,.165,.15,0,.042),(1.7,.176,.17,0,.024),(1.79,.158,.162,0,.012),(1.86,.08,.09,0,.02)],'14505c',14)
        for i,dx in enumerate((-.13,-.075,-.02,.035,.09,.14)): # thick locks: up from the brow, back and down
            h=.07+.05*(1-abs(dx)/.14); l=.3+.05*(i%3)
            way=[(dx*.8,-.15,1.745),(dx,-.06,1.86+h),(dx*1.25,.1,1.87+h*.7),(dx*1.5,.1+l*.5,1.74),(dx*1.6,.1+l*.75,1.6-.05*(i%2)),(dx*1.6,.12+l,1.58-.05*(i%2))]
            for a,b,r,e in zip(way,way[1:],(.03,.046,.044,.036,.024),(.046,.044,.036,.024,.004)):rod(a,b,r,('14505c','1f7d86')[i%2],6,e)
            rod(way[-2],way[-1],.025,'8fe0cf',6,.004)
        for s in (-1,1):
            scales([((s*(.118+.012*j),-.125+.022*j,1.585+.034*j),unit((s*.75,-.65,0)),.016,.023) for j in range(4)],*scale)
            strip([(s*.17,.0,1.6),(s*.176,-.005,1.55)],.006,BRASS,4); stack(s*.178,-.006,[(1.515,.005,.005),(1.532,.014,.014),(1.55,.005,.005)],EYE,6)
    elif style==1: # a spark of the lighthouse: a cropped jacket, lens glass, hair that burns
        skirt([(.6,.3,.24),(.63,.302,.242),(.75,.288,.215),(.89,.25,.182)],[BRASS,c1,c1])
        belt(HIDE,BRASS)
        use('Hips')
        stack(.27,.0,[(.7,.045,.045),(.715,.05,.05),(.725,.036,.036)],BRASS,8); stack(.27,.0,[(.725,.034,.034),(.8,.036,.036)],EMBER,8); stack(.27,0,[(.8,.05,.05),(.825,.036,.036),(.85,.01,.01)],BRASS,8)
        use('Torso') # an open jacket that ends above the belt, a bare throat
        stack(0,-.004,[(.93,.23,.166),(1.08,.245,.178),(1.24,.3,.195),(1.33,.26,.17)],deep,14)
        shell(0,.0,[(1.03,.272,.2),(1.06,.276,.206),(1.24,.332,.224),(1.37,.335,.218),(1.45,.2,.17)],[46,44,40,40,56],[BRASS,c1,c1,c2],16,.022,deep)
        for s in (-1,1):
            front([(s*.03,1.33),(s*.13,1.35),(s*.17,1.1),(s*.12,1.05),(s*.05,1.16)],c2,-.226,.02)
            gem(s*.1,-.25,1.2,.014,.024,EMBER)
        scales([((0+dx,-.2+.02*abs(dx)*8*.1,1.3-.05*j),(0,-1,0),.02,.03) for j in range(4) for dx in ((-.024,.024) if j%2 else (0,))],*scale)
        for s in (-1,1): # rings of a lighthouse lens on the shoulders
            side(s,'Arm'); x=.358*s
            for k,r in enumerate((.155,.118,.08)):
                strip([(x+s*(.03+.03*k),r*cos(TAU*i/12),1.4+r*sin(TAU*i/12)+.02) for i in range(13)],.016,(BRASS,EDGE,BRASS)[k],5)
            stack(x+s*.1,0,[(1.36,.012,.03),(1.42,.024,.055),(1.48,.012,.03)],LAMP,8)
        use('Cape') # short tails, scorched at the ends
        for s in (-1,1):
            rows=[[(s*(.02+.0*i),.2+.05*i,1.03-.16*i),(s*(.13+.01*i),.19+.05*i,1.03-.17*i),(s*(.24-.02*i),.12+.06*i,1.04-.13*i)] for i in range(4)]
            sheet(rows[:3],c1,deep); sheet(rows[2:],EMBER,EMBER)
        human(skin,None,None,'5a1d12')
        use('Head')
        stack(0,.0,[(1.56,.16,.145,0,.045),(1.7,.176,.168,0,.022),(1.79,.155,.16,0,.008),(1.83,.09,.1)],'5a1d12',14)
        for i in range(17): # tongues of fire, tallest over the brow
            a=2.39996*i; r=.135*sqrt((i+.5)/17); x,y=r*sin(a),r*cos(a)*1.05+.01
            h=.17-.55*r*(1 if y>0 else .5)+.03*(i%3)
            base_=(x,y,1.78-.5*r*r/.02*.1); mid=(x*1.25,y*1.2+.02,base_[2]+h*.55); tip=(x*1.35,y*1.25+.075,base_[2]+h)
            c=('ff9a3c','c4481f','ffc04a')[i%3]
            rod(base_,mid,.034,c,6,.026); rod(mid,tip,.026,c,6,.002)
        for s in (-1,1):
            scales([((s*(.115+.012*j),-.13+.022*j,1.58+.034*j),unit((s*.75,-.65,0)),.016,.023) for j in range(4)],*scale)
            strip([(s*.02,-.186,1.674),(s*.062,-.184,1.694),(s*.115,-.15,1.7)],.008,EMBER,4) # brows that glow
    else: # misty blood: horns, a veil over the eyes, a gown that melts away at the hem
        skirt([(.1,.44,.4),(.16,.42,.38),(.45,.345,.3),(.7,.28,.22),(.87,.246,.178)],[c2,c1,c1,c1])
        use('SkirtFront')
        for i in range(7): # torn tongues of cloth trail below the edge
            a=-1.2+.4*i
            p=lambda k,z,w,y:(.44*sin(a+k*w),-.4*cos(a+k*w)*y,z)
            q=[p(-1,.13,.17,1),p(1,.13,.17,1),p(0,.015+.03*(i%2),0,1.06)];face(q,c2);face(q,c2,True)
        use('SkirtBack')
        for i in range(7):
            a=pi-1.2+.4*i
            q=[(.44*sin(a-.17),-.4*cos(a-.17),.13),(.44*sin(a+.17),-.4*cos(a+.17),.13),(.47*sin(a),-.5*cos(a),.012+.03*(i%2))];face(q,c2);face(q,c2,True)
        belt(c2,edge)
        use('SkirtFront'); front([(-.05,.86),(.05,.86),(.07,.3),(0,.2),(-.07,.3)],c2,-.33,.07); gem(0,-.42,.42,.022,.04,edge)
        use('Torso')
        for z,w,d in ((1.02,.262,.19),(1.12,.275,.2),(1.22,.31,.212)):strip([(w*sin(TAU*i/18),-d*cos(TAU*i/18),z-.03*cos(TAU*i/18)) for i in range(19)],.008,c2,4)
        shell(0,.03,[(1.37,.24,.2),(1.47,.2,.19),(1.6,.255,.235),(1.72,.31,.27)],[60,74,82,96],[c1,c1,c2],14,.02,deep) # a tall collar
        gem(0,-.225,1.33,.03,.05,edge)
        for s in (-1,1): # sleeves that hang like fog
            side(s,'Forearm'); x=.358*s
            rows=[]
            for i in range(6):
                t=i/5
                y0,y1=.0-.03*t,.11+.12*t
                rows.append([(x+s*(.03+.02*t),-.05-.04*t,1.12-.14*t),(x+s*(.13+.05*t),y0+.03,1.08-.25*t),(x+s*(.11+.05*t),y1,1.05-.46*t),(x-s*(.03+.02*t),y1,1.04-.44*t),(x-s*(.06+.01*t),y0+.03,1.08-.24*t),(x+s*.0,-.05-.04*t,1.12-.14*t)])
            sheet(rows[:-1],c1,deep); sheet(rows[-2:],c2,c2)
        human(skin,'ece8f2',None,'8f86a6','b9b0c8')
        use('Head')
        for s in (-1,1): # horns that sweep back over the skull
            way=[(s*.09,-.07,1.8),(s*.15,-.03,1.88),(s*.19,.08,1.93),(s*.19,.2,1.91),(s*.16,.3,1.96),(s*.13,.36,2.05)]
            for j,(a,b) in enumerate(zip(way,way[1:])):rod(a,b,.04-.0075*j,(deep,'5a5078')[j%2],8,.04-.0075*(j+1))
            for j in range(3):
                a=lerp(way[j],way[j+1],.5); strip([(a[0]+(.04-.006*j)*cos(TAU*i/8),a[1]+.0,a[2]+(.04-.006*j)*sin(TAU*i/8)) for i in range(9)],.005,edge,4)
            for k in range(3): # straight white hair to the waist
                x0=s*(.1+.03*k); strip([(x0,.05+.05*k,1.72),(x0*1.35,.08+.05*k,1.5),(x0*1.6,.13+.04*k,1.25),(x0*1.6,.17+.04*k,1.02-.05*k)],.034-.004*k,('ece8f2','cfc9de')[k%2],6)
            scales([((s*(.118+.012*j),-.125+.022*j,1.55+.03*j),unit((s*.75,-.65,0)),.015,.021) for j in range(2)],*scale)
        stack(0,-.012,[(1.612,.158,.17),(1.63,.165,.178),(1.672,.166,.178),(1.69,.16,.172)],c2,14) # the veil
        for s in (-1,1):gem(s*.062,-.196,1.65,.016,.01,EYE)
        for dx in (-.05,.05):sheet([[(dx-.03,.17,1.66),(dx+.03,.17,1.66)],[(dx*1.6-.035,.26,1.5),(dx*1.6+.035,.26,1.5)],[(dx*2.4-.03,.33,1.2),(dx*2.4+.03,.33,1.2)]],c2)

# --- the warlock ------------------------------------------------------------------

def relic(style):
    """What the patron gave as a pledge hangs from the left hand; view/motion.gd keeps it upright."""
    use('LeftItem')
    x,y,z=HAND_L
    if style==0: # a ship's bell without a clapper: it tolls by itself
        chain([(x,y,z),(x,y,z-.11)],.011,BRASS)
        rod((x-.03,y,z-.115),(x+.03,y,z-.115),.012,EDGE,6)
        stack(x,y,[(z-.33,.098,.098),(z-.318,.1,.1),(z-.29,.078,.078),(z-.2,.056,.056),(z-.145,.046,.046),(z-.12,.018,.018)],[EDGE,'3f7f6f','4f9a86','3f7f6f',BRASS],12)
        stack(x,y,[(z-.335,.03,.03),(z-.3,.036,.036),(z-.27,.02,.02)],'8ff5d8',8)
    elif style==1: # a glass that looks back
        chain([(x,y,z),(x,y,z-.1)],.009,'8a7bb0')
        strip([(x+.082*sin(TAU*i/14),y,z-.19-.082*cos(TAU*i/14)) for i in range(15)],.012,'c9b6ff',6)
        stack(x,y,[(z-.24,.01,.01),(z-.225,.03,.03),(z-.19,.05,.05),(z-.155,.03,.03),(z-.14,.01,.01)],'b07bff',10)
        for f in (-1,1):gem(x,y+f*.052-(.012 if f<0 else 0),z-.19,.011,.035,INK)
    else: # the smallest link of a debt: a kedge anchor
        chain([(x,y,z),(x,y,z-.1)],.012,IRON)
        strip([(x+.026*cos(TAU*i/8),y,z-.125+.026*sin(TAU*i/8)) for i in range(9)],.007,RUST,4)
        rod((x,y,z-.14),(x,y,z-.35),.013,IRON,6); rod((x-.055,y,z-.175),(x+.055,y,z-.175),.01,WOOD,6)
        strip([(x-.1,y,z-.27),(x-.07,y,z-.33),(x,y,z-.355),(x+.07,y,z-.33),(x+.1,y,z-.27)],.013,RUST,6)
        for s in (-1,1):front([(x+s*.12,z-.29),(x+s*.1,z-.235),(x+s*.07,z-.295)],IRON,y-.008,.016)
def pactblade(style):
    """Called out of nowhere: a splinter of the patron."""
    use('RightItem')
    at=frame(HAND,(.22,-1,-.02))
    if style==0: # cast like a bell, green with the sea, pierced so that it hums
        rod(at(-.11),at(.09),.022,HIDE); rod(at(-.15),at(-.11),.034,BRASS,8,.02)
        strip([at(.09,-.085,-.02),at(.115,0,0),at(.09,.085,.02)],.02,BRASS,8)
        way=[(.11,.0,.036),(.3,.012,.045),(.52,.03,.05),(.72,.075,.042),(.9,.16,.002)]
        cols=['4f9a86','3f7f6f']
        for (a,x0,w0),(b,x1,w1) in zip(way,way[1:]):
            r0=[at(a,x0+w0),at(a,x0,w0*.3),at(a,x0-w0),at(a,x0,-w0*.3)]; r1=[at(b,x1+w1),at(b,x1,w1*.3),at(b,x1-w1),at(b,x1,-w1*.3)]
            for i in range(4):face([r0[i],r0[(i+1)%4],r1[(i+1)%4],r1[i]],(EDGE if i in (0,3) else cols[i%2]))
        for d,x in ((.3,.012),(.42,.02),(.54,.032)):
            for f in (-1,1):gemlike=[at(d-.03,x,f*.018),at(d,x+.014,f*.02),at(d+.03,x,f*.018),at(d,x-.014,f*.02)];face(gemlike,'8ff5d8',f<0)
    elif style==1: # a shard of a dark mirror with an eye at the guard
        rod(at(-.1),at(.08),.019,'2a1f45'); rod(at(-.14),at(-.1),.012,'c9b6ff',6,.028)
        strip([at(.1,.13),at(.075,.06),at(.1,0),at(.075,-.06),at(.1,-.13)],.013,'c9b6ff',6)
        rows=[[at(t,w),at(t,0,w*.35),at(t,-w),at(t,0,-w*.35)] for t,w in ((.11,.022),(.2,.045),(.5,.026),(.78,.036),(1.0,.001))]
        for a,b in zip(rows,rows[1:]):
            for i in range(4):face([a[i],a[(i+1)%4],b[(i+1)%4],b[i]],('3a2a66','6d55b0','2a1f45','6d55b0')[i])
        rod(at(.1,0,-.03),at(.1,0,.03),.028,'b07bff',8,.028); rod(at(.1,0,-.034),at(.1,0,.034),.01,INK,6)
    else: # a fluke broken off an anchor
        rod(at(-.1),at(.3),.022,IRON); rod(at(-.08),at(.07),.027,HIDE); strip([at(-.13+.03*cos(TAU*i/8),.03*sin(TAU*i/8)) for i in range(9)],.01,RUST,5)
        way=[(.3,.0,.03),(.46,.0,.055),(.62,.02,.075),(.76,.075,.06),(.84,.17,.002)]
        for (a,x0,w0),(b,x1,w1) in zip(way,way[1:]):
            r0=[at(a,x0+w0),at(a,x0,w0*.32),at(a,x0-w0),at(a,x0,-w0*.32)]; r1=[at(b,x1+w1),at(b,x1,w1*.32),at(b,x1-w1),at(b,x1,-w1*.32)]
            for i in range(4):face([r0[i],r0[(i+1)%4],r1[(i+1)%4],r1[i]],(RUST,IRON,LIGHT,IRON)[i])
        front_=[at(.5,-.05,0),at(.62,-.13,0),at(.66,-.055,0)];face(front_,IRON);face(front_,IRON,True)
def shadowbook(style):
    """The Book of Shadows, open on the left hand; the same one hangs shut at the belt."""
    cover,line,glow=[('14403f',BRASS,'8ff5d8'),('241a3d','c9b6ff','b07bff'),('4a2018',IRON,'ff9a3c')][style]
    use('OffItem')
    x,y,z=-.41,-.2,.93
    for s in (-1,1):
        def b(x0,x1,z0,z1,h,c,lift=0.0):
            a,d=x+s*x0,x+s*x1
            row=[(a,y-h,z+z0),(d,y-h,z+z0+lift),(d,y+h,z+z0+lift),(a,y+h,z+z0)]; top=[(p[0],p[1],p[2]+z1-z0) for p in row]
            surface([row,top] if s>0 else [row[::-1],top[::-1]],c)
        b(0,.165,-.04,-.03,.15,cover,.02); b(.004,.155,-.03,0,.14,'2b2530',.02); b(.01,.15,0,.002,.132,'4b4152',.02)
        for i in range(5):strip([(x+s*.03,y-.09+.045*i,z+.007),(x+s*(.135-.02*(i%2)),y-.09+.045*i,z+.021)],.0035,glow,4)
        for f in (-1,1):gemlike=(x+s*.15,y+f*.135,z-.008);rod(add(gemlike,(0,0,-.02)),add(gemlike,(0,0,.014)),.017,line,6)
    rod((x,y-.155,z-.034),(x,y+.155,z-.034),.015,line,6)
    use('Stowed')
    chain([(-.2,-.16,.86),(-.29,-.12,.8)],.01,line)
    surface([[(-.375+dx,-.17+dy,h) for dx,dy in ((0,0),(.05,-.045),(.16,.09),(.11,.135))] for h in (.58,.8)],cover)
    strip([(-.36,-.19,.6),(-.36,-.19,.78)],.012,line,5); rod((-.33,-.11,.69),(-.385,-.15,.69),.026,glow,8,.02)
def warlock(style):
    c1,c2,edge,deep=[('1d5a57','2f7f74',BRASS,'0f2b33'),('2a1f45','4b3a78','c9b6ff','15102a'),('5a2a22','7d3f2a',RUST,'1d2430')][style]
    skin=['a9c4b8','cdbfd8','b98a68'][style]
    if style==0: # the ringer of the deep: a man under a bell, drowned long ago and still at his post
        robe(c1,deep,edge); belt(HIDE,edge); trunk(c1,c1,deep)
        for s in (-1,1):legs(s,deep,SHOE,SHOE,HIDE);sleeves(s,c1,c2,True,'3b4a44')
        use('Hips') # weed that never dries
        for i,(px,py,l) in enumerate(((-.24,-.1,.26),(-.17,-.17,.34),(.2,-.15,.3),(.26,-.05,.22),(.1,.17,.36),(-.12,.18,.3))):
            strip([(px,py,.87),(px*1.12,py*1.15,.87-l*.5),(px*1.08,py*1.3,.87-l)],.013,('3e6b3a','6b8a45')[i%2],4)
        use('Torso') # the mouth of a bell over the shoulders
        stack(0,.0,[(1.17,.43,.35),(1.185,.44,.36),(1.21,.425,.345),(1.3,.36,.28),(1.4,.27,.225),(1.47,.2,.18)],[EDGE,'3f7f6f','4f9a86','3f7f6f',BRASS],18)
        for i in range(9): # verdigris runs down from the rim of the collar
            a=TAU*i/9+.2; r=lambda z,w,d:(w*sin(a),-d*cos(a),z)
            strip([r(1.4,.274,.229),r(1.31,.36,.28),r(1.23+.03*(i%3),.4,.32)],.009,('8fd0ba','2c5f56')[i%2],4)
        human(skin,None,None,'5f7d70','8fb0a2')
        use('Head')
        for s in (-1,1): # eyes with nothing behind them
            box(s*.06,-.184,1.643,.056,.014,.032,'8ff5d8')
        stack(0,-.02,[(1.3,.02,.02,0,-.2),(1.4,.07,.045,0,-.17),(1.5,.115,.08,0,-.09),(1.57,.13,.09,0,-.06)],'3e5a4d',9)
        stack(0,.01,[(1.7,.335,.335),(1.715,.345,.345),(1.74,.31,.31),(1.8,.235,.24),(1.92,.2,.205),(2.02,.17,.175),(2.07,.1,.105)],[EDGE,'3f7f6f','4f9a86','4f9a86','3f7f6f',BRASS],18) # the bell itself
        for z,r in ((1.83,.232),(1.95,.198)):strip([(r*sin(TAU*i/18),.01-r*cos(TAU*i/18),z) for i in range(19)],.009,EDGE,4)
        strip([(-.06,.01,2.06),(-.055,.01,2.15),(0,.01,2.18),(.055,.01,2.15),(.06,.01,2.06)],.022,BRASS,7)
        strip([(.1,-.205,1.99),(.06,-.225,1.9),(.12,-.24,1.83),(.09,-.29,1.75)],.007,INK,4) # the crack
    elif style==1: # the eye of the abyss: thin, blindfolded, seen through by what stands behind
        skirt([(.06,.36,.33),(.1,.365,.335),(.42,.32,.285),(.7,.285,.235),(.87,.246,.178)],[edge,c1,c1,c2])
        use('SkirtFront'); front([(-.06,.84),(.06,.84),(.09,.22),(0,.1),(-.09,.22)],deep,-.335,.1)
        for z,k in ((.3,1.0),(.48,.8),(.64,.6)): # eyes sewn down the front
            front([(-.06*k,z),(0,z-.028*k),(.06*k,z),(0,z+.028*k)],edge,-.347,.012); gem(0,-.357,z,.012*k,.022*k,'b07bff')
        belt(deep,edge); trunk(c1,c1,deep)
        for s in (-1,1):
            legs(s,deep,deep,SHOE); sleeves(s,c1,edge,True,'b9a8cc')
            side(s,'Arm'); x=.358*s # shoulders drawn up into points
            rod((x,0,1.42),(x+s*.14,.02,1.6),.075,c2,8,.004); rod((x+s*.1,.015,1.545),(x+s*.14,.02,1.6),.022,edge,6,.003)
        use('Torso')
        shell(0,.02,[(1.36,.2,.17),(1.46,.17,.16),(1.6,.23,.22),(1.74,.3,.27)],[36,44,62,84],[c2,c1,c1],14,.018,deep) # a collar like a lid
        gem(0,-.215,1.3,.05,.03,edge); gem(0,-.228,1.3,.014,.026,'b07bff')
        human(skin,None,None,'8a7bb0','b5a3c6')
        use('Head')
        stack(0,0,[(1.5,.13,.12,0,.05),(1.6,.166,.155,0,.04),(1.72,.172,.17,0,.022),(1.82,.14,.15,0,.012),(1.88,.05,.06)],'15102a',14)
        for s in (-1,1):strip([(s*.13,-.02,1.76),(s*.175,.0,1.6),(s*.19,-.01,1.4),(s*.17,-.05,1.2)],.03,'15102a',6)
        stack(0,-.012,[(1.6,.17,.19),(1.612,.178,.2),(1.675,.178,.2),(1.69,.168,.188)],deep,16) # no need of these two
        front([(-.052,1.745),(0,1.715),(.052,1.745),(0,1.775)],edge,-.184,.014); gem(0,-.198,1.745,.015,.026,'b07bff')
        use('Cape') # behind the head an eye stands open
        cx,cz=0,1.79; r=.29
        strip([(cx+r*sin(TAU*i/24),.24,cz+r*cos(TAU*i/24)) for i in range(25)],.016,edge,6)
        for f in (-1,1):strip([(cx-r+2*r*i/12,.24,cz+f*.14*sin(pi*i/12)) for i in range(13)],.013,edge,6)
        for i in range(12): # lashes
            a=TAU*(i+.5)/12; rod((cx+(r+.01)*sin(a),.24,cz+(r+.01)*cos(a)),(cx+(r+.08+.04*(i%2))*sin(a),.25,cz+(r+.08+.04*(i%2))*cos(a)),.016,edge if i%2 else '6d55b0',5,.002)
        rod((0,.235,cz),(0,.255,cz),.103,'6d55b0',16); rod((0,.23,cz),(0,.26,cz),.082,'b07bff',16)
        rod((0,.24,1.36),(0,.24,cz-r),.016,edge,6)
        for f in (-1,1):front([(-.017,cz),(0,cz-.074),(.017,cz),(0,cz+.074)],INK,.24+f*.022,.004)
    else: # the debtor of the anchor: a sailor who was let go once and carries the price on his back
        trunk('d8c9ad','d8c9ad',deep); skirt([(.42,.3,.25),(.45,.302,.252),(.68,.275,.215),(.89,.248,.18)],[edge,c1,c1]); belt(HIDE,IRON)
        use('SkirtBack')
        for i in range(6): # the hem was dragged over the bottom
            a=pi-1.1+.44*i; q=[(.3*sin(a-.2),-.25*cos(a-.2),.44),(.3*sin(a+.2),-.25*cos(a+.2),.44),(.33*sin(a),-.3*cos(a),.26+.06*(i%2))];face(q,c2);face(q,c2,True)
        for s in (-1,1):
            legs(s,deep,['3b2525',HIDE][s>0],SHOE,RUST); sleeves(s,c1 if s<0 else 'd8c9ad',edge,False,skin,(IRON,RUST) if s>0 else None)
        side(1,'Forearm') # a chain goes round the arm that swore
        strip([(.4+.088*cos(TAU*i/7),-.055+.1*sin(TAU*i/7)-.0008*i,.94+.0062*i) for i in range(29)],.014,IRON,5)
        use('Torso')
        shell(0,0,[(.95,.262,.2),(1.1,.275,.206),(1.25,.332,.224),(1.37,.33,.216),(1.46,.19,.165)],[24,22,26,32,44],[c1,c1,c1,c2],16,.022,deep)
        chain([(.27,-.13,1.4),(.16,-.225,1.26),(.0,-.235,1.12),(-.16,-.2,1.0),(-.25,-.12,.93)],.024,IRON)
        chain([(-.27,-.13,1.4),(-.17,-.22,1.28),(-.03,-.24,1.14)],.02,RUST)
        use('Cape') # the anchor itself
        y=.27
        rod((0,y,.62),(0,y,1.86),.036,IRON,8,.03); strip([(.07*sin(TAU*i/10),y,1.93+.07*cos(TAU*i/10)) for i in range(11)],.018,RUST,6)
        rod((-.36,y,1.7),(.36,y,1.7),.03,WOOD,8,.03)
        for s in (-1,1):rod((s*.36,y,1.7),(s*.4,y,1.7),.042,RUST,8)
        strip([(-.4,y+.02,.96),(-.36,y+.02,.78),(-.22,y+.02,.64),(0,y,.59),(.22,y+.02,.64),(.36,y+.02,.78),(.4,y+.02,.96)],.036,IRON,8)
        for s in (-1,1):front([(s*.5,.93),(s*.41,1.12),(s*.29,.95),(s*.4,.92)],RUST,y,.045)
        for i in range(5):stack((-1)**i*.05,y+.03,[(.8+.17*i-.02,.03,.02),(.8+.17*i,.036,.03),(.8+.17*i+.03,.012,.012)],'b9b39a',6) # barnacles
        human(skin,'2b1d18','short','2b1d18')
        use('Head')
        stack(0,-.002,[(1.4,.125,.118),(1.415,.135,.13),(1.45,.135,.13),(1.465,.125,.118)],IRON,12); rod((0,-.13,1.43),(0,-.165,1.43),.022,RUST,6) # the collar
        stack(0,.0,[(1.715,.176,.186),(1.73,.182,.192),(1.77,.182,.192),(1.785,.172,.182)],'7d3f2a',14) # a headscarf
        stack(0,.0,[(1.78,.17,.18),(1.84,.13,.14),(1.88,.05,.06)],'7d3f2a',14)
        for k in (-1,1):strip([(.02*k,.18,1.74),(.05*k,.25,1.68),(.06*k,.29,1.56-.03*k)],.022,'7d3f2a',5)
        for s in (-1,1):strip([(s*.14,.05,1.7),(s*.19,.06,1.56),(s*.185,.03,1.42),(s*.2,.02,1.34)],.026,('2b1d18','3e6b3a')[s>0],5)
        box(-.06,-.18,1.643,.05,.012,.026,EMBER) # one eye is no longer his
        strip([(-.02,-.19,1.7),(-.06,-.19,1.64),(-.085,-.175,1.58)],.006,'7d4136',4)
    relic(style); pactblade(style); shadowbook(style)

# --- the species: what is laid over the head of any figure ----------------------------

PELT='c08050'; SHADE='a06040'; HAIR='503020' # repainted by the game, see view/physique.gd
BROW='503021'; WHISKER='503022'; INKED='28406a'; HORN='3a3231'; LIPS='7d4136'
CLAW='3a3230'
def curve(points,radii,c,n=8,flat=1.0,ref=(0,0,1)):
    """A tapering tube along a curve; flat squeezes it along the second axis: ears, horns, snouts."""
    rows=[]
    for i,p in enumerate(points):
        axis=unit(sub(points[min(i+1,len(points)-1)],points[max(i-1,0)]))
        v=unit(cross(axis,ref)); u=cross(v,axis)
        rows.append([add(p,add(mul(u,flat*radii[i]*cos(TAU*k/n)),mul(v,radii[i]*sin(TAU*k/n)))) for k in range(n)])
    surface(rows,c)
def ball(x,y,z,r,c,n=8,tall=1.0):
    stack(x,y,[(z-r*tall,r*.3,r*.3),(z-r*tall*.6,r*.8,r*.8),(z,r,r),(z+r*tall*.6,r*.8,r*.8),(z+r*tall,r*.3,r*.3)],c,n)
def ear(s,points,radii,inner=.62):
    q=[(s*x,y,z) for x,y,z in points]
    curve(q,radii,PELT,8,.34,(0,1,0))
    curve([add(p,(0,-.012-.1*r,0)) for p,r in zip(q[1:],radii[1:])],[r*inner for r in radii[1:]],SHADE,6,.22,(0,1,0))
def kin(style):
    repainted()
    use('Head')
    if style=="dwarf": # the beard lies over any collar, two braids with rings
        stack(0,-.02,[(1.12,.02,.018,0,-.232),(1.2,.075,.036,0,-.226),(1.33,.128,.06,0,-.196),(1.44,.158,.1,0,-.125),(1.54,.168,.125,0,-.06),(1.6,.162,.11,0,-.035)],WHISKER,12)
        for s in (-1,1):
            curve([(s*.012,-.208,1.572),(s*.07,-.212,1.56),(s*.135,-.19,1.52),(s*.16,-.175,1.46)],[.024,.03,.022,.006],WHISKER,7)
            curve([(s*.085,-.262,1.42),(s*.105,-.284,1.3),(s*.095,-.29,1.17),(s*.09,-.288,1.08)],[.026,.032,.026,.008],WHISKER,7)
            hairs[color(RINGS)]=BEARD_TAG # goes away with the beard; metal is never repainted
            for z in (1.35,1.17):rod((s*.1,-.284,z-.014),(s*.1,-.286,z+.014),.037,RINGS,9)
            strip([(s*.018,-.196,1.684),(s*.07,-.193,1.7),(s*.128,-.158,1.676)],.022,BROW,6)
        curve([(0,-.15,1.668),(0,-.196,1.63),(0,-.226,1.592)],[.02,.03,.036],SHADE,8)
    elif style=="gnome": # all ears, nose and brows
        for s in (-1,1):
            ear(s,[(.13,.0,1.6),(.2,.02,1.625),(.285,.055,1.672),(.355,.09,1.73)],[.034,.066,.05,.006])
            strip([(s*.018,-.186,1.692),(s*.07,-.19,1.728),(s*.15,-.17,1.724)],.02,BROW,6)
            ball(s*.098,-.138,1.578,.036,SHADE,8)
            curve([(s*.142,-.05,1.55),(s*.186,-.045,1.6),(s*.2,-.01,1.665)],[.012,.034,.01],HAIR,7)
        ball(0,-.206,1.596,.042,SHADE,9)
    elif style=="halfling": # curls under every hat, round cheeks
        for s in (-1,1):
            ear(s,[(.13,.0,1.625),(.18,.012,1.65),(.232,.035,1.69)],[.028,.034,.004])
            for a,z,r in ((-.55,1.672,.036),(-.15,1.6,.04),(.35,1.55,.044),(.85,1.52,.046),(1.35,1.54,.046),(-.35,1.735,.036),(.3,1.66,.034)):
                ball(s*.178*cos(a),.182*sin(a)+.01,z,r,HAIR,7)
            ball(s*.092,-.138,1.584,.038,SHADE,8)
        ball(0,-.192,1.6,.027,SHADE,8)
    elif style=="orc": # a heavy jaw with tusks that no visor hides
        stack(0,-.05,[(1.455,.075,.06,0,-.02),(1.49,.134,.108,0,-.018),(1.55,.15,.125),(1.6,.125,.105)],PELT,12)
        strip([(-.13,-.142,1.688),(-.06,-.182,1.698),(0,-.19,1.682),(.06,-.182,1.698),(.13,-.142,1.688)],.024,PELT,7)
        curve([(0,-.15,1.66),(0,-.19,1.62),(0,-.206,1.594)],[.016,.03,.036],SHADE,8,.7)
        for s in (-1,1):
            curve([(s*.05,-.18,1.516),(s*.066,-.226,1.53),(s*.074,-.24,1.572),(s*.066,-.234,1.618)],[.016,.017,.013,.002],BONE,7)
            ear(s,[(.135,.01,1.62),(.185,.04,1.65),(.225,.085,1.7)],[.03,.034,.004])
        strip([(-.05,-.182,1.522),(0,-.189,1.518),(.05,-.182,1.522)],.008,SHADE,5)
    elif style=="goliath": # brow and jaw of stone, a trail of plates over the crown
        strip([(-.135,-.138,1.692),(-.066,-.18,1.7),(.0,-.186,1.692),(.066,-.18,1.7),(.135,-.138,1.692)],.026,PELT,7)
        stack(0,-.045,[(1.452,.085,.07,0,-.012),(1.49,.13,.105,0,-.008),(1.545,.142,.115)],PELT,9)
        curve([(0,-.155,1.67),(0,-.198,1.6)],[.018,.03],PELT,7)
        cells=[]
        for s in (-1,1):
            for x,y,z,w,h in ((.045,-.166,1.752,.03,.024),(.1,-.142,1.75,.028,.026),(.146,-.086,1.72,.026,.03),(.142,-.1,1.56,.026,.024),(.162,-.03,1.58,.026,.03)):
                cells.append(((s*x*1.04,y*1.04,z),unit((s*x,y,(z-1.63)*.9)),w,h))
        for y,z in ((-.1,1.806),(-.03,1.828),(.045,1.822)):cells.append(((0,y,z),unit((0,y*.6,1)),.034,.036))
        scales(cells,SHADE,SHADE)
        for s in (-1,1):ear(s,[(.135,.0,1.625),(.17,.012,1.64)],[.034,.026])
    elif style.startswith("tiefling"):
        for s in (-1,1):
            ear(s,[(.135,.0,1.62),(.18,.02,1.645),(.235,.055,1.69)],[.028,.036,.004])
            glow={"tiefling_infernal":EMBER,"tiefling_abyssal":'b07bff',"tiefling_chthonic":'8ff5d8'}[style]
            hairs[color(glow)]=IRIS_TAG
            box(s*.058,-.181,1.643,.042,.014,.024,glow)
        use('Tail'); curve([(0,.14,.9),(0,.24,.82),(0,.36,.66),(0,.41,.57)],[.045,.044,.036,.032],PELT,8)
        use('Tail2'); curve([(0,.4,.6),(0,.45,.47),(0,.53,.37),(0,.6,.33)],[.032,.029,.025,.022],PELT,8)
        use('Tail3'); curve([(0,.58,.335),(0,.69,.325),(0,.78,.38),(0,.82,.45)],[.022,.018,.014,.01],PELT,7)
    elif style=="dragonborn":
        curve([(0,-.05,1.63),(0,-.15,1.625),(0,-.235,1.6),(0,-.32,1.584),(0,-.375,1.578)],[.135,.128,.104,.082,.048],PELT,10,.66)
        use('Jaw')
        curve([(0,-.04,1.52),(0,-.15,1.522),(0,-.26,1.532),(0,-.335,1.542)],[.115,.104,.076,.038],PELT,10,.42)
        curve([(0,-.06,1.488),(0,-.17,1.492),(0,-.28,1.512)],[.08,.066,.036],SHADE,8,.35)
        for s in (-1,1):
            for y,x in ((-.2,.074),(-.25,.066),(-.3,.05)):curve([(s*x,y,1.55),(s*x*1.02,y-.004,1.585)],[.009,.001],BONE,5)
        use('Head')
        for s in (-1,1):
            ball(s*.036,-.362,1.602,.013,INK,6)
            hairs[color(AMBER)]=IRIS_TAG
            box(s*.094,-.148,1.672,.05,.05,.034,AMBER)
            box(s*.098,-.176,1.672,.012,.012,.036,INK)
            curve([(s*.03,-.21,1.678),(s*.085,-.19,1.71),(s*.15,-.11,1.712),(s*.17,-.02,1.7)],[.016,.027,.027,.012],PELT,7)
            curve([(s*.14,.0,1.57),(s*.205,.06,1.57),(s*.245,.14,1.59)],[.03,.022,.002],BONE,7)
            curve([(s*.15,.0,1.66),(s*.205,.07,1.68),(s*.24,.16,1.71)],[.026,.018,.002],BONE,7)
        for y,z,k in ((-.17,1.745,.8),(-.1,1.795,1.0),(-.02,1.83,1.1),(.07,1.83,1.1),(.15,1.79,1.0),(.19,1.7,.9)):
            curve([(0,y,z-.02),(0,y+.03,z+.045*k)],[.026*k,.002],SHADE,6,.5,(1,0,0))
        cells=[]
        for s in (-1,1):
            for x,y,z in ((.05,-.24,1.655),(.045,-.3,1.63),(.075,-.12,1.76),(.13,-.06,1.745)):cells.append(((s*x,y,z),unit((s*x*.8,y*.3-.05,.12)),.024,.024))
        scales(cells,SHADE,SHADE)

# --- what a player chooses in the editor: one small file with every piece ----------------

PIECES={key:"Head" for key in ("Bare","HairCrop","HairSide","HairLong","HairTail","HairBraids","HairBun","HairMohawk","HairCurls","HairBob",
    "BeardGoatee","BeardShort","BeardLong","BeardMoustache","BeardBraided","BeardSides","HornsRam","HornsSwept","HornsCrown","HornsBack","HornsShort",
    "EarsLong","EarsUp","EarsLow","ScarEye","ScarCheek","ScarLip","ScarFreckles","InkBand","InkStripes","InkRunes","InkHalf",
    "FaceSharp","FaceSoft","FaceBroad","FaceOld")}
PIECES.update({key:"Tail3" for key in ("TipSpade","TipFork","TipTuft")})
def trim_joints():
    out={key:JOINTS[key] for key in ("Hips","Torso","Head","Tail","Tail2","Tail3")}
    out.update({key:(above,JOINTS[above][1]) for key,above in PIECES.items()})
    return out
def repainted():
    marks.update({color(PELT):SKIN_TAG,color(SHADE):SHADE_TAG,color(INKED):INK_TAG,color(HORN):HORN_TAG})
    hairs.update({color(HAIR):HAIR_TAG,color(BROW):BROW_TAG,color(WHISKER):BEARD_TAG})
def cheek(x,z,out=.004):
    """The point of the bare face in front of (x,z), a little above the skin."""
    rows=[(1.475,.07,.08,-.04),(1.515,.12,.13,-.028),(1.6,.15,.163,-.01),(1.7,.155,.17,-.01),(1.77,.13,.145,-.01),(1.815,.06,.07,-.01)]
    for a,b in zip(rows,rows[1:]):
        if a[0]<=z<=b[0]:
            k=(z-a[0])/(b[0]-a[0]); w,d,y=(a[i]*(1-k)+b[i]*k for i in (1,2,3))
            return (x,y-(d+out)*sqrt(max(0,1-(x/(w+out))**2)),z)
def patch(outline,c,out=.004,cells=6):
    """A painted quad on the face: outline is four (x,z) corners, left bottom first, anticlockwise."""
    a,b,c_,d=outline
    def at(u,v):
        p=[(a[i]*(1-u)+b[i]*u)*(1-v)+(d[i]*(1-u)+c_[i]*u)*v for i in (0,1)]
        return cheek(p[0],p[1],out)
    for i in range(cells):
        for j in range(cells):
            u,v=i/cells,j/cells; du=dv=1/cells
            face([at(u,v),at(u+du,v),at(u+du,v+dv),at(u,v+dv)],c)
def cap(c,low=1.56,k=1.0):
    stack(0,.0,[(low,.166*k,.15*k,0,.045),(1.7,.176*k,.168*k,0,.026),(1.79,.155*k,.16*k,0,.008),(1.85,.07,.08)],c,14)
def braid(points,r,c):
    for i,(p,q) in enumerate(zip(points,points[1:])):
        curve([p,lerp(p,q,.5),q],[r*.62,r,r*.62],c,7)
def trim(_):
    repainted()
    human(PELT,None,None,HAIR,SHADE,'Bare'); repainted()
    use('HairCrop'); stack(0,.0,[(1.6,.161,.15,0,.042),(1.7,.169,.166,0,.022),(1.785,.148,.156,0,.008),(1.832,.07,.08)],HAIR,14)
    use('HairSide'); cap(HAIR,1.58)
    for x0,x1,z1,y in ((.1,-.02,1.742,-.17),(.06,-.075,1.728,-.166),(.02,-.13,1.712,-.146)):
        curve([(x0,-.09,1.835),((x0+x1)/2,y+.012,1.8),(x1,y,z1)],[.03,.04,.008],HAIR,7,.6)
    use('HairLong'); cap(HAIR)
    stack(0,.0,[(1.16,.1,.018,0,.215),(1.26,.15,.035,0,.2),(1.42,.17,.06,0,.15),(1.56,.176,.12,0,.07),(1.66,.174,.12,0,.07)],HAIR,14)
    for s in (-1,1):curve([(s*.12,-.1,1.79),(s*.168,-.09,1.68),(s*.182,-.07,1.54),(s*.17,-.09,1.4),(s*.15,-.13,1.27)],[.022,.034,.036,.032,.006],HAIR,7,.7)
    use('HairTail'); cap(HAIR,1.6,.985)
    rod((0,.17,1.755),(0,.215,1.765),.04,RINGS,9); curve([(0,.2,1.765),(0,.262,1.762),(0,.312,1.69),(0,.325,1.58),(0,.312,1.46),(0,.285,1.34)],[.03,.05,.062,.06,.045,.004],HAIR,9,.8,(1,0,0))
    use('HairBraids'); cap(HAIR)
    for s in (-1,1):
        braid([(s*.16,-.02,1.62),(s*.184,-.05,1.54),(s*.182,-.095,1.46),(s*.17,-.14,1.38),(s*.156,-.172,1.3),(s*.148,-.186,1.22)],.036,HAIR)
        rod((s*.147,-.187,1.225),(s*.146,-.19,1.195),.027,RINGS,8); curve([(s*.146,-.19,1.195),(s*.145,-.193,1.15)],[.024,.004],HAIR,6)
    use('HairBun'); cap(HAIR,1.6,.985); ball(0,.075,1.905,.075,HAIR,9,.85)
    rod((-.13,.06,1.93),(.13,.09,1.9),.009,RINGS,6,.007)
    use('HairMohawk')
    for k in range(9):
        a=-.62+k*.33; y=-.165*cos(a+.35)*1.02+.0; z=1.655+.17*sin(min(a+.62,2.6)*.62+.55)
        a=pi*(.16+.092*k); p=(0,-.17*cos(a)*.98,1.66+.165*sin(a)); q=(0,-.27*cos(a-.12),1.66+(.27+.035*sin(k*.8))*sin(a-.04))
        curve([p,lerp(p,q,.55),q],[.034,.03,.004],HAIR,7,.55,(1,0,0))
    use('HairCurls'); cap(HAIR,1.58)
    for ring,(z,r,n,size) in enumerate(((1.6,.17,9,.05),(1.69,.178,10,.054),(1.775,.148,8,.056),(1.85,.075,4,.056))):
        for i in range(n):
            a=TAU*(i+.5*(ring%2))/n
            x,y=r*sin(a),-r*cos(a)+.02
            if y<-.09 and z<1.74:continue # the face stays free
            ball(x,y,z,size,HAIR,7)
    use('HairBob')
    stack(0,.0,[(1.46,.172,.12,0,.07),(1.5,.188,.14,0,.062),(1.6,.186,.155,0,.05),(1.7,.182,.17,0,.028),(1.79,.158,.162,0,.01),(1.85,.07,.08)],HAIR,14)
    for x in (-.1,-.05,0,.05,.1):curve([(x*.8,-.13,1.815),(x,-.178+abs(x)*.2,1.765),(x*1.05,-.186+abs(x)*.25,1.712)],[.026,.032,.02],HAIR,6,.6)
    use('BeardGoatee'); stack(0,-.01,[(1.4,.012,.012,0,-.158),(1.45,.04,.032,0,-.142),(1.505,.056,.045,0,-.125),(1.53,.05,.04,0,-.128)],WHISKER,9)
    use('BeardShort'); beards("short",WHISKER); beards("moustache",WHISKER)
    use('BeardLong'); beards("long",WHISKER)
    use('BeardMoustache')
    for s in (-1,1):curve([(s*.004,-.19,1.572),(s*.055,-.192,1.558),(s*.11,-.172,1.572),(s*.15,-.15,1.612)],[.016,.023,.016,.003],WHISKER,7)
    use('BeardBraided'); stack(0,-.014,[(1.4,.05,.04,0,-.13),(1.46,.1,.07,0,-.1),(1.54,.135,.11,0,-.052),(1.585,.138,.1,0,-.04)],WHISKER,11); beards("moustache",WHISKER)
    for s in (-1,0,1):
        braid([(s*.052,-.155,1.44),(s*.06,-.19,1.36),(s*.062,-.205,1.28),(s*.06,-.21,1.2)],.026,WHISKER); rod((s*.06,-.21,1.215),(s*.06,-.212,1.185),.022,RINGS,7)
    use('BeardSides')
    for s in (-1,1):curve([(s*.152,-.03,1.655),(s*.158,-.055,1.59),(s*.138,-.1,1.525),(s*.09,-.142,1.5)],[.012,.026,.03,.008],WHISKER,7,.7)
    for s in (-1,1):
        use('HornsRam'); curve([(s*.09,-.09,1.74),(s*.17,-.06,1.86),(s*.25,.05,1.88),(s*.285,.15,1.78),(s*.27,.15,1.65),(s*.27,.06,1.59),(s*.3,-.02,1.62)],[.042,.046,.042,.036,.028,.018,.003],HORN,8)
        use('HornsSwept'); curve([(s*.08,-.1,1.74),(s*.115,-.09,1.87),(s*.15,-.01,2.0),(s*.145,.13,2.09),(s*.11,.25,2.09)],[.036,.036,.029,.018,.003],HORN,8)
        use('HornsCrown'); curve([(s*.1,-.08,1.74),(s*.185,-.075,1.84),(s*.2,-.09,1.96),(s*.135,-.12,2.06)],[.034,.034,.024,.003],HORN,8)
        curve([(s*.13,.03,1.76),(s*.205,.06,1.83),(s*.225,.07,1.92)],[.024,.022,.003],HORN,7)
        use('HornsBack'); curve([(s*.095,.0,1.77),(s*.125,.1,1.83),(s*.14,.22,1.855),(s*.13,.35,1.83)],[.04,.036,.024,.003],HORN,8)
        use('HornsShort'); curve([(s*.085,-.09,1.745),(s*.11,-.105,1.82),(s*.118,-.1,1.875)],[.036,.028,.004],HORN,8)
        use('EarsLong'); ear(s,[(.135,.0,1.625),(.19,.02,1.655),(.255,.055,1.705),(.33,.105,1.785)],[.03,.044,.031,.003])
        use('EarsUp'); ear(s,[(.135,.0,1.625),(.175,.012,1.67),(.2,.025,1.735),(.212,.045,1.815)],[.03,.042,.03,.003])
        use('EarsLow'); ear(s,[(.135,.0,1.63),(.2,.03,1.64),(.275,.07,1.628),(.35,.12,1.592)],[.03,.044,.031,.003])
    use('ScarEye'); patch([(.028,1.575),(.044,1.572),(.098,1.735),(.084,1.74)],SHADE,.006)
    use('ScarCheek'); patch([(-.13,1.575),(-.122,1.562),(-.05,1.61),(-.056,1.622)],SHADE,.006); patch([(-.115,1.545),(-.108,1.533),(-.05,1.572),(-.056,1.583)],SHADE,.006)
    use('ScarLip'); patch([(.012,1.485),(.027,1.485),(.05,1.6),(.038,1.602)],SHADE,.008)
    use('ScarFreckles')
    for s in (-1,1):
        for x,z in ((.03,1.612),(.052,1.6),(.075,1.614),(.096,1.602),(.062,1.622),(.112,1.618),(.084,1.588)):patch([(s*x-.0045,z-.0045),(s*x+.0045,z-.0045),(s*x+.0045,z+.0045),(s*x-.0045,z+.0045)],SHADE,.004,1)
    use('InkBand'); patch([(-.148,1.622),(.148,1.622),(.148,1.668),(-.148,1.668)],INKED,.003,12)
    use('InkStripes')
    for s in (-1,1):
        for x in (.062,.09,.118):
            q=[(s*x-.008,1.555+x*.2),(s*x+.008,1.555+x*.2),(s*x+.008,1.612+x*.1),(s*x-.008,1.612+x*.1)]
            patch(q,INKED,.005,3)
    use('InkRunes')
    for x,z,w,h in ((0,1.735,.014,.026),(-.045,1.728,.01,.018),(.045,1.728,.01,.018),(0,1.502,.01,.018)):patch([(x,z-h),(x+w,z),(x,z+h),(x-w,z)],INKED,.005,3)
    for s in (-1,1):patch([(s*.07-.004,1.715),(s*.07+.004,1.715),(s*.105+.004,1.755),(s*.105-.004,1.755)],INKED,.005,3)
    use('InkHalf') # a wave that climbs one side of the face
    for z in (1.512,1.556,1.6,1.7,1.738):patch([(-.07,z+.006),(-.006,z-.012),(-.006,z+.01),(-.07,z+.034)],INKED,.0045,5); patch([(-.132,z+.004),(-.07,z+.006),(-.07,z+.034),(-.132,z+.014)],INKED,.0045,5)
    use('FaceSharp') # cheekbones, a hawk's nose, a narrow chin
    for s in (-1,1):
        a=[(s*.07,1.55),(s*.098,1.556),(s*.132,1.606),(s*.104,1.592)] # hollow cheeks
        patch(a if s>0 else [a[1],a[0],a[3],a[2]],SHADE,.004,4)
    curve([(0,-.155,1.684),(0,-.198,1.65),(0,-.219,1.608),(0,-.196,1.584)],[.011,.017,.02,.01],SHADE,8,.75)
    stack(0,-.014,[(1.462,.035,.03,0,-.085),(1.49,.06,.05,0,-.085),(1.515,.07,.05,0,-.08)],PELT,9)
    use('FaceSoft') # full lips, lashes, round cheeks
    patch([(-.036,1.545),(0,1.542),(0,1.557),(-.018,1.561)],LIPS,.0135,3); patch([(0,1.542),(.036,1.545),(.018,1.561),(0,1.557)],LIPS,.0135,3); patch([(-.02,1.526),(.02,1.526),(.036,1.543),(-.036,1.543)],LIPS,.0135,4)
    for s in (-1,1):
        strip([(s*.034,-.18,1.655),(s*.062,-.181,1.661),(s*.09,-.168,1.654),(s*.104,-.16,1.663)],.006,near(INK,3),5)
        patch([(s*.092-.02,1.578),(s*.092+.02,1.578),(s*.092+.02,1.603),(s*.092-.02,1.603)],SHADE,.003,3) # a blush
    use('FaceBroad') # a square jaw and a broken nose
    stack(0,-.03,[(1.462,.09,.08,0,-.02),(1.49,.136,.122,0,-.008),(1.54,.152,.142,0,.006),(1.6,.146,.138,0,.018)],PELT,14)
    curve([(0,-.158,1.68),(.007,-.196,1.65),(-.006,-.206,1.616),(0,-.198,1.588)],[.016,.022,.03,.026],SHADE,8,.75); strip([(-.045,-.183,1.542),(0,-.189,1.537),(.045,-.183,1.542)],.0085,SHADE,5)
    use('FaceOld') # years: the brow, the corners of the eyes and of the mouth
    for z,w in ((1.722,.07),(1.742,.05)):patch([(-w,z),(w,z),(w,z+.007),(-w,z+.007)],SHADE,.004,8)
    for s in (-1,1):
        for dz in (-.012,.004):patch([(s*.1,1.64+dz),(s*.13,1.636+dz*2),(s*.13,1.642+dz*2),(s*.1,1.646+dz)],SHADE,.005,3)
        patch([(s*.046,1.545),(s*.054,1.545),(s*.042,1.6),(s*.034,1.6)],SHADE,.005,4); patch([(s*.03,1.612),(s*.085,1.606),(s*.085,1.613),(s*.03,1.62)],SHADE,.005,4)
    use('TipSpade'); curve([(0,.81,.43),(0,.835,.475),(0,.85,.52),(0,.86,.6)],[.008,.05,.04,.002],SHADE,8,.3,(0,1,0))
    use('TipFork')
    for s in (-1,1):curve([(0,.815,.44),(s*.03,.84,.5),(s*.05,.83,.58)],[.011,.014,.002],SHADE,7)
    use('TipTuft')
    for i in range(5):curve([(0,.815,.44),(.022*cos(TAU*i/5),.835+.02*sin(TAU*i/5),.5),(.03*cos(TAU*i/5+.5),.85+.026*sin(TAU*i/5+.5),.585)],[.012,.024,.003],near(HAIR,3),6)

def dyed(objects_):
    """The colours of the outfit a player may dye: the largest patch of coloured cloth and its shades."""
    from colorsys import rgb_to_hsv
    area={}
    keep={color(c) for c in (WOOD,TAN,HIDE,SHOE,BONE,OXIDE,RUST,INK,BLACK,PINE,SKIN,ROSY,WHITE,GREY,'7d4136','d9c08a')}|set(marks)|set(hairs)
    for key,kinds in objects_.items():
        if key in ("LeftItem","RightItem","OffItem","Leaf","Page","Rune","Stowed","BackItem","Lens") or 0 not in kinds:continue
        verts=list(kinds[0][0]); order=kinds[0][1]
        for i in range(0,len(order),3):
            a,b,c=(verts[k] for k in order[i:i+3])
            if a[6:9] in keep:continue
            n=cross(sub(b[:3],a[:3]),sub(c[:3],a[:3])); area[a[6:9]]=area.get(a[6:9],0)+sqrt(dot(n,n))/2
    hsv={c:rgb_to_hsv(*c) for c in area}
    vivid={c:a*hsv[c][1] for c,a in area.items() if hsv[c][1]>.24}
    if sum(area[c] for c in vivid)<.22*sum(area.values()): # an outfit of white, grey and black
        return {c for c in area if hsv[c][1]<=.24 and hsv[c][2]>.3}
    best=max(vivid,key=lambda c:sum(a for o,a in vivid.items() if abs((hsv[o][0]-hsv[c][0]+.5)%1-.5)<.06))
    return {o for o in area if hsv[o][1]>.2 and abs((hsv[o][0]-hsv[best][0]+.5)%1-.5)<.06}

# file name: (maker, style). view/look.gd and core/config.gd use the same names.
CAST={"fighter_channel":(warrior,0),"fighter_veteran":(warrior,1),"fighter_beacon":(warrior,2),
    "wizard_stars":(wizard,0),"wizard_storm":(wizard,1),"wizard_charts":(wizard,2),
    "rogue_shadow":(rogue,0),"rogue_smuggler":(rogue,1),"rogue_scout":(rogue,2),
    "priest_lantern":(priest,0),"priest_tide":(priest,1),"priest_pilgrim":(priest,2),
    "barbarian_whaler":(barbarian,0),"barbarian_drifter":(barbarian,1),"barbarian_breaker":(barbarian,2),
    "bard_minstrel":(bard,0),"bard_herald":(bard,1),"bard_skald":(bard,2),
    "monk_silence":(monk,0),"monk_pier":(monk,1),"monk_heron":(monk,2),
    "paladin_dawn":(paladin,0),"paladin_harbor":(paladin,1),"paladin_vow":(paladin,2),
    "sorcerer_tideborn":(sorcerer,0),"sorcerer_ember":(sorcerer,1),"sorcerer_mist":(sorcerer,2),
    "warlock_bell":(warlock,0),"warlock_eye":(warlock,1),"warlock_anchor":(warlock,2),
    "ranger_trail":(ranger,0),"ranger_heron":(ranger,1),"ranger_ice":(ranger,2),
    "hound_trail":(hound,0),"hound_heron":(hound,1),"hound_ice":(hound,2),
    "druid_kelp":(druid,0),"druid_antler":(druid,1),"druid_thorn":(druid,2),
    "wolf_kelp":(wolf,0),"wolf_antler":(wolf,1),"wolf_thorn":(wolf,2),
    "bear_kelp":(bear,0),"bear_antler":(bear,1),"bear_thorn":(bear,2),
    "cat_kelp":(cat,0),"cat_antler":(cat,1),"cat_thorn":(cat,2),
    **{"kin_"+k:(kin,k) for k in ("dwarf","gnome","halfling","orc","goliath","tiefling_infernal","tiefling_abyssal","tiefling_chthonic","dragonborn")},
    "owl":(owl,0),"raven":(raven,0),"hawk":(hawk,0),"cat_spirit":(cat,3),"rat":(rat,0),
    "steed_celestial":(steed,0),"steed_fey":(steed,1),"steed_fiend":(steed,2),
    "zombie_guard":(zombie_guard,0),"zombie_lookout":(zombie_lookout,0),"skeleton":(skeleton,0),
    "trim":(trim,0),"guard":(guard,0),"lookout":(lookout,0),"keeper":(keeper,0),"mechanic":(mechanic,0)}

WORN=("fighter","wizard","rogue","priest","barbarian","bard","monk","paladin","sorcerer","warlock","ranger","druid")
def export(name):
    order=[key for key in JOINTS if objects[key]]
    if name.startswith("kin_"):order=[key for key in JOINTS if objects[key] or key in ("Hips","Torso","Head")]
    if name=="trim":order=list(JOINTS)
    if name.split("_")[0] in WORN:
        for c in dyed(objects):marks.setdefault(c,CLOTH_TAG)
        print("  cloth of",name,' '.join(''.join('%02x'%round(v*255) for v in c) for c,t in marks.items() if t==CLOTH_TAG))
    def painted(key,c):return c+((hairs.get(c) if key in ("Head","Jaw") or key in PIECES else None) or marks.get(c,1.0),)
    index={}
    nodes=[]
    for key in order: # a joint and, apart from it, its shape: hiding one keeps the other
        index[key]=len(nodes)
        parent,pivot=JOINTS[key]
        origin=PIVOTS[parent] if parent else (0,0,0)
        nodes.append({"name":key,"translation":god(sub(pivot,origin)),"children":[]})
    for key in order:
        if JOINTS[key][0]:nodes[index[JOINTS[key][0]]]["children"].append(index[key])
    gltf={"asset":{"generator":"Third Bell figurines","version":"2.0"},"scene":0,"scenes":[{"nodes":[index["Hips"]]}],
          "extensionsUsed":["KHR_materials_unlit"],
          "nodes":nodes,"meshes":[],"bufferViews":[],"accessors":[],"materials":[]}
    for title,m,r in [('Paint',0,.79),('Metal',.48,.36),('Glow',0,1)]:
        item={"name":title,"pbrMetallicRoughness":{"metallicFactor":m,"roughnessFactor":r}}
        if title=='Glow':item["extensions"]={"KHR_materials_unlit":{}}
        gltf["materials"].append(item)
    binary=bytearray()
    def accessor(values,k=3,idx=False,extent=False):
        while len(binary)%4:binary.append(0)
        start=len(binary)
        if idx: binary.extend(struct.pack('<%dH'%len(values),*values))
        else:
            for v in values:binary.extend(struct.pack('<%df'%k,*v))
        i=len(gltf["accessors"])
        gltf["bufferViews"].append({"buffer":0,"byteOffset":start,"byteLength":len(binary)-start,"target":34963 if idx else 34962})
        acc={"bufferView":i,"count":len(values),"type":"SCALAR" if idx else "VEC%d"%k,"componentType":5123 if idx else 5126}
        if extent:
            acc["min"]=[min(struct.unpack('<f',struct.pack('<f',u))[0] for u in col) for col in zip(*values)]
            acc["max"]=[max(struct.unpack('<f',struct.pack('<f',u))[0] for u in col) for col in zip(*values)]
        gltf["accessors"].append(acc)
        return i
    total=0
    for key in order:
        if not objects[key]:continue
        mesh={"name":key,"primitives":[]}
        for kind,(verts,indices) in sorted(objects[key].items()):
            total+=len(indices)//3
            attrs={"POSITION":accessor([v[:3] for v in verts],extent=True),"NORMAL":accessor([v[3:6] for v in verts]),"COLOR_0":accessor([painted(key,v[6:9]) for v in verts],4)}
            mesh["primitives"].append({"material":kind,"attributes":attrs,"indices":accessor(indices,1,True)})
        nodes[index[key]]["children"].append(len(nodes))
        nodes.append({"name":key+"Shape","mesh":len(gltf["meshes"])})
        gltf["meshes"].append(mesh)
    for node in nodes:
        if not node.get("children",[1]):del node["children"]
    while len(binary)%4:binary.append(0)
    gltf["buffers"]=[{"byteLength":len(binary)}]
    blob=json.dumps(gltf,separators=(',',':')).encode()
    while len(blob)%4:blob+=b' '
    stream=struct.pack('<4sII',b'glTF',2,28+len(blob)+len(binary))+struct.pack('<I4s',len(blob),b'JSON')+blob+struct.pack('<I4s',len(binary),b'BIN\0')+binary
    (ROOT/(name+'.glb')).write_bytes(stream)
    print("%-18s %5d triangles %7d bytes" % (name,total,len(stream)))

if __name__=="__main__":
    ROOT.mkdir(parents=True,exist_ok=True)
    for name,(maker,n) in CAST.items():
        if len(sys.argv)>1 and not any(name.startswith(a) for a in sys.argv[1:]):continue
        JOINTS=PEOPLE
        if maker.__name__ in BEASTS:JOINTS=beast_joints(maker.__name__) # four legs have joints of their own
        elif maker.__name__ in ('owl','raven','hawk'):JOINTS=bird_joints(maker.__name__)
        elif name=="trim":JOINTS=trim_joints()
        PIVOTS={key:item[1] for key,item in JOINTS.items()}
        objects={key:{} for key in JOINTS}
        marks.clear(); hairs.clear()
        maker(n)
        export(name)
