#!/usr/bin/env python3
"""화면 단추의 기호(＋ › ⚙ 등)를 선 그림 한 벌로 보여 주는 글꼴을 만든다.

    python3 tools/build-icon-font.py    index.html 의 oc-icon9058 글꼴을 새로 넣는다 (fonttools 필요)

문구는 그대로 두고 글꼴만 바꾸므로 번역과 단추 동작이 달라지지 않는다.
24칸 그림, 선 굵기 1.75. 획마다 네모와 동그라미를 겹쳐 놓아 굵기를 만든다.
"""
from pathlib import Path
import base64, io, math, re
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

ROOT = Path(__file__).resolve().parent.parent
c = lambda x, y, r: f'M{x-r} {y}a{r} {r} 0 1 0 {2*r} 0a{r} {r} 0 1 0 {-2*r} 0'
STAR = 'm12 3.500 2.600 5.400 5.900.8-4.300 4.100 1 5.900-5.200-2.800-5.200 2.800 1-5.900L3.500 9.700l5.900-.8z'
ICONS = {
    '＋': 'M12 5v14M5 12h14', '›': 'm9 6 6 6-6 6', '‹': 'm15 6-6 6 6 6', '×✕': 'm6 6 12 12M18 6 6 18',
    '←': 'M20 12H4m6-6-6 6 6 6', '↗': 'M7 17 17 7M8 7h9v9', '▶': 'm8 5 11 7-11 7z',
    '↶': 'M9 6 3 12l6 6M3 12h11a6 6 0 0 1 6 6', '☰': 'M4 6h16M4 12h16M4 18h16',
    '⚗': 'M9 3h6M10 3v6L4.500 18.500A1.700 1.700 0 0 0 6 21h12a1.700 1.700 0 0 0 1.500-2.500L14 9V3M7.500 15h9',
    '⚙': 'M4 7h9M17 7h3M4 17h3M11 17h9' + c(15, 7, 2) + c(9, 17, 2),
    '🌐◎': c(12, 12, 9) + 'M3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18',
    '☆★⭐': STAR, '📘': 'M12 6c-2-1.500-5-2-8-2v14c3 0 6 .5 8 2 2-1.500 5-2 8-2V4c-3 0-6 .5-8 2zM12 6v14',
    '⚠': 'M12 4 3 20h18zM12 10v5M12 17.500v.1', '💡': 'M9 18h6M10 21h4M8.500 15A6 6 0 1 1 15.500 15c-.6.700-.5 1.500-.5 3H9c0-1.500.1-2.300-.5-3z',
    '🖼': 'M4 4h16v16H4zM4 16l5-5 4 4 2-2 5 5' + c(15.5, 8.5, 1.2), '✎': 'm4 16 12-12 4 4L8 20H4zM14 6l4 4',
    '◐': c(12, 12, 9) + 'M12 3v18M15 5v14M18 7.500v9', '▤': 'M6 3h9l4 4v14H6zM15 3v5h4M9 12h7M9 16h7',
    '❝': 'M10 7c-3 0-5 2-5 5v5h5v-5H5M19 7c-3 0-5 2-5 5v5h5v-5h-5', '◉': 'M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3', '◇': 'M12 3l9 9-9 9-9-9z',
}
SCALE, W, UP = 1240 / 24, 1.75 / 2, 980   # 글자 크기의 1.24배, 한글 가운데에 맞춘다


def lines(d):
    pen = RecordingPen()
    parse_path(d, pen)
    out, cur = [], []
    for op, a in pen.value:
        if op == 'moveTo':
            cur = [a[0]]
            out.append(cur)
        elif op == 'lineTo':
            cur.append(a[0])
        elif op in ('curveTo', 'qCurveTo'):
            p = [cur[-1], *a]
            for i in range(1, 9):
                t = i / 8
                q = p
                while len(q) > 1:
                    q = [((1-t)*x[0]+t*y[0], (1-t)*x[1]+t*y[1]) for x, y in zip(q, q[1:])]
                cur.append(q[0])
        elif op == 'closePath':
            cur.append(cur[0])
    return out


def draw(d):
    pen = TTGlyphPen(None)

    def poly(pts):
        pts = [(round(x*SCALE + 40), round(UP - y*SCALE)) for x, y in pts]
        if sum(a[0]*b[1]-b[0]*a[1] for a, b in zip(pts, pts[1:]+pts[:1])) > 0:
            pts.reverse()
        pen.moveTo(pts[0])
        for p in pts[1:]:
            pen.lineTo(p)
        pen.closePath()
    for line in lines(d):
        for x, y in dict.fromkeys(line):
            poly([(x+W*math.cos(i*math.pi/6), y+W*math.sin(i*math.pi/6)) for i in range(12)])
        for (x, y), (u, v) in zip(line, line[1:]):
            n = math.hypot(u-x, v-y)
            if n > .01:
                a, b = -(v-y)/n*W, (u-x)/n*W
                poly([(x+a, y+b), (u+a, v+b), (u-a, v-b), (x-a, y-b)])
    g = pen.glyph()
    g.flags[0] |= 0x40  # 겹친 획이 있다는 표시
    return g


def main():
    glyphs, cmap, adv = {'.notdef': TTGlyphPen(None).glyph(), 'vs': TTGlyphPen(None).glyph()}, {0xFE0F: 'vs'}, {'.notdef': (0, 0), 'vs': (0, 0)}
    for i, (chars, d) in enumerate(ICONS.items()):
        glyphs[f'i{i}'] = draw(d)
        adv[f'i{i}'] = (1320, 40)
        cmap.update({ord(x): f'i{i}' for x in chars})
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({k: (w, glyphs[k].xMin if getattr(glyphs[k], 'numberOfContours', 0) else 0) for k, (w, _) in adv.items()})
    fb.setupHorizontalHeader(ascent=900, descent=-250)
    fb.setupNameTable({'familyName': 'OC Icon', 'styleName': 'Regular'})
    fb.setupOS2(sTypoAscender=900, sTypoDescender=-250, usWinAscent=1000, usWinDescent=300)
    fb.setupPost()
    fb.font.flavor = 'woff'
    buf = io.BytesIO()
    fb.save(buf)
    rng = ','.join(f'U+{x:X}' for x in sorted(cmap))
    css = f'@font-face{{font-family:"OC Icon";src:url(data:font/woff;base64,{base64.b64encode(buf.getvalue()).decode()}) format("woff");unicode-range:{rng}}}'
    f = ROOT / 'index.html'
    s = f.read_text(encoding='utf-8')
    s = re.sub(r'<style id="ocIcon9058">.*?</style>', '', s, flags=re.S)
    i = s.rindex('</body></html>')
    f.write_text(s[:i] + '<style id="ocIcon9058">' + css + '</style>' + s[i:], encoding='utf-8')
    print(len(ICONS), '개,', len(buf.getvalue()), 'bytes')


if __name__ == '__main__':
    main()
