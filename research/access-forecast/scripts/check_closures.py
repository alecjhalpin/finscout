#!/usr/bin/env python3
"""Weekly closures check.
  check_closures.py             read the page. Unchanged: renew comparedAt and rebuild dnr-live/. Changed: save the notices, change nothing, exit 3.
  check_closures.py --accept H  after closures.json was edited to match the notices with hash H: record it and rebuild.
Exit 0 renewed, 2 page unreadable (nothing changed), 3 notices changed and need comparing."""
import json, os, re, subprocess, sys
import build_access as A
from common import fetch, now, write_json
H = os.path.dirname(os.path.abspath(__file__)); P = os.path.join(H, "closures.json"); N = os.path.join(H, "..", "closures-page")

def main(accept=None):
    cl = json.load(open(P))
    try: status, _, page = fetch(cl["url"], retries=1)
    except Exception as e: status, page = str(e), b""
    text = A.notices(page) if status == 200 else None
    if text is None: print(f"UNREADABLE ({status}): nothing changed; the list keeps its old date"); return 2
    h = A.sha(text.encode()); os.makedirs(N, exist_ok=True)
    if h != (accept or cl["reviewedPageHash"]):
        open(os.path.join(N, "latest.txt"), "w").write(text)
        print("CHANGED", h, "\ncompare closures-page/latest.txt with closures-page/compared.txt and closures.json"); return 3
    cl.update({"reviewedPageHash": h, "comparedAt": now(), "comparedBy": "AI; not human reviewed"}); write_json(P, cl)
    open(os.path.join(N, "compared.txt"), "w").write(text)
    subprocess.run([sys.executable, os.path.join(H, "build_dnr_live.py")], check=True)
    print("RENEWED", h, cl["comparedAt"]); return 0

if __name__ == "__main__": sys.exit(main(sys.argv[2] if sys.argv[1:2] == ["--accept"] else None))
