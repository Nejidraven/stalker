
import bpy
def fixhead(nm,xlim=0.2):
    ob=bpy.data.objects[nm]; me=ob.data
    gH=ob.vertex_groups['Head']; gN=ob.vertex_groups['Neck']; cnt=0
    for v in me.vertices:
        if abs(v.co.x)>xlim or v.co.y>-0.03: continue
        k=min(1,max(0,(-0.03-v.co.y)/0.095))
        z0=1.54-0.05*k; z1=z0+0.05
        if v.co.z<z0: continue
        t=min(1,(v.co.z-z0)/(z1-z0)); t=t*t*(3-2*t)
        w={g.group:g.weight for g in v.groups}
        h=w.get(gH.index,0); n=w.get(gN.index,0); hn=h+n
        if hn<=0: continue
        wh=max(h/hn,t)
        gH.add([v.index],wh*hn,'REPLACE'); gN.add([v.index],(1-wh)*hn,'REPLACE'); cnt+=1
    return cnt

def fixtorso(nm,r0=0.09,r1=0.14,zmax=1.60):
    import math
    ob=bpy.data.objects[nm]; me=ob.data
    gN=ob.vertex_groups['Neck']; gC=ob.vertex_groups['Chest']; cnt=0
    for v in me.vertices:
        if v.co.z>zmax: continue
        wN=0
        for g in v.groups:
            if g.group==gN.index: wN=g.weight
        if wN<=0.001: continue
        if v.co.y<-0.03 and abs(v.co.x)<0.2 and v.co.z>1.49: continue   # accessory zone
        r=math.hypot(v.co.x,v.co.y-0.02)
        t=min(1,max(0,(r-r0)/(r1-r0))); t=t*t*(3-2*t)
        if t<=0: continue
        mv=wN*t
        wC=0
        for g in v.groups:
            if g.group==gC.index: wC=g.weight
        gN.add([v.index],wN-mv,'REPLACE'); gC.add([v.index],wC+mv,'REPLACE'); cnt+=1
    return cnt


def fixhead2(nm,L=0.3,xlim=0.2):
    """Длинный переход весов Head/Neck в зоне противогаза/трубок (против сжатия в беге). Применять ко ВСЕМ бронями."""
    ob=bpy.data.objects[nm]; me=ob.data
    gH=ob.vertex_groups['Head']; gN=ob.vertex_groups['Neck']
    for v in me.vertices:
        if abs(v.co.x)>xlim or v.co.y>-0.03: continue
        k=min(1,max(0,(-0.03-v.co.y)/0.095))
        z1=1.54-0.05*k+0.05; z0=z1-L
        if v.co.z<z0: continue
        t=min(1,(v.co.z-z0)/(z1-z0)); t=t*t*(3-2*t)
        w={g.group:g.weight for g in v.groups}
        h=w.get(gH.index,0); n=w.get(gN.index,0); hn=h+n
        if hn<=0: continue
        wh=max(h/hn,t)
        gH.add([v.index],wh*hn,'REPLACE'); gN.add([v.index],(1-wh)*hn,'REPLACE')
