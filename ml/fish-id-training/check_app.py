"""After training: scores the model the way the FinScout app would use it, on the tuning and test photos.
python check_app.py phone336      Writes runs/<stage>/app_check.json. Changes nothing else."""
import sys
from train import *

def app_rule(P, accept, margin, floor):
    """The app's own rule, without its extra look-alike check. 2 = names one fish, 1 = shows a shortlist, 0 = not recognised."""
    o = np.argsort(-P, 1); r = np.arange(len(P)); a, b = P[r, o[:, 0]], P[r, o[:, 1]]; rej = o[:, 0] == P.shape[1] - 1
    return np.where(rej | (a < floor), 0, np.where((a >= accept) & (a - b >= margin), 2, 1)), o[:, 0]

def main():
    stage = sys.argv[1] if len(sys.argv) > 1 else 'phone336'; D = os.path.join(sys.argv[2] if len(sys.argv) > 2 else RUNS, stage); dev = 'cuda' if torch.cuda.is_available() else 'cpu'
    z = torch.load(os.path.join(D, 'final.pt'), map_location='cpu', weights_only=False); n = z['size']; C = np.array(z['classes'], dtype=object); net = timm.create_model(z['model'], pretrained=False, num_classes=len(C), img_size=n); net.load_state_dict(z['weights']); net.to(dev).eval()
    data, classes = load_data(); assert classes == z['classes'], 'the photo list has changed since training'
    views = dict(whole_photo=T.Resize((n, n), interpolation=T.InterpolationMode.BICUBIC), centre_crop=T.Compose([T.Resize(n, interpolation=T.InterpolationMode.BICUBIC), T.CenterCrop(n)])); out = {}
    for name, v in views.items():
        P = {}
        for s in ('val', 'test'):
            ds = Photos(data[s]['pid'], np.zeros(len(data[s]['pid'])), n, False); ds.t = T.Compose([v, T.ToTensor(), T.Normalize(MEAN, STD)]); L = []
            with torch.no_grad():
                for x, _ in torch.utils.data.DataLoader(ds, 32, num_workers=min(8, os.cpu_count() // 2)):
                    with torch.autocast(dev, torch.bfloat16): L.append(net(x.to(dev)).float().cpu())
            P[s] = softmax(torch.cat(L).numpy() / z['temperature'])
        def tell(s, cut):
            k, g = app_rule(P[s], *cut); lab = data[s]['label']; fish = np.array([not l.startswith('__') for l in lab]); ok = C[g] == lab; F = P[s].copy(); F[:, -1] = 0; t = np.argsort(-F, 1)[:, :3]
            r = dict(first_guess=round(float((C[t[:, 0]] == lab)[fish].mean()), 4), within_three=round(float((C[t] == lab[:, None]).any(1)[fish].mean()), 4), fish_named=round(float((k[fish] == 2).mean()), 4), named_right=round(float(ok[fish & (k == 2)].mean()), 4) if (fish & (k == 2)).any() else None, fish_not_recognised=round(float((k[fish] == 0).mean()), 4))
            for q in ('__nonfish__', '__otherfish__'):
                if (lab == q).any(): r[q.strip('_') + '_named'] = round(float((k[lab == q] == 2).mean()), 4)
            return r, float((ok & (k == 2) & fish).sum() / max(1, (k == 2).sum())), int((k == 2).sum())
        cut = next(((round(float(a), 2), .15, .2) for a in np.arange(.2, 1, .01) if tell('val', (a, .15, .2))[2] >= 50 and tell('val', (a, .15, .2))[1] >= .95), None)    # the lowest cut-off that is right 95% of the time on tuning photos
        out[name] = dict(accept=cut and cut[0], minimumMargin=.15, reject=.2, tuning=tell('val', cut or (1.01, .15, .2))[0], test=tell('test', cut or (1.01, .15, .2))[0]); print(name, json.dumps(out[name]), flush=True)
    write_json(os.path.join(D, 'app_check.json'), out)
if __name__ == '__main__': main()
