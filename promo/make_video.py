"""渲染“同传翻译”宣传片（竖屏 1080x1920，30fps，约 44 秒）。

用法: python make_video.py <ffmpeg路径> <输出mp4> [--preview t1,t2,...]
素材: ../test_promo/frames/*.png（flutter test test_promo --update-goldens 生成）
      ../test_shots/shots/final_neon.png（App 图标）
"""
import math
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FRAMES = os.path.join(ROOT, 'test_promo', 'frames')
ICON = os.path.join(ROOT, 'test_shots', 'shots', 'final_mint.png')
MUSIC = os.path.join(HERE, 'music.wav')

W, H, FPS, DUR = 1080, 1920, 30, 44.0

F_BOLD = r'C:\Windows\Fonts\msyhbd.ttc'
F_REG = r'C:\Windows\Fonts\msyh.ttc'
F_THAI = r'C:\Windows\Fonts\tahomabd.ttf'
F_KR = r'C:\Windows\Fonts\malgunbd.ttf'
F_JP = r'C:\Windows\Fonts\YuGothB.ttc'
F_LAT = r'C:\Windows\Fonts\segoeuib.ttf'

GRAD = [(0.0, (34, 211, 238)), (0.45, (167, 139, 250)), (1.0, (244, 114, 182))]


# ------------------------------------------------------------ 工具
def clamp01(x):
    return 0.0 if x < 0 else 1.0 if x > 1 else x


def prog(t, a, b):
    return clamp01((t - a) / (b - a))


def ease_out(x):
    return 1 - (1 - x) ** 3


def ease_in(x):
    return x ** 3


def ease_io(x):
    return 4 * x ** 3 if x < 0.5 else 1 - (-2 * x + 2) ** 3 / 2


def ease_back(x):
    c1, c3 = 1.70158, 2.70158
    return 1 + c3 * (x - 1) ** 3 + c1 * (x - 1) ** 2


_font_cache = {}


def font(path, size):
    k = (path, size)
    if k not in _font_cache:
        _font_cache[k] = ImageFont.truetype(path, size)
    return _font_cache[k]


def grad_img(w, h, stops=GRAD, angle=0):
    y, x = np.mgrid[0:h, 0:w]
    a = math.radians(angle)
    t = x * math.cos(a) + y * math.sin(a)
    t = (t - t.min()) / max(1e-6, (t.max() - t.min()))
    pos = [p for p, _ in stops]
    out = np.zeros((h, w, 4), np.uint8)
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, [c[ch] for _, c in stops])
    out[..., 3] = 255
    return Image.fromarray(out, 'RGBA')


_txt_cache = {}


def text(s, path, size, fill=(255, 255, 255), gradient=False, glow=0, shadow=True):
    """预渲染一段文字（居中锚点由调用方处理），返回 RGBA。"""
    k = (s, path, size, fill, gradient, glow, shadow)
    if k in _txt_cache:
        return _txt_cache[k]
    f = font(path, size)
    l, t, r, b = f.getbbox(s)
    pad = max(20, glow * 3)
    w, h = r - l + pad * 2, b - t + pad * 2
    mask = Image.new('L', (w, h), 0)
    ImageDraw.Draw(mask).text((pad - l, pad - t), s, font=f, fill=255)
    if gradient:
        body = grad_img(w, h, angle=0)
    else:
        body = Image.new('RGBA', (w, h), fill + (255,))
    body.putalpha(mask)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    if shadow:
        sh = Image.new('RGBA', (w, h), (0, 0, 0, 0))
        sh.putalpha(mask.point(lambda v: v * 110 // 255))
        out.alpha_composite(sh.filter(ImageFilter.GaussianBlur(8)), (0, 0))
    if glow:
        g = grad_img(w, h) if gradient else Image.new('RGBA', (w, h), (167, 139, 250, 255))
        g.putalpha(mask)
        g = g.filter(ImageFilter.GaussianBlur(glow))
        g.putalpha(g.getchannel('A').point(lambda v: int(v * 0.55)))
        out.alpha_composite(g)
    out.alpha_composite(body)
    _txt_cache[k] = out
    return out


def with_alpha(img, a):
    if a >= 0.999:
        return img
    im = img.copy()
    im.putalpha(im.getchannel('A').point(lambda v: int(v * a)))
    return im


def put(canvas, img, cx, cy, alpha=1.0, scale=1.0):
    if alpha <= 0.003:
        return
    if abs(scale - 1) > 0.002:
        w, h = img.size
        img = img.resize((max(1, int(w * scale)), max(1, int(h * scale))), Image.BILINEAR)
    img = with_alpha(img, alpha)
    w, h = img.size
    x, y = int(cx - w / 2), int(cy - h / 2)
    canvas.alpha_composite(img, (x, y)) if x >= 0 and y >= 0 and x + w <= W and y + h <= H \
        else _safe_composite(canvas, img, x, y)


def _safe_composite(canvas, img, x, y):
    w, h = img.size
    sx0, sy0 = max(0, -x), max(0, -y)
    dx0, dy0 = max(0, x), max(0, y)
    sx1, sy1 = min(w, W - x), min(h, H - y)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    canvas.alpha_composite(img.crop((sx0, sy0, sx1, sy1)), (dx0, dy0))


def pill(label, size=40, bg=(255, 255, 255, 38), border=(255, 255, 255, 90),
         path=F_BOLD, fg=(255, 255, 255), padx=34, pady=18, dot=None):
    f = font(path, size)
    l, t, r, b = f.getbbox(label)
    tw, th = r - l, b - t
    extra = 34 if dot else 0
    w, h = tw + padx * 2 + extra, th + pady * 2
    im = Image.new('RGBA', (w + 4, h + 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([2, 2, w + 1, h + 1], radius=h // 2, fill=bg, outline=border, width=2)
    x = 2 + padx
    if dot:
        d.ellipse([x, 2 + h / 2 - 9, x + 18, 2 + h / 2 + 9], fill=dot)
        x += extra
    d.text((x - l, 2 + pady - t), label, font=f, fill=fg)
    return im


# ------------------------------------------------------------ 背景
BG_W, BG_H = 270, 480
_yy, _xx = np.mgrid[0:BG_H, 0:BG_W]
STARS = np.random.default_rng(3).random((70, 4))


def background(t):
    base = np.zeros((BG_H, BG_W, 3))
    v = _yy / BG_H
    base[..., 0] = 7 + 12 * v
    base[..., 1] = 8 + 4 * v
    base[..., 2] = 24 + 22 * v
    blobs = [
        ((124, 58, 237), 0.30 + 0.12 * math.sin(t * 0.35), 0.25 + 0.06 * math.cos(t * 0.3), 0.42, 0.55),
        ((6, 182, 212), 0.75 + 0.10 * math.cos(t * 0.28), 0.42 + 0.08 * math.sin(t * 0.33), 0.38, 0.40),
        ((236, 72, 153), 0.45 + 0.14 * math.sin(t * 0.22 + 1), 0.80 + 0.05 * math.cos(t * 0.4), 0.40, 0.38),
        ((59, 130, 246), 0.15 + 0.06 * math.cos(t * 0.5), 0.65 + 0.07 * math.sin(t * 0.26), 0.30, 0.30),
    ]
    for col, cx, cy, r, k in blobs:
        d2 = ((_xx / BG_W - cx) ** 2) * (BG_W / BG_H) ** 2 + (_yy / BG_H - cy) ** 2
        g = np.exp(-d2 / (2 * (r * 0.45) ** 2)) * k
        for ch in range(3):
            base[..., ch] += col[ch] * g
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), 'RGB').resize((W, H), Image.BILINEAR)
    img = img.convert('RGBA')
    d = ImageDraw.Draw(img)
    for sx, sy, sp, ph in STARS:
        y = (sy * H - t * (20 + 50 * sp)) % H
        x = sx * W + 8 * math.sin(t * 0.7 + ph * 6)
        a = int(90 + 120 * (0.5 + 0.5 * math.sin(t * 2 + ph * 10)))
        r = 1.2 + 2.2 * sp
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, a))
    return img


# ------------------------------------------------------------ 手机外壳
def make_phone(name, width=600, dark=False):
    shot = Image.open(os.path.join(FRAMES, name + '.png')).convert('RGBA')
    bez = 16
    sw = width - bez * 2
    sh = int(shot.height * sw / shot.width)
    status_h = 46
    screen = Image.new('RGBA', (sw, sh + status_h), (24, 24, 30, 255) if dark else (245, 246, 251, 255))
    screen.alpha_composite(shot.resize((sw, sh), Image.LANCZOS), (0, status_h))
    d = ImageDraw.Draw(screen)
    fg = (240, 240, 245) if dark else (20, 20, 30)
    d.text((34, 10), '9:41', font=font(F_BOLD, 24), fill=fg)
    bx = sw - 70
    d.rounded_rectangle([bx, 16, bx + 40, 34], radius=5, outline=fg, width=2)
    d.rectangle([bx + 4, 20, bx + 30, 30], fill=fg)
    for i in range(4):
        d.rectangle([bx - 46 + i * 8, 30 - i * 4, bx - 41 + i * 8, 34], fill=fg)
    d.ellipse([sw / 2 - 13, 10, sw / 2 + 13, 36], fill=(8, 8, 12))
    sw2, sh2 = screen.size
    m = Image.new('L', (sw2, sh2), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, sw2 - 1, sh2 - 1], radius=58, fill=255)
    screen.putalpha(m)

    pw, ph = sw2 + bez * 2, sh2 + bez * 2
    pad = 70
    out = Image.new('RGBA', (pw + pad * 2, ph + pad * 2), (0, 0, 0, 0))
    shadow = Image.new('RGBA', out.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([pad + 10, pad + 30, pad + pw - 10, pad + ph + 10],
                                             radius=74, fill=(0, 0, 0, 170))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(30)))
    body = Image.new('RGBA', out.size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.rounded_rectangle([pad, pad, pad + pw - 1, pad + ph - 1], radius=74, fill=(16, 16, 24, 255))
    bd.rounded_rectangle([pad + 2, pad + 2, pad + pw - 3, pad + ph - 3], radius=72,
                         outline=(120, 110, 170, 255), width=3)
    out.alpha_composite(body)
    out.alpha_composite(screen, (pad + bez, pad + bez))
    meta = dict(pad=pad, bez=bez, status_h=status_h, scale=sw / shot.width, sw=sw)
    return out, meta


# ------------------------------------------------------------ 公共元素
def header(canvas, t, t0, num, title, sub, out_t):
    a_in = ease_out(prog(t, t0, t0 + 0.5))
    a_out = 1 - prog(t, out_t - 0.35, out_t)
    a = a_in * a_out
    if a <= 0:
        return
    dy = (1 - a_in) * 40
    put(canvas, pill(num, 34, bg=(167, 139, 250, 70), border=(196, 181, 253, 160), padx=22, pady=8),
        W / 2, 150 + dy, a)
    put(canvas, text(title, F_BOLD, 92, gradient=True, glow=14), W / 2, 262 + dy, a)
    a2 = ease_out(prog(t, t0 + 0.25, t0 + 0.75)) * a_out
    put(canvas, text(sub, F_REG, 44, fill=(226, 232, 240)), W / 2, 368 + (1 - a2) * 30, a2)


def chips(canvas, t, t0, items, out_t):
    """左右交替飘出的功能标签: items=[(label, x, y)]"""
    for i, (label, x, y) in enumerate(items):
        s = t0 + i * 0.35
        a = ease_out(prog(t, s, s + 0.45)) * (1 - prog(t, out_t - 0.35, out_t))
        if a <= 0:
            continue
        dx = (1 - a) * (-80 if x < W / 2 else 80)
        bob = 6 * math.sin((t - s) * 2.2 + i)
        im = pill(label, 38, bg=(15, 12, 40, 210), border=(167, 139, 250, 200),
                  dot=[(34, 211, 238), (167, 139, 250), (244, 114, 182)][i % 3])
        put(canvas, im, x + dx, y + bob, a)


def soundbars(canvas, t, cy, a, n=34, width=820, maxh=90):
    if a <= 0:
        return
    lay = Image.new('RGBA', (W, maxh * 2 + 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    step = width / n
    x0 = (W - width) / 2
    for i in range(n):
        env = math.sin(math.pi * (i + 0.5) / n)
        h = maxh * env * (0.25 + 0.75 * abs(math.sin(t * 7 + i * 0.7) * math.cos(t * 3.1 + i * 0.33)))
        x = x0 + i * step + step / 2
        k = i / (n - 1)
        col = tuple(int(np.interp(k, [p for p, _ in GRAD], [c[j] for _, c in GRAD])) for j in range(3))
        d.rounded_rectangle([x - 6, maxh + 20 - h, x + 6, maxh + 20 + h], radius=6, fill=col + (255,))
    glowl = lay.filter(ImageFilter.GaussianBlur(10))
    put(canvas, glowl, W / 2, cy, a)
    put(canvas, lay, W / 2, cy, a)


# ------------------------------------------------------------ 场景
class Assets:
    pass


def load_assets():
    A = Assets()
    icon = Image.open(ICON).convert('RGBA')
    A.icon = icon.resize((420, 420), Image.LANCZOS)
    halo = Image.new('RGBA', (900, 900), (0, 0, 0, 0))
    ImageDraw.Draw(halo).ellipse([200, 200, 700, 700], fill=(45, 212, 191, 200))
    A.halo = halo.filter(ImageFilter.GaussianBlur(90))
    A.p_listen, A.m_listen = make_phone('conv_listen')
    A.p_full, _ = make_phone('conv_full')
    A.p_text, _ = make_phone('text_result')
    A.p_photo, A.m_photo = make_phone('photo_result')
    A.p_price, _ = make_phone('pricing', width=560)
    A.greets = [
        ('你好', F_BOLD), ('สวัสดี', F_THAI), ('Hello', F_LAT), ('こんにちは', F_JP),
        ('안녕하세요', F_KR), ('Bonjour', F_LAT), ('Xin chào', F_LAT), ('Hola', F_LAT),
        ('Привет', F_LAT), ('Ciao', F_LAT), ('Hallo', F_LAT), ('Olá', F_LAT),
    ]
    langs = ('中文 英语 泰语 日语 韩语 越南语 印度尼西亚语 马来语 菲律宾语 俄语 法语 德语 西班牙语 '
             '葡萄牙语 意大利语 阿拉伯语 土耳其语 印地语 乌尔都语 波斯语 希伯来语 荷兰语 波兰语 捷克语 '
             '瑞典语 丹麦语 挪威语 芬兰语 冰岛语 粤语 希腊语 乌克兰语 孟加拉语 罗马尼亚语 匈牙利语 '
             '保加利亚语 克罗地亚语 斯洛伐克语 哈萨克语 爪哇语 斯瓦希里语 加泰罗尼亚语').split()
    A.rows = []
    for r in range(4):
        items = langs[r::4]
        ims = [pill(s, 40, bg=(255, 255, 255, 30), border=(255, 255, 255, 70),
                    dot=[(34, 211, 238), (167, 139, 250), (244, 114, 182), (96, 165, 250)][r])
               for s in items]
        tw = sum(i.width + 24 for i in ims)
        strip = Image.new('RGBA', (tw * 2, max(i.height for i in ims)), (0, 0, 0, 0))
        x = 0
        for _ in range(2):
            for im in ims:
                strip.alpha_composite(im, (x, 0))
                x += im.width + 24
        A.rows.append((strip, tw))
    return A


def scene_intro(c, t, A):
    if t >= 4.3:
        return
    out = 1 - ease_in(prog(t, 3.7, 4.2))
    s_in = ease_back(prog(t, 0.2, 1.1))
    pulse = 1 + 0.06 * math.sin(t * 3)
    put(c, A.halo, W / 2, 720, clamp01(prog(t, 0.2, 1.0)) * out * 0.9, pulse * (0.6 + 0.4 * s_in))
    put(c, A.icon, W / 2, 720, clamp01(prog(t, 0.2, 0.7)) * out, (0.55 + 0.45 * s_in) * (1 + 0.15 * (1 - out)))
    a1 = ease_out(prog(t, 1.1, 1.7)) * out
    put(c, text('同传翻译', F_BOLD, 136, glow=18), W / 2, 1100 + (1 - a1) * 50, a1)
    a2 = ease_out(prog(t, 1.6, 2.2)) * out
    put(c, text('开口即译  ·  跨越 60 种语言', F_BOLD, 56, gradient=True, glow=10), W / 2, 1230 + (1 - a2) * 40, a2)
    a3 = ease_out(prog(t, 2.2, 2.8)) * out
    put(c, text('实时语音同传  |  打字翻译  |  拍照翻译', F_REG, 38, fill=(203, 213, 225)), W / 2, 1330, a3)


GREET_POS = [(200, 330), (820, 280), (540, 190), (250, 560), (850, 520), (170, 1420),
             (880, 1380), (540, 1600), (300, 1720), (800, 1730), (290, 1290), (720, 1270)]


def scene_hook(c, t, A):
    if not 4.1 <= t < 8.5:
        return
    out = 1 - prog(t, 8.0, 8.4)
    for i, ((s, fp), (x, y)) in enumerate(zip(A.greets, GREET_POS)):
        st = 4.3 + i * 0.12
        a = ease_back(prog(t, st, st + 0.5))
        if a <= 0:
            continue
        im = pill(s, 46, path=fp, bg=(255, 255, 255, 34), border=(255, 255, 255, 110))
        fy = 14 * math.sin(t * 1.4 + i)
        put(c, im, x, y + fy - (t - 4.3) * 12, clamp01(a) * out, 0.6 + 0.4 * a)
    a1 = ease_out(prog(t, 4.6, 5.1)) * out
    put(c, text('出国旅行 · 商务洽谈 · 跨国交友', F_BOLD, 54, fill=(226, 232, 240)), W / 2, 790 + (1 - a1) * 30, a1)
    a2 = ease_back(prog(t, 5.0, 5.6))
    put(c, text('语言不通？', F_BOLD, 156, gradient=True, glow=20), W / 2, 960, clamp01(a2) * out, 0.7 + 0.3 * a2)
    a3 = ease_out(prog(t, 6.4, 6.9)) * out
    put(c, text('一个 App，全部搞定', F_BOLD, 64), W / 2, 1140 + (1 - a3) * 30, a3)


def phone_motion(t, t0, out_t, from_dir='bottom', to_dir='left'):
    p_in = ease_out(prog(t, t0, t0 + 0.75))
    p_out = ease_in(prog(t, out_t - 0.45, out_t))
    dx = dy = 0.0
    if from_dir == 'bottom':
        dy += (1 - p_in) * 1100
    elif from_dir == 'right':
        dx += (1 - p_in) * 1000
    elif from_dir == 'left':
        dx -= (1 - p_in) * 1000
    if to_dir == 'left':
        dx -= p_out * 1100
    elif to_dir == 'bottom':
        dy += p_out * 1100
    float_y = 10 * math.sin(t * 1.3)
    return dx, dy + float_y, clamp01(p_in * 3) * (1 - p_out * 0.3)


def scene_live(c, t, A):
    t0, t1 = 8.4, 16.4
    if not t0 - 0.05 <= t < t1 + 0.05:
        return
    header(c, t, t0 + 0.1, '01', '实时语音同传', '面对面说话，说完自动翻译并朗读', t1)
    dx, dy, a = phone_motion(t, t0 + 0.3, t1, 'bottom', 'left')
    cx, cy = W / 2 + dx, 1170 + dy
    put(c, A.p_listen, cx, cy, a)
    k = ease_io(prog(t, 12.0, 12.6))
    if k > 0:
        put(c, A.p_full, cx, cy, a * k)
    sb = prog(t, 9.0, 9.5) * (1 - prog(t, 11.8, 12.3))
    soundbars(c, t, 1800 + dy, sb)
    chips(c, t, 12.8, [('低延迟实时同传', 250, 640), ('自动朗读译文', 840, 980), ('专有词表更准确', 240, 1420)], t1)


def scene_text(c, t, A):
    t0, t1 = 16.4, 22.4
    if not t0 - 0.05 <= t < t1 + 0.05:
        return
    header(c, t, t0 + 0.1, '02', '打字翻译', '聊天消息、长文本，粘贴即译', t1)
    dx, dy, a = phone_motion(t, t0 + 0.2, t1, 'right', 'left')
    put(c, A.p_text, W / 2 + dx, 1170 + dy, a)
    chips(c, t, t0 + 1.2, [('自动识别语言', 250, 700), ('一键朗读 / 复制', 830, 1080), ('翻译记录随时查', 250, 1500)], t1)


def scene_photo(c, t, A):
    t0, t1 = 22.4, 28.6
    if not t0 - 0.05 <= t < t1 + 0.05:
        return
    header(c, t, t0 + 0.1, '03', '拍照翻译', '菜单、路牌、说明书，拍一下就懂', t1)
    dx, dy, a = phone_motion(t, t0 + 0.2, t1, 'right', 'bottom')
    cx, cy = W / 2 + dx, 1170 + dy
    put(c, A.p_photo, cx, cy, a)
    # 扫描线：照片区域（截图坐标 y≈158..815）
    m = A.m_photo
    ph = A.p_photo
    top = cy - ph.height / 2 + m['pad'] + m['bez'] + m['status_h']
    left = cx - ph.width / 2 + m['pad'] + m['bez']
    y0, y1 = top + 158 * m['scale'], top + 815 * m['scale']
    for st in (t0 + 1.0, t0 + 2.4):
        k = prog(t, st, st + 1.1)
        if 0 < k < 1:
            y = y0 + (y1 - y0) * ease_io(k)
            lay = Image.new('RGBA', (int(m['sw']) - 40, 60), (0, 0, 0, 0))
            d = ImageDraw.Draw(lay)
            d.rectangle([0, 24, lay.width, 36], fill=(34, 211, 238, 255))
            g = lay.filter(ImageFilter.GaussianBlur(10))
            put(c, g, left + m['sw'] / 2, y, 1.0)
            put(c, g, left + m['sw'] / 2, y, 1.0)
            put(c, lay, left + m['sw'] / 2, y, 0.9)
    chips(c, t, t0 + 1.4, [('自动识别图中文字', 260, 640), ('原文译文对照', 840, 1150), ('拍照或相册都行', 250, 1560)], t1)


def scene_langs(c, t, A):
    t0, t1 = 28.6, 34.0
    if not t0 - 0.05 <= t < t1 + 0.05:
        return
    out = 1 - prog(t, t1 - 0.4, t1)
    n = int(round(60 * ease_out(prog(t, t0 + 0.2, t0 + 1.4))))
    a = ease_out(prog(t, t0 + 0.1, t0 + 0.5)) * out
    put(c, text(str(n), F_LAT, 300, gradient=True, glow=24), W / 2, 500, a)
    a2 = ease_out(prog(t, t0 + 0.6, t0 + 1.1)) * out
    put(c, text('种语言 自由互译', F_BOLD, 84, glow=10), W / 2, 740 + (1 - a2) * 30, a2)
    for r, (strip, tw) in enumerate(A.rows):
        st = t0 + 0.8 + r * 0.15
        ar = ease_out(prog(t, st, st + 0.5)) * out
        if ar <= 0:
            continue
        speed = 110 + 25 * r
        off = ((t - t0) * speed) % tw
        x = -off if r % 2 == 0 else -(tw - off)
        y = 940 + r * 120
        crop_x = int(-x)
        piece = strip.crop((crop_x, 0, crop_x + W, strip.height))
        put(c, piece, W / 2, y, ar)
    a3 = ease_out(prog(t, t0 + 1.6, t0 + 2.1)) * out
    put(c, text('其中 29 种支持语音朗读', F_BOLD, 50, gradient=True), W / 2, 1520, a3)
    a4 = ease_out(prog(t, t0 + 2.0, t0 + 2.5)) * out
    put(c, text('语言选好自动记住，下次打开直接用', F_REG, 40, fill=(203, 213, 225)), W / 2, 1610, a4)


def scene_free(c, t, A):
    t0, t1 = 34.0, 39.6
    if not t0 - 0.05 <= t < t1 + 0.05:
        return
    out = 1 - prog(t, t1 - 0.4, t1)
    a = ease_out(prog(t, t0 + 0.1, t0 + 0.6)) * out
    put(c, text('完全免费', F_BOLD, 120, gradient=True, glow=18), W / 2, 210 + (1 - a) * 40, a)
    a0 = ease_out(prog(t, t0 + 0.35, t0 + 0.85)) * out
    put(c, text('接入你自己的大模型 API，按量付费更省钱', F_REG, 42, fill=(226, 232, 240)), W / 2, 330, a0)
    cards = [('无广告 · 不收集数据', 290, 455), ('支持 9 家主流大模型', 790, 455),
             ('智谱等免费模型可用', 290, 575), ('Key 只保存在本机', 790, 575)]
    for i, (s, x, y) in enumerate(cards):
        st = t0 + 0.6 + i * 0.15
        k = ease_back(prog(t, st, st + 0.5))
        if k <= 0:
            continue
        im = pill(s, 38, bg=(15, 12, 40, 215), border=(167, 139, 250, 210),
                  dot=[(34, 211, 238), (167, 139, 250), (244, 114, 182), (96, 165, 250)][i], padx=26)
        put(c, im, x, y, clamp01(k) * out, 0.8 + 0.2 * k)
    p_in = ease_out(prog(t, t0 + 0.5, t0 + 1.3))
    put(c, A.p_price, W / 2, 1400 + (1 - p_in) * 900 + 8 * math.sin(t * 1.3), clamp01(p_in * 3) * out)


def scene_outro(c, t, A):
    t0 = 39.6
    if t < t0 - 0.05:
        return
    fade = 1 - prog(t, 43.2, 44.0)
    s = ease_back(prog(t, t0 + 0.1, t0 + 0.9))
    put(c, A.halo, W / 2, 680, clamp01(prog(t, t0, t0 + 0.8)) * fade * 0.9, 0.8 + 0.06 * math.sin(t * 3))
    put(c, A.icon, W / 2, 680, clamp01(prog(t, t0 + 0.1, t0 + 0.5)) * fade, 0.5 + 0.35 * s)
    a1 = ease_out(prog(t, t0 + 0.6, t0 + 1.1)) * fade
    put(c, text('同传翻译', F_BOLD, 128, glow=18), W / 2, 1000 + (1 - a1) * 40, a1)
    a2 = ease_out(prog(t, t0 + 1.0, t0 + 1.5)) * fade
    put(c, text('开口即译，沟通无界', F_BOLD, 62, gradient=True, glow=10), W / 2, 1130 + (1 - a2) * 30, a2)
    a3 = ease_back(prog(t, t0 + 1.5, t0 + 2.0))
    put(c, pill('安卓版  ·  免费使用', 44, bg=(139, 92, 246, 200), border=(196, 181, 253, 255), padx=46, pady=22),
        W / 2, 1300, clamp01(a3) * fade, 0.8 + 0.2 * a3)


SCENES = [scene_intro, scene_hook, scene_live, scene_text, scene_photo, scene_langs, scene_free, scene_outro]


def render(t, A):
    c = background(t)
    for s in SCENES:
        s(c, t, A)
    # 开头/结尾黑场
    k = min(prog(t, 0, 0.35), 1 - prog(t, 43.4, 44.0))
    if k < 1:
        black = Image.new('RGBA', (W, H), (0, 0, 0, int(255 * (1 - k))))
        c.alpha_composite(black)
    return c.convert('RGB')


def main():
    ffmpeg, out = sys.argv[1], sys.argv[2]
    A = load_assets()
    if len(sys.argv) > 3 and sys.argv[3] == '--preview':
        ts = [float(x) for x in sys.argv[4].split(',')]
        thumbs = [render(t, A).resize((360, 640), Image.LANCZOS) for t in ts]
        cols = 4
        rows = (len(thumbs) + cols - 1) // cols
        sheet = Image.new('RGB', (cols * 370 + 10, rows * 650 + 10), 'white')
        for i, im in enumerate(thumbs):
            sheet.paste(im, (10 + (i % cols) * 370, 10 + (i // cols) * 650))
        sheet.save(out)
        return
    cmd = [ffmpeg, '-y', '-loglevel', 'error',
           '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
           '-i', MUSIC,
           '-c:v', 'libx264', '-preset', 'medium', '-crf', '18', '-pix_fmt', 'yuv420p',
           '-c:a', 'aac', '-b:a', '192k', '-shortest', '-movflags', '+faststart', out]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    total = int(DUR * FPS)
    for i in range(total):
        p.stdin.write(render(i / FPS, A).tobytes())
        if i % 60 == 0:
            print(f'{i}/{total}', flush=True)
    p.stdin.close()
    p.wait()
    print('done', out, p.returncode)


if __name__ == '__main__':
    main()
