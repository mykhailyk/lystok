# SPDX-License-Identifier: GPL-3.0-or-later
# convert a non-interlaced PNG (palette/gray/rgb, 1-8 bit) to 8-bit grayscale PNG (eips format)
# usage: python3 png8.py in.png out.png   (the picture must already be 1264x1680 for the Oasis 3)
import sys,zlib,struct
def rd(p):
    d=open(p,'rb').read(); i=8; ch={}; idat=b''
    while i<len(d):
        n,=struct.unpack('>I',d[i:i+4]); t=d[i+4:i+8]; x=d[i+8:i+8+n]; i+=12+n
        if t==b'IDAT': idat+=x
        else: ch.setdefault(t,x)
    W,H,bd,ct,_,_,il=struct.unpack('>IIBBBBB',ch[b'IHDR']); assert il==0
    ncomp={0:1,2:3,3:1,4:2,6:4}[ct]; bpp=max(1,ncomp*bd//8); stride=(W*ncomp*bd+7)//8
    raw=zlib.decompress(idat); out=[]; prev=bytearray(stride); p=0
    for y in range(H):
        f=raw[p]; line=bytearray(raw[p+1:p+1+stride]); p+=1+stride
        for x in range(stride):
            a=line[x-bpp] if x>=bpp else 0; b=prev[x]; c=prev[x-bpp] if x>=bpp else 0
            if f==1: line[x]=(line[x]+a)&255
            elif f==2: line[x]=(line[x]+b)&255
            elif f==3: line[x]=(line[x]+(a+b)//2)&255
            elif f==4:
                pp=a+b-c; pa,pb,pc=abs(pp-a),abs(pp-b),abs(pp-c)
                line[x]=(line[x]+(a if pa<=pb and pa<=pc else b if pb<=pc else c))&255
        prev=line; out.append(bytes(line))
    pal=ch.get(b'PLTE')
    def gray(r,g,b): return (r*299+g*587+b*114)//1000
    rows=bytearray()
    for line in out:
        rows.append(0)
        if bd<8:
            per=8//bd; m=(1<<bd)-1; vals=[(line[x//per]>>(8-bd*(x%per+1)))&m for x in range(W)]
        else:
            vals=[line[x*bpp] for x in range(W)] if ct in (0,3,4) else None
        if ct==3: rows+=bytes(gray(*pal[v*3:v*3+3]) for v in vals)
        elif ct in (0,4): rows+=bytes(v*255//((1<<bd)-1) for v in vals)
        else: rows+=bytes(gray(line[x*bpp],line[x*bpp+1],line[x*bpp+2]) for x in range(W))
    return W,H,bytes(rows)
W,H,rows=rd(sys.argv[1])
def c(t,x): return struct.pack('>I',len(x))+t+x+struct.pack('>I',zlib.crc32(t+x)&0xffffffff)
open(sys.argv[2],'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',W,H,8,0,0,0,0))+c(b'IDAT',zlib.compress(rows,9))+c(b'IEND',b''))
