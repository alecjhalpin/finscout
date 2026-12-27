"""Trains one stage. Saves progress every few minutes and carries on from there when started again.
Exit codes: 0 finished, 3 stopped on request, 1 error."""
import argparse, math, sys, collections
from common import *
import numpy as np, torch, torch.nn.functional as F, timm
from PIL import Image
from torchvision import transforms as T
from timm.optim import param_groups_layer_decay
from timm.utils import ModelEmaV3
MEAN, STD = (0.485, 0.456, 0.406), (0.229, 0.224, 0.225)
EFF = 64                                            # photos per optimizer step, whatever fits in memory at once
STAGES = {
 'small224': dict(model='vit_small_patch14_dinov2.lvd142m', size=224, lr=2e-4, drop_path=.1, epochs=20, share=.10, micro=(64, 32, 16, 8)),
 'base336': dict(model='vit_base_patch14_dinov2.lvd142m', size=336, lr=1e-4, drop_path=.2, epochs=15, share=.42, micro=(16, 8, 4, 2)),
 'phone336': dict(model='vit_small_patch14_dinov2.lvd142m', size=336, lr=2e-4, drop_path=.1, epochs=30, share=.48, micro=(32, 16, 8, 4), teacher='base336'),
}

class Photos(torch.utils.data.Dataset):
    def __init__(s, pid, y, size, train):
        s.pid, s.y, s.size = np.asarray(pid, dtype=np.int64), np.asarray(y, dtype=np.int64), size; N = T.Normalize(MEAN, STD)
        # Mild colour changes only: colour separates several look-alikes.
        s.t = T.Compose([T.RandomResizedCrop(size, scale=(.4, 1), ratio=(.6, 1.67), interpolation=T.InterpolationMode.BICUBIC), T.RandomHorizontalFlip(), T.RandomApply([T.ColorJitter(.25, .25, .15, .015)], .8), T.RandomApply([T.GaussianBlur(5, (.1, 1.2))], .1), T.ToTensor(), N]) if train else \
              T.Compose([T.Resize((size, size), interpolation=T.InterpolationMode.BICUBIC), T.ToTensor(), N])
    def __len__(s): return len(s.pid)
    def __getitem__(s, i):
        try:
            with Image.open(img_path(s.pid[i])) as im: x = s.t(im.convert('RGB'))
            return x, int(s.y[i])
        except Exception: return torch.zeros(3, s.size, s.size), -100   # -100 is ignored by the loss
def worker_init(k): torch.set_num_threads(1); random.seed(torch.initial_seed() % 2**32)

def load_data(limit=0, need=5):
    R = [r for r in rows() if os.path.exists(img_path(r['pid']))]
    if limit: R = [r for r in R if int(r['pid']) % limit == 0]
    n = collections.Counter(r['label'] for r in R if r['set'] == 'train' and not r['label'].startswith('__'))
    classes = sorted(k for k, v in n.items() if v >= need) + ['__reject__']; ix = {c: i for i, c in enumerate(classes)}
    out = {}
    for s in ('train', 'val', 'test'):
        q = [r for r in R if r['set'] == s]; y = [ix['__reject__'] if r['label'].startswith('__') else ix.get(r['label'], -1) for r in q]
        if s == 'train': q, y = zip(*[(r, k) for r, k in zip(q, y) if k >= 0])
        out[s] = dict(pid=[int(r['pid']) for r in q], y=np.array(y), label=np.array([r['label'] for r in q], dtype=object), obs=np.array([r['observer'] for r in q]), ga=np.array([r.get('ga') == '1' for r in q]))
    seen = set(out['train']['obs']); out['test']['new'] = np.array([o not in seen for o in out['test']['obs']])
    return out, classes

def epoch_order(y, n_cls, epoch, length, reject_share=.15):
    """Rare fish are shown more often and common ones less, the same way every time for a given pass."""
    n = np.bincount(y, minlength=n_cls).astype(float); p = np.sqrt(np.minimum(n, 1500)); p[-1] = 0; p *= (1 - reject_share) / p.sum(); p[-1] = reject_share if n[-1] else 0
    w = p[y] / n[y]; r = np.random.default_rng(1000 + epoch); return r.choice(len(y), size=length, replace=True, p=w / w.sum())

@torch.no_grad()
def predict(model, d, size, dev, bs, workers):
    model.eval(); L = []; ds = Photos(d['pid'], np.zeros(len(d['pid'])), size, False)
    for x, _ in torch.utils.data.DataLoader(ds, bs, num_workers=workers, pin_memory=dev == 'cuda'):
        with torch.autocast(dev, torch.bfloat16): L.append(model(x.to(dev, non_blocking=True)).float().cpu())
    return torch.cat(L).numpy()

def softmax(x): e = np.exp(x - x.max(1, keepdims=True)); return e / e.sum(1, keepdims=True)
def fit_temperature(L, y):
    k = y >= 0; g = np.exp(np.linspace(math.log(.2), math.log(5), 120)); return float(g[np.argmin([-np.log(softmax(L[k] / t)[np.arange(k.sum()), y[k]] + 1e-9).mean() for t in g])])
def boot(ok, g, n=1000):
    u, i = np.unique(g, return_inverse=True); a, b = np.bincount(i, ok.astype(float)), np.bincount(i); q = np.random.default_rng(0).integers(0, len(u), (n, len(u))); return [round(float(v), 4) for v in np.percentile(a[q].sum(1) / b[q].sum(1), [2.5, 97.5])]
def score(L, d, classes, t, cuts=None):
    P = softmax(L / t); P[:, -1] = 0; c = np.array(classes, dtype=object); o = np.argsort(-P, 1)[:, :3]; p = P.max(1); lab = d['label']; fish = np.array([not x.startswith('__') for x in lab]); ok = c[o[:, 0]] == lab; t3 = (c[o] == lab[:, None]).any(1)
    r = dict(fish_photos=int(fish.sum()), first_guess=round(float(ok[fish].mean()), 4), first_guess_range=boot(ok[fish], d['obs'][fish]), within_three=round(float(t3[fish].mean()), 4), within_three_range=boot(t3[fish], d['obs'][fish]))
    r['average_species'] = round(float(np.mean([ok[lab == s].mean() for s in set(lab[fish])])), 4)
    b = np.minimum((p * 10).astype(int), 9); r['confidence_gap'] = round(float(sum(abs(ok[fish & (b == i)].mean() - p[fish & (b == i)].mean()) * (fish & (b == i)).sum() for i in range(10) if (fish & (b == i)).any()) / fish.sum()), 4)
    if d['ga'][fish].any(): r['georgia'] = dict(n=int((fish & d['ga']).sum()), first_guess=round(float(ok[fish & d['ga']].mean()), 4))
    if d.get('new') is not None and (fish & d['new']).any(): r['photographers_never_seen'] = dict(n=int((fish & d['new']).sum()), first_guess=round(float(ok[fish & d['new']].mean()), 4), within_three=round(float(t3[fish & d['new']].mean()), 4))
    if cuts is None:
        cuts = {}
        for goal in (.8, .9, .95):
            for v in np.arange(.05, 1, .01):
                k = p >= v
                if k.sum() >= 50 and ok[k].mean() >= goal: cuts[str(goal)] = round(float(v), 2); break
    r['at'] = {}
    for goal, v in cuts.items():
        k = p >= v; r['at'][goal] = dict(cutoff=v, answered=round(float(k[fish].mean()), 4), right=round(float(ok[k & fish].mean()), 4) if (k & fish).any() else None, nonfish_named=round(float(k[lab == '__nonfish__'].mean()), 4) if (lab == '__nonfish__').any() else None, otherfish_named=round(float(k[lab == '__otherfish__'].mean()), 4) if (lab == '__otherfish__').any() else None)
    return r, cuts, dict(guess=c[o[:, 0]], p=p, ok=ok, within3=t3)

def save_ckpt(path, obj):
    t = path + '.tmp'; torch.save(obj, t); torch.load(t, map_location='cpu', weights_only=False, mmap=True)   # proves that the file is readable before it replaces the old one
    if os.path.exists(path): retry(lambda: os.replace(path, path + '.prev'))
    retry(lambda: os.replace(t, path))
def load_ckpt(path):
    for p in (path, path + '.prev'):
        if os.path.exists(p):
            try: return torch.load(p, map_location='cpu', weights_only=False)
            except Exception as e: log(f'Could not read {os.path.basename(p)} ({type(e).__name__}); trying the older copy')

def main():
    a = argparse.ArgumentParser(); a.add_argument('stage', choices=STAGES); a.add_argument('--hours', type=float, default=16, help='total for all stages'); a.add_argument('--epochs', type=int); a.add_argument('--epoch-photos', type=int, default=60000)
    a.add_argument('--workers', type=int, default=8); a.add_argument('--save-minutes', type=float, default=10); a.add_argument('--every', type=int, default=0, help='testing: use one photo in N'); a.add_argument('--random-weights', action='store_true', help='testing only'); a.add_argument('--speed-test', type=int, default=0, help='run N steps, report speed and memory, save nothing'); a.add_argument('--out', default=RUNS); a.add_argument('--size', type=int); a.add_argument('--micro', type=int); a.add_argument('--head-lr', type=float, default=5.); a = a.parse_args()
    keep_awake(); S = dict(STAGES[a.stage]); S['size'] = a.size or S['size']; dev = 'cuda' if torch.cuda.is_available() else 'cpu'; D = os.path.join(a.out, a.stage); os.makedirs(D, exist_ok=True); done = os.path.join(D, 'results.json'); ck = os.path.join(D, 'progress.pt')
    if os.path.exists(done) and not a.speed_test: log(f'{a.stage}: already finished'); return 0
    torch.manual_seed(0); torch.backends.cuda.matmul.allow_tf32 = True
    if dev == 'cuda':
        free, total = torch.cuda.mem_get_info(); g = gpu()
        if g: free = min(free, max(0, g['total'] - g['used'] - 450) * 2**20)     # Windows tells PyTorch that memory used by other apps is free, then swaps, which is very slow
        log(f'{a.stage}: {torch.cuda.get_device_name()}, {free / 1e9:.1f} of {total / 1e9:.1f} GB graphics memory free')
        torch.cuda.set_per_process_memory_fraction(min(.97, max(.2, free / total)))   # fail cleanly instead of spilling into slow system memory
    elif not a.random_weights and not a.every: log('No NVIDIA card is available to PyTorch. Stopping.'); return 1
    data, classes = load_data(a.every); tr = data['train']; N = min(a.epoch_photos, len(tr['pid'])) // EFF * EFF; log(f"{a.stage}: {len(classes) - 1} fish, {len(tr['pid'])} training, {len(data['val']['pid'])} tuning and {len(data['test']['pid'])} test photos")
    C = load_ckpt(ck) if not a.speed_test else None
    if C and C['classes'] != classes: classes = C['classes']; log('The photo list has changed since this stage began. Finish with the old one, or delete the folder ' + D); return 1
    make = lambda name, pre, dp=0., size=S['size']: timm.create_model(name, pretrained=pre, num_classes=len(classes), img_size=size, drop_path_rate=dp)
    net = make(S['model'], not a.random_weights and not C, S['drop_path']); torch.nn.init.trunc_normal_(net.head.weight, std=.01); torch.nn.init.zeros_(net.head.bias)
    ema = ModelEmaV3(net, decay=.9998, use_warmup=True, device=dev); net.to(dev)
    G = param_groups_layer_decay(net, weight_decay=.05, no_weight_decay_list=net.no_weight_decay(), layer_decay=.75); hd = list(net.head.parameters()); hid = {id(p) for p in hd}
    for g in G: g['params'] = [p for p in g['params'] if id(p) not in hid]
    G = [g for g in G if g['params']] + [dict(params=hd, weight_decay=.01, lr_scale=a.head_lr)]     # the new last layer starts from nothing, so it learns faster than the rest
    opt = torch.optim.AdamW(G, lr=S['lr'], betas=(.9, .999)); base = [g.get('lr_scale', 1.) for g in opt.param_groups]
    teach = None
    if S.get('teacher'):
        q = os.path.join(a.out, S['teacher'], 'final.pt')
        if os.path.exists(q): z = torch.load(q, map_location='cpu', weights_only=False)
        elif a.speed_test: K = STAGES[S['teacher']]; z = dict(classes=classes, model=K['model'], size=a.size or K['size'], weights=make(K['model'], False, size=a.size or K['size']).state_dict())   # an untrained stand-in, for timing only
        else: log(f"{a.stage}: the teacher ({S['teacher']}) has not finished yet"); return 1
        if z['classes'] != classes: log('The teacher knows a different list of fish. Stopping.'); return 1
        teach = make(z['model'], False, size=z['size']); teach.load_state_dict(z['weights']); teach.to(dev).eval().requires_grad_(False); tsize = z['size']
    E = a.epochs; step = 0; hist = []; best = None
    if C: net.load_state_dict(C['net']); ema.module.load_state_dict(C['ema']); opt.load_state_dict(C['opt']); step, E, hist, spent = C['step'], C['epochs'], C['hist'], C['spent']; N = C['epoch_photos']; ema_steps = C['ema_steps']; log(f'{a.stage}: carrying on from step {step}')
    else: spent = 0.; ema_steps = 0
    lossf = torch.nn.CrossEntropyLoss(ignore_index=-100, label_smoothing=.1)
    def forward_backward(x, y, k):
        with torch.autocast(dev, torch.bfloat16):
            o = net(x).float(); l = lossf(o, y) if (y >= 0).any() else o.sum() * 0
            if teach is not None:
                with torch.no_grad(): v = teach(x if tsize == S['size'] else F.interpolate(x, tsize, mode='bicubic', antialias=True)).float()
                m = y >= 0
                if m.any(): l = .4 * l + .6 * 4 * F.kl_div(F.log_softmax(o[m] / 2, 1), F.log_softmax(v[m] / 2, 1), log_target=True, reduction='batchmean')
        (l * k).backward(); return l.detach()
    # find the largest group of photos that fits in memory
    net.train(); micro = None
    for b in ([a.micro] if a.micro else S['micro'] if dev == 'cuda' else (8,)):
        try:
            for _ in range(2): forward_backward(torch.randn(b, 3, S['size'], S['size'], device=dev), torch.zeros(b, dtype=torch.long, device=dev), .5)
            micro = b
        except torch.OutOfMemoryError: pass
        opt.zero_grad(set_to_none=True)
        if dev == 'cuda': torch.cuda.empty_cache()
        if micro: break
    if not micro: log('Not enough free graphics memory. Close other apps and start again.'); return 1
    if dev == 'cuda': torch.cuda.reset_peak_memory_stats()
    log(f'{a.stage}: {micro} photos at a time, {EFF} per step'); acc = EFF // micro
    def loader(epoch, skip):
        o = epoch_order(tr['y'], len(classes), epoch, N)[skip:]; g = torch.Generator(); g.manual_seed(epoch * 1000003 + skip)
        ds = Photos(np.array(tr['pid'])[o], tr['y'][o], S['size'], True); return torch.utils.data.DataLoader(ds, micro, shuffle=False, num_workers=a.workers, pin_memory=dev == 'cuda', drop_last=True, worker_init_fn=worker_init, generator=g, prefetch_factor=4 if a.workers else None)
    def lr_at(s, total): w = max(1, min(total // 20, N // EFF)); return s / w if s < w else .02 + .98 * .5 * (1 + math.cos(math.pi * (s - w) / max(1, total - w)))
    def ckpt():
        save_ckpt(ck, dict(net=net.state_dict(), ema=ema.module.state_dict(), opt=opt.state_dict(), step=step, epochs=None if provisional else E, hist=hist, spent=spent, epoch_photos=N, classes=classes, ema_steps=ema_steps, stage=a.stage))
    last = tick = time.time(); lastgpu = last; rest = 0.; run = collections.deque(maxlen=200); speed = collections.deque(maxlen=200); bad = 0; warm = 40 if dev == 'cuda' else 3; t_meas = None; provisional = E is None; E = E or S['epochs']; seen = 0
    while step < E * N // EFF:
        ep, skip = step * EFF // N, step * EFF % N; it = iter(loader(ep, skip)); interrupted = False
        try:
            while True:
                tl = 0.; k = 0; f = lr_at(step, E * N // EFF)
                for g, s0 in zip(opt.param_groups, base): g['lr'] = S['lr'] * f * s0
                for _ in range(acc):
                    try: x, y = next(it)
                    except StopIteration: break
                    tl += float(forward_backward(x.to(dev, non_blocking=True), y.to(dev, non_blocking=True), 1 / acc)) / acc; k += 1
                if k < acc: opt.zero_grad(set_to_none=True); break
                gn = torch.nn.utils.clip_grad_norm_(net.parameters(), 1.)
                if math.isfinite(tl) and torch.isfinite(gn): opt.step(); ema_steps += 1; ema.update(net, step=ema_steps); run.append(tl); bad = 0
                else:
                    bad += 1; log(f'{a.stage}: skipped a bad step ({bad})')
                    if bad > 20: log('Too many bad steps. Stopping so it can restart from the last save.'); return 1
                opt.zero_grad(set_to_none=True); step += 1; seen += 1; now = time.time(); speed.append(now - tick); spent += min(now - tick, 60); tick = now
                if seen == warm: t_meas = now
                if a.speed_test and seen >= warm + a.speed_test:
                    r = dict(stage=a.stage, photos_per_second=round(a.speed_test * EFF / (now - t_meas), 1), micro=micro, peak_gb=round(torch.cuda.max_memory_reserved() / 1e9, 2) if dev == 'cuda' else None, gpu=gpu(), rest_per_step=round(rest, 3)); log('SPEED ' + json.dumps(r)); write_json(os.path.join(D, 'speed.json'), r); return 0
                if provisional and seen == warm + (150 if dev == 'cuda' else 3):     # now that the real speed is known, choose how many passes fit the time
                    v = 150 * EFF / (now - t_meas) if dev == 'cuda' else 3 * EFF / (now - t_meas); fit = int(a.hours * S['share'] * 3600 * .92 * v / N); E = max(3, min(S['epochs'], fit)); provisional = False; log(f'{a.stage}: {v:.0f} photos a second, so {E} passes, about {E * N / v / 3600:.1f} hours'); ckpt()
                if step % 25 == 0 or a.every:
                    sp = EFF * len(speed) / sum(speed); left = (E * N // EFF - step) * EFF / sp / 3600; status(f'{a.stage}: pass {step * EFF // N + 1} of {E}, step {step} of {E * N // EFF}, {sp:.0f} photos a second, about {left:.1f} hours left in this stage')
                    if step % 200 == 0: log(f'{a.stage} step {step}/{E * N // EFF} loss {np.mean(run):.3f} {sp:.0f} photos/s, {left:.1f} h left')
                if now - lastgpu > 10:                                  # stay cool by resting briefly after each step
                    lastgpu = now; g = gpu()
                    if g:
                        st = max(.02, float(np.median(list(speed)[-20:])) - rest); rest = min(2 * st, rest + .06 * st * (g['temp'] - 81)) if g['temp'] > 82 else max(0., rest - .04 * st) if g['temp'] < 79 else rest
                        if g['temp'] >= 88:
                            log(f"Card at {g['temp']:.0f} C. Pausing to cool.")
                            while g and g['temp'] > 72: time.sleep(10); g = gpu()
                            tick = time.time()
                if rest: time.sleep(rest)
                if os.path.exists(STOP): interrupted = True; break
                if now - last > a.save_minutes * 60 and not provisional: ckpt(); last = tick = time.time()
        except KeyboardInterrupt: interrupted = True
        del it
        if interrupted:
            if not a.speed_test: ckpt()
            log(f'{a.stage}: stopped on request. Progress is saved at step {step}.'); status(f'Stopped at {a.stage}, step {step}. Progress is saved.'); return 3
        if step * EFF % N == 0 and not a.speed_test:                    # a full pass is complete
            V = predict(ema.module, data['val'], S['size'], dev, micro * 2, a.workers); r, _, _ = score(V, data['val'], classes, 1.); hist.append(dict(epoch=step * EFF // N, loss=round(float(np.mean(run)), 4), first_guess=r['first_guess'], within_three=r['within_three'])); net.train(); ckpt(); last = tick = time.time()
            log(f"{a.stage}: pass {hist[-1]['epoch']} of {E} done, loss {hist[-1]['loss']}, tuning photos {r['first_guess']:.1%} first guess, {r['within_three']:.1%} within three")
    status(f'{a.stage}: testing'); V = predict(ema.module, data['val'], S['size'], dev, micro * 2, a.workers); t = fit_temperature(V, data['val']['y']); vr, cuts, _ = score(V, data['val'], classes, t)
    L = predict(ema.module, data['test'], S['size'], dev, micro * 2, a.workers); r, _, det = score(L, data['test'], classes, t, cuts)
    f = os.path.join(D, 'final.pt'); torch.save(dict(weights=ema.module.state_dict(), classes=classes, model=S['model'], size=S['size'], temperature=t, cutoffs=cuts), f + '.tmp'); retry(lambda: os.replace(f + '.tmp', f))
    with open(os.path.join(D, 'predictions.csv'), 'w', newline='', encoding='utf-8') as h:
        w = csv.writer(h); w.writerow(['pid', 'label', 'guess', 'confidence', 'right', 'within_three']); w.writerows(zip(data['test']['pid'], data['test']['label'], det['guess'], det['p'].round(4), det['ok'], det['within3']))
    write_json(done, dict(stage=a.stage, model=S['model'], size=S['size'], passes=E, training_hours=round(spent / 3600, 2), fish=len(classes) - 1, temperature=t, tuning=vr, test=r, history=hist, approvedForProduction=False)); log(f"{a.stage} FINISHED: test photos {r['first_guess']:.1%} first guess, {r['within_three']:.1%} within three")
    for p in (ck, ck + '.prev'):
        if os.path.exists(p): os.remove(p)
    return 0
if __name__ == '__main__': sys.exit(main())
