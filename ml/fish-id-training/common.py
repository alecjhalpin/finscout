import os, csv, json, time, subprocess, datetime, random
HERE = os.path.dirname(os.path.abspath(__file__))
IMG, RUNS, LOGS = (os.path.join(HERE, x) for x in ('images', 'runs', 'logs'))
STOP = os.path.join(HERE, 'STOP')
os.environ.setdefault('HF_HOME', os.path.join(HERE, 'models'))
os.environ.setdefault('HF_HUB_DISABLE_TELEMETRY', '1'); os.environ.setdefault('HF_HUB_DISABLE_SYMLINKS_WARNING', '1')
for d in (IMG, RUNS, LOGS): os.makedirs(d, exist_ok=True)

def img_path(pid): return os.path.join(IMG, str(pid)[-2:], f'{pid}.jpg')
def rows(path=None):
    with open(path or os.path.join(HERE, 'photos.csv'), newline='', encoding='utf-8') as f: return list(csv.DictReader(f))
def retry(f, tries=12):
    for i in range(tries):                       # antivirus and indexers can hold a file for a moment on Windows
        try: return f()
        except PermissionError:
            if i == tries - 1: raise
            time.sleep(.5)
def write_json(path, obj):
    t = path + '.tmp'
    with open(t, 'w', encoding='utf-8') as f: json.dump(obj, f, indent=1); f.flush(); os.fsync(f.fileno())
    retry(lambda: os.replace(t, path))
def read_json(path, default=None):
    try:
        with open(path, encoding='utf-8') as f: return json.load(f)
    except (OSError, ValueError): return default
def log(msg, name='training.log'):
    s = f"{datetime.datetime.now():%Y-%m-%d %H:%M:%S}  {msg}"; print(s, flush=True)
    with open(os.path.join(LOGS, name), 'a', encoding='utf-8') as f: f.write(s + '\n')
def status(msg):
    try:
        with open(os.path.join(HERE, 'STATUS.txt'), 'w', encoding='utf-8') as f: f.write(f"{datetime.datetime.now():%a %d %b %H:%M}  {msg}\n")
    except OSError: pass
def keep_awake():
    """Asks Windows not to sleep while this process lives. Changes no setting."""
    if os.name == 'nt':
        import ctypes; k = ctypes.windll.kernel32; k.SetThreadExecutionState(0x80000000 | 0x00000001)
        try:                                     # otherwise a stray click in the window would freeze the run
            k.GetStdHandle.restype = ctypes.c_void_p; h = ctypes.c_void_p(k.GetStdHandle(-10)); m = ctypes.c_uint32()
            if k.GetConsoleMode(h, ctypes.byref(m)): k.SetConsoleMode(h, (m.value | 0x80) & ~0x40)
        except Exception: pass
def gpu():
    try:
        o = subprocess.run(['nvidia-smi', '--query-gpu=temperature.gpu,memory.used,memory.total,power.draw,utilization.gpu', '--format=csv,noheader,nounits'], capture_output=True, text=True, timeout=20, creationflags=0x08000000 if os.name == 'nt' else 0).stdout.splitlines()[0]
        return dict(zip(('temp', 'used', 'total', 'power', 'util'), (float(x) for x in o.split(','))))
    except Exception: return None
