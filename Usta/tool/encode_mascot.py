"""Сжимает кадры маскота из Blender в анимированные WebP для приложения.

Запуск (из папки Usta):
    python3 tool/encode_mascot.py ~/Desktop/mascot_src/render

Два набора, у каждого своя общая рамка (чтобы персонаж не прыгал между клипами):
- правый край: все папки-клипы без «_bottom» и позы взгляда look_*.png. Правую сторону кадра
  не обрезаем — это край телефона;
- нижний край: папки «*_bottom». Не обрезаем низ кадра.
Кадры уменьшаются до 280 px по высоте (правый) или по ширине (нижний) и сохраняются
в assets/mascot/<имя>.webp. Ожидание — каждый второй кадр: дыхание медленное, а файл вдвое легче.
Нужен Pillow с поддержкой WebP.
"""

import os
import sys

from PIL import Image

SIZE = 280
FRAME_MS = 42  # 24 кадра в секунду
HALF_RATE = {'idle', 'idle_bottom'}

src = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else '~/Desktop/mascot_src/render')
out_dir = os.path.join(os.path.dirname(__file__), '..', 'assets', 'mascot')
os.makedirs(out_dir, exist_ok=True)


def load(path):
    return Image.open(path).convert('RGBA')


def union(box, im):
    b = im.split()[3].getbbox()
    if not b:
        return box
    return b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))


def save(name, ims, box, size, step=1):
    out = [im.crop(box).resize(size, Image.LANCZOS) for im in ims[::step]]
    path = os.path.join(out_dir, f'{name}.webp')
    if len(out) == 1:
        out[0].save(path, quality=80, method=6)
    else:
        out[0].save(path, save_all=True, append_images=out[1:], duration=FRAME_MS * step, loop=0,
                    quality=76, method=6, minimize_size=True)
    kb = os.path.getsize(path) // 1024
    print(f'{name}: {len(out)} кадр(ов), {kb} КБ')
    return kb


sets = {'right': {}, 'bottom': {}}
for d in sorted(os.listdir(src)):
    p = os.path.join(src, d)
    if os.path.isdir(p):
        names = sorted(f for f in os.listdir(p) if f.endswith('.png'))
        if names:
            sets['bottom' if d.endswith('_bottom') else 'right'][d] = [load(os.path.join(p, f)) for f in names]
    elif d.startswith('look_') and d.endswith('.png'):
        sets['right'][d[:-4]] = [load(p)]

total = 0
for side, clips in sets.items():
    if not clips:
        continue
    box = None
    for ims in clips.values():
        for im in ims:
            box = union(box, im)
    w0, h0 = next(iter(clips.values()))[0].size
    if side == 'right':
        box = (max(0, box[0] - 4), max(0, box[1] - 4), w0, min(h0, box[3] + 4))
        size = (round((box[2] - box[0]) * SIZE / (box[3] - box[1])), SIZE)
    else:
        box = (max(0, box[0] - 4), max(0, box[1] - 4), min(w0, box[2] + 4), h0)
        size = (SIZE, round((box[3] - box[1]) * SIZE / (box[2] - box[0])))
    print(f'— {side}: кадр {size[0]}×{size[1]}')
    for name, ims in clips.items():
        total += save(name, ims, box, size, 2 if name in HALF_RATE else 1)
print(f'Всего {total} КБ')
