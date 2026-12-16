#!/usr/bin/env python3
"""Compare captures, calibrating on independent same-app repeat runs."""
import csv
import fnmatch
import hashlib
import json
import math
import re
import statistics
import subprocess
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
BUILD = Path.home() / 'Documents/GitHub/tmp/rn-build'
SHOTS = BUILD / 'shots/e2e'
REPEATS = BUILD / 'repeat'
sys.path.insert(0, str(BUILD / 'e2e'))
from elements import hierarchy, match_elements, norm  # noqa: E402
from layoutdiff import masked as masked_digits, match as match_text  # noqa: E402

MASKS = json.loads((BUILD / 'e2e/noise-masks.json').read_text())
STATUS = 54
WIDTH = 402
MIN_BASELINE = 20
OCR_CACHE = HERE / 'ocr-cache'
OCR_TEXT = {}


def prepare_ocr(paths):
    OCR_CACHE.mkdir(exist_ok=True)
    hashes = {}
    for path in sorted(set(paths)):
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        hashes[path] = digest
    missing = {}
    for path, digest in hashes.items():
        if not (OCR_CACHE / (digest + '.json')).exists():
            missing.setdefault(digest, path)
    entries = list(missing.items())
    batches = [entries[i:i+50] for i in range(0, len(entries), 50)]

    def extract(batch):
        proc = subprocess.run([str(BUILD/'e2e/ocr'), *(str(path) for _, path in batch)],
                              capture_output=True, text=True, timeout=900, check=True)
        found = {item['file']: item['items'] for item in map(json.loads, proc.stdout.splitlines())}
        for digest, path in batch:
            if str(path) not in found:
                raise ValueError(f'OCR produced no result for {path}: {proc.stderr}')
            (OCR_CACHE / (digest+'.json')).write_text(json.dumps(found[str(path)], ensure_ascii=False))

    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = [pool.submit(extract, batch) for batch in batches]
        for future in as_completed(futures):
            future.result()
    for path, digest in hashes.items():
        OCR_TEXT[path] = json.loads((OCR_CACHE / (digest+'.json')).read_text())


def text_key(text):
    text = norm(text)
    text = re.sub(r'\b0x[0-9a-f]{4,}\b', '<address>', text)
    text = re.sub(r'\b[0-9a-f]{4,}…[0-9a-f]{3,}\b', '<address>', text)
    text = re.sub(r'\b\d{1,2}:\d{2}(?::\d{2})?\s*(?:am|pm)?\b', '<time>', text)
    return re.sub(r'#+(?:[.,]#+)*', '#', masked_digits(text))


def visible(nodes, size):
    width, height = size[0] / 3, size[1] / 3
    result = []
    for node in nodes:
        x, y, w, h = node['box']
        if x >= width or x + w <= 0 or y >= height or y + h <= STATUS:
            continue
        n = dict(node)
        n['box'] = (x * WIDTH / width, y, w * WIDTH / width, h)
        result.append(n)
    return result


def texts(path):
    return Counter(text_key(n['t']) for n in OCR_TEXT[path]
                   if n['t'].strip() and n['y'] >= STATUS and n['c'] >= .5)


def ocr_boxes(path, size):
    scale = WIDTH / (size[0] / 3)
    return [{'t': text_key(n['t']), 'x': n['x'] * scale, 'y': n['y'],
             'w': n['w'] * scale, 'h': n['h']} for n in OCR_TEXT[path]
            if n['t'].strip() and n['y'] >= STATUS and n['c'] >= .5]


def text_agreement(r, p):
    common = sum((r & p).values())
    return (common / sum(p.values()) if p else (1.0 if not r else 0.0),
            common / sum(r.values()) if r else (1.0 if not p else 0.0))


def differences(c):
    return '; '.join(f'{s} ×{n}' if n != 1 else s for s, n in sorted(c.items()))


def live_price(node):
    t = norm(node['text'])
    _, _, w, h = node['box']
    return bool(re.search(r'[$€£¥]|\b(?:usd|eth|btc)\b|%', t) and re.search(r'\d', t) and w <= 360 and h <= 70)


def image_similarity(rp, pp, rn, port, key):
    with Image.open(rp) as src:
        a = src.convert('L')
    with Image.open(pp) as src:
        b = src.convert('L')
    dims = (201, max(1, round(min(a.height, b.height) / 6)))
    a = a.resize((dims[0], max(1, round(a.height / 6))), Image.Resampling.LANCZOS).crop((0, 0, *dims))
    b = b.resize((dims[0], max(1, round(b.height / 6))), Image.Resampling.LANCZOS).crop((0, 0, *dims))
    mask = Image.new('L', dims, 255)
    draw = ImageDraw.Draw(mask)
    draw.rectangle((0, 0, dims[0], math.ceil(STATUS / 2)), fill=0)
    for rule in MASKS:
        if fnmatch.fnmatch('e2e/' + key, rule['glob']):
            for x, y, w, h in rule['rects']:
                draw.rectangle((x / 2, y / 2, (x + w) / 2, (y + h) / 2), fill=0)
    for n in rn + port:
        if live_price(n):
            x, y, w, h = n['box']
            draw.rectangle(((x-2)/2, (y-2)/2, (x+w+2)/2, (y+h+2)/2), fill=0)
    aa, bb, valid = np.asarray(a, dtype=float), np.asarray(b, dtype=float), np.asarray(mask) != 0
    scores, weights = [], []
    for y in range(0, dims[1], 8):
        for x in range(0, dims[0], 8):
            v = valid[y:y+8, x:x+8]
            if not v.any():
                continue
            u, w = aa[y:y+8, x:x+8][v], bb[y:y+8, x:x+8][v]
            mu, mv = u.mean(), w.mean()
            du, dv = u-mu, w-mv
            scores.append(((2*mu*mv+6.5025)*(2*(du*dv).mean()+58.5225)) /
                          ((mu*mu+mv*mv+6.5025)*((du*du).mean()+(dv*dv).mean()+58.5225)))
            weights.append(len(u))
    if not weights:
        raise ValueError(f'{key}: mask covers image')
    return float(np.average(scores, weights=weights))


def display_path(path):
    try:
        return '~/' + Path(path).relative_to(Path.home()).as_posix()
    except ValueError:
        return str(path)


def compare(rp, pp, key):
    with Image.open(rp) as image:
        rs = image.size
    with Image.open(pp) as image:
        ps = image.size
    r, p = visible(hierarchy(rp), rs), visible(hierarchy(pp), ps)
    rt, pt = texts(rp), texts(pp)
    precision, recall = text_agreement(rt, pt)
    ocr_matches, _, _ = match_text(ocr_boxes(rp, rs), ocr_boxes(pp, ps))
    ocr_detail = []
    for a, b in ocr_matches:
        dx, dy = abs(a['x']-b['x']), abs(a['y']-b['y'])
        ocr_detail.append((max(dx, dy), f"{a['t']} ⇄ {b['t']}: (Δx={dx:.1f}, Δy={dy:.1f})"))
    ocr_detail.sort(reverse=True)
    # Role-only matching confuses unrelated anonymous containers. Match IDs or text only.
    matches = [(a, b, why) for a, b, why in match_elements(r, p) if a and b and why in ('id', 'text')]
    ds = [[abs(a['box'][i]-b['box'][i]) for a, b, _ in matches] for i in range(4)]
    detail = []
    for a, b, why in matches:
        d = [abs(a['box'][i]-b['box'][i]) for i in range(4)]
        detail.append((max(d), f"{a['text'] or a['id']} [{why}]: ({', '.join(f'{v:.1f}' for v in d)})"))
    detail.sort(reverse=True)
    row = dict(checkpoint=key, rn_path=display_path(rp), port_path=display_path(pp), rn_width_pt=rs[0]/3,
               port_width_pt=ps[0]/3, capture_gap_hours=abs(rp.stat().st_mtime-pp.stat().st_mtime)/3600,
               text_precision=precision, text_recall=recall, rn_only_text=differences(rt-pt),
               port_only_text=differences(pt-rt), matched_elements=len(matches),
               image_ssim=image_similarity(rp, pp, r, p, key),
               largest_element_deltas='; '.join(d[1] for d in detail[:10]))
    row['matched_ocr'] = len(ocr_matches)
    row['largest_ocr_deltas'] = '; '.join(item[1] for item in ocr_detail[:10])
    for axis in ('x', 'y'):
        delta = [abs(a[axis]-b[axis]) for a, b in ocr_matches]
        row['ocr_median_d'+axis] = statistics.median(delta) if delta else None
        row['ocr_max_d'+axis] = max(delta) if delta else None
    for i, name in enumerate('xywh'):
        row['median_d'+name] = statistics.median(ds[i]) if matches else None
        row['max_d'+name] = max(ds[i]) if matches else None
    row['suspected_different_screen'] = min(precision, recall) < .30 and sum(rt.values()) >= 3 and sum(pt.values()) >= 3
    return row


def repeat_pairs(side):
    root = REPEATS / side
    if not root.exists():
        return
    for first in sorted(root.rglob('run1')):
        second = first.parent / 'run2'
        if not second.is_dir():
            continue
        flow = first.parent.relative_to(root)
        for a in sorted(first.rglob('*.png')):
            rel = a.relative_to(first)
            b = second / rel
            if b.exists() and a.with_suffix('.hierarchy.json').exists() and b.with_suffix('.hierarchy.json').exists():
                yield a, b, (flow / rel).as_posix()


def clean(s):
    return str(s).replace('|', '\\|').replace('\n', ' ')


def main():
    allowed = {}
    for line in (HERE / 'allowlist.txt').read_text().splitlines():
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        key, sep, reason = line.partition('\t')
        if not sep or not reason.strip() or key in allowed:
            raise ValueError('allowlist requires unique exact checkpoint<TAB>reason entries')
        allowed[key] = reason.strip()
    left = {p.relative_to(SHOTS / 'rn') for p in (SHOTS / 'rn').rglob('*.png')}
    right = {p.relative_to(SHOTS / 'port') for p in (SHOTS / 'port').rglob('*.png')}
    pairs = sorted(left & right)
    if not pairs:
        raise ValueError('no paired screenshots found')
    unknown = set(allowed) - {x.as_posix() for x in pairs}
    if unknown:
        raise ValueError(f'allowlisted checkpoint not found: {sorted(unknown)}')
    repeats = {side: list(repeat_pairs(side)) for side in ('rn', 'port')}
    paths = [SHOTS/side/rel for rel in pairs for side in ('rn', 'port')]
    paths.extend(path for entries in repeats.values() for a, b, _ in entries for path in (a, b))
    prepare_ocr(paths)
    baseline = []
    for side in ('rn', 'port'):
        for a, b, key in repeats[side]:
            row = compare(a, b, key)
            row['app'] = side
            row['eligible'] = (row['rn_width_pt'] == row['port_width_pt'] and not row['suspected_different_screen'] and row['matched_ocr'] > 0)
            baseline.append(row)
    eligible = [r for r in baseline if r['eligible']]
    counts = Counter(r['app'] for r in eligible)
    coverage = {side: dict(Counter(str(Path(r['checkpoint']).parent) for r in eligible if r['app'] == side))
                for side in ('rn', 'port')}
    calibrated = all(counts[s] >= MIN_BASELINE for s in ('rn', 'port'))
    metrics = ['image_ssim', 'text_precision', 'text_recall', 'ocr_median_dx', 'ocr_median_dy', 'ocr_max_dx', 'ocr_max_dy']
    thresholds = {}
    if calibrated:
        # Combine each app conservatively, not by pooling a sample-size imbalance.
        for metric in metrics:
            q = 5 if metric in ('image_ssim', 'text_precision', 'text_recall') else 95
            vals = [float(np.percentile([r[metric] for r in eligible if r['app'] == side], q)) for side in ('rn', 'port')]
            thresholds[metric] = max(0, min(vals) - (.02 if metric == 'image_ssim' else .03)) if q == 5 else max(vals) + 2.0
    (HERE / 'calibration.json').write_text(json.dumps({'repeat_root': display_path(REPEATS), 'eligible_counts': counts,
        'flow_coverage': coverage, 'min_per_app': MIN_BASELINE, 'calibrated': calibrated, 'thresholds': thresholds}, indent=2) + '\n')
    if baseline:
        with (HERE / 'baseline.csv').open('w', newline='') as f:
            writer = csv.DictWriter(f, fieldnames=list(baseline[0])); writer.writeheader(); writer.writerows(baseline)
    rows = []
    for rel in pairs:
        key = rel.as_posix()
        row = compare(SHOTS/'rn'/rel, SHOTS/'port'/rel, key)
        row['fresh_same_width'] = row['capture_gap_hours'] <= 24 and row['rn_width_pt'] == row['port_width_pt']
        row['allowlist_reason'] = allowed.get(key, '')
        fails = []
        if calibrated:
            for metric in ('image_ssim', 'text_precision', 'text_recall'):
                if row[metric] < thresholds[metric]: fails.append(metric)
            if not row['matched_ocr']:
                fails.append('no_ocr_geometry_matches')
            else:
                fails.extend(m for m in metrics if m.startswith('ocr_') and row[m] > thresholds[m])
        row['failures'] = ','.join(fails)
        rows.append(row)
    with (HERE / 'matrix.csv').open('w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0])); writer.writeheader(); writer.writerows(rows)
    gated = [r for r in rows if r['fresh_same_width']]
    fails = [r for r in gated if r['failures'] and not r['allowlist_reason']]
    def rank(r):
        return (len(r['failures'].split(',')), 1-r['image_ssim'],
                1-min(r['text_precision'], r['text_recall']))
    ranked = sorted((r for r in gated if r['failures'] and not r['suspected_different_screen']), key=rank, reverse=True)[:30]
    out = ['# Empirical capture parity', '',
           f"{len(rows)} pairs; {len(gated)} fresh, same-width: {len(gated)-len(fails)} pass or allowlisted, {len(fails)} unallowlisted failures; {len(rows)-len(gated)} stale or different-width pairs excluded; {sum(r['fresh_same_width'] and r['suspected_different_screen'] for r in rows)} fresh pairs have possible screen divergence and remain gated.",
           f"{len(left-right)} RN-only and {len(right-left)} port-only captures are not paired.", '',
           f"Baseline: RN {counts['rn']} and port {counts['port']} eligible independent repeat pairs; minimum {MIN_BASELINE} per app. Calibrated: {calibrated}.",
           f"Thresholds: per-app p95 OCR geometry + 2pt, or p5 OCR text / SSIM minus 0.03 / 0.02, taking the more permissive app: `{json.dumps(thresholds, sort_keys=True)}`", '',
           'Visible text uses Vision OCR at confidence ≥ 0.5; results can contain OCR errors or miss text. Numbers, prices, timestamps and addresses are normalized before multiset comparison.',
           'Possible screen divergence uses a conservative OCR-overlap heuristic and is not proof of automation failure. Other results may still be data, state, capture, or accessibility differences and require screenshot review.', '',
           f"## Top 30 fresh same-width candidate differences ({len(fails)} unallowlisted failing checkpoints)", '']
    if not calibrated:
        out += ['Calibration unavailable; no threshold-based ranking or gate is valid. Collect independent same-app PNG + hierarchy repeats for Home, Discover, SwapTransaction and Settings.', '']
    for i, r in enumerate(ranked, 1):
        out += [f"### {i}. {clean(r['checkpoint'])}", f"Failures: {r['failures']}; SSIM {r['image_ssim']:.3f}; matched OCR strings {r['matched_ocr']}.",
                f"- RN screenshot: `{r['rn_path']}`", f"- Port screenshot: `{r['port_path']}`",
                f"- RN-only OCR strings: {clean(r['rn_only_text']) or 'none'}",
                f"- Port-only OCR strings: {clean(r['port_only_text']) or 'none'}",
                f"- Largest matched OCR position deltas: {clean(r['largest_ocr_deltas']) or 'none'}", '']
    out += ['## Excluded stale or different-width pairs', '',
            'See `matrix.csv` rows where `fresh_same_width` is false; timestamps and widths are included there.', '',
            '## Potential different screens', '',
            'See `matrix.csv` rows where `suspected_different_screen` is true. These are not automatically allowlisted.', '']
    (HERE / 'REPORT.md').write_text('\n'.join(out), encoding='utf-8')
    print(f'{len(rows)} pairs; {len(gated)} gated candidates; baseline RN={counts["rn"]}, port={counts["port"]}; {len(fails)} unallowlisted failures')
    return 1 if not calibrated or fails else 0


if __name__ == '__main__':
    sys.exit(main())
