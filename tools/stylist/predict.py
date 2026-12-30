"""문장 파일 → 모델 답 (문장은 화면에 안 보임). score.mjs --모델 이 읽음
   python predict.py data/valid.txt models/v1 data/valid.pred.tsv"""
import sys
import time
from pathlib import Path

from common import FITS, STYLES, load, logits_of

src, model_dir, dst = map(Path, sys.argv[1:4])
lines = [l.strip() for l in src.read_text(encoding='utf-8-sig').splitlines()]
texts = [l.split('|')[0].strip() for l in lines if l and not l.startswith('#')]
model, tok = load(model_dir)
logits_of(model, tok, texts[:1])
t = time.time()
s, f = logits_of(model, tok, texts, size=1)
ms = (time.time() - t) * 1000 / len(texts)
(sp, si), (fp, fi) = s.softmax(-1).max(-1), f.softmax(-1).max(-1)
dst.write_text(''.join(f'{STYLES[a]}\t{p:.4f}\t{FITS[b]}\t{q:.4f}\n' for a, p, b, q in zip(si.tolist(), sp.tolist(), fi.tolist(), fp.tolist())), encoding='utf-8')
print(f'{len(texts)}문장, 한 문장 {ms:.0f}ms')
