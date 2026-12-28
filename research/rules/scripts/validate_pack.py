#!/usr/bin/env python3
"""Checks a FinScout rule pack against contracts/README.md. Usage: validate_pack.py PACK.json [PACK2.json ...]"""
import json,re,sys
from decimal import Decimal
from datetime import date
E=[]
def ck(c,m):
    if not c: E.append(m)
RD=re.compile(r'^--(\d\d)-(\d\d)$'); TS=re.compile(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$')
def isdate(s):
    try: date.fromisoformat(s); return True
    except Exception: return False
def recur(s):
    m=RD.match(s or ''); 
    try: return bool(m) and bool(date(2024,int(m[1]),int(m[2])))
    except ValueError: return False
JT={'state','federal','tribal','refuge','park','interstate'};WK={'lake','river','stream','estuary','coastal','offshore','pond','other'};WC={'freshwater','saltwater','tidal'}
CS={'directoryOnly','pendingReview','partial','verified','stale','suspended'};RT={'retentionProhibited','season','length','weight','count','requirement','unparsed'}
MT={'total','fork','standard','lowerJawFork','carapace','unspecified'};UN={'in','cm','mm','ft','lb','oz','kg','g'}
def walk(o,p=''):
    if isinstance(o,dict):
        for k,v in o.items():
            ck(re.match(r'^[a-z][A-Za-z0-9]*$',k),f'{p}.{k}: key is not camelCase')
            if k in('reviewer','lastReviewedAt'): ck(v is None,f'{p}.{k}: only a named human may set this')
            if k=='reviewStatus': ck(v in('unreviewed','pendingReview'),f'{p}.{k}: {v} needs a human')
            ck(v!='',f'{p}.{k}: empty string'); walk(v,p+'.'+k)
    elif isinstance(o,list):
        for i,v in enumerate(o): walk(v,f'{p}[{i}]')
def bound(r,p):
    for a,b in(('min','minInclusive'),('max','maxInclusive')):
        if r.get(a) is not None: ck(isinstance(r[a],str) and isinstance(r.get(b),bool),f'{p}: {a} must be a string with {b}')
    ck(r.get('min') is not None or r.get('max') is not None,p+': empty range')
    if r.get('min') and r.get('max'): ck(Decimal(r['min'])<=Decimal(r['max']),p+': min above max')
def check(P):
    ck(P.get('schemaVersion')==1 and P.get('version') and P.get('dataClass') in('production','synthetic'),'header')
    walk(P)
    ids={}
    for k in('jurisdictions','waterbodies','taxonGroups','sources','ruleSets','coverage','notices'):
        l=[x['id'] for x in P.get(k,[])]; ck(len(l)==len(set(l)),k+': duplicate ids'); ids[k]=set(l)
    J,W,G,S=(ids[k] for k in('jurisdictions','waterbodies','taxonGroups','sources'))
    tid=lambda t:bool(re.match(r'^(itis-\d+|finscout-[a-z-]+)$',t))
    def scope(o,p):
        t=o['taxa']; ck(all(map(tid,t['taxonIDs'])),p+': taxon id'); ck(set(t['groupIDs'])<=G,p+': group '+str(set(t['groupIDs'])-G))
        w=o['waterScope']; ck(set(w['waterbodyIDs'])|set(w['excludedWaterbodyIDs'])<=W,p+': unknown waterbody'); ck(set(w['waterClasses'])<=WC,p+': water class')
    def dates(o,p):
        for k in('effectiveStart','effectiveEnd','publishedDate','refreshBy'):
            if o.get(k): ck(isdate(o[k]),f'{p}: {k}')
        if o.get('effectiveStart') and o.get('effectiveEnd'): ck(o['effectiveStart']<=o['effectiveEnd'],p+': dates reversed')
    for j in P['jurisdictions']: ck(j['type'] in JT,j['id']+': type'); ck(j['officialURL'].startswith('https://'),j['id']+': url')
    for w in P['waterbodies']: ck(w['kind'] in WK and set(w['waterClasses'])<=WC and set(w['jurisdictionIDs'])<=J,w['id'])
    for g in P['taxonGroups']: ck(g['taxonIDs'] and all(map(tid,g['taxonIDs'])) and g['sourceID'] in S and len(set(g['taxonIDs']))==len(g['taxonIDs']),g['id'])
    for s in P['sources']:
        ck(s['jurisdictionID'] in J and s['officialURL'].startswith('https://') and s.get('rights') and s.get('section'),s['id']+': required fields'); ck(TS.match(s['retrievedAt']),s['id']+': retrievedAt'); dates(s,s['id'])
        if s.get('contentHash'): ck(re.match(r'^sha256:[0-9a-f]{64}$',s['contentHash']),s['id']+': hash')
    allr={}
    for rs in P['ruleSets']:
        ck(rs['jurisdictionID'] in J and rs['status'] in('draft','suspended'),rs['id']+': status must be draft until reviewed'); ck(set(rs['sourceIDs'])<=S,rs['id'])
        for r in rs['rules']: ck(r['id'] not in allr,'duplicate rule '+r['id']); allr[r['id']]=r; ck(r['sourceID'] in rs['sourceIDs'],r['id']+': source missing from rule set')
    for i,r in allr.items():
        ck(r['type'] in RT and r.get('locator') and r['sourceID'] in S,i+': type, locator or source'); scope(r,i); dates(r,i); v=r['value']; t=r['type']
        ck(set(r.get('overrides',[]))<=set(allr),i+': override target'); ck(not r.get('overrides') or r.get('overrideBasis'),i+': override without basis')
        for c in r['conditions']: ck(c['kind'] in{'mode','gear','residency','permit','age','other'} and c['question'].endswith('?'),i+': condition')
        if t=='season':
            ck(('open' in v)!=('closed' in v),i+': season'); 
            for x in v.get('open',v.get('closed',[])): ck(all(recur(x[k]) or isdate(x[k]) for k in('start','end')),i+': season dates')
        elif t in('length','weight'):
            ck(v['unit'] in UN and (t=='weight' or v['method'] in MT),i+': unit or method'); [bound(x,i) for x in v['permitted']]
        elif t=='count':
            ck(isinstance(v['max'],int) and v['period'] in('daily','possession','trip') and v['per'] in('person','vessel','party'),i+': count')
            if v['sizeRange']: ck(v['sizeRange']['method'] in MT,i); bound(v['sizeRange']['range'],i)
        elif t=='requirement': ck(v['kind'] in('permit','licence','gear','reporting','other') and v['question'].endswith('?'),i+': requirement')
        elif t=='unparsed': ck(v.get('summary'),i)
        else: ck(v.get('reason'),i)
    for c in P['coverage']:
        ck(c['jurisdictionID'] in J and c['status'] in CS and c['status']!='verified',c['id']+': status'); ck(set(c['sourceIDs'])<=S and set(c['ruleTypes'])<=RT,c['id']); scope(c,c['id'])
    for n in P.get('notices',[]): ck(n['kind'] in('closure','ruleChange','advisory') and n['state'] in('active','lifted','unknown') and n['sourceID'] in S and TS.match(n['checkedAt']),n['id']); scope(n,n['id']); dates(n,n['id'])
    if P.get('closureCheck'): ck(set(P['closureCheck']['sourceIDs'])<=S and TS.match(P['closureCheck']['checkedAt']),'closureCheck')
    return len(allr)
if __name__=='__main__':
    bad=0
    for f in sys.argv[1:]:
        E.clear(); n=check(json.load(open(f))); print(f'{f}: {n} rules, {len(E)} problems'); [print('  -',e) for e in E]; bad+=len(E)
    sys.exit(bool(bad))
