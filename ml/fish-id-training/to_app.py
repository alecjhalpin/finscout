"""Turns a finished stage into what the FinScout app loads: a Core ML model and classifier-manifest.json.
Run after training, on Linux or macOS (Core ML tools do not run on Windows): python to_app.py final.pt species.json out_folder app_check.json
Needs: torch 2.7.1, timm 1.0.32, coremltools 9.0 (newer torch versions no longer have the export step it uses).
app_check.json comes from check_app.py; without it the model can only offer shortlists, never one clear answer. The manifest always says approvedForProduction false; only a person may change that."""
import sys, os, json, hashlib, numpy as np, torch, timm, coremltools as ct
MEAN, STD = (0.485, 0.456, 0.406), (0.229, 0.224, 0.225)

class ForApp(torch.nn.Module):
    """Takes RGB scaled 0-1. The app does no colour scaling and no temperature step of its own, so both happen in here."""
    def __init__(s, net, t):
        super().__init__(); s.net = net; s.t = float(t); s.register_buffer('m', torch.tensor(MEAN).view(1, 3, 1, 1)); s.register_buffer('d', torch.tensor(STD).view(1, 3, 1, 1))
    def forward(s, x): return torch.softmax(s.net((x - s.m) / s.d) / s.t, 1)

def labels(classes, taxa):
    by = {t['scientificName']: t for t in taxa}; out = []
    for i, c in enumerate(classes):
        if c == '__reject__': out.append(dict(index=i, name='Not a supported fish', taxonID=None, isReject=True)); continue
        t = by.get(c) or next((t for t in taxa if c in t['synonyms']), None)
        if not t: raise SystemExit(f'{c} is not in the app species list')
        out.append(dict(index=i, name=t['commonNames'][0], taxonID=t['id'], isReject=False))
    ids = [l['taxonID'] for l in out if l['taxonID']]; assert len(ids) == len(set(ids)); return out

def main(src, species, out, check=None):
    timm.layers.set_fused_attn(False); z = torch.load(src, map_location='cpu', weights_only=False); n = z['size']; L = labels(z['classes'], json.load(open(species, encoding='utf-8'))['taxa'])
    net = timm.create_model(z['model'], pretrained=False, num_classes=len(L), img_size=n); net.load_state_dict(z['weights']); w = ForApp(net.eval(), z['temperature']).eval(); x = torch.rand(1, 3, n, n)
    with torch.no_grad(): tr = torch.jit.trace(w, x); print('trace difference', float((tr(x) - w(x)).abs().max()))
    m = ct.convert(tr, inputs=[ct.ImageType(name='image', shape=(1, 3, n, n), scale=1 / 255., color_layout=ct.colorlayout.RGB)], outputs=[ct.TensorType(name='scores')], convert_to='mlprogram', minimum_deployment_target=ct.target.iOS17, compute_precision=ct.precision.FLOAT16)
    os.makedirs(out, exist_ok=True); f = os.path.join(out, 'FishClassifier.mlpackage'); m.save(f)
    h = hashlib.sha256()
    for d, _, q in sorted(os.walk(f)):
        for p in sorted(q): h.update(open(os.path.join(d, p), 'rb').read())
    c = json.load(open(check))['centre_crop'] if check else {}      # the app takes the middle square of the photo
    json.dump(dict(schemaVersion=1, modelID='finscout-fish-dinov2', version='0.1.0-research', file='FishClassifier.mlpackage', sha256=h.hexdigest(), format='coreml', inputWidth=n, inputHeight=n, labels=L,
        calibration=dict(status='uncalibrated', method='temperature scaling, already inside the model', temperature=z['temperature']), thresholds=dict(accept=c.get('accept') or 1.01, minimumMargin=c.get('minimumMargin', .15), reject=c.get('reject', .2)),
        licence='DINOv2 base weights Apache 2.0; photos CC0, CC BY and public domain', provenance='Fine-tuned on iNaturalist open data', geographicScope='us-ga', approvedForProduction=False), open(os.path.join(out, 'classifier-manifest.json'), 'w'), indent=1)
    print('saved', out, len(L), 'labels', round(sum(os.path.getsize(os.path.join(d, p)) for d, _, q in os.walk(f) for p in q) / 1e6, 1), 'MB')
if __name__ == '__main__': main(*sys.argv[1:5])
