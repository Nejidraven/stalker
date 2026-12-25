import subprocess,bpy,numpy as np
ROOT=r"C:\Users\User\Documents\stalker-zone"
SHOTS=ROOT+r"\_shots"
def run(args,timeout=150,keep=("SCRIPT","Parse")):
    r=subprocess.run([r"D:\godot\Godot_v4.7.2-stable_win64.exe","--path",ROOT,"--script","res://scripts/debug/"+args[0],"--"]+args[1:],capture_output=True,text=True,timeout=timeout,encoding='utf-8',errors='replace')
    return "\n".join(l for l in (r.stdout+r.stderr).split("\n") if l.startswith(keep) or ('rror' in l and 'material' not in l))
def montage(files,out,cols=2,scale=0.5):
    arrs=[]
    for f in files:
        im=bpy.data.images.load(f); w,h=im.size
        im.scale(int(w*scale),int(h*scale)); w2,h2=im.size
        a=np.array(im.pixels[:],dtype=np.float32).reshape(h2,w2,4)
        arrs.append(a); bpy.data.images.remove(im)
    h2,w2=arrs[0].shape[:2]
    rows=(len(arrs)+cols-1)//cols
    M=np.zeros((rows*h2,cols*w2,4),np.float32); M[...,3]=1
    for i,a in enumerate(arrs):
        r,c=i//cols,i%cols
        M[(rows-1-r)*h2:(rows-r)*h2, c*w2:(c+1)*w2]=a
    o=bpy.data.images.new("m",cols*w2,rows*h2); o.pixels=M.ravel().tolist()
    o.filepath_raw=out; o.file_format='JPEG'; o.save(); bpy.data.images.remove(o)
