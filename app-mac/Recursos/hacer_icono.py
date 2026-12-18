"""Dibuja el ícono de Laser Cure (1024x1024) sin recursos externos."""
import math, sys
from PIL import Image, ImageDraw, ImageFilter
S = 1024
img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
# fondo: cuadrado redondeado con degradé oscuro
bg = Image.new('RGBA', (S, S))
d = ImageDraw.Draw(bg)
for y in range(S):
    t = y / S
    d.line([(0, y), (S, y)], fill=(int(28 + 20 * t), int(24 + 10 * t), int(46 + 30 * t), 255))
m = Image.new('L', (S, S), 0); ImageDraw.Draw(m).rounded_rectangle([90, 90, S - 90, S - 90], 190, fill=255)
img.paste(bg, (0, 0), m)
d = ImageDraw.Draw(img)
cx, cy, R = S / 2, S / 2, 300
# anillo de lente
d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=(210, 214, 230, 255), width=26)
d.ellipse([cx - R + 50, cy - R + 50, cx + R - 50, cy + R - 50], fill=(18, 20, 34, 255))
# hojas del diafragma
for k in range(6):
    a = math.radians(k * 60 + 15)
    x1, y1 = cx + 230 * math.cos(a), cy + 230 * math.sin(a)
    a2 = a + math.radians(95)
    x2, y2 = cx + 110 * math.cos(a2), cy + 110 * math.sin(a2)
    d.line([(x1, y1), (x2, y2)], fill=(70, 76, 110, 255), width=12)
# línea punteada de manchas: rosas a la izquierda, se "curan" hacia la derecha
glow = Image.new('RGBA', (S, S), (0, 0, 0, 0)); g = ImageDraw.Draw(glow)
for i in range(9):
    t = i / 8
    x = cx - 250 + 500 * t; y = cy + 120 - 200 * t + 30 * math.sin(t * 3)
    r = 26 - 10 * t
    col = (255, int(60 + 150 * t), int(150 + 60 * t), int(255 * (1 - 0.75 * t)))
    g.ellipse([x - r, y - r, x + r, y + r], fill=col)
glow2 = glow.filter(ImageFilter.GaussianBlur(14))
img = Image.alpha_composite(img, glow2); img = Image.alpha_composite(img, glow)
# destello de "curado"
d = ImageDraw.Draw(img)
sx, sy = cx + 250, cy - 90
for ang, ln in ((0, 70), (90, 70), (45, 38), (135, 38)):
    a = math.radians(ang)
    d.line([(sx - ln * math.cos(a), sy - ln * math.sin(a)), (sx + ln * math.cos(a), sy + ln * math.sin(a))], fill=(255, 255, 255, 255), width=12)
img.save(sys.argv[1])
