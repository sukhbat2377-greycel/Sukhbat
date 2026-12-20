# Hand-drawn (in code) manga bust of Dorj: ink lines, flat tones, screentone.
# Run: python tools/portrait/dorj_svg.py [talk]   (needs pip install cairosvg)
import math, os, random, cairosvg
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'portrait')
random.seed(7)
W, H = 400, 480
INK = '#141016'
o = []
def add(s): o.append(s)

add(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">')
add('''<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9cc3e6"/><stop offset="1" stop-color="#eef3f6"/></linearGradient>
<pattern id="tone" width="7" height="7" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><circle cx="3.5" cy="3.5" r="1.4" fill="#1a1a2a" opacity="0.35"/></pattern>
<pattern id="tone2" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><circle cx="2.5" cy="2.5" r="1.1" fill="#3a1a10" opacity="0.28"/></pattern>
<clipPath id="hat"><path d="M120,214 C112,150 150,96 200,94 C250,96 288,150 280,214 Z"/></clipPath>
<clipPath id="face"><path d="M132,196 C128,240 132,282 150,316 C166,342 186,356 202,356 C220,356 240,340 254,316 C270,284 274,240 270,196 Z"/></clipPath>
</defs>''')
# background: sky, distant ridge, speed lines, screentone
add(f'<rect width="{W}" height="{H}" fill="url(#sky)"/>')
add('<path d="M0,330 L60,270 L95,290 L150,215 L190,250 L230,200 L290,262 L330,240 L400,300 L400,480 L0,480 Z" fill="#dfe7ee" stroke="#8a96a6" stroke-width="2"/>')
add('<path d="M150,215 L165,240 L158,262 M230,200 L240,228 L232,250" fill="none" stroke="#8a96a6" stroke-width="1.5"/>')
for k in range(46):
    a = k / 46 * 2 * math.pi + random.uniform(-0.03, 0.03)
    r0 = random.uniform(190, 230)
    x0, y0 = 200 + math.cos(a) * r0, 230 + math.sin(a) * r0
    x1, y1 = 200 + math.cos(a) * 420, 230 + math.sin(a) * 420
    add(f'<line x1="{x0:.0f}" y1="{y0:.0f}" x2="{x1:.0f}" y2="{y1:.0f}" stroke="{INK}" stroke-width="{random.uniform(0.6,2.2):.1f}" opacity="0.55"/>')
add('<rect x="0" y="0" width="400" height="120" fill="url(#tone)" opacity="0.6"/>')

# shoulders: puffy down jacket
add(f'<path d="M-10,480 L-10,420 C10,392 70,376 130,366 L270,366 C330,376 390,392 410,420 L410,480 Z" fill="#c8312b" stroke="{INK}" stroke-width="4"/>')
for y, c in ((408, 0.9), (446, 1.0)):
    add(f'<path d="M{10*c:.0f},{y+14} C90,{y-8} 310,{y-8} {400-10*c:.0f},{y+14}" fill="none" stroke="{INK}" stroke-width="2.4"/>')
add(f'<path d="M270,366 C330,376 390,392 410,420 L410,480 L300,480 C320,440 300,400 270,366 Z" fill="#8f1d1a" opacity="0.55"/>')
add(f'<path d="M200,372 L200,480" stroke="{INK}" stroke-width="3"/><rect x="194" y="398" width="12" height="18" rx="2" fill="#bbb" stroke="{INK}" stroke-width="2"/>')
# stand-up collar and grey neck gaiter
add(f'<path d="M140,360 L150,330 L250,330 L262,360 C240,384 162,384 140,360 Z" fill="#6f727e" stroke="{INK}" stroke-width="3.5"/>')
add(f'<path d="M156,344 C180,352 222,352 246,344 M152,354 C180,364 224,364 250,354" fill="none" stroke="{INK}" stroke-width="1.5" opacity="0.6"/>')
add(f'<path d="M118,368 L136,326 L160,346 L150,384 Z" fill="#c8312b" stroke="{INK}" stroke-width="3.5" stroke-linejoin="round"/>')
add(f'<path d="M284,368 L266,326 L242,346 L252,384 Z" fill="#a82621" stroke="{INK}" stroke-width="3.5" stroke-linejoin="round"/>')
# neck
add(f'<path d="M172,320 L170,344 C186,352 216,352 232,344 L230,318 Z" fill="#a8704e" stroke="{INK}" stroke-width="3"/>')

# ear flaps (behind face)
for s in (-1, 1):
    x = 200 + s * 78
    add(f'<path d="M{x - s*14},200 C{x + s*14},204 {x + s*20},250 {x + s*14},296 C{x + s*4},312 {x - s*16},310 {x - s*22},298 L{x - s*22},214 Z" fill="#b8302a" stroke="{INK}" stroke-width="3.5"/>')
    add(f'<path d="M{x + s*14},284 C{x + s*6},314 {x - s*18},314 {x - s*24},296 C{x - s*12},300 {x + s*4},298 {x + s*14},284 Z" fill="#efe6d6" stroke="{INK}" stroke-width="3"/>')
    for k in range(5):
        add(f'<path d="M{x - s*(20-k*8)},{300+ (k%2)*3} l{s*3},6" stroke="{INK}" stroke-width="1.4"/>')
    add(f'<path d="M{x},312 C{x + s*4},336 {x - s*6},356 {x - s*16},372" fill="none" stroke="#e0b52e" stroke-width="3"/>')

# face
add(f'<path d="M132,196 C128,240 132,282 150,316 C166,342 186,356 202,356 C220,356 240,340 254,316 C270,284 274,240 270,196 Z" fill="#c58a61"/>')
# shadow side (light from upper left) + hat shadow, clipped to the face
add('<g clip-path="url(#face)">')
add('<path d="M226,200 C246,226 250,270 236,306 C224,334 206,350 196,360 L290,360 L290,190 Z" fill="#9c6445"/>')
add('<path d="M226,200 C246,226 250,270 236,306 C224,334 206,350 196,360 L290,360 L290,190 Z" fill="url(#tone2)"/>')
add('<path d="M120,190 L290,190 L290,222 C250,212 160,212 120,226 Z" fill="#7a4a33" opacity="0.85"/>')
add('</g>')
add(f'<path d="M132,196 C128,240 132,282 150,316 C166,342 186,356 202,356 C220,356 240,340 254,316 C270,284 274,240 270,196" fill="none" stroke="{INK}" stroke-width="4.5" stroke-linecap="round"/>')
# ears
for s in (-1, 1):
    x = 200 + s * 70
    add(f'<path d="M{x},238 C{x + s*14},236 {x + s*16},266 {x + s*2},276" fill="#c58a61" stroke="{INK}" stroke-width="3"/>')

# brows: thick, angled, determined
add(f'<path d="M144,232 C156,222 176,220 192,226 L190,234 C176,230 160,232 146,240 Z" fill="{INK}"/>')
add(f'<path d="M256,232 C244,222 224,220 208,226 L210,234 C224,230 240,232 254,240 Z" fill="{INK}"/>')
# eyes: narrowed against the glare, sharp upper lids
for s, cx in ((-1, 170), (1, 230)):
    add(f'<path d="M{cx-22},254 C{cx-12},244 {cx+12},243 {cx+22},250 C{cx+10},262 {cx-12},264 {cx-22},254 Z" fill="#f6f2ea"/>')
    add(f'<ellipse cx="{cx + s*-2}" cy="253" rx="8.5" ry="9" fill="#3a2418"/>')
    add(f'<ellipse cx="{cx + s*-2}" cy="254" rx="4" ry="5" fill="{INK}"/>')
    add(f'<circle cx="{cx + s*-2 - 3}" cy="249" r="2.6" fill="#fff"/>')
    add(f'<path d="M{cx-24},255 C{cx-12},242 {cx+12},241 {cx+24},249" fill="none" stroke="{INK}" stroke-width="4.5" stroke-linecap="round"/>')
    add(f'<path d="M{cx-14},262 C{cx-4},265 {cx+8},264 {cx+16},259" fill="none" stroke="{INK}" stroke-width="1.6"/>')
    # crow's feet from squinting at snow
    xo = cx + s * 26
    add(f'<path d="M{xo},250 l{s*9},-4 M{xo},255 l{s*10},1 M{xo},260 l{s*8},5" stroke="{INK}" stroke-width="1.3"/>')
# nose
add(f'<path d="M204,258 C206,272 210,282 212,290 C206,294 198,294 192,290" fill="none" stroke="{INK}" stroke-width="2.6" stroke-linecap="round"/>')
add('<path d="M206,262 C210,276 214,284 214,292 L208,292 Z" fill="#7a4a33" opacity="0.6"/>')
# wind-burnt cheeks: hatching
for s, cx in ((-1, 162), (1, 240)):
    for k in range(4):
        add(f'<line x1="{cx + k*6}" y1="280" x2="{cx + k*6 - 6}" y2="292" stroke="#b03a2c" stroke-width="2"/>')
# smile lines + mouth: a calm, confident half smile
add(f'<path d="M176,292 C172,304 174,316 180,322 M226,292 C232,304 230,316 224,322" fill="none" stroke="{INK}" stroke-width="1.8"/>')
add(f'<path d="M184,316 C194,322 210,322 222,312" fill="none" stroke="{INK}" stroke-width="3.2" stroke-linecap="round"/>')
add(f'<path d="M222,312 l5,-3" stroke="{INK}" stroke-width="2.2" stroke-linecap="round"/>')
add(f'<path d="M192,330 C198,332 206,332 212,330" stroke="{INK}" stroke-width="1.5" fill="none"/>')
# stubble
for k in range(70):
    a = random.uniform(0.15, math.pi - 0.15)
    r = random.uniform(0.86, 1.0)
    x = 202 + math.cos(a) * 62 * r
    y = 300 + math.sin(a) * 52 * r
    if y > 318 or (abs(x - 202) > 44 and y > 300):
        add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="0.9" fill="{INK}" opacity="0.7"/>')

# knit hat with ear-flap band
add(f'<path d="M120,214 C112,150 150,96 200,94 C250,96 288,150 280,214 Z" fill="#c8312b" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>')
add('<path d="M238,104 C268,124 284,168 280,214 L246,214 C252,170 248,132 238,104 Z" fill="#8f1d1a" opacity="0.6"/>')
add('<g clip-path="url(#hat)">')
for k in range(-3, 4):          # knit ribs
    add(f'<path d="M{200 + k*18},100 C{200 + k*24},140 {200 + k*26},180 {200 + k*27},206" fill="none" stroke="#7d1815" stroke-width="1.6" opacity="0.8"/>')
# zig-zag band pattern
zz = ' '.join(f'L{122 + i*8},{150 + (i%2)*10}' for i in range(20))
add(f'<path d="M110,150 {zz}" fill="none" stroke="#f0d27a" stroke-width="3"/>')
add('</g>')
# brim band
add(f'<path d="M114,204 C150,190 250,190 286,204 L288,226 C250,212 150,212 112,226 Z" fill="#e5b737" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>')
# pompom
add(f'<circle cx="200" cy="86" r="17" fill="#e5b737" stroke="{INK}" stroke-width="4"/>')
add(f'<path d="M190,78 l4,4 M202,74 l-2,5 M210,84 l-5,1 M196,94 l2,-4" stroke="{INK}" stroke-width="1.5"/>')
# glacier glasses pushed up on the hat
add(f'<path d="M126,170 C160,158 240,158 274,170" fill="none" stroke="#2b2b33" stroke-width="5"/>')
for cx in (170, 230):
    add(f'<circle cx="{cx}" cy="166" r="23" fill="#2b2b33" stroke="{INK}" stroke-width="3.5"/>')
    add(f'<circle cx="{cx}" cy="166" r="16" fill="#3f7fb4" stroke="{INK}" stroke-width="2"/>')
    add(f'<path d="M{cx-10},160 A12,12 0 0 1 {cx+2},152" fill="none" stroke="#fff" stroke-width="3.5" stroke-linecap="round"/>')
    add(f'<circle cx="{cx+7}" cy="173" r="2" fill="#fff"/>')
add(f'<path d="M193,164 C197,158 203,158 207,164" fill="none" stroke="{INK}" stroke-width="4"/>')

# manga panel border
add(f'<rect x="3" y="3" width="{W-6}" height="{H-6}" fill="none" stroke="{INK}" stroke-width="6"/>')
add('</svg>')
import sys
TALK = len(sys.argv) > 1
if TALK:
    i = [n for n, x in enumerate(o) if 'M184,316 C194,322' in x][0]
    o[i] = f'<path d="M184,312 C194,318 212,318 222,310 C220,326 208,334 198,332 C190,330 185,322 184,312 Z" fill="#5a1e1a" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/><path d="M188,314 C196,318 210,318 219,312 L218,316 C208,321 196,321 189,318 Z" fill="#fff"/>'
svg = '\n'.join(o)
open(os.path.join(OUT, 'dorj%s.svg' % ('_talk' if TALK else '')), 'w').write(svg)
cairosvg.svg2png(bytestring=svg.encode(), write_to=os.path.join(OUT, 'dorj%s.png' % ('_talk' if TALK else '')), output_width=400, output_height=480)
print('ok')
