"""Downloads the photos in photos.csv and stores them at 512 px on the short side. Safe to stop and run again.
Usage: python download.py [--limit N] [--threads 24] [--hash-check]"""
import argparse, io, os, sys, time, shutil, collections, concurrent.futures as cf
import requests
from PIL import Image, ImageOps, ImageFile
from common import *
B = 'https://inaturalist-open-data.s3.amazonaws.com/photos/'

def save(raw, dst):
    im = Image.open(io.BytesIO(raw)); im.draft('RGB', (1024, 1024)); im = ImageOps.exif_transpose(im).convert('RGB'); w, h = im.size
    if min(w, h) < 64: raise ValueError('too small')
    s = 512 / min(w, h)
    if s < 1: im = im.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)
    os.makedirs(os.path.dirname(dst), exist_ok=True); t = dst + '.part'; im.save(t, 'JPEG', quality=90); retry(lambda: os.replace(t, dst))

def main():
    a = argparse.ArgumentParser(); a.add_argument('--limit', type=int, default=0); a.add_argument('--threads', type=int, default=24); a = a.parse_args(); keep_awake()
    R = rows(); order = {'test': 0, 'val': 1, 'train': 2}
    if a.limit: random.Random(0).shuffle(R); R = R[:a.limit]
    R.sort(key=lambda r: order[r['set']]); gone = set(read_json(os.path.join(HERE, 'missing.json'), []))
    todo = [r for r in R if r['pid'] not in gone and not os.path.exists(img_path(r['pid']))]
    if shutil.disk_usage(HERE).free < 20e9 + len(todo) * 9e4: sys.exit('Less than 20 GB would be left free on this drive. Nothing was downloaded.')
    log(f'{len(R)} photos listed, {len(R) - len(todo)} already here or gone, {len(todo)} to download', 'download.log')
    s = requests.Session(); s.mount('https://', requests.adapters.HTTPAdapter(pool_maxsize=a.threads)); s.headers['User-Agent'] = 'photo-dataset-download/1.0'
    n = collections.Counter(); got = 0; t0 = time.time(); bad = []
    def one(r):
        for k in range(5):
            if os.path.exists(STOP): return 'stopped', 0
            try:
                q = s.get(f"{B}{r['pid']}/large.{r['ext']}", timeout=60)
                if q.status_code in (403, 404): bad.append(r['pid']); return 'gone', 0
                q.raise_for_status()
            except requests.RequestException: time.sleep(2 ** k); continue
            try: save(q.content, img_path(r['pid'])); return 'ok', len(q.content)
            except (OSError, ValueError, Image.DecompressionBombError):
                if k: bad.append(r['pid']); return 'unreadable', len(q.content)
        return 'failed', 0
    with cf.ThreadPoolExecutor(a.threads) as ex:
        for i, f in enumerate(cf.as_completed([ex.submit(one, r) for r in todo]), 1):
            k, b = f.result(); n[k] += 1; got += b
            if i % 1000 == 0 or i == len(todo):
                e = time.time() - t0; m = f'{i}/{len(todo)} photos, {got / 1e9:.1f} GB, {got * 8 / e / 1e6:.0f} Mbit/s, about {(len(todo) - i) * e / i / 60:.0f} minutes left {dict(n)}'; log(m, 'download.log'); status('Downloading: ' + m)
    write_json(os.path.join(HERE, 'missing.json'), sorted(gone | set(bad)))
    have = sum(os.path.exists(img_path(r['pid'])) for r in R); log(f'Finished: {have} of {len(R)} photos on disk {dict(n)}', 'download.log')
    if n['failed'] or n['stopped']: log('Some photos are still to come. Run this again to fetch them.', 'download.log'); sys.exit(2)
if __name__ == '__main__': main()
