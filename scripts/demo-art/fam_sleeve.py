"""fam_sleeve — made square and capsule art: album covers, podcast episodes and
Steam library headers.

Every cover is DRAWN for its row and imitates no real sleeve, show art or game
logo: the albums carry no words and are abstract pictures of each record's mood;
the podcast shows each have one identity (name, type, colour system) that their
two episodes share while their motif, colour and title differ; the game headers
evoke each world with the name set in a face chosen here.

Everything is inline SVG/CSS with system fonts; no image, font or script is
fetched.
"""

import math
import random

# ── shared helpers ────────────────────────────────────────────────────────


def doc(w, h, body, css=""):
    return (
        "<!doctype html><html><head><meta charset='utf-8'><style>"
        f"html,body{{margin:0;padding:0;width:{w}px;height:{h}px;overflow:hidden;background:#000}}"
        "svg{display:block}"
        f"{css}</style></head><body>{body}</body></html>"
    )


def svg(w, h, inner, defs=""):
    return (f"<svg xmlns='http://www.w3.org/2000/svg' width='{w}' height='{h}' "
            f"viewBox='0 0 {w} {h}'><defs>{defs}</defs>{inner}</svg>")


def lin(id_, stops, x1=0, y1=0, x2=0, y2=1):
    s = "".join(f"<stop offset='{o}' stop-color='{c}' stop-opacity='{a}'/>"
                for o, c, a in (st if len(st) == 3 else (*st, 1) for st in stops))
    return f"<linearGradient id='{id_}' x1='{x1}' y1='{y1}' x2='{x2}' y2='{y2}'>{s}</linearGradient>"


def rad(id_, stops, cx=0.5, cy=0.5, r=0.5, fx=None, fy=None):
    s = "".join(f"<stop offset='{o}' stop-color='{c}' stop-opacity='{a}'/>"
                for o, c, a in (st if len(st) == 3 else (*st, 1) for st in stops))
    f = f" fx='{fx}' fy='{fy}'" if fx is not None else ""
    return f"<radialGradient id='{id_}' cx='{cx}' cy='{cy}' r='{r}'{f}>{s}</radialGradient>"


def blur(id_, sd):
    return (f"<filter id='{id_}' x='-50%' y='-50%' width='200%' height='200%'>"
            f"<feGaussianBlur stdDeviation='{sd}'/></filter>")


def stars(rng, n, w, h, color="#fff", rmax=1.3, ymax=None):
    ymax = ymax or h
    return "".join(
        f"<circle cx='{rng.uniform(0, w):.1f}' cy='{rng.uniform(0, ymax):.1f}' "
        f"r='{rng.uniform(.3, rmax):.2f}' fill='{color}' opacity='{rng.uniform(.25, .9):.2f}'/>"
        for _ in range(n))


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


# ── podcast episodes (600×600) ────────────────────────────────────────────


def signals(ep_no, title, accent, ground, motif):
    """Signals and Threads: an engineering show. Dark ground, Menlo, a
    two-thread mark; each episode changes its phosphor and its figure."""
    mark = (f"<path d='M40 58 C54 36 66 80 80 58 S106 36 120 58' stroke='{accent}' stroke-width='3' fill='none'/>"
            f"<path d='M40 58 C54 80 66 36 80 58 S106 80 120 58' stroke='{accent}' stroke-width='3' fill='none' opacity='.45'/>")
    lines = title.split("|")
    tspans = "".join(f"<tspan x='40' dy='{0 if i == 0 else 58}'>{esc(t)}</tspan>" for i, t in enumerate(lines))
    rule = "".join(f"<rect x='{40 + i * 8}' y='396' width='4' height='4' fill='{accent}' opacity='.35'/>" for i in range(65))
    inner = (f"<rect width='600' height='600' fill='{ground}'/>"
             f"<rect width='600' height='600' fill='url(#tint)'/>"
             + mark +
             f"<text x='136' y='65' font-family='Menlo' font-size='21' fill='#e9efe9'>Signals and Threads</text>"
             f"<text x='560' y='65' text-anchor='end' font-family='Menlo' font-size='18' fill='{accent}'>ep {ep_no}</text>"
             + motif + rule +
             f"<text y='468' font-family='system-ui' font-weight='700' font-size='50' fill='#f4f7f4'>{tspans}</text>")
    defs = rad("tint", [(0, accent, .16), (1, accent, 0)], .7, .35, .6)
    return svg(600, 600, inner, defs)


def podcast_compilers():
    acc = "#5cf0a0"
    nodes = {"fn": (330, 120), "let": (220, 200), "ret": (440, 200), "=": (150, 290), "+": (285, 290),
             "x": (110, 360), "1": (190, 360), "a": (250, 360), "b": (320, 360), "call": (440, 290)}
    edges = [("fn", "let"), ("fn", "ret"), ("let", "="), ("let", "+"), ("=", "x"), ("=", "1"),
             ("+", "a"), ("+", "b"), ("ret", "call")]
    e = "".join(f"<line x1='{nodes[a][0]}' y1='{nodes[a][1]}' x2='{nodes[b][0]}' y2='{nodes[b][1]}' "
                f"stroke='{acc}' stroke-width='1.6' opacity='.55'/>" for a, b in edges)
    n = "".join(
        f"<circle cx='{x}' cy='{y}' r='24' fill='#0c1512' stroke='{acc}' stroke-width='2'/>"
        f"<text x='{x}' y='{y + 6}' text-anchor='middle' font-family='Menlo' font-size='{15 if len(k) > 2 else 18}' fill='{acc}'>{esc(k)}</text>"
        for k, (x, y) in nodes.items())
    return signals(41, "The one about|compilers", acc, "#0c1512", e + n)


def podcast_latency():
    acc = "#ffb547"
    rng = random.Random(88)
    bars = []
    for i in range(44):
        x = 40 + i * 12
        t = i / 43
        h = 230 * math.exp(-((t - .16) ** 2) / .012) + 14 * math.exp(-t * 2.2) + (6 if i in (31, 36, 40) else 0) + rng.uniform(0, 3)
        bars.append(f"<rect x='{x}' y='{360 - h:.0f}' width='8' height='{h:.0f}' rx='1.5' fill='{acc}' "
                    f"opacity='{.9 if t < .4 else .5}'/>")
    p99 = (f"<line x1='436' y1='120' x2='436' y2='366' stroke='#f4f7f4' stroke-width='1.5' stroke-dasharray='4 5'/>"
           f"<text x='446' y='138' font-family='Menlo' font-size='17' fill='#f4f7f4'>p99</text>"
           f"<text x='446' y='160' font-family='Menlo' font-size='15' fill='{acc}' opacity='.8'>412 µs</text>")
    return signals(42, "Latency,|end to end", acc, "#15110b", "".join(bars) + p99)


def design_details(ground, ink, title, motif):
    """Design Details: a design show. Light ground, a heavy black frame, the
    name in Avenir Next, the title in Georgia italic; each episode is one
    shape in its own two colours."""
    lines = title.split("|")
    tspans = "".join(f"<tspan x='300' dy='{0 if i == 0 else 46}'>{esc(t)}</tspan>" for i, t in enumerate(lines))
    inner = (f"<rect width='600' height='600' fill='{ground}'/>"
             f"<rect x='22' y='22' width='556' height='556' rx='18' fill='none' stroke='{ink}' stroke-width='8'/>"
             f"<text x='300' y='82' text-anchor='middle' font-family='Avenir Next' font-weight='800' font-size='30' fill='{ink}'>Design Details</text>"
             f"<rect x='270' y='98' width='60' height='5' rx='2.5' fill='{ink}'/>"
             + motif +
             f"<text y='{482 if len(lines) > 1 else 505}' text-anchor='middle' font-family='Georgia' font-style='italic' font-size='40' fill='{ink}'>{tspans}</text>")
    return svg(600, 600, inner)


def podcast_two_people():
    motif = ("<g style='mix-blend-mode:multiply'>"
             "<circle cx='246' cy='280' r='118' fill='#ff6b4a'/>"
             "<circle cx='354' cy='280' r='118' fill='#3d7bff'/></g>"
             "<circle cx='246' cy='280' r='6' fill='#1b1b1f'/><circle cx='354' cy='280' r='6' fill='#1b1b1f'/>")
    return design_details("#f5efe3", "#1b1b1f", "Making things|for two people", motif)


def podcast_good_demo():
    # the arc of a demo: a slow rise, a peak, then an ending that lands
    pts = [(96, 380), (170, 360), (250, 300), (330, 196), (380, 164), (430, 214), (480, 330), (506, 380)]
    d = f"M{pts[0][0]} {pts[0][1]} " + " ".join(
        f"S{(a[0] + b[0]) / 2:.0f} {b[1]} {b[0]} {b[1]}" for a, b in zip(pts, pts[1:]))
    motif = ("<rect x='80' y='392' width='440' height='16' rx='8' fill='#1b1b1f'/>"
             "<path d='M380 150 L300 392 L460 392 Z' fill='#ffd84a' opacity='.55'/>"
             f"<path d='{d}' stroke='#2c3fd9' stroke-width='10' fill='none' stroke-linecap='round'/>"
             "<circle cx='380' cy='164' r='16' fill='#ffd84a' stroke='#1b1b1f' stroke-width='5'/>")
    return design_details("#e6eaf7", "#1b1b1f", "The shape of|a good demo", motif)


def heat_and_salt(ground, accent, ep_no, title, motif, defs=""):
    """Heat and Salt: a cooking show. Rockwell throughout, a flame-and-salt-crystal
    mark, and every episode's title printed on a kitchen order ticket; each
    episode has its own ground colour and its own figure from the stove."""
    ink, cream = "#2a1c16", "#f6ecd8"
    mark = (f"<path d='M58 30 C70 46 74 54 70 64 C67 72 60 76 54 76 C44 76 38 68 39 59 C40 50 48 46 47 36 "
            f"C53 40 55 46 54 52 C58 46 59 38 58 30 Z' fill='{accent}'/>"
            "<path d='M64 60 L76 54 L88 60 L76 66 Z' fill='#ffffff'/>"
            "<path d='M64 60 L76 66 L76 80 L64 74 Z' fill='#e4dccd'/>"
            "<path d='M88 60 L76 66 L76 80 L88 74 Z' fill='#c9bfae'/>")
    lines = title.split("|")
    tspans = "".join(f"<tspan x='70' dy='{0 if i == 0 else 42}'>{esc(t)}</tspan>" for i, t in enumerate(lines))
    teeth = "".join(f"L{48 + k * 16 + 8} 418 L{48 + k * 16 + 16} 426 " for k in range(32))
    ticket = (f"<g transform='rotate(-2 300 488)'>"
              f"<path d='M48 572 L48 426 {teeth} L560 426 L560 572 Z' fill='#000' opacity='.22' transform='translate(5 7)'/>"
              f"<path d='M48 572 L48 426 {teeth} L560 426 L560 572 Z' fill='{cream}'/>"
              f"<text x='70' y='458' font-family='Rockwell' font-size='16' fill='{ink}' opacity='.6'>No. {ep_no}</text>"
              f"<line x1='70' y1='470' x2='538' y2='470' stroke='{ink}' stroke-width='1.5' stroke-dasharray='2 5' opacity='.45'/>"
              f"<text y='{510 if len(lines) > 1 else 526}' font-family='Rockwell' font-weight='bold' font-size='34' fill='{ink}'>{tspans}</text>"
              f"</g>")
    inner = (f"<rect width='600' height='600' fill='{ground}'/>"
             f"<rect width='600' height='600' fill='url(#hs-glow)'/>"
             + mark +
             f"<text x='104' y='68' font-family='Rockwell' font-weight='bold' font-size='30' fill='{cream}'>Heat and Salt</text>"
             + motif + ticket)
    defs = rad("hs-glow", [(0, accent, .22), (1, accent, 0)], .5, .48, .55) + defs
    return svg(600, 600, inner, defs)


def podcast_stock():
    """Stock, slowly: a tall enamel stockpot on a low blue flame, bones and an
    onion half in the broth, steam taking its time."""
    acc = "#f2a541"
    steam = "".join(
        f"<path d='M{x} 196 C{x - 22} 170 {x + 22} 150 {x} 124 S{x - 18} 86 {x + 4} 70' stroke='#f6ecd8' "
        f"stroke-width='{sw}' fill='none' stroke-linecap='round' opacity='{op}'/>"
        for x, sw, op in ((236, 9, .28), (300, 12, .35), (366, 8, .25)))
    flames = "".join(
        f"<path d='M{x - 7} 392 Q{x - 6} 380 {x} 372 Q{x + 6} 380 {x + 7} 392 Z' fill='#5ab4ff'/>"
        f"<path d='M{x - 3} 392 Q{x - 2} 385 {x} 381 Q{x + 2} 385 {x + 3} 392 Z' fill='#d8f0ff'/>"
        for x in range(222, 384, 20))
    pepper = "".join(f"<circle cx='{x}' cy='{y}' r='3' fill='#3a2412'/>"
                     for x, y in ((206, 214), (296, 206), (312, 214), (322, 203), (398, 206), (404, 214), (268, 220)))
    motif = ("<defs_placeholder/>"
             "<rect x='196' y='392' width='208' height='10' rx='5' fill='#14302f'/>"
             + flames +
             # the pot: cream enamel, a dark rim and foot band, two loop handles
             "<path d='M170 206 L430 206 L424 360 Q422 380 400 382 L200 382 Q178 380 176 360 Z' fill='url(#pot)'/>"
             "<rect x='176' y='344' width='248' height='12' fill='#24383a' opacity='.85'/>"
             "<path d='M170 222 Q136 222 136 252 Q136 278 172 276' stroke='#24383a' stroke-width='10' fill='none'/>"
             "<path d='M430 222 Q464 222 464 252 Q464 278 428 276' stroke='#24383a' stroke-width='10' fill='none'/>"
             "<ellipse cx='300' cy='206' rx='134' ry='24' fill='#24383a'/>"
             "<ellipse cx='300' cy='208' rx='122' ry='18' fill='#c98b3a'/>"
             "<ellipse cx='300' cy='211' rx='112' ry='13' fill='#d9a24a'/>"
             # what's in the broth: a bone, an onion half, bay leaves, peppercorns
             "<g transform='rotate(-8 250 206)'><rect x='222' y='200' width='58' height='12' rx='6' fill='#f3ead8'/>"
             "<circle cx='222' cy='200' r='8' fill='#f3ead8'/><circle cx='222' cy='212' r='8' fill='#f3ead8'/>"
             "<circle cx='280' cy='200' r='8' fill='#f3ead8'/><circle cx='280' cy='212' r='8' fill='#f3ead8'/></g>"
             "<ellipse cx='344' cy='208' rx='26' ry='12' fill='#f4dca8'/>"
             "<ellipse cx='344' cy='208' rx='18' ry='8' fill='none' stroke='#d6a85a' stroke-width='2'/>"
             "<ellipse cx='344' cy='208' rx='9' ry='4' fill='none' stroke='#d6a85a' stroke-width='2'/>"
             "<ellipse cx='380' cy='216' rx='16' ry='5' fill='#4f6a2a' transform='rotate(-20 380 216)'/>"
             "<ellipse cx='300' cy='218' rx='14' ry='4.5' fill='#5a7a32' transform='rotate(14 300 218)'/>"
             + pepper +
             # the enamel's shine
             "<path d='M196 230 L206 230 L204 334 L194 334 Z' fill='#ffffff' opacity='.35'/>"
             + steam)
    defs = lin("pot", [(0, "#d9cdb4"), (.3, "#f6efe0"), (.7, "#ece2cc"), (1, "#b8ab92")], 0, 0, 1, 0)
    return heat_and_salt("#1f4a4c", acc, 14, "Stock, slowly", motif.replace("<defs_placeholder/>", ""), defs)


def podcast_rice():
    """Why restaurant rice tastes better: a black wok tossing rice through a
    wall of flame — the breath of the wok the episode is about."""
    acc = "#ffd166"
    rng = random.Random(505)
    # rice and egg and scallion flying up out of the wok in an arc
    grains = []
    for _ in range(150):
        t = rng.random()
        x = 210 + t * 250 + rng.gauss(0, 12)
        y = 300 - math.sin(t * math.pi) * 170 + rng.gauss(0, 14) * (0.5 + t)
        a = rng.uniform(0, 180)
        grains.append(f"<ellipse cx='{x:.0f}' cy='{y:.0f}' rx='5.5' ry='2.6' fill='#fbf6ea' transform='rotate({a:.0f} {x:.0f} {y:.0f})'/>")
    for _ in range(14):
        t = rng.random()
        x = 220 + t * 230 + rng.gauss(0, 10)
        y = 300 - math.sin(t * math.pi) * 160 + rng.gauss(0, 12)
        grains.append(f"<path d='M{x:.0f} {y:.0f} l9 -3 l2 7 l-8 3 Z' fill='#ffcf3a'/>")
    for _ in range(10):
        t = rng.random()
        x = 220 + t * 230 + rng.gauss(0, 10)
        y = 300 - math.sin(t * math.pi) * 160 + rng.gauss(0, 12)
        grains.append(f"<circle cx='{x:.0f}' cy='{y:.0f}' r='5' fill='none' stroke='#6fbf4a' stroke-width='3'/>")
    flames = []
    for k in range(9):
        x = 150 + k * 34
        hgt = 70 + (k % 3) * 22 + rng.uniform(0, 14)
        flames.append(f"<path d='M{x - 22} 392 Q{x - 26} {392 - hgt * .55} {x + 4} {392 - hgt} "
                      f"Q{x - 4} {392 - hgt * .45} {x + 22} 392 Z' fill='#ff7a2a' opacity='.9'/>")
        flames.append(f"<path d='M{x - 12} 392 Q{x - 12} {392 - hgt * .4} {x + 2} {392 - hgt * .7} "
                      f"Q{x} {392 - hgt * .3} {x + 12} 392 Z' fill='{acc}'/>")
    motif = ("<ellipse cx='300' cy='330' rx='190' ry='70' fill='#ff8a3a' opacity='.25' filter='url(#wokglow)'/>"
             + "".join(flames) +
             # the wok, tipped toward us: a dark bowl, its lip lit by the fire, a long handle
             "<path d='M146 318 Q300 300 446 312 Q430 396 300 400 Q172 398 146 318 Z' fill='#1c1918'/>"
             "<path d='M146 318 Q300 300 446 312' stroke='#ffb36a' stroke-width='5' fill='none'/>"
             "<path d='M170 324 Q300 312 420 318 Q400 340 300 344 Q196 342 170 324 Z' fill='#2c2622'/>"
             "<path d='M440 318 L556 282' stroke='#1c1918' stroke-width='14' stroke-linecap='round'/>"
             "<path d='M498 300 L556 282' stroke='#6a3a22' stroke-width='18' stroke-linecap='round'/>"
             "<path d='M200 330 Q260 312 330 316 Q380 318 404 326 Q300 340 200 330 Z' fill='#f2e6c8'/>"
             + "".join(f"<ellipse cx='{rng.uniform(214, 392):.0f}' cy='{rng.uniform(319, 330):.0f}' rx='4.5' ry='2' fill='#fffaf0'/>"
                       for _ in range(40))
             + "".join(grains))
    defs = blur("wokglow", 18)
    return heat_and_salt("#b5361f", acc, 15, "Why restaurant rice|tastes better", motif, defs)


# ── Steam library headers (736×344) ───────────────────────────────────────

W, H = 736, 344


def title_block(text, font, size, fill, x=44, y=None, weight="700", extra="", style=""):
    y = y or H - 48
    return (f"<text x='{x}' y='{y}' font-family=\"{font}\" font-weight='{weight}' font-size='{size}' "
            f"fill='{fill}' {extra} style='{style}'>{esc(text)}</text>")


def factorio():
    rng = random.Random(101)
    belt_h = "<pattern id='chev' width='22' height='26' patternUnits='userSpaceOnUse'>" \
             "<rect width='22' height='26' fill='#3b352e'/>" \
             "<path d='M4 5 L12 13 L4 21' stroke='#d9ab38' stroke-width='3' fill='none' opacity='.85'/></pattern>"
    belt_v = "<pattern id='chevv' width='26' height='22' patternUnits='userSpaceOnUse'>" \
             "<rect width='26' height='22' fill='#3b352e'/>" \
             "<path d='M5 4 L13 12 L21 4' stroke='#d9ab38' stroke-width='3' fill='none' opacity='.85'/></pattern>"
    grid = "<pattern id='grid' width='32' height='32' patternUnits='userSpaceOnUse'>" \
           "<rect width='32' height='32' fill='#2a251f'/><rect width='31' height='31' fill='#2f2a23'/></pattern>"
    defs = (belt_h + belt_v + grid
            + lin("plate", [(0, "#16130f", .97), (.75, "#16130f", .9), (1, "#16130f", 0)], 0, 0, 1, 0)
            + rad("fire", [(0, "#ffd27a"), (.6, "#ff8a2a"), (1, "#ff5a1a", 0)])
            + blur("b", 6))

    def machine(x, y, s, lit=True):
        g = (f"<rect x='{x + 4}' y='{y + 6}' width='{s}' height='{s}' rx='4' fill='#000' opacity='.35'/>"
             f"<rect x='{x}' y='{y}' width='{s}' height='{s}' rx='4' fill='#5c5249'/>"
             f"<rect x='{x + 5}' y='{y + 5}' width='{s - 10}' height='{s - 10}' rx='3' fill='#4a423a'/>"
             f"<circle cx='{x + s / 2}' cy='{y + s / 2}' r='{s * .24}' fill='none' stroke='#8a7e70' stroke-width='4' stroke-dasharray='5 4'/>")
        if lit:
            g += (f"<circle cx='{x + s / 2}' cy='{y + s / 2}' r='{s * .28}' fill='url(#fire)' filter='url(#b)' opacity='.8'/>"
                  f"<rect x='{x + s * .3}' y='{y + s * .72}' width='{s * .4}' height='6' rx='2' fill='#ffb347'/>")
        return g

    parts = ["<rect width='736' height='344' fill='url(#grid)'/>"]
    for y in (40, 150, 262):
        parts.append(f"<rect x='0' y='{y}' width='736' height='26' fill='url(#chev)'/>")
    for x in (300, 520, 640):
        parts.append(f"<rect x='{x}' y='0' width='26' height='344' fill='url(#chevv)'/>")
    parts.append("<path d='M360 110 L470 110 L470 220 L700 220' stroke='#7c8a93' stroke-width='12' fill='none' stroke-linejoin='round'/>"
                 "<path d='M360 110 L470 110 L470 220 L700 220' stroke='#a9b6bd' stroke-width='3' fill='none' opacity='.5' transform='translate(0 -3)'/>")
    for (x, y, s, lit) in [(360, 72, 64, True), (560, 80, 64, False), (400, 184, 56, True), (566, 300, 56, True),
                           (660, 110, 60, False), (350, 290, 48, False), (440, 20, 40, True), (690, 20, 40, True)]:
        parts.append(machine(x, y, s, lit))
    for _ in range(26):
        x, y = rng.choice([(rng.uniform(0, 736), 53), (rng.uniform(0, 736), 163), (rng.uniform(0, 736), 275)])
        c = rng.choice(["#c77a3a", "#8fa3ad", "#b8b0a0", "#4fa35a"])
        parts.append(f"<rect x='{x - 5:.0f}' y='{y - 5}' width='10' height='10' rx='2' fill='{c}'/>")
    parts.append("<rect width='360' height='344' fill='url(#plate)'/>")
    parts.append(title_block("Factorio", "Futura", 62, "#f2e2c4", y=210, weight="700"))
    parts.append("<rect x='46' y='232' width='96' height='6' rx='3' fill='#e09a3a'/>")
    return svg(W, H, "".join(parts), defs)


def balatro():
    suits = [("♠", "#1b1f3a"), ("♥", "#e0304a"), ("♦", "#e0304a"), ("♣", "#1b1f3a"), ("♥", "#e0304a")]
    ranks = ["A", "K", "7", "J", "Q"]
    cards = []
    for i, ((s, c), r) in enumerate(zip(suits, ranks)):
        rot = -28 + i * 14
        cards.append(
            f"<g transform='translate(580 410) rotate({rot}) translate(-58 -300)'>"
            f"<rect x='-2' y='-2' width='120' height='168' rx='12' fill='#6ef2ff' opacity='.35' filter='url(#glow)'/>"
            f"<rect width='116' height='164' rx='11' fill='#f7f1e3' stroke='#1b1f3a' stroke-width='3'/>"
            f"<text x='12' y='34' font-family='Rockwell' font-weight='700' font-size='28' fill='{c}'>{r}</text>"
            f"<text x='12' y='58' font-family='system-ui' font-size='22' fill='{c}'>{s}</text>"
            f"<text x='58' y='118' text-anchor='middle' font-family='system-ui' font-size='56' fill='{c}'>{s}</text></g>")
    chips = "".join(
        f"<g transform='translate({x} {y})'><circle r='22' fill='{c}'/>"
        f"<circle r='22' fill='none' stroke='#fff' stroke-width='5' stroke-dasharray='6 5.5'/>"
        f"<circle r='12' fill='none' stroke='#fff' stroke-width='1.5' opacity='.7'/></g>"
        for x, y, c in [(400, 296, "#2f6bff"), (436, 314, "#e0304a"), (706, 60, "#f0b429")])
    defs = (rad("sw1", [(0, "#ff3d6e", .9), (1, "#ff3d6e", 0)], .5, .5, .5)
            + rad("sw2", [(0, "#2de0d0", .7), (1, "#2de0d0", 0)], .5, .5, .5)
            + rad("sw3", [(0, "#7a3dff", .9), (1, "#7a3dff", 0)], .5, .5, .5)
            + blur("glow", 8) + blur("soft", 30))
    inner = ("<rect width='736' height='344' fill='#1c0f33'/>"
             "<g filter='url(#soft)'>"
             "<ellipse cx='160' cy='80' rx='300' ry='180' fill='url(#sw3)'/>"
             "<ellipse cx='600' cy='300' rx='280' ry='200' fill='url(#sw1)'/>"
             "<ellipse cx='380' cy='20' rx='220' ry='120' fill='url(#sw2)'/>"
             "<path d='M-40 260 C140 120 300 380 520 200 S760 60 800 120' stroke='#ff9a3d' stroke-width='40' fill='none' opacity='.45'/></g>"
             + "".join(cards) + chips +
             title_block("Balatro", "Rockwell", 84, "#2de0d0", x=47, y=213, extra="opacity='.9'")
             + title_block("Balatro", "Rockwell", 84, "#ff3d6e", x=41, y=209)
             + title_block("Balatro", "Rockwell", 84, "#fff6e8", x=44, y=210)
             + "<text x='48' y='252' font-family='Menlo' font-size='18' fill='#f0b429'>× 4 mult</text>")
    return svg(W, H, inner, defs)


def outer_wilds():
    rng = random.Random(202)

    def planet(cx, cy, r, base, shade, extra=""):
        return (f"<circle cx='{cx}' cy='{cy}' r='{r}' fill='{base}'/>"
                f"<circle cx='{cx + r * .35}' cy='{cy + r * .3}' r='{r}' fill='{shade}' opacity='.55' clip-path='url(#c{cx})'/>"
                f"<clipPath id='c{cx}'><circle cx='{cx}' cy='{cy}' r='{r}'/></clipPath>{extra}")

    trees = "".join(
        f"<g transform='rotate({math.degrees(a) + 90:.0f} 188 128)'>"
        f"<path d='M{188 - 5} {128 - 28} l5 -{h} l5 {h} Z' fill='#2c6a3e'/></g>"
        for a, h in [(-2.5, 12), (-2.1, 16), (-1.75, 11), (-1.3, 15), (-0.9, 12), (-0.5, 9)])
    defs = (rad("sun", [(0, "#fff2c8"), (.25, "#ffc05a"), (.6, "#ff7a2a", .6), (1, "#ff5a1a", 0)])
            + rad("fire", [(0, "#fff0b0"), (.5, "#ffa53a"), (1, "#ff5a1a", 0)])
            + lin("ground", [(0, "#3d3a2f"), (1, "#1c1a15")])
            + blur("b", 4))
    inner = ("<rect width='736' height='344' fill='#070a18'/>"
             + stars(rng, 140, 736, 344, "#dfe6ff", 1.3) +
             "<circle cx='760' cy='60' r='250' fill='url(#sun)'/>"
             + planet(188, 128, 30, "#6cae6a", "#1c3a2a", trees)
             + planet(470, 70, 16, "#e0c08a", "#5a3a20")
             + planet(500, 82, 12, "#d8a36a", "#5a3a20")
             + planet(620, 210, 40, "#3f8fc4", "#0e2a4a",
                      "<path d='M590 196 Q620 186 650 200' stroke='#9fd4ff' stroke-width='3' fill='none' opacity='.6'/>")
             + planet(330, 36, 9, "#b0b6c4", "#2a2f3a")
             + "<ellipse cx='330' cy='36' rx='20' ry='5' fill='none' stroke='#d8dde8' stroke-width='1.5' opacity='.7'/>"
             "<path d='M-20 344 Q368 212 756 344 Z' fill='url(#ground)'/>"
             "<ellipse cx='520' cy='250' rx='120' ry='40' fill='#ff8a2a' opacity='.22' filter='url(#b)'/>"
             "<g transform='translate(520 254) scale(1.9) translate(-368 -262)'>"
             "<path d='M352 268 L384 260 M354 260 L382 270' stroke='#5a3a22' stroke-width='4' stroke-linecap='round'/>"
             "<path d='M368 262 C356 248 362 236 368 226 C372 240 382 244 368 262 Z' fill='url(#fire)'/>"
             "<circle cx='375' cy='236' r='1.4' fill='#ffd07a'/><circle cx='362' cy='222' r='1.1' fill='#ffd07a' opacity='.7'/>"
             "<circle cx='371' cy='212' r='.9' fill='#ffd07a' opacity='.5'/></g>"
             "<g transform='translate(420 150) rotate(-18)'><rect x='-14' y='-9' width='28' height='18' rx='8' fill='#d8d2c4'/>"
             "<circle cx='5' cy='0' r='4.5' fill='#6fd0ff'/><path d='M-14 -6 L-24 -12 M-14 6 L-24 12' stroke='#d8d2c4' stroke-width='3'/>"
             "<path d='M-16 0 L-34 0' stroke='#ffb45a' stroke-width='4' stroke-linecap='round' opacity='.8'/></g>"
             + title_block("Outer Wilds", "Avenir Next", 56, "#f7ead2", y=312, weight="600", extra="letter-spacing='1'"))
    return svg(W, H, inner, defs)


def slay_the_spire():
    rng = random.Random(303)
    spire = ("M520 344 L520 250 L536 220 L530 190 L548 150 L542 120 L556 84 L552 60 L562 22 L566 0 "
             "L572 22 L580 58 L576 84 L592 122 L586 150 L602 190 L596 222 L612 250 L612 344 Z")
    windows = "".join(f"<rect x='{rng.uniform(548, 580):.0f}' y='{y}' width='3' height='7' fill='#ff6a3a' opacity='{rng.uniform(.5, 1):.2f}'/>"
                      for y in range(90, 320, 26))
    clouds = "".join(
        f"<ellipse cx='{rng.uniform(0, 736):.0f}' cy='{y:.0f}' rx='{rng.uniform(90, 220):.0f}' ry='{rng.uniform(10, 22):.0f}' "
        f"fill='{c}' opacity='{o}' filter='url(#b)'/>"
        for y, c, o in [(120, "#3a1520", .6), (180, "#5a1a22", .5), (240, "#7a2422", .45), (150, "#2a1022", .6),
                        (270, "#9a3a28", .35), (210, "#431822", .55)])
    crags = ("M0 344 L0 290 L60 270 L110 288 L170 262 L240 292 L320 280 L380 300 L450 284 L520 310 "
             "L612 300 L680 276 L736 290 L736 344 Z")
    defs = (lin("sky", [(0, "#0d0f1c"), (.55, "#2a1224"), (.85, "#7a2a22"), (1, "#c2522c")])
            + rad("moon", [(0, "#f2d9a8", .9), (1, "#f2d9a8", 0)])
            + lin("sp", [(0, "#0a0a12"), (1, "#1c1016")], 0, 0, 1, 0)
            + blur("b", 7))
    inner = ("<rect width='736' height='344' fill='url(#sky)'/>"
             "<circle cx='640' cy='70' r='80' fill='url(#moon)'/>"
             "<circle cx='640' cy='70' r='24' fill='#f4e2bc'/>"
             + clouds +
             f"<path d='{spire}' fill='url(#sp)'/>" + windows +
             "<path d='M566 0 L566 -4' stroke='#ff6a3a'/>"
             "<circle cx='566' cy='40' r='4' fill='#ff5a3a'/><circle cx='566' cy='40' r='12' fill='#ff5a3a' opacity='.4' filter='url(#b)'/>"
             f"<path d='{crags}' fill='#08070c'/>"
             + title_block("Slay the Spire", "Didot", 66, "#efe0c4", y=150, weight="700")
             + "<path d='M46 176 L330 176' stroke='#c2522c' stroke-width='3'/>"
             "<path d='M330 176 l-10 -6 l0 12 Z' fill='#c2522c'/>")
    return svg(W, H, inner, defs)


def tunic():
    tw, th, dz = 58, 29, 24

    def iso(i, j, k=0):
        return 480 + (i - j) * tw / 2, 58 + (i + j) * th / 2 - k * dz

    def block(i, j, k, top, left, right):
        x, y = iso(i, j, k)
        return (f"<path d='M{x} {y} l{tw / 2} {th / 2} l{-tw / 2} {th / 2} l{-tw / 2} {-th / 2} Z' fill='{top}'/>"
                f"<path d='M{x - tw / 2} {y + th / 2} l{tw / 2} {th / 2} l0 {dz} l{-tw / 2} {-th / 2} Z' fill='{left}'/>"
                f"<path d='M{x} {y + th} l{tw / 2} {-th / 2} l0 {dz} l{-tw / 2} {th / 2} Z' fill='{right}'/>")

    rng = random.Random(404)
    heights = {}
    for i in range(9):
        for j in range(9):
            d = math.hypot(i - 4, j - 4)
            if d < 4.6:
                heights[(i, j)] = 1 if (i <= 3 and j <= 2) or (i <= 1 and j <= 4) else 0
    water = {(6, 2), (7, 2), (6, 3), (7, 3)}
    parts = []
    for (i, j) in sorted(heights, key=lambda t: (t[0] + t[1], t[0])):
        k = heights[(i, j)]
        if (i, j) in water:
            parts.append(block(i, j, -0.3, "#5fc8e8", "#3a8fb0", "#2f7a98"))
            continue
        for kk in range(k + 1):
            top = "#8fdc7a" if kk == k else "#8fdc7a"
            parts.append(block(i, j, kk, top, "#d3a86a", "#b08650"))
        if rng.random() < (.45 if k else .1) and (i, j) not in {(4, 4), (4, 5), (5, 4), (3, 4)}:
            x, y = iso(i, j, k)
            parts.append(f"<path d='M{x} {y - 30} l15 38 l-30 0 Z' fill='#2f9a5a'/><path d='M{x} {y - 30} l15 38 l-15 0 Z' fill='#237a46'/>"
                         f"<rect x='{x - 2.5}' y='{y + 8}' width='5' height='9' fill='#8a5a30'/>")
    fx, fy = iso(4, 4, 0)
    fox = (f"<g transform='translate({fx} {fy + 16}) scale(1.35)'>"
           f"<ellipse cx='0' cy='6' rx='12' ry='4' fill='#000' opacity='.18'/>"
           f"<path d='M-9 4 Q-10 -14 0 -18 Q10 -14 9 4 Z' fill='#3f9a5a'/>"
           f"<circle cx='0' cy='-24' r='8' fill='#ff8a2a'/>"
           f"<path d='M-7 -28 L-6 -40 L-1 -30 Z M7 -28 L6 -40 L1 -30 Z' fill='#ff8a2a'/>"
           f"<path d='M-3 -21 L0 -16 L3 -21 Z' fill='#fff4e6'/>"
           f"<path d='M10 -6 L22 -24' stroke='#e8f2ff' stroke-width='3' stroke-linecap='round'/>"
           f"<path d='M9 -12 L15 -8' stroke='#b08650' stroke-width='3'/></g>")
    defs = (lin("sky", [(0, "#bfeaff"), (1, "#f4fbff")])
            + rad("sun", [(0, "#fffbe0"), (1, "#fffbe0", 0)]))
    clouds = "".join(f"<ellipse cx='{x}' cy='{y}' rx='{rx}' ry='{rx * .34:.0f}' fill='#fff' opacity='.85'/>"
                     for x, y, rx in [(110, 90, 60), (150, 76, 40), (650, 60, 70), (690, 50, 40), (620, 280, 50)])
    inner = ("<rect width='736' height='344' fill='url(#sky)'/>"
             "<circle cx='620' cy='40' r='120' fill='url(#sun)'/>"
             + clouds + "".join(parts) + fox +
             "<text x='46' y='196' font-family='Gill Sans' font-weight='600' font-size='84' fill='#1e7a8a' opacity='.25' transform='translate(3 4)'>Tunic</text>"
             + title_block("Tunic", "Gill Sans", 84, "#1f5a6e", x=46, y=196, weight="600")
             + "<path d='M50 222 L150 222' stroke='#ff8a2a' stroke-width='5' stroke-linecap='round'/>"
             "<path d='M150 222 l10 -9 l6 9 l-6 9 Z' fill='#ff8a2a'/>")
    return svg(W, H, inner, defs)


# ── dispatch ──────────────────────────────────────────────────────────────

DRAW = {
    "podcast-0": podcast_compilers,
    "podcast-1": podcast_latency,
    "podcast-2": podcast_two_people,
    "podcast-3": podcast_good_demo,
    "podcast-4": podcast_stock,
    "podcast-5": podcast_rice,
    "steam-0": factorio,
    "steam-1": balatro,
    "steam-2": outer_wilds,
    "steam-3": slay_the_spire,
    "steam-4": tunic,
}


def html(p):
    w, h = p["size"]
    return doc(w, h, DRAW[p["key"]]())
