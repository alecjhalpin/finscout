"""Runs every stage in order. Start it again after a stop or a restart and it carries on."""
import argparse, sys
from common import *
def progress():
    t = 0
    for d, _, fs in os.walk(RUNS):
        for f in fs: t = max(t, os.path.getmtime(os.path.join(d, f)))
    return t
def main():
    a = argparse.ArgumentParser(); a.add_argument('--hours', type=float, default=16); a, x = a.parse_known_args(); a.extra = x; keep_awake()
    lock = os.path.join(HERE, 'running.lock')
    try: L = open(lock, 'a+'); (__import__('msvcrt').locking(L.fileno(), 2, 1) if os.name == 'nt' else __import__('fcntl').flock(L, 6))
    except OSError: print('Training is already running in another window.'); return 1
    if os.path.exists(STOP): os.remove(STOP)
    log(f'Training started, planned for about {a.hours:g} hours')
    for s in ('small224', 'base336', 'phone336'):
        fails = 0
        while True:
            before = progress(); c = subprocess.run([sys.executable, os.path.join(HERE, 'train.py'), s, '--hours', str(a.hours)] + a.extra).returncode
            if c == 0: break
            if c == 3 or os.path.exists(STOP): log('Training stopped. Double-click START TRAINING to carry on.'); return 3
            fails = 1 if progress() > before + 1 else fails + 1; log(f'{s} ended early (code {c}). Try {fails} of 5.')
            if fails >= 5: status(f'{s} failed five times. See logs\\training.log'); return 1
            time.sleep(30)
    R = {s: read_json(os.path.join(RUNS, s, 'results.json')) for s in ('small224', 'base336', 'phone336')}; m = '; '.join(f"{s} {r['test']['first_guess']:.1%} first guess, {r['test']['within_three']:.1%} within three" for s, r in R.items()); status('ALL DONE. ' + m); log('ALL DONE. ' + m); return 0
if __name__ == '__main__': sys.exit(main())
