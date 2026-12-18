import math
BG0='#0B1A1D'; BG1='#1B3C40'; ACC='#5FB8B0'; SOFT='#9CD8D2'; DEEP='#2C6E68'
defs=f'''<defs><radialGradient id="bg" cx="50%" cy="44%" r="72%"><stop offset="0" stop-color="{BG1}"/><stop offset="1" stop-color="{BG0}"/></radialGradient>
<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{SOFT}"/><stop offset="1" stop-color="{ACC}"/></linearGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="28"/></filter></defs>'''
def kite(cx,cy,ang,length,width,c1,c2,back=0.5):
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); px,py=-uy,ux
    tip=(cx+ux*length*(1-back),cy+uy*length*(1-back)); tail=(cx-ux*length*back,cy-uy*length*back)
    l=(cx+px*width/2,cy+py*width/2); r=(cx-px*width/2,cy-py*width/2)
    f=lambda p:f'{p[0]:.1f},{p[1]:.1f}'
    return f'<polygon points="{f(tip)} {f(l)} {f(r)}" fill="{c1}"/><polygon points="{f(tail)} {f(l)} {f(r)}" fill="{c2}"/>'
def crescent(ox,oy,r_out,r_in,mid):
    return (f'<mask id="{mid}"><rect x="-600" y="-600" width="1200" height="1200" fill="#fff"/>'
            f'<circle cx="{ox}" cy="{oy}" r="{r_in}" fill="#000"/></mask>'
            f'<circle r="{r_out}" fill="url(#g)" mask="url(#{mid})"/>')
def wrap(body, glow=True, bg=True, scale=1.0):
    g=f'<g filter="url(#glow)" opacity="0.55">{body}</g>' if glow else ''
    b='<rect width="1024" height="1024" fill="url(#bg)"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{defs}{b}<g transform="translate(512 512) scale({scale})">{g}{body}</g></svg>'
