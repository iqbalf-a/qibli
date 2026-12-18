import sys
BG0='#0B1A1D'; BG1='#1B3C40'; ACC='#5FB8B0'; SOFT='#9CD8D2'; DEEP='#2C6E68'

def mark(mono=False, bgcol=BG0):
    a = '#FFFFFF' if mono else ACC
    s = '#FFFFFF' if mono else 'url(#north)'
    d = '#FFFFFF' if mono else DEEP
    south_op = '0.55' if mono else '1'
    ring_op = '1' if mono else '0.8'
    ticks = ''
    for ang in (90, 180, 270):
        ticks += f'<rect x="-11" y="-258" width="22" height="44" rx="11" fill="{a}" opacity="{ring_op}" transform="rotate({ang})"/>'
    # gap in ring at top for crescent: draw ring as path arc leaving top gap
    import math
    gap = 22  # degrees half-gap
    r = 290
    x1 = r*math.sin(math.radians(gap)); y1 = -r*math.cos(math.radians(gap))
    ring = f'<path d="M {x1:.1f} {y1:.1f} A {r} {r} 0 1 1 {-x1:.1f} {y1:.1f}" fill="none" stroke="{a}" stroke-width="28" stroke-linecap="round" opacity="{ring_op}"/>'
    # crescent at top
    cres = (f'<mask id="cm{int(mono)}"><rect x="-400" y="-400" width="800" height="800" fill="#fff"/>'
            f'<circle cx="25" cy="-314" r="48" fill="#000"/></mask>'
            f'<circle cx="0" cy="-290" r="58" fill="{"#FFFFFF" if mono else SOFT}" mask="url(#cm{int(mono)})"/>')
    needle = (f'<polygon points="0,-225 78,0 -78,0" fill="{s}"/>'
              f'<polygon points="78,0 0,225 -78,0" fill="{d}" opacity="{south_op}"/>')
    hub = '' if mono else f'<circle r="20" fill="{bgcol}"/>'
    return ring + ticks + cres + needle + hub

defs = f'''<defs>
<radialGradient id="bg" cx="50%" cy="42%" r="70%"><stop offset="0" stop-color="{BG1}"/><stop offset="1" stop-color="{BG0}"/></radialGradient>
<linearGradient id="north" x1="0" y1="-225" x2="0" y2="0" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{SOFT}"/><stop offset="1" stop-color="{ACC}"/></linearGradient>
</defs>'''

def svg(body): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{defs}{body}</svg>'

# full legacy icon: full-bleed bg, mark scale 1.15
full = svg(f'<rect width="1024" height="1024" fill="url(#bg)"/><g transform="translate(512 512) scale(1.18)">{mark()}</g>')
# adaptive foreground: transparent, mark within ~60% safe circle (radius ~307) -> mark radius ~342 (incl crescent) * s <= 300
fg = svg(f'<g transform="translate(512 512) scale(0.95)">{mark()}</g>')
bgsvg = svg('<rect width="1024" height="1024" fill="url(#bg)"/>')
mono = svg(f'<g transform="translate(512 512) scale(0.95)">{mark(True)}</g>')
for n,c in [('full',full),('fg',fg),('bg',bgsvg),('mono',mono)]:
    open(n+'.svg','w').write(c)
