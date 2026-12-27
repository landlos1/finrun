# -*- coding: utf-8 -*-
"""Иконка «ФинБег» из иллюстрации docs/design/icon_source.jpg (2000×2000).

Раскладывает иконку во все места:
  docs/design/icon_master.png (1024), icon_512.png, icon_bg.png / icon_fg.png (слои adaptive 108);
  release/ru_store/icon_512.png (RuStore);
  app/web/icons/Icon-192.png, Icon-512.png, Icon-maskable-192.png, Icon-maskable-512.png, favicon.png;
  Android: mipmap-*/ic_launcher.png (legacy 48dp) + ic_launcher_foreground/background.png (adaptive 108dp).

Запуск: python -X utf8 tools/icon_gen.py
"""
from PIL import Image
import numpy as np
import os, sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else r'D:\dev\finrun'
SRC = os.path.join(ROOT, 'docs', 'design', 'icon_source.jpg')
DESIGN = os.path.join(ROOT, 'docs', 'design')

# Adaptive-иконка: иллюстрация 68×68 в центре слоя 108×108 (видимая область 72×72 = 18..90).
# Углы иллюстрации (68/√2 = 48 > 36) срезаются круглыми масками — потому фон продолжаем
# растяжением крайних пикселей (edge padding), чтобы срез выглядел бесшовно.
FG_SIZE = 68
FG_PAD = (108 - FG_SIZE) // 2  # 20


def load_source():
    return Image.open(SRC).convert('RGB')


def make_layers(src):
    art = src.resize((FG_SIZE, FG_SIZE), Image.LANCZOS)
    fg = Image.new('RGBA', (108, 108), (0, 0, 0, 0))
    fg.paste(art, (FG_PAD, FG_PAD))
    a = np.asarray(art)
    b = np.pad(a, ((FG_PAD, FG_PAD), (FG_PAD, FG_PAD), (0, 0)), mode='edge')
    bg = Image.fromarray(b, 'RGB')
    return bg, fg


def export_all(root=ROOT):
    src = load_source()
    os.makedirs(DESIGN, exist_ok=True)
    master = src.resize((1024, 1024), Image.LANCZOS)
    master.save(os.path.join(DESIGN, 'icon_master.png'), optimize=True)
    src.resize((512, 512), Image.LANCZOS).save(os.path.join(DESIGN, 'icon_512.png'), optimize=True)
    ico = src.resize((256, 256), Image.LANCZOS)
    ico.save(os.path.join(DESIGN, 'icon_master.ico'), sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    bg, fg = make_layers(src)
    bg.save(os.path.join(DESIGN, 'icon_bg.png'), optimize=True)
    fg.save(os.path.join(DESIGN, 'icon_fg.png'), optimize=True)
    comp = Image.alpha_composite(bg.convert('RGBA'), fg).convert('RGB')
    vis = comp.crop((18, 18, 90, 90))  # видимая область 72×72 для maskable

    def save(im, path, size, method=Image.LANCZOS):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.resize((size, size), method).save(path, optimize=True)
        return os.path.getsize(path)

    # RuStore 512×512
    save(src, os.path.join(root, 'release', 'ru_store', 'icon_512.png'), 512)
    # Web
    web = os.path.join(root, 'app', 'web')
    save(master, os.path.join(web, 'icons', 'Icon-192.png'), 192)
    save(master, os.path.join(web, 'icons', 'Icon-512.png'), 512)
    save(vis, os.path.join(web, 'icons', 'Icon-maskable-192.png'), 192)
    save(vis, os.path.join(web, 'icons', 'Icon-maskable-512.png'), 512)
    save(master, os.path.join(web, 'favicon.png'), 64)
    # Android
    res = os.path.join(root, 'app', 'android', 'app', 'src', 'main', 'res')
    dens = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}
    for name, k in dens.items():
        d = os.path.join(res, 'mipmap-' + name)
        os.makedirs(d, exist_ok=True)
        save(src, os.path.join(d, 'ic_launcher.png'), int(48 * k))
        sz = int(round(108 * k))
        save(fg, os.path.join(d, 'ic_launcher_foreground.png'), sz)
        save(bg, os.path.join(d, 'ic_launcher_background.png'), sz)
    d26 = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(d26, exist_ok=True)
    with open(os.path.join(d26, 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as f:
        f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
    print('icon: exported (source %s -> docs/design, release/ru_store, app/web, android mipmaps)' % (src.size,))


if __name__ == '__main__':
    export_all()
