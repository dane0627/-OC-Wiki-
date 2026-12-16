#!/usr/bin/env python3
"""Run inside a full, non-shallow Git clone. No secret values are printed."""
import subprocess as sp, re, sys
from pathlib import PurePosixPath

def git(*args): return sp.check_output(['git',*args])
if git('rev-parse','--is-shallow-repository').strip()!=b'false':
    sys.exit('Full clone required: git fetch --unshallow --tags')
patterns={
 'Supabase secret':rb'sb_secret_[A-Za-z0-9_-]{12,}',
 'JWT-like (review role; public anon tokens are not secrets)':rb'eyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}',
 'GitHub token':rb'(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})',
 'Private key':rb'-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----',
 'OpenAI key':rb'sk-(?:proj-)?[A-Za-z0-9_-]{30,}',
 'AWS access key':rb'(?:AKIA|ASIA)[A-Z0-9]{16}',
 'Webhook secret':rb'whsec_[A-Za-z0-9]{16,}',
}
patterns={k:re.compile(v) for k,v in patterns.items()}
objects={}
for line in git('rev-list','--objects','--all').decode('utf-8','replace').splitlines():
    oid,_,path=line.partition(' ')
    objects.setdefault(oid,path)
# Include paths of env files even when duplicate blob ids are shown under other names.
paths=git('log','--all','--format=','--name-only','--diff-filter=AMR').decode('utf-8','replace').splitlines()
env=sorted({p for p in paths if PurePosixPath(p).name.startswith('.env') and not PurePosixPath(p).name.endswith(('.example','.sample','.template'))})
for p in env: print('REVIEW env history:',p)
proc=sp.Popen(['git','cat-file','--batch'],stdin=sp.PIPE,stdout=sp.PIPE)
count=0; hits=0
for oid,path in objects.items():
    proc.stdin.write((oid+'\n').encode());proc.stdin.flush();head=proc.stdout.readline().split()
    if len(head)!=3: continue
    _,typ,size=head;size=int(size)
    # Stream large objects; overlap so a token split across chunks can be matched.
    names=set();tail=b'';remaining=size
    while remaining:
        chunk=proc.stdout.read(min(1024*1024,remaining));remaining-=len(chunk)
        if not chunk: raise RuntimeError('Unexpected git stream EOF')
        if typ==b'blob':
            data=tail+chunk
            names.update(k for k,r in patterns.items() if r.search(data));tail=data[-8192:]
    proc.stdout.read(1)
    if typ==b'blob': count+=1
    for name in sorted(names):
        hits+=1;print(f'REVIEW {name} | {oid[:12]} | {path}')
proc.stdin.close();proc.wait()
print(f'Checked {count} distinct Git blobs; {hits} pattern matches; {len(env)} env paths.')
print('Pattern scan is not proof of no leaked secrets; rotate confirmed secrets before history cleanup.')
sys.exit(2 if hits or env else 0)
