#!/usr/bin/env python3
"""Generates cohesive high-resolution iOS App Icons, Launch Screens, Logo, and Skill/Item icons for FANTASY RPG."""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icons")
os.makedirs(OUT_DIR, exist_ok=True)


def get_font(size: int):
    for candidate in [
        r"C:\Windows\Fonts\georgia.ttf",
        r"C:\Windows\Fonts\georgiab.ttf",
        r"C:\Windows\Fonts\timesbd.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
    ]:
        if os.path.exists(candidate):
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def draw_arcane_emblem(img: Image.Image, cx: int, cy: int, scale: float, tint_only: bool = False):
    draw = ImageDraw.Draw(img, "RGBA")
    r_outer = int(340 * scale)
    r_inner = int(265 * scale)

    gold_bright = (245, 245, 245, 255) if tint_only else (255, 214, 102, 255)
    gold_deep = (180, 180, 180, 255) if tint_only else (204, 138, 38, 255)
    cyan_glow = (220, 220, 220, 190) if tint_only else (76, 209, 255, 210)
    blade_light = (250, 250, 255, 255)
    blade_mid = (195, 210, 232, 255)

    # Outer & inner arcane rings
    draw.ellipse([cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer], outline=gold_deep, width=max(4, int(14 * scale)))
    draw.ellipse([cx - r_inner, cy - r_inner, cx + r_inner, cy + r_inner], outline=cyan_glow, width=max(3, int(8 * scale)))

    # 8 radial rune diamonds
    for i in range(8):
        ang = i * (math.pi / 4.0)
        rx = cx + math.cos(ang) * ((r_outer + r_inner) * 0.5)
        ry = cy + math.sin(ang) * ((r_outer + r_inner) * 0.5)
        d = max(5, int(18 * scale))
        pts = [(rx, ry - d), (rx + d * 0.7, ry), (rx, ry + d), (rx - d * 0.7, ry)]
        draw.polygon(pts, fill=gold_bright)

    # Royal Shield silhouette
    sw, sh = int(220 * scale), int(270 * scale)
    shield_pts = [
        (cx - sw, cy - int(sh * 0.65)),
        (cx + sw, cy - int(sh * 0.65)),
        (cx + int(sw * 0.88), cy + int(sh * 0.18)),
        (cx, cy + int(sh * 0.92)),
        (cx - int(sw * 0.88), cy + int(sh * 0.18)),
    ]
    shield_fill = (55, 55, 62, 235) if tint_only else (22, 34, 68, 238)
    draw.polygon(shield_pts, fill=shield_fill, outline=gold_bright)
    draw.line(shield_pts + [shield_pts[0]], fill=gold_bright, width=max(4, int(12 * scale)))

    # Forged Greatsword vertical centerpiece
    bw = max(6, int(34 * scale))
    top_y = cy - int(395 * scale)
    bot_y = cy + int(250 * scale)
    guard_y = cy - int(155 * scale)

    # Blade left/right facets
    draw.polygon([(cx, top_y), (cx - bw, guard_y + int(30 * scale)), (cx, bot_y)], fill=blade_light)
    draw.polygon([(cx, top_y), (cx + bw, guard_y + int(30 * scale)), (cx, bot_y)], fill=blade_mid)
    # Glowing fuller rune line
    draw.line([(cx, top_y + int(45 * scale)), (cx, bot_y - int(55 * scale))], fill=cyan_glow, width=max(2, int(7 * scale)))

    # Crossguard wings
    gw = int(155 * scale)
    gh = int(26 * scale)
    guard_pts = [
        (cx - gw, guard_y - gh),
        (cx, guard_y + gh),
        (cx + gw, guard_y - gh),
        (cx + int(gw * 0.78), guard_y + gh * 2),
        (cx, guard_y + gh * 2 + int(10 * scale)),
        (cx - int(gw * 0.78), guard_y + gh * 2),
    ]
    draw.polygon(guard_pts, fill=gold_bright, outline=gold_deep)

    # Hilt & Pommel gem
    hilt_top = guard_y - int(125 * scale)
    draw.rectangle([cx - int(15 * scale), hilt_top, cx + int(15 * scale), guard_y], fill=gold_deep)
    pr = int(28 * scale)
    draw.ellipse([cx - pr, hilt_top - pr * 2, cx + pr, hilt_top], fill=gold_bright, outline=gold_deep)
    jr = int(14 * scale)
    draw.ellipse([cx - jr, guard_y - jr + int(14 * scale), cx + jr, guard_y + jr + int(14 * scale)], fill=cyan_glow)


def make_radial_bg(w: int, h: int, inner_rgb, outer_rgb) -> Image.Image:
    base = Image.new("RGB", (w, h), outer_rgb)
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    cx, cy = w // 2, h // 2
    max_r = int(math.hypot(cx, cy))
    for step in range(40, 0, -1):
        t = step / 40.0
        r = int(max_r * t)
        col = (
            int(inner_rgb[0] * (1 - t) + outer_rgb[0] * t),
            int(inner_rgb[1] * (1 - t) + outer_rgb[1] * t),
            int(inner_rgb[2] * (1 - t) + outer_rgb[2] * t),
            255,
        )
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
    base.paste(overlay, (0, 0), overlay)
    return base


def build_app_icons():
    # Light/Standard iOS 1024x1024 (strictly RGB, no alpha per Apple App Store & Xcode requirement)
    icon_std = make_radial_bg(1024, 1024, (36, 62, 118), (9, 14, 28))
    draw_arcane_emblem(icon_std, 512, 535, 1.0, tint_only=False)
    icon_std.convert("RGB").save(os.path.join(OUT_DIR, "icon_1024.png"), "PNG")

    # Dark Mode iOS 1024x1024
    icon_dark = make_radial_bg(1024, 1024, (20, 28, 52), (4, 6, 12))
    draw_arcane_emblem(icon_dark, 512, 535, 1.0, tint_only=False)
    icon_dark.convert("RGB").save(os.path.join(OUT_DIR, "icon_1024_dark.png"), "PNG")

    # Tinted Monochrome iOS 1024x1024
    icon_tint = make_radial_bg(1024, 1024, (70, 72, 78), (16, 17, 20))
    draw_arcane_emblem(icon_tint, 512, 535, 1.0, tint_only=True)
    icon_tint.convert("RGB").save(os.path.join(OUT_DIR, "icon_1024_tinted.png"), "PNG")

    # Also save 256x256 project window icon
    icon_std.resize((256, 256), Image.Resampling.LANCZOS).convert("RGB").save(
        os.path.join(OUT_DIR, "project_icon.png"), "PNG"
    )


def build_launch_screens():
    for filename, w, h in [
        ("launch_screen_2x.png", 1334, 750),
        ("launch_screen_3x.png", 2622, 1206),
    ]:
        bg = make_radial_bg(w, h, (28, 48, 92), (7, 10, 20))
        sc = h / 1200.0
        draw_arcane_emblem(bg, w // 2, int(h * 0.42), sc * 0.72)
        draw = ImageDraw.Draw(bg)
        title_font = get_font(max(28, int(86 * sc)))
        sub_font = get_font(max(16, int(34 * sc)))
        title = "FANTASY RPG"
        sub = "HUYỀN THOẠI KIẾM THẦN • 3D ACTION RPG"

        tb = draw.textbbox((0, 0), title, font=title_font)
        tw = tb[2] - tb[0]
        draw.text(((w - tw) // 2 + 3, int(h * 0.74) + 3), title, font=title_font, fill=(0, 0, 0))
        draw.text(((w - tw) // 2, int(h * 0.74)), title, font=title_font, fill=(255, 218, 118))

        sb = draw.textbbox((0, 0), sub, font=sub_font)
        sw = sb[2] - sb[0]
        draw.text(((w - sw) // 2, int(h * 0.85)), sub, font=sub_font, fill=(145, 215, 255))
        bg.convert("RGB").save(os.path.join(OUT_DIR, filename), "PNG")


def build_logo_and_hud_icons():
    # Transparent Main Menu Logo
    logo = Image.new("RGBA", (960, 320), (0, 0, 0, 0))
    draw_arcane_emblem(logo, 160, 165, 0.34)
    draw = ImageDraw.Draw(logo, "RGBA")
    f_main = get_font(78)
    f_sub = get_font(30)
    draw.text((318, 86), "FANTASY RPG", font=f_main, fill=(12, 16, 28, 220))
    draw.text((314, 82), "FANTASY RPG", font=f_main, fill=(255, 219, 112, 255))
    draw.text((320, 182), "HUYỀN THOẠI RỪNG THIÊNG & HẮC ĐỘNG", font=f_sub, fill=(148, 222, 255, 245))
    logo.save(os.path.join(OUT_DIR, "game_logo.png"), "PNG")

    # Crisp 128x128 Skill, Combat & Item Badges
    badges = [
        ("icon_attack.png", (215, 72, 48), (255, 214, 120), "sword"),
        ("icon_dodge.png", (38, 132, 196), (162, 240, 255), "wing"),
        ("icon_jump.png", (48, 158, 112), (182, 255, 210), "arrow"),
        ("skill_whirlwind.png", (36, 138, 215), (120, 242, 255), "swirl"),
        ("skill_wave.png", (128, 62, 215), (222, 168, 255), "wave"),
        ("skill_thunder.png", (212, 138, 24), (255, 244, 132), "bolt"),
        ("item_potion_hp.png", (185, 32, 52), (255, 132, 148), "flask"),
        ("item_potion_mp.png", (32, 92, 198), (128, 198, 255), "flask"),
        ("item_sword_iron.png", (92, 108, 132), (226, 236, 250), "sword"),
        ("item_sword_flame.png", (198, 68, 24), (255, 206, 88), "sword"),
        ("item_armor_knight.png", (58, 92, 148), (198, 222, 255), "shield"),
        ("item_ring_crit.png", (142, 48, 168), (255, 212, 96), "ring"),
    ]
    for name, bg_col, fg_col, shape in badges:
        im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
        d = ImageDraw.Draw(im, "RGBA")
        d.ellipse([6, 6, 122, 122], fill=(*bg_col, 235), outline=(*fg_col, 255), width=5)
        if shape == "sword":
            d.line([(34, 94), (94, 34)], fill=(*fg_col, 255), width=10)
            d.line([(42, 68), (68, 94)], fill=(255, 255, 255, 240), width=6)
        elif shape == "wing":
            d.arc([24, 28, 104, 100], 200, 355, fill=(*fg_col, 255), width=9)
            d.arc([34, 42, 98, 96], 195, 345, fill=(255, 255, 255, 235), width=6)
        elif shape == "arrow":
            d.polygon([(64, 24), (96, 64), (76, 64), (76, 100), (52, 100), (52, 64), (32, 64)], fill=(*fg_col, 255))
        elif shape == "swirl":
            d.arc([22, 22, 106, 106], 20, 290, fill=(*fg_col, 255), width=9)
            d.arc([36, 36, 92, 92], 140, 410, fill=(255, 255, 255, 240), width=7)
        elif shape == "wave":
            d.arc([18, 22, 98, 106], -65, 65, fill=(*fg_col, 255), width=10)
            d.arc([36, 30, 110, 98], -60, 60, fill=(255, 255, 255, 240), width=7)
        elif shape == "bolt":
            d.polygon([(72, 18), (36, 68), (62, 68), (52, 110), (94, 56), (68, 56)], fill=(*fg_col, 255))
        elif shape == "flask":
            d.polygon([(52, 28), (76, 28), (76, 48), (96, 88), (84, 104), (44, 104), (32, 88), (52, 48)], fill=(*fg_col, 255))
        elif shape == "shield":
            d.polygon([(34, 30), (94, 30), (88, 74), (64, 104), (40, 74)], fill=(*fg_col, 255))
        elif shape == "ring":
            d.ellipse([34, 38, 94, 98], outline=(*fg_col, 255), width=10)
            d.polygon([(64, 22), (76, 38), (64, 48), (52, 38)], fill=(255, 255, 255, 255))
        im.save(os.path.join(OUT_DIR, name), "PNG")


if __name__ == "__main__":
    build_app_icons()
    build_launch_screens()
    build_logo_and_hud_icons()
    print("Generated branding icons in:", OUT_DIR)
