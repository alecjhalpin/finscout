import csv,os,sys,requests,concurrent.futures as cf
size,src,dst=sys.argv[1:4]; os.makedirs(dst,exist_ok=True); s=requests.Session()
s.mount('https://',requests.adapters.HTTPAdapter(pool_maxsize=16,max_retries=3))
def g(r):
    p=f"{dst}/{r['pid']}.jpg"
    if os.path.exists(p): return 1
    q=s.get(f"https://inaturalist-open-data.s3.amazonaws.com/photos/{r['pid']}/{size}.{r['ext']}",timeout=60)
    if q.status_code!=200: return 0
    open(p,'wb').write(q.content); return 1
R=list(csv.DictReader(open(src)))
with cf.ThreadPoolExecutor(16) as e: print(sum(e.map(g,R)),'of',len(R))
