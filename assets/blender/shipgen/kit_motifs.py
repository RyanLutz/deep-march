"""Make the six engine motif normal maps (spec system-shipgen, "Engine motifs"). Run:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python kit_motifs.py
Each motif is a height field seen from above; `U` is the distance from the centre line, so left mirrors right."""
import bpy, math, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit_engines import MOTIF_X, MOTIF_Y

OUT = os.path.dirname(os.path.abspath(__file__)) + "/../../../content/ships/zenith/shared/"
SIZE, DEPTH = 512, 0.14        # pixels; relief in metres
X, Y = np.meshgrid(np.linspace(*MOTIF_X, SIZE), np.linspace(*MOTIF_Y, SIZE))
U = np.abs(X)


def box(u0,u1,v0,v1,c=0.0):  # filled rectangle with optional cut corners
    m=(U>=u0)&(U<=u1)&(Y>=v0)&(Y<=v1)
    if c: m&=(np.minimum(U-u0,u1-U)+np.minimum(Y-v0,v1-Y))>=c
    return m
def E():  # ziggurat steps, narrowing toward the rear
    h=np.zeros_like(X)
    for w,v in ((1.7,-6.2),(1.2,-7.8),(0.75,-9.2),(0.35,-10.4)): h+=box(0,w,v,-2.5)*0.33
    return h
def F(uc=3.1,w=1.15):  # fluting
    m=box(uc-w,uc+w,-7.6,-2.6,0.25)
    return m*(0.5+0.5*np.cos((U-uc)*2*math.pi/0.46))
def G():  # scallop scales
    h=np.zeros_like(X); r=0.55
    for j in range(16):
        v=-10.0+j*0.48; off=0 if j%2==0 else r
        for i in range(-3,4):
            cx=i*2*r+off; d=np.hypot(X-cx,Y-v)
            ring=(np.abs(d-r)<0.09)&(Y<=v)&(U<1.6)
            h=np.maximum(h,ring*1.0)
    return h
def Hm(uc=3.1):  # portholes and bands
    h=np.zeros_like(X)
    for s in (-0.85,0.85): h=np.maximum(h,box(uc+s-0.11,uc+s+0.11,-7.8,-2.4)*1.0)
    for v in (-6.8,-5.4,-4.0,-2.9):
        d=np.hypot(U-uc,Y-v); h=np.maximum(h,((np.abs(d-0.42)<0.1)|(d<0.18))*1.0)
    return h
def I():  # nested stepped arches, round end to the front
    h=np.zeros_like(X); vc=-4.6
    for k,r in enumerate((1.65,1.2,0.75,0.3)):
        d=np.where(Y>vc,np.hypot(X,Y-vc),U)
        h=np.maximum(h,((np.abs(d-r)<0.12)&(Y>-9.6+k*0.7))*1.0)
    return h
def J(uc=0.0):  # diamond chain
    h=box(max(uc-0.07,0),uc+0.07,-10.4,-2.5)*0.6
    for v,a in ((-9.4,0.45),(-7.8,0.65),(-5.9,0.95),(-3.9,0.65)):
        d=np.abs(U-uc)/(a*0.75)+np.abs(Y-v)/(a*1.15)
        h=np.maximum(h,(d<=1)*0.55+(d<=0.55)*0.45)
    return h
def JL(): return J(3.1)
COMBOS={"1 E+F  steps, fluted lobes":(E,F),"2 E+H  steps, porthole lobes":(E,Hm),
        "3 J+F  diamond spine, fluted lobes":(J,F),"4 I+F  arches, fluted lobes":(I,F),
        "5 G+H  scale spine, porthole lobes":(G,Hm),"6 I+J  arches, diamond lobes":(I,JL)}
def blur(a,n=1):
    for _ in range(3):
        for ax in (0,1): a=sum(np.roll(a,k,ax) for k in range(-n,n+1))/(2*n+1)
    return a

os.makedirs(OUT, exist_ok=True)
for i, (a, b) in enumerate(COMBOS.values(), 1):
    h = np.clip(blur(np.maximum(a(), b()).astype(float)), 0, 1) * DEPTH
    gy, gx = np.gradient(h, (MOTIF_Y[1] - MOTIF_Y[0]) / SIZE, (MOTIF_X[1] - MOTIF_X[0]) / SIZE)
    n = np.dstack((-gx, -gy, np.ones_like(h)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    rgba = np.ones((SIZE, SIZE, 4), np.float32)
    rgba[..., :3] = n * 0.5 + 0.5
    assert np.abs(rgba[:5, :5, :2] - 0.5).max() < 0.01, "the flat corner is not flat"
    img = bpy.data.images.new("n", SIZE, SIZE, alpha=False)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw, img.file_format = OUT + f"engine_motif_{i}_normal.png", "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("MOTIF", i, os.path.getsize(OUT + f"engine_motif_{i}_normal.png") // 1000, "KB")
