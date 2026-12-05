#!/usr/bin/env python3
"""Turns the real home gem render into every 8X app icon / splash / favicon.

  flutter test tool/tactile_icons/render_gem_test.dart      # -> build/icon-v15/gem-master.png
  python tool/tactile_icons/make_icons.py build/icon-v15/gem-master.png .

Writes over the Android (legacy, round, adaptive fg/mono/bg, splash), web,
iOS, macOS and Windows icon files under the repo root given as 2nd arg.
Needs Pillow + numpy. Background = TactilePalette.cream (#FFF3D6).
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw

BG = (0xFF, 0xF3, 0xD6)
BG_HEX = '#FFF3D6'
INK = (0x2A, 0x1B, 0x4D)
DPI = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

master = Image.open(sys.argv[1]).convert('RGBA')
root = sys.argv[2] if len(sys.argv) > 2 else '.'
gem = master.crop(master.getbbox())
A = np.array(gem)[..., 3] > 128
ys, xs = np.nonzero(A)
cx, cy = (gem.width - 1) / 2, (gem.height - 1) / 2
RMAX = float(np.max(np.hypot(xs - cx, ys - cy)))  # farthest opaque px from bbox centre


def put(img, rel):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p, optimize=True)


def write(rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, 'w', newline='\n') as f:
        f.write(text)


def gem_layer(size, rfrac=None, hfrac=None, art=None):
    """Transparent size x size layer, gem centred on its bbox centre.
    rfrac: farthest gem pixel stays within rfrac*size of centre (safe zones).
    hfrac: gem height = hfrac*size (legacy full icons)."""
    art = art or gem
    s = (rfrac * size / RMAX) if rfrac else (hfrac * size / gem.height)
    w, h = max(1, round(gem.width * s)), max(1, round(gem.height * s))
    g = art.resize((w, h), Image.LANCZOS)
    lay = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    lay.alpha_composite(g, ((size - w) // 2, (size - h) // 2))
    return lay


def mask(size, shape, inset=0.0):
    ss = 4 if size < 512 else 2
    m = Image.new('L', (size * ss, size * ss), 0)
    d = ImageDraw.Draw(m)
    i = inset * size * ss
    box = [i, i, size * ss - 1 - i, size * ss - 1 - i]
    if shape == 'circle':
        d.ellipse(box, fill=255)
    elif shape == 'round':
        d.rounded_rectangle(box, radius=0.2 * (box[2] - box[0]), fill=255)
    elif shape == 'squircle':
        n = 4.0
        pts = []
        c = (box[0] + box[2]) / 2
        r = (box[2] - box[0]) / 2
        for k in range(720):
            t = 2 * math.pi * k / 720
            x, y = math.cos(t), math.sin(t)
            pts.append((c + r * math.copysign(abs(x) ** (2 / n), x),
                        c + r * math.copysign(abs(y) ** (2 / n), y)))
        d.polygon(pts, fill=255)
    else:
        d.rectangle(box, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def icon(size, shape='square', rfrac=None, hfrac=None, inset=0.0, opaque=False):
    bg = Image.new('RGBA', (size, size), BG + (255,))
    bg.alpha_composite(gem_layer(size, rfrac, hfrac))
    if shape != 'square' or inset:
        bg.putalpha(mask(size, shape, inset))
    return bg.convert('RGB') if opaque else bg


# ---- silhouette for the Android 13 themed (monochrome) layer ---------------
cols = np.array([INK, (0xE8, 0xFF, 0xF9), (0x4A, 0xF5, 0xD8), (0xB8, 0xFF, 0xF0),
                 (0x32, 0xC4, 0xA8), (255, 255, 255)], dtype=float)
arr = np.array(gem).astype(float)
cls = np.argmin(((arr[..., None, :3] - cols[None, None]) ** 2).sum(-1), axis=-1)
solid = np.isin(cls, [0, 2, 4])  # ink outline/drop + left crown + pavilion; table/right crown/glint cut out
mono = np.zeros(arr.shape, dtype=np.uint8)
mono[..., :3] = 0
mono[..., 3] = (arr[..., 3] * solid).astype(np.uint8)
mono = Image.fromarray(mono, 'RGBA')

# ---- Android ---------------------------------------------------------------
RES = 'android/app/src/main/res'
SAFE = 0.30       # adaptive 108dp layer: gem radius <= 32.4dp (66dp safe circle = 33dp)
SPLASH = 0.31     # 288dp splash canvas: gem radius <= 89dp inside the 192dp circle (96dp)
for d, f in DPI.items():
    put(icon(round(48 * f), 'round', hfrac=0.66, inset=0.02), f'{RES}/mipmap-{d}/ic_launcher.png')
    put(icon(round(48 * f), 'circle', hfrac=0.58), f'{RES}/mipmap-{d}/ic_launcher_round.png')
    put(gem_layer(round(108 * f), rfrac=SAFE), f'{RES}/drawable-{d}/ic_launcher_foreground.png')
    put(gem_layer(round(108 * f), rfrac=SAFE, art=mono), f'{RES}/drawable-{d}/ic_launcher_monochrome.png')
    put(gem_layer(round(288 * f), rfrac=SPLASH), f'{RES}/drawable-{d}/splash_gem.png')

adaptive = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
'''
write(f'{RES}/mipmap-anydpi-v26/ic_launcher.xml', adaptive)
write(f'{RES}/mipmap-anydpi-v26/ic_launcher_round.xml', adaptive)
write(f'{RES}/values/ic_launcher_background.xml', f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{BG_HEX}</color>
</resources>
''')
launch = '''<?xml version="1.0" encoding="utf-8"?>
<!-- Pre-Android 12 launch screen: Tactile cream with the 8X gem centred. -->
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/ic_launcher_background" />
    <item>
        <bitmap
            android:gravity="center"
            android:src="@drawable/splash_gem" />
    </item>
</layer-list>
'''
write(f'{RES}/drawable/launch_background.xml', launch)
write(f'{RES}/drawable-v21/launch_background.xml', launch)
v31 = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Android 12+ system splash: cream background, the 8X gem centred inside the
         circle mask (gem sits in the central two thirds of the 288dp icon). -->
    <style name="LaunchTheme" parent="@android:style/Theme.%s.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/ic_launcher_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_gem</item>
    </style>
</resources>
'''
write(f'{RES}/values-v31/styles.xml', v31 % 'Light')
write(f'{RES}/values-night-v31/styles.xml', v31 % 'Black')

# ---- Web -------------------------------------------------------------------
put(gem_layer(32, hfrac=0.94), 'web/favicon.png')
put(icon(192, hfrac=0.64, opaque=True), 'web/icons/Icon-192.png')
put(icon(512, hfrac=0.64, opaque=True), 'web/icons/Icon-512.png')
put(icon(192, rfrac=0.34, opaque=True), 'web/icons/Icon-maskable-192.png')   # inside the 80% safe circle
put(icon(512, rfrac=0.34, opaque=True), 'web/icons/Icon-maskable-512.png')
mp = os.path.join(root, 'web/manifest.json')
if os.path.exists(mp):
    txt = open(mp, newline='').read()
    txt = txt.replace('"background_color": "#141414"', f'"background_color": "{BG_HEX}"')
    txt = txt.replace('"theme_color": "#141414"', f'"theme_color": "{BG_HEX}"')
    open(mp, 'w', newline='').write(txt)

# ---- iOS (opaque, system masks it) / macOS (rounded, transparent) / Windows --
IOS = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
MAC = 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
ios_names = {'1024.png': 1024, '114.png': 114, '120.png': 120, '180.png': 180, '29.png': 29, '40.png': 40,
             '57.png': 57, '58.png': 58, '60.png': 60, '80.png': 80, '87.png': 87,
             'Icon-App-1024x1024@1x.png': 1024, 'Icon-App-20x20@1x.png': 20, 'Icon-App-20x20@2x.png': 40,
             'Icon-App-20x20@3x.png': 60, 'Icon-App-29x29@1x.png': 29, 'Icon-App-29x29@2x.png': 58,
             'Icon-App-29x29@3x.png': 87, 'Icon-App-40x40@1x.png': 40, 'Icon-App-40x40@2x.png': 80,
             'Icon-App-40x40@3x.png': 120, 'Icon-App-60x60@2x.png': 120, 'Icon-App-60x60@3x.png': 180,
             'Icon-App-76x76@1x.png': 76, 'Icon-App-76x76@2x.png': 152, 'Icon-App-83.5x83.5@2x.png': 167}
for n, px in ios_names.items():
    put(icon(px, hfrac=0.62, opaque=True), f'{IOS}/{n}')
for px in (16, 32, 64, 128, 256, 512, 1024):
    put(icon(px, 'round', hfrac=0.56, inset=0.06), f'{MAC}/app_icon_{px}.png')
ico = icon(256, 'round', hfrac=0.66, inset=0.01)
p = os.path.join(root, 'windows/runner/resources/app_icon.ico')
os.makedirs(os.path.dirname(p), exist_ok=True)
ico.save(p, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print('ok; gem bbox', gem.size, 'RMAX', round(RMAX, 1))
