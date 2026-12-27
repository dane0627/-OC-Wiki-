#!/usr/bin/env python3
"""Run after editing any of the three HTML files, before deploying to Cloudflare Pages."""
from pathlib import Path
from html.parser import HTMLParser
from hashlib import sha256
from base64 import b64encode
import json
import re
ROOT = Path(__file__).resolve().parent
class ScriptCollector(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=False)
        self.inside = False
        self.buffer = []
        self.scripts = []
    def handle_starttag(self, tag, attrs):
        if tag == 'script' and not dict(attrs).get('src'):
            self.inside = True
            self.buffer = []
    def handle_data(self, data):
        if self.inside:
            self.buffer.append(data)
    def handle_endtag(self, tag):
        if tag == 'script' and self.inside:
            self.scripts.append(''.join(self.buffer))
            self.inside = False
common = '''/*
  X-Content-Type-Options: nosniff
  Referrer-Policy: no-referrer
  X-Frame-Options: SAMEORIGIN
  Strict-Transport-Security: max-age=63072000; includeSubDomains
  Permissions-Policy: camera=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), midi=(), magnetometer=(), gyroscope=(), accelerometer=(), display-capture=(), browsing-topics=()
'''
headers = common
for filename, paths in [('index.html', ['/', '/index', '/index.html']), ('admin.html', ['/admin', '/admin.html']), ('sheet-maker.html', ['/sheet-maker', '/sheet-maker.html']), ('home.html', ['/home.html'])]:
    parser = ScriptCollector()
    parser.feed((ROOT / filename).read_text(encoding='utf-8'))
    hashes = ["'sha256-" + b64encode(sha256(script.encode('utf-8')).digest()).decode() + "'" for script in parser.scripts]
    if filename == 'index.html':
        maker = ScriptCollector()
        maker.feed((ROOT / 'sheet-maker.html').read_text(encoding='utf-8'))
        hashes += ["'sha256-" + b64encode(sha256(script.encode('utf-8')).digest()).decode() + "'" for script in maker.scripts]
        # 문서 안에 끼워 넣은 템플릿 화면(iframe srcdoc)은 이 정책을 물려받으므로 그 스크립트도 허용한다
        page = (ROOT / filename).read_text(encoding='utf-8')
        for embedded in re.finditer(r'frame\.srcdoc=(?=")', page):
            inner = ScriptCollector()
            inner.feed(json.JSONDecoder().raw_decode(page[embedded.end():])[0])
            hashes += ["'sha256-" + b64encode(sha256(script.encode('utf-8')).digest()).decode() + "'" for script in inner.scripts]
    if not hashes:
        raise RuntimeError('No scripts: ' + filename)
    policy = 'script-src ' + ' '.join(hashes)
    if filename == 'index.html':
        policy += " https://static.cloudflareinsights.com https://pagead2.googlesyndication.com https://cdnjs.cloudflare.com/ajax/libs/html2canvas/1.4.1/html2canvas.min.js; worker-src 'self' blob:;"
    elif filename == 'sheet-maker.html':
        policy += ' https://cdnjs.cloudflare.com/ajax/libs/html2canvas/1.4.1/html2canvas.min.js;'
    elif filename == 'home.html':
        # 내 홈페이지(/home/아이디): 유튜브, 그리고 이미지로 저장할 때 자기 화면만 안에서 연다
        policy += "; frame-src 'self' https://www.youtube-nocookie.com;"
    else:
        policy += ' https://challenges.cloudflare.com; frame-src https://challenges.cloudflare.com;' 
    policy += " script-src-attr 'none'; object-src 'none'; base-uri 'none'; frame-ancestors " + ("'none'" if filename == 'admin.html' else "'self'") + "; form-action " + ("'none'" if filename == 'admin.html' else "'self'") + ';'
    if len(policy) > 1900:
        raise RuntimeError('Policy too long: ' + filename)
    for path in paths:
        headers += '\n' + path + '\n'
        if filename == 'index.html':
            headers += '  Cache-Control: no-cache, max-age=0, must-revalidate\n'
        headers += '  Content-Security-Policy: ' + policy + '\n'
        if filename == 'admin.html':
            headers += '  Cache-Control: no-store\n  X-Robots-Tag: noindex, nofollow, noarchive\n'
headers += '\n/sw.js\n  Cache-Control: no-cache, max-age=0, must-revalidate\n'
(ROOT / '_headers').write_text(headers, encoding='utf-8')
print('Updated _headers for all pages.')
