"""Shared helpers. Standard library only."""
import datetime as dt, hashlib, json, os, time, urllib.error, urllib.request

USER_AGENT = "OpenDataBuilder/1.0"   # generic on purpose: names neither the project nor a person

def now():
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def sha(b):
    return "sha256:" + hashlib.sha256(b).hexdigest()

def fetch(url, timeout=60, retries=2, accept=None):
    """Return (status, headers, body). HTTP errors are returned, not raised: their bodies matter.
    Retries only 429/5xx, waiting 60 s as the NWS disclaimer asks (its rate limit clears in ~5 s)."""
    h = {"User-Agent": USER_AGENT}
    if accept: h["Accept"] = accept
    for attempt in range(retries + 1):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=timeout) as r:
                return r.status, dict(r.headers), r.read()
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 502, 503, 504) or attempt == retries:
                return e.code, dict(e.headers), e.read()
            time.sleep(60)

def fetch_json(url, **k):
    status, _, body = fetch(url, **k)
    if status != 200: raise RuntimeError(f"HTTP {status} from {url}: {body[:200]!r}")
    d = json.loads(body)
    if isinstance(d, dict) and "error" in d:      # ArcGIS and CO-OPS report errors inside HTTP 200
        raise RuntimeError(f"error body from {url}: {d['error']}")
    return d, body

def write_json(path, obj):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, ensure_ascii=False, sort_keys=False); f.write("\n")
