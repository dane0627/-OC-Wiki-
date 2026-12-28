#!/usr/bin/env python3
"""화면 틀(chrome)의 여백, 모서리, 글자 크기와 굵기를 디자인 눈금에 맞춘다. 여러 번 돌려도 결과가 같다.

    python3 tools/design-scale.py          고치기
    python3 tools/design-scale.py --check  눈금에서 벗어난 값이 있으면 실패

눈금은 docs/DESIGN-SYSTEM.md 에 있다. 이용자가 꾸민 문서(.article, .wk*), 상점 테마,
시트 그림, 내 홈페이지(home.html)는 이용자의 것이라 바꾸지 않는다.
돌린 뒤에는 refresh-security-headers.py 와 tools/build-worker-pages.py 를 실행한다.
"""
from pathlib import Path
import json, re, sys

ROOT = Path(__file__).resolve().parent.parent
SPACE = {3: 4, 5: 4, 7: 8, 9: 8, 10: 12, 11: 12, 13: 12, 14: 16, 15: 16, 17: 16, 18: 20, 19: 20, 21: 20, 22: 24, 23: 24, 25: 24, 26: 24}
GAP = {**SPACE, 10: 8, 14: 12, 18: 16}
RADIUS = {5: 4, 6: 8, 7: 8, 9: 8, 10: 12, 11: 12, 13: 12, 14: 16, 15: 16, 17: 16, 18: 16, 19: 20, 21: 20}
# 이용자의 문서, 테마, 그림, 효과에 닿는 선택자
SKIP = re.compile(r'\.article|\.wk|wk[a-z]|\.info\b|iname|genre|\.g61|skin|theme|releaseWiki|releaseDecor|releasePreview|quote|\.toc|fold|\.fx|rel(graph|map)|chart|print|\.sheet\b|\.t-|\.c-|infotable|\.doc\b|\.document|@font|glyph|ruby|spoiler|\.node|\.phone|\.bubble|talk', re.I)
PROPS = re.compile(r'(?<![\w-])(padding(?:-[a-z-]+)?|margin(?:-[a-z-]+)?|(?:row-|column-)?gap|border(?:-[a-z]+){0,2}-radius)(\s*:\s*)([^;{}]+)')


def snap(prop, value):
    table = RADIUS if 'radius' in prop else GAP if 'gap' in prop else SPACE
    out, depth = [], 0
    for part in re.split(r'([()])', value):  # calc, clamp, env, var 의 괄호 안은 그대로 둔다
        if part == '(':
            depth += 1
        elif part == ')':
            depth -= 1
        elif not depth:
            part = re.sub(r'(?<![\w.])(-?)(\d+)px\b', lambda m: f"{m[1]}{table.get(int(m[2]), int(m[2]))}px", part)
        out.append(part)
    return ''.join(out)


def text_size(n):
    """글자 크기 일곱 가지: 12 14 16 18 22 28 36 (그보다 큰 장식 글자는 그대로)"""
    for top, size in [(12.9, 12), (14.9, 14), (16.9, 16), (19.9, 18), (24.9, 22), (31.9, 28), (40, 36)]:
        if n <= top:
            return size
    return n


def text_weight(v):
    """굵기 세 가지: 400 600 800"""
    n = {'normal': 400, 'bold': 600}.get(v) or int(v)
    return str(400 if n < 500 else 600 if n <= 700 else 800)


def type_scale(body):
    px = lambda m: m[1] + f'{text_size(float(m[2])):g}px'
    body = re.sub(r'((?<![\w-])font-size\s*:\s*)(\d+(?:\.\d+)?)px', lambda m: m[0] if float(m[2]) < 6 else px(m), body)
    body = re.sub(r'((?<![\w-])font-weight\s*:\s*)(normal|bold|\d{3})\b', lambda m: m[1] + text_weight(m[2]), body)
    def short(m):
        v = re.sub(r'^(\s*)(normal|bold|\d{3})\b', lambda k: k[1] + text_weight(k[2]), m[2])
        v = re.sub(r'(^|\s)(\d+(?:\.\d+)?)px', lambda k: k[1] + f'{text_size(float(k[2])):g}px', v, count=1)
        return m[1] + v
    return re.sub(r'((?<![\w-])font\s*:)([^;{}]+)', short, body)


def css(text):
    def rule(m):
        if SKIP.search(re.sub(r':not\([^()]*(?:\([^()]*\)[^()]*)*\)', '', m[1])):
            return m[0]
        return m[1] + '{' + type_scale(PROPS.sub(lambda p: p[1] + p[2] + snap(p[1], p[3]), m[2])) + '}'
    return re.sub(r'([^{}]*)\{([^{}]*)\}', rule, text)


def page(text, only=None):
    n = -1

    def block(m):
        nonlocal n
        n += 1
        return m[0] if only is not None and n not in only else m[1] + css(m[2]) + m[3]
    # 문서 안에 글자로 들어 있는 <style>(백업 파일 만들기 등)은 <script> 안에 있으므로 건너뛴다
    parts = re.split(r'(<script\b[^>]*>.*?</script>)', text, flags=re.S)
    return ''.join(p if p.startswith('<script') else re.sub(r'(<style[^>]*>)(.*?)(</style>)', block, p, flags=re.S) for p in parts)


MAKER = {0, 1}  # 시트 메이커는 앞의 두 묶음만 화면 틀이고 나머지는 시트 그림이다


def embedded(text, marker, fn):
    """index.html 이 문자열로 품고 있는 화면도 같이 고친다."""
    i = text.index(marker + '"') + len(marker)
    value, end = json.JSONDecoder().raw_decode(text[i:])
    return text[:i] + json.dumps(fn(value), ensure_ascii=False).replace('<', '\\u003c').replace('\u2028', '\\u2028').replace('\u2029', '\\u2029') + text[i + end:]


def main():
    check, bad = '--check' in sys.argv, []
    for name in ['index.html', 'admin.html', 'wiki-templates.html', 'sheet-maker.html', 'privacy.html', 'terms.html', 'account-deletion.html', 'assets/pages.css', 'assets/doc9042.css']:
        f = ROOT / name
        old = f.read_text(encoding='utf-8')
        new = css(old) if name.endswith('.css') else page(old, MAKER if name == 'sheet-maker.html' else None)
        if name == 'index.html':
            new = embedded(new, 'const embedded8864=', lambda _: (ROOT / 'sheet-maker.html').read_text(encoding='utf-8') if check else page((ROOT / 'sheet-maker.html').read_text(encoding='utf-8'), MAKER))
            new = embedded(new, 'frame.srcdoc=', page)
        if new != old:
            bad.append(name)
            if not check:
                f.write_text(new, encoding='utf-8')
    print(('눈금에서 벗어남: ' if check else '고침: ') + (', '.join(bad) or '없음'))
    return 1 if check and bad else 0


if __name__ == '__main__':
    sys.exit(main())
