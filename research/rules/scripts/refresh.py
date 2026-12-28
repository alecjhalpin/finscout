#!/usr/bin/env python3
"""Refresh helper for FinScout rule sources. Standard library only.

  refresh.py fetch  --registry source-registry.json --store DIR [--only PREFIX] [--accept]
      Downloads each source, hashes the original bytes and the visible text, and compares them
      with the last run in DIR/state.json. Never edits the registry or a rule pack.
      A changed page is reported on every run until someone reviews it and reruns with --accept.
  refresh.py stale  --pack rulepack-us-ga.json [--on YYYY-MM-DD]
      Lists sources past refreshBy, rules starting or ending soon, and whether the closure check is fresh.

Exit code 0: nothing to do. 1: something changed, is stale or could not be checked.
A failed download is never treated as "unchanged". A changed hash means a human must look; it does not say what changed.
A source may carry fetchURL (an official download used instead of officialURL) and fetchSection (a CFR section in it).
DIR holds copies of third-party pages. Keep it private and out of the public repository.
"""
import argparse,hashlib,json,re,sys,time,urllib.error,urllib.request,urllib.robotparser
from datetime import date,datetime,timedelta,timezone
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
UA='rules-refresh/1.0'
class Text(HTMLParser):
    def __init__(s): super().__init__(convert_charrefs=True); s.o=[]; s.skip=0
    def handle_starttag(s,t,a): s.skip+=t in('script','style','noscript')
    def handle_endtag(s,t):
        if t in('script','style','noscript') and s.skip: s.skip-=1
    def handle_data(s,d):
        if not s.skip: s.o.append(d)
def visible(b):
    p=Text(); p.feed(b.decode('utf-8','replace')); return re.sub(r'\s+',' ',' '.join(p.o)).strip()
def get(url):
    r=urllib.request.Request(url,headers={'User-Agent':UA})
    with urllib.request.urlopen(r,timeout=120) as f: return f.read(),f.headers.get('Content-Type',''),f.geturl()
ROB={}
def allowed(url):
    u=urlsplit(url); base=f'{u.scheme}://{u.netloc}'
    if base not in ROB:
        p=urllib.robotparser.RobotFileParser()
        try: p.parse(get(base+'/robots.txt')[0].decode('utf-8','replace').splitlines())
        except urllib.error.HTTPError as e:
            if e.code in(404,410): p.parse([])
            else: p=None
        except Exception: p=None
        ROB[base]=p
    return None if ROB[base] is None else ROB[base].can_fetch(UA,url)
def fetch(a):
    store=Path(a.store); store.mkdir(parents=True,exist_ok=True); sf=store/'state.json'
    state=json.loads(sf.read_text()) if sf.exists() else {}
    bad=0; seen={}
    for s in json.loads(Path(a.registry).read_text())['sources']:
        if a.only and not s['id'].startswith(a.only): continue
        url=s.get('fetchURL') or s['officialURL']; now=datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        if url not in seen:
            try:
                ok=allowed(url)
                if ok is None: seen[url]=('UNCHECKED','robots.txt could not be read')
                elif not ok: seen[url]=('REFUSED','robots.txt disallows this page; a person must open it')
                else:
                    b,ct,final=get(url); seen[url]=('OK',b,ct,final)
            except Exception as e: seen[url]=('FAILED',f'{type(e).__name__}: {e}')
            time.sleep(a.delay)
        r=seen[url]
        if r[0]!='OK': print(f"{r[0]:9} {s['id']}: {r[1]}"); bad=1; continue
        _,b,ct,final=r; html='html' in ct
        if s.get('fetchSection'):
            # Official bulk XML holds a whole CFR title. Keep and hash only the cited section.
            m=re.search(rb'<DIV8 N="[^"]*?\b'+re.escape(s['fetchSection']).encode()+rb'"[^>]*>.*?</DIV8>',b,re.S)
            if not m: print(f"FAILED    {s['id']}: section {s['fetchSection']} not found in the file"); bad=1; continue
            b=m.group(0); html=True; ct='text/xml'
        new=dict(fetchedAt=now,finalURL=final,contentType=ct,sha256=hashlib.sha256(b).hexdigest(),textSha256=hashlib.sha256(visible(b).encode()).hexdigest() if html else None)
        old=state.get(s['id']); k='textSha256' if html else 'sha256'
        res='BASELINE' if not old else 'SAME' if old.get(k)==new[k] else 'CHANGED'
        d=store/s['id']; d.mkdir(exist_ok=True); ext='.xml' if 'xml' in ct else '.html' if html else '.pdf' if 'pdf' in ct else '.bin'
        if res!='SAME': (d/(new['sha256'][:16]+ext)).write_bytes(b)
        if res=='CHANGED': bad=1
        # On SAME keep the first record: its sha256 names the saved file. Only the check date moves.
        if res=='SAME': state[s['id']]={**old,'lastCheckedAt':now}
        elif res=='BASELINE' or a.accept: state[s['id']]={**new,'lastCheckedAt':now}
        print(f"{res:9} {s['id']}  original sha256:{new['sha256'][:16]}…")
    sf.write_text(json.dumps(state,indent=1)); return bad
def stale(a):
    P=json.loads(Path(a.pack).read_text()); on=date.fromisoformat(a.on) if a.on else datetime.now(timezone.utc).date(); bad=0
    for s in P['sources']:
        if s.get('refreshBy') and date.fromisoformat(s['refreshBy'])<on: print('STALE    ',s['id'],'was due',s['refreshBy']); bad=1
    c=P.get('closureCheck')
    if c:
        age=(on-date.fromisoformat(c['checkedAt'][:10])).days
        if age>c['freshForDays']: print(f'STALE     closure check is {age} days old, limit {c["freshForDays"]}'); bad=1
    else: print('STALE     no closure check'); bad=1
    for rs in P['ruleSets']:
        for r in rs['rules']:
            for k in('effectiveStart','effectiveEnd'):
                if r.get(k) and on<=date.fromisoformat(r[k])<=on+timedelta(days=14): print('SOON     ',r['id'],k,r[k])
    return bad
p=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter); q=p.add_subparsers(dest='c',required=True)
f=q.add_parser('fetch'); f.add_argument('--registry',required=True); f.add_argument('--store',required=True); f.add_argument('--only'); f.add_argument('--accept',action='store_true',help='make changed pages the new baseline, after a person has reviewed them'); f.add_argument('--delay',type=float,default=2.0); f.set_defaults(fn=fetch)
t=q.add_parser('stale'); t.add_argument('--pack',required=True); t.add_argument('--on'); t.set_defaults(fn=stale)
if __name__=='__main__':
    a=p.parse_args(); sys.exit(a.fn(a))
