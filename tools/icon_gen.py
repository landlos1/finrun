# -*- coding: utf-8 -*-
"""Пиксель-арт иконка «ФинБег»: человечек бежит за монеткой (64×64, без сглаживания)."""
from PIL import Image, ImageDraw, ImageFilter
import io, math, os, sys

N = 64
PAPER   = (0xF2, 0xE2, 0xBE)
RAY     = (0xF8, 0xE9, 0xC4)
GLOW    = (0xFF, 0xF3, 0xD7)
INK     = (0x1A, 0x14, 0x0C)
RED     = (0xD7, 0x26, 0x3D)
RED2    = (0xA8, 0x1B, 0x30)
WHITE   = (0xFF, 0xF8, 0xE6)
SKIN    = (0xFF, 0xDF, 0xA8)
SKIN2   = (0xE9, 0xBC, 0x7E)
GOLD    = (0xF0, 0xB4, 0x29)
GOLD2   = (0xC9, 0x8A, 0x0B)
GOLD3   = (0xFF, 0xDC, 0x6A)
BLUE    = (0x7F, 0xC8, 0xE8)
BLUSH   = (0xE8, 0x9A, 0x6E)
PANTS   = (0x2B, 0x25, 0x3A)
SHIRT   = RED


def mask_poly(points):
    m = Image.new('L', (N, N), 0)
    ImageDraw.Draw(m).polygon(points, fill=255)
    return m


def shift_mask(m, dx, dy):
    out = Image.new('L', (N, N), 0)
    out.paste(m, (dx, dy))
    return out


def make_bg(n=N, coin_center=(55, 14), sectors=16):
    im = Image.new('RGB', (n, n), PAPER)
    px = im.load()
    cx, cy = coin_center
    for y in range(n):
        for x in range(n):
            dx, dy = x - cx, y - cy
            dist = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)
            sector = int((ang + math.pi) / (2 * math.pi) * sectors) % 2
            if dist < 10:
                px[x, y] = GLOW
            elif sector == 0:
                px[x, y] = RAY
    return im


def draw_art(im):
    def P(x, y, c):
        if 0 <= x < N and 0 <= y < N:
            im.putpixel((x, y), c)
    def rect(x0, y0, x1, y1, c):
        for yy in range(y0, y1 + 1):
            for xx in range(x0, x1 + 1):
                P(xx, yy, c)
    def fill_white(mask):
        """Заливка маски светлым цветом с 1px чернильной обводкой."""
        big = mask.filter(ImageFilter.MaxFilter(3))
        im.paste(Image.new('RGB', (N, N), INK), (0, 0), big)
        im.paste(Image.new('RGB', (N, N), SKIN), (0, 0), mask)

    # ---------- земля: пунктирные штрихи (как в референсе) ----------
    for (a, b, yy) in [(4, 8, 59), (14, 18, 59), (24, 28, 60), (34, 38, 59), (44, 47, 59)]:
        for xx in range(a, b + 1):
            P(xx, yy, INK)

    # ---------- задняя рука (мах назад) ----------
    m = Image.new('L', (N, N), 0); d = ImageDraw.Draw(m)
    d.line([(28, 35), (21, 38)], fill=255, width=4)
    d.rectangle([17, 31, 21, 35], fill=255)     # кулак
    fill_white(m)
    d2 = Image.new('L', (N, N), 0)
    ImageDraw.Draw(d2).rectangle([17, 31, 21, 35], fill=255)
    im.paste(INK, (0, 0), d2.filter(ImageFilter.MinFilter(3)))  # кулак чёрный

    # ---------- задняя нога (назад) ----------
    m = Image.new('L', (N, N), 0); d = ImageDraw.Draw(m)
    d.line([(27, 47), (19, 48)], fill=255, width=5)   # бедро назад
    d.line([(19, 48), (18, 54)], fill=255, width=4)   # голень вниз
    fill_white(m)
    # задний кроссовок
    rect(10, 53, 20, 57, INK)
    rect(17, 54, 20, 54, SKIN)  # носок вверх
    for xx in range(11, 20): P(xx, 57, WHITE)

    # ---------- передняя нога ----------
    m = Image.new('L', (N, N), 0); d = ImageDraw.Draw(m)
    d.line([(33, 46), (39, 49)], fill=255, width=5)   # бедро вперёд
    d.line([(39, 49), (38, 55)], fill=255, width=4)   # голень вниз
    fill_white(m)
    # передний кроссовок
    rect(35, 53, 45, 57, INK)
    rect(42, 52, 45, 53, INK)     # носок
    for xx in range(36, 45): P(xx, 57, WHITE)
    P(42, 55, SKIN); P(43, 55, SKIN)

    # ---------- торс: футболка (с обводкой, наклон вперёд) ----------
    m = Image.new('L', (N, N), 0)
    ImageDraw.Draw(m).polygon([(26, 31), (38, 31), (38, 35), (37, 42), (25, 42), (25, 36)], fill=255)
    im.paste(Image.new('RGB', (N, N), INK), (0, 0), m.filter(ImageFilter.MaxFilter(3)))
    im.paste(Image.new('RGB', (N, N), SHIRT), (0, 0), m)

    # ---------- шорты ----------
    rect(24, 41, 36, 46, INK)

    # ---------- передняя рука (взмах вперёд) ----------
    m = Image.new('L', (N, N), 0); d = ImageDraw.Draw(m)
    d.line([(37, 34), (43, 38)], fill=255, width=4)
    d.line([(43, 38), (44, 33)], fill=255, width=4)
    d.rectangle([42, 29, 46, 33], fill=255)   # кулак
    fill_white(m)
    d2 = Image.new('L', (N, N), 0)
    ImageDraw.Draw(d2).rectangle([42, 29, 46, 33], fill=255)
    im.paste(INK, (0, 0), d2.filter(ImageFilter.MinFilter(3)))

    # ---------- голова ----------
    # лицо (светлое, с обводкой)
    m = Image.new('L', (N, N), 0); d = ImageDraw.Draw(m)
    d.rectangle([29, 20, 38, 30], fill=255)
    d.rectangle([38, 24, 40, 27], fill=255)   # нос
    fill_white(m)
    # волосы (чёрные, растрёпанные)
    for (x0, y0, x1, y1) in [(26, 18, 35, 22), (25, 20, 29, 28), (28, 22, 31, 24), (36, 18, 37, 21)]:
        rect(x0, y0, x1, y1, INK)
    for (x, y) in [(27, 16), (28, 17), (30, 17), (33, 16), (34, 17), (39, 19), (38, 18), (25, 18), (24, 21), (24, 24)]:
        P(x, y, INK)
    # глаз, бровь, рот
    rect(35, 24, 36, 25, INK)
    P(34, 22, INK); P(35, 22, INK); P(36, 22, INK)
    P(36, 29, INK); P(37, 29, INK)
    # шея
    rect(32, 30, 35, 31, SKIN)

    # ---------- монета (далеко впереди) ----------
    cxm, cym, rr = 55, 14, 7.2
    for y in range(cym - 9, cym + 10):
        for x in range(cxm - 9, cxm + 10):
            dist = math.hypot(x - cxm, y - cym)
            if dist <= rr:
                if dist > rr - 1.0:
                    P(x, y, INK)
                elif 4.7 < dist <= 5.7:
                    P(x, y, GOLD2)
                else:
                    P(x, y, GOLD)
    for (x, y) in [(50, 10), (51, 9)]:
        P(x, y, GOLD3)
    rub = ["XXXX.", "X...X", "X...X", "XXXX.", "XXXXX", "X....", "X...."]
    tx, ty = cxm - 2, cym - 4
    for j, row in enumerate(rub):
        for i, ch in enumerate(row):
            if ch == 'X':
                P(tx + i, ty + j, INK)
    for (x, y) in [(44, 4), (44, 5), (44, 6), (44, 7), (44, 8), (42, 6), (43, 6), (45, 6), (46, 6)]:
        P(x, y, WHITE)


def compose_legacy():
    im = make_bg()
    draw_art(im)
    return im


def compose_adaptive():
    bg = make_bg(108, coin_center=(55 + 22, 14 + 22))
    art = Image.new('RGB', (64, 64), PAPER)
    draw_art(art)
    bg64 = make_bg()
    fg = Image.new('RGBA', (108, 108), (0, 0, 0, 0))
    src, b, fgp = art.load(), bg64.load(), fg.load()
    for y in range(64):
        for x in range(64):
            if src[x, y] != b[x, y]:
                fgp[22 + x, 22 + y] = src[x, y] + (255,)
    return bg, fg


def export_all(root=r'D:\\dev\\finrun'):
    """Сохраняет иконку во все места: docs/design, release/ru_store, web, Android mipmaps."""
    docs = os.path.join(root, 'docs', 'design')
    os.makedirs(docs, exist_ok=True)
    legacy = compose_legacy()
    legacy.save(os.path.join(docs, 'icon_pixel_64.png'))
    master = legacy.resize((1024, 1024), Image.NEAREST).convert('RGB')
    master.save(os.path.join(docs, 'icon_master.png'))
    legacy.resize((512, 512), Image.NEAREST).convert('RGB').save(os.path.join(docs, 'icon_512.png'))
    bg, fg = compose_adaptive()
    bg.save(os.path.join(docs, 'icon_bg.png'))
    fg.save(os.path.join(docs, 'icon_fg.png'))
    comp = Image.alpha_composite(bg.convert('RGBA'), fg).convert('RGB')

    def save(im, path, size, method=Image.LANCZOS):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.resize((size, size), method).save(path, optimize=True)

    # RuStore 512×512 (мастер ×8, пиксель-в-пиксель)
    save(master, os.path.join(root, 'release', 'ru_store', 'icon_512.png'), 512, Image.NEAREST)
    # Web (manifest + favicon): any — полный квадрат, maskable — с полями адаптивной раскладки
    web = os.path.join(root, 'app', 'web')
    save(master, os.path.join(web, 'icons', 'Icon-192.png'), 192, Image.NEAREST)
    save(master, os.path.join(web, 'icons', 'Icon-512.png'), 512, Image.NEAREST)
    save(comp, os.path.join(web, 'icons', 'Icon-maskable-192.png'), 192, Image.LANCZOS)
    save(comp, os.path.join(web, 'icons', 'Icon-maskable-512.png'), 512, Image.LANCZOS)
    save(legacy, os.path.join(web, 'favicon.png'), 64, Image.NEAREST)
    # Android: legacy ic_launcher (48dp) + adaptive слои (108dp) для 5 плотностей
    res = os.path.join(root, 'app', 'android', 'app', 'src', 'main', 'res')
    dens = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}
    for name, k in dens.items():
        d = os.path.join(res, 'mipmap-' + name)
        save(master, os.path.join(d, 'ic_launcher.png'), int(48 * k), Image.LANCZOS)
        fsz = int(round(108 * k))
        method = Image.NEAREST if float(k).is_integer() else Image.LANCZOS
        save(fg, os.path.join(d, 'ic_launcher_foreground.png'), fsz, method)
        save(bg, os.path.join(d, 'ic_launcher_background.png'), fsz, method)
    d26 = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(d26, exist_ok=True)
    with io.open(os.path.join(d26, 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as f:
        f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
    print('icon: exported to docs/design, release/ru_store, app/web, android mipmaps')


if __name__ == '__main__':
    export_all(sys.argv[1] if len(sys.argv) > 1 else r'D:\\dev\\finrun')
