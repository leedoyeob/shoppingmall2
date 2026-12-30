"""KoELECTRA-small에 스타일·핏을 가르침 (CPU). 출력 12칸 = 스타일 7 + 핏 5
   python train.py --steps 20        걸리는 시간만 재기 (저장 안 함)
   python train.py                   학습 → models/v1 (검증 점수가 가장 좋은 때를 저장)"""
import argparse
import hashlib
import json
import random
import time

import torch
from sklearn.metrics import confusion_matrix, f1_score

from common import BASE, FITS, HERE, MAX_LEN, REVISION, STYLES, base, logits_of

a = argparse.ArgumentParser()
a.add_argument('--epochs', type=int, default=10)
a.add_argument('--lr', type=float, default=3e-4)
a.add_argument('--head-lr', type=float, default=1e-3)   # 새로 만든 끝부분은 더 빨리 배움
a.add_argument('--pool', default='mean', choices=['mean', 'cls'])
a.add_argument('--batch', type=int, default=16)
a.add_argument('--steps', type=int, default=0)
a.add_argument('--seed', type=int, default=1)
a.add_argument('--threads', type=int, default=3)   # 코어 4개 중 1개는 남겨 둠
a.add_argument('--out', default='v1')
a.add_argument('--train', default='train2.tsv')
a.add_argument('--valid', default='valid2.txt')
A = a.parse_args()

torch.manual_seed(A.seed)
rnd = random.Random(A.seed)
torch.set_num_threads(A.threads)
train_file, valid_file = HERE / 'data' / A.train, HERE / 'data' / A.valid
train = [l.split('\t') for l in train_file.read_text(encoding='utf-8').splitlines()]
train = [(t, STYLES.index(s), FITS.index(f)) for t, s, f in train]
valid = [[c.strip() for c in l.split('|')] for l in valid_file.read_text(encoding='utf-8').splitlines() if not l.startswith('#')]
valid = [(t, STYLES.index('모름' if not s or s.startswith('/') else s), FITS.index(f or '모름')) for t, f, s in valid]
vt, vs, vf = map(list, zip(*valid))

model, tok = base(A.pool)
opt = torch.optim.AdamW([{'params': model.encoder.parameters(), 'lr': A.lr}, {'params': model.head.parameters(), 'lr': A.head_lr}], weight_decay=0.01)
per_epoch = -(-len(train) // A.batch)
total = A.steps or per_epoch * A.epochs
sched = torch.optim.lr_scheduler.LambdaLR(opt, lambda s: min(1, (s + 1) / (total * 0.1)) * max(0.0, 1 - s / total))
loss_of = torch.nn.functional.cross_entropy


def check():
    s, f = logits_of(model, tok, vt)
    s, f = s.argmax(-1).tolist(), f.argmax(-1).tolist()
    both = sum(x == y and p == q for x, y, p, q in zip(s, vs, f, vf)) / len(vs)
    return both, f1_score(vs, s, average='macro'), f1_score(vf, f, average='macro'), s


out = HERE / 'models' / A.out
best, step, t0, log = -1.0, 0, time.time(), []
for epoch in range(1, 10_000):
    model.train()
    rnd.shuffle(train)
    run = 0.0
    for i in range(0, len(train), A.batch):
        part = train[i:i + A.batch]
        x = tok([p[0] for p in part], padding=True, truncation=True, max_length=MAX_LEN, return_tensors='pt')
        z = model(**x)
        loss = loss_of(z[:, :len(STYLES)], torch.tensor([p[1] for p in part])) + loss_of(z[:, len(STYLES):], torch.tensor([p[2] for p in part]))
        opt.zero_grad()
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        opt.step()
        sched.step()
        run += loss.item()
        step += 1
        if step == total:
            break
    if A.steps:
        sec = (time.time() - t0) / step
        print(f'{step}번에 {time.time() - t0:.0f}초 → 전체 {per_epoch * A.epochs}번은 약 {sec * per_epoch * A.epochs / 60:.1f}분')
        break
    both, sf, ff, pred = check()
    log.append({'epoch': epoch, 'loss': round(run / per_epoch, 3), 'both': round(both, 4), 'style_f1': round(sf, 4), 'fit_f1': round(ff, 4)})
    print(log[-1], f'{time.time() - t0:.0f}초', flush=True)
    # 전부 '모름'인 모델이 뽑히지 않게 라벨마다 똑같이 치는 점수(macro F1)로 고름
    if (sf + ff) / 2 > best:
        best, matrix = (sf + ff) / 2, confusion_matrix(vs, pred, labels=range(len(STYLES))).tolist()
        model.save(out, tok)
    if step == total:
        sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()[:16]
        (out / 'info.json').write_text(json.dumps({
            'base': BASE, 'revision': REVISION, 'styles': STYLES, 'fits': FITS, 'args': vars(A), 'train': [len(train), sha(train_file)],
            'valid': [len(valid), sha(valid_file)], 'minutes': round((time.time() - t0) / 60, 1), 'log': log, 'style_confusion': matrix}, ensure_ascii=False, indent=1), encoding='utf-8')
        print('혼동 행렬 (줄 = 정답, 칸 = 모델)', ' '.join(STYLES))
        for name, row in zip(STYLES, matrix):
            print(f'{name:5}', ' '.join(f'{v:4}' for v in row))
        break
