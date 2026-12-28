"""Start bib prints (numbers 1 to 12) and the knit pattern of the race suit."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
OUTDIR = os.environ.get("OUT", "racer_bake"); os.makedirs(OUTDIR, exist_ok=True)
F1="/usr/share/fonts/opentype/inter/Inter-BoldItalic.otf"
W,H=512,512; at=Image.new("RGB",(W*4,H*3),(244,245,247)); 
def fit(d,msg,box,fill):
    x0,y0,x1,y1=box; s=400
    while True:
        f=ImageFont.truetype(F1,s); l,t,r,b=d.textbbox((0,0),msg,font=f)
        if r-l<=x1-x0 and b-t<=y1-y0: break
        s-=4
    d.text(((x0+x1)/2-(l+r)/2,(y0+y1)/2-(t+b)/2),msg,font=f,fill=fill)
for i in range(12):
    c=Image.new("RGB",(W,H),(244,245,247)); d=ImageDraw.Draw(c)
    d.rectangle((0,96,W,166),fill=(18,40,92)); fit(d,"FLY TO THE SKI",(70,110,W-70,152),(255,255,255))
    fit(d,str(i+1),(110,186,W-110,392),(14,16,22))
    d.polygon([(0,418),(W,404),(W,470),(0,484)],fill=(206,32,28)); fit(d,"KITE & LARCH",(90,424,W-90,462),(255,255,255))
    for k in range(5): d.polygon([(0+k*16,190),(8+k*16,190),(8+k*16-26,390),(-26+k*16,390)],fill=(206,32,28) if k%2==0 else (18,40,92)); d.polygon([(W-k*16,190),(W-8-k*16,190),(W-8-k*16+26,390),(W+26-k*16,390)],fill=(206,32,28) if k%2==0 else (18,40,92))
    at.paste(c,((i%4)*W,i//4*H))
at.save(OUTDIR + "/bibs.png")
n=256; y,x=np.mgrid[0:n,0:n]/n; k=16
u=x*k; v=y*k*1.0; h=np.maximum(np.sin(np.pi*(u%1))**.6*(.55+.45*np.cos(2*np.pi*(v+.35*np.abs((u%1)-.5)*2))),0)
gx=(np.roll(h,-1,1)-np.roll(h,1,1)); gy=(np.roll(h,-1,0)-np.roll(h,1,0)); m=np.dstack([-gx*2.2,gy*2.2,np.ones_like(h)]); m/=np.linalg.norm(m,axis=2)[:,:,None]
Image.fromarray(((m*.5+.5)*255).astype('u1')).save(OUTDIR + "/knit.png")
