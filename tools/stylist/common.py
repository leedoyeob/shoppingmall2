"""학습·예측이 같이 쓰는 것: 라벨 순서, 모델 위치와 버전, 모델 모양"""
from pathlib import Path

import torch
from transformers import AutoModel, AutoTokenizer

HERE = Path(__file__).parent
STYLES = ['모름', '미니멀', '캐주얼', '포멀', '스트릿', '빈티지', '스포티']
FITS = ['모름', '슬림', '레귤러', '오버', '와이드']
# KoELECTRA-small-v3 (Apache-2.0, https://github.com/monologg/KoELECTRA). 버전을 고정해 늘 같은 모델을 받음
BASE = 'monologg/koelectra-small-v3-discriminator'
REVISION = '7488f8db0f208beff4a1f3f9bb3ed04650a89ed7'
CACHE = HERE / 'models' / 'base'
MAX_LEN = 48


class Net(torch.nn.Module):
    """KoELECTRA → 문장 요약 → 12칸 (스타일 7 + 핏 5).
    pool=mean: 모든 글자 조각의 평균. 첫 칸([CLS])은 바탕 모델에서 어느 문장이나 거의 같음(95~99%).
    같은 조건 2번 반복 비교: 스타일 F1 첫 칸 0.21 · 평균 0.26 (2026-12-24)"""

    def __init__(self, encoder, pool='mean'):
        super().__init__()
        self.encoder, self.pool = encoder, pool
        self.drop = torch.nn.Dropout(0.1)
        self.head = torch.nn.Linear(encoder.config.hidden_size, len(STYLES) + len(FITS))

    def forward(self, input_ids, attention_mask, token_type_ids=None):
        h = self.encoder(input_ids=input_ids, attention_mask=attention_mask).last_hidden_state
        if self.pool == 'cls':
            v = h[:, 0]
        else:
            m = attention_mask.unsqueeze(-1).to(h.dtype)
            v = (h * m).sum(1) / m.sum(1)
        return self.head(self.drop(v))

    def save(self, folder, tok):
        folder.mkdir(parents=True, exist_ok=True)
        self.encoder.save_pretrained(folder)
        tok.save_pretrained(folder)
        # 저장만 함. 숫자(state_dict)와 글자(pool)만 담고, 읽을 때는 아래 load가 weights_only=True로 엶
        # nosemgrep: trailofbits.python.pickles-in-pytorch.pickles-in-pytorch
        torch.save({'pool': self.pool, 'head': self.head.state_dict()}, folder / 'head.pt')


def base(pool):
    a = dict(revision=REVISION, cache_dir=CACHE)
    return Net(AutoModel.from_pretrained(BASE, **a), pool), AutoTokenizer.from_pretrained(BASE, **a)


def load(folder):
    # weights_only=True: 파일 안의 코드를 실행하지 않음 (악성 모델 파일이어도 숫자·글자만 읽음). 이 옵션을 빼면 안 됨
    # nosemgrep: trailofbits.python.pickles-in-pytorch.pickles-in-pytorch
    h = torch.load(Path(folder) / 'head.pt', weights_only=True)
    net = Net(AutoModel.from_pretrained(folder), h['pool'])
    net.head.load_state_dict(h['head'])
    return net.eval(), AutoTokenizer.from_pretrained(folder)


def batches(tok, texts, size):
    for i in range(0, len(texts), size):
        yield i, tok(texts[i:i + size], padding=True, truncation=True, max_length=MAX_LEN, return_tensors='pt')


def logits_of(model, tok, texts, size=32):
    model.eval()
    with torch.inference_mode():
        out = torch.cat([model(**b) for _, b in batches(tok, texts, size)])
    return out[:, :len(STYLES)], out[:, len(STYLES):]
