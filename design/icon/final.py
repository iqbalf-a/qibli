import math
from lib import *
def pt(r,deg): a=math.radians(deg); return r*math.cos(a), -r*math.sin(a)
def mark(mono=False):
    c1 = '#FFFFFF' if mono else 'url(#g)'
    dot = '#FFFFFF' if mono else ACC
    hi = '#FFFFFF' if mono else SOFT
    gnd = '#FFFFFF' if mono else DEEP
    R=270; cy=120
    ax,ay=pt(R,168); bx,by=pt(R,12)
    s=f'<path d="M {ax:.1f} {ay+cy:.1f} A {R} {R} 0 0 1 {bx:.1f} {by+cy:.1f}" fill="none" stroke="{c1}" stroke-width="26" stroke-linecap="round" opacity="{1 if mono else 0.6}"/>'
    for i,deg in enumerate([168,129,90,51,12]):
        x,y=pt(R,deg); y+=cy
        s+=f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{66 if i==2 else 38}" fill="{hi if i==2 else dot}"/>'
    s+=f'<rect x="-310" y="{cy+20}" width="620" height="30" rx="15" fill="{gnd}"/>'
    s+=f'<rect x="-190" y="{cy+80}" width="380" height="24" rx="12" fill="{gnd}" opacity="{0.6 if not mono else 0.5}"/>'
    return f'<g transform="translate(0 -{(cy+146-(cy-R-66))/2 - (cy+146) + 0:.0f})">{s}</g>' if False else f'<g transform="translate(0 {-((cy+104)+(cy-R-66))/2:.0f})">{s}</g>'
open('full.svg','w').write(wrap(mark(), scale=1.12))
open('fg.svg','w').write(wrap(mark(), bg=False, scale=0.92))
open('bg.svg','w').write(wrap('', glow=False))
open('mono.svg','w').write(wrap(mark(True), glow=False, bg=False, scale=0.92))
