#!/usr/bin/env python3
from pathlib import Path
from html.parser import HTMLParser
import tempfile, subprocess
root=Path(__file__).resolve().parent.parent
class Scripts(HTMLParser):
 def __init__(self): super().__init__(convert_charrefs=False);self.on=False;self.buf=[];self.s=[]
 def handle_starttag(self,t,a):
  if t=='script' and not dict(a).get('src') and dict(a).get('type','') not in ('application/json','application/ld+json'): self.on=True;self.buf=[]
 def handle_data(self,d):
  if self.on:self.buf.append(d)
 def handle_endtag(self,t):
  if t=='script' and self.on:self.s.append(''.join(self.buf));self.on=False
with tempfile.TemporaryDirectory() as tmp:
 for name in ['index.html','admin.html','sheet-maker.html','home.html']:
  p=Scripts();p.feed((root/name).read_text());
  for i,s in enumerate(p.s):
   f=Path(tmp)/f'{i}.js';f.write_text(s);subprocess.run(['node','--check',str(f)],check=True,capture_output=True)
  print(name, len(p.s),'scripts OK')
 for f in [root/'sw.js',*root.glob('functions/api/*.js'),root/'tools/payment-webhook-example.mjs']:
  dest=Path(tmp)/'check.mjs';dest.write_text(f.read_text());subprocess.run(['node','--check',str(dest)],check=True);print(f.name,'OK')
