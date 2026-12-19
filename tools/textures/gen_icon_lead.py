#!/usr/bin/env python3
"""
FOA 공대장 아이콘: Megaphone(경보) · Timer(풀 카운트) — Lucide (ISC) 선 아이콘
다른 FOA 아이콘과 같은 규칙: 24칸 · 선 굵기 2 · 둥근 끝 → 64 / 42(_q) / 32(_s, 선 2.25) 흰색 알파 TGA
사용: python3 gen_icon_lead.py <FOA_UI/Media/Icons>
"""
import sys, os, io, cairosvg
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1]
for name in ("Megaphone", "Timer"):
    svg = open(os.path.join(here, name + ".svg"), encoding="utf-8").read()
    for sz, suf, sw in ((64, "", 2), (42, "_q", 2), (32, "_s", 2.25)):
        s = svg.replace('stroke-width="2"', 'stroke-width="%s"' % sw).encode()
        im = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s, output_width=sz, output_height=sz))).convert("RGBA")
        o = Image.new("RGBA", (sz, sz), (255, 255, 255, 0))
        o.putalpha(im.getchannel("A"))
        o.save(os.path.join(out, "%s%s.tga" % (name, suf)))
