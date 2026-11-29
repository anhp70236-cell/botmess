#!/usr/bin/env python3
"""Downloads verified CC0 OGG Music & SFX (OpenGameArt CC0 + Kenney RPG/Impact Audio) and synthesizes complementary CC0 arcane/boss WAV SFX."""
import hashlib
import json
import math
import os
import struct
import urllib.parse
import urllib.request
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

OGA_MUSIC = [
    ("assets/audio/music/main_menu.ogg", "an-untold-legend/an_untold_legend_v2_1.ogg", "An Untold Legend (Main Menu Theme)"),
    ("assets/audio/music/forest.ogg", "album-1-0/album_1_0/Album_1/garden2.ogg", "Sacred Garden (Fantasy Forest Theme)"),
    ("assets/audio/music/cave.ogg", "album-1-0/album_1_0/Album_1/deep.ogg", "Deep Cavern (Dark Cave Theme)"),
    ("assets/audio/music/combat.ogg", "16-bit-battle-theme-i/battle_theme_i/battle_theme_I/01. Battle Theme I (loop).ogg", "Battle Theme I (Combat Loop)"),
    ("assets/audio/music/boss.ogg", "album-1-0/album_1_0/Album_1/Gates_2.ogg", "Gates of Fury (Boss Battle Theme)"),
    ("assets/audio/music/victory.ogg", "album-1-0/album_1_0/Album_1/Great.ogg", "Triumph Fanfare (Victory Theme)"),
    ("assets/audio/music/game_over.ogg", "album-1-0/album_1_0/Album_1/Desolate_6.ogg", "Desolate Fall (Game Over Theme)"),
]

KENNEY_SFX = [
    ("assets/audio/sfx/footstep.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/footstep_0.ogg", "Kenney RPG Footstep"),
    ("assets/audio/sfx/jump.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/cloth_1.ogg", "Kenney RPG Jump Cloth"),
    ("assets/audio/sfx/land.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/footstep_4.ogg", "Kenney RPG Land"),
    ("assets/audio/sfx/sword_swing_1.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/knife_slice.ogg", "Kenney RPG Sword Swing 1"),
    ("assets/audio/sfx/sword_swing_2.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/knife_slice_2.ogg", "Kenney RPG Sword Swing 2"),
    ("assets/audio/sfx/sword_swing_3.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/chop.ogg", "Kenney RPG Heavy Cleave 3"),
    ("assets/audio/sfx/hit_impact.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/metal_pot_1.ogg", "Kenney RPG Hit Impact"),
    ("assets/audio/sfx/dodge.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/cloth_belt.ogg", "Kenney RPG Dodge Roll"),
    ("assets/audio/sfx/player_hurt.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/drop_leather.ogg", "Kenney RPG Player Hurt"),
    ("assets/audio/sfx/monster_attack.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/draw_knife_1.ogg", "Kenney RPG Monster Strike"),
    ("assets/audio/sfx/item_pickup.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/handle_coins.ogg", "Kenney RPG Item & Coin Pickup"),
    ("assets/audio/sfx/ui_click.ogg", "Boyquotes/kenney-rpg-audio-for-godot", "addons/kenney rpg audio/metal_click.ogg", "Kenney RPG UI Click"),
]


def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-AudioFetcher/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def synth_wav(dest_rel: str, duration: float, generator_fn):
    full_path = os.path.join(ROOT, dest_rel)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    sr = 44100
    n_samples = int(sr * duration)
    buf = bytearray()
    for i in range(n_samples):
        t = i / sr
        val = max(-1.0, min(1.0, generator_fn(t, duration)))
        buf += struct.pack("<h", int(val * 30000))
    with wave.open(full_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(bytes(buf))
    print(f"Synthesized WAV {dest_rel} ({os.path.getsize(full_path)/1024:.1f} KB)")


def main():
    manifest_path = os.path.join(ROOT, "settings", "asset_manifest.json")
    manifest = json.loads(open(manifest_path, "r", encoding="utf-8").read()) if os.path.exists(manifest_path) else []
    reg = {m["dest"]: m for m in manifest}

    # Fetch OGA .mirror.json for exact attribution
    mirror_info = {}
    try:
        mirror_raw = json.loads(fetch_bytes("https://raw.githubusercontent.com/zuujis-cc0/opengameart-music/main/.mirror.json").decode("utf-8"))
        if isinstance(mirror_raw, dict):
            mirror_info = mirror_raw
    except Exception:
        pass

    for dest_rel, rel_path, title in OGA_MUSIC:
        quoted = "/".join(urllib.parse.quote(seg) for seg in rel_path.split("/"))
        url = f"https://raw.githubusercontent.com/zuujis-cc0/opengameart-music/main/{quoted}"
        data = fetch_bytes(url)
        full_dest = os.path.join(ROOT, dest_rel)
        os.makedirs(os.path.dirname(full_dest), exist_ok=True)
        with open(full_dest, "wb") as f:
            f.write(data)
        slug = rel_path.split("/")[0]
        meta = mirror_info.get(slug, {}) if isinstance(mirror_info, dict) else {}
        author = meta.get("author", "OpenGameArt CC0 Contributors")
        src_url = meta.get("url", f"https://opengameart.org/content/{slug}")
        reg[dest_rel] = {
            "dest": dest_rel,
            "url": url,
            "name": title,
            "author": author,
            "license": "CC0 1.0 Universal",
            "source_page": src_url,
            "sha256": hashlib.sha256(data).hexdigest(),
            "size_bytes": len(data),
        }
        print(f"OK Music {dest_rel} ({len(data)/1024:.1f} KB)")

    for dest_rel, repo, rel_path, title in KENNEY_SFX:
        quoted = "/".join(urllib.parse.quote(seg) for seg in rel_path.split("/"))
        url = f"https://raw.githubusercontent.com/{repo}/main/{quoted}"
        data = fetch_bytes(url)
        full_dest = os.path.join(ROOT, dest_rel)
        os.makedirs(os.path.dirname(full_dest), exist_ok=True)
        with open(full_dest, "wb") as f:
            f.write(data)
        reg[dest_rel] = {
            "dest": dest_rel,
            "url": url,
            "name": title,
            "author": "Kenney Vleugels (Kenney.nl)",
            "license": "CC0 1.0 Universal",
            "source_page": "https://kenney.nl/assets/rpg-audio",
            "sha256": hashlib.sha256(data).hexdigest(),
            "size_bytes": len(data),
        }
        print(f"OK SFX {dest_rel} ({len(data)/1024:.1f} KB)")

    # Complementary custom-synthesized 44.1kHz WAV SFX for arcane skills, monster growls, boss roar, level-up & portal
    synth_wav("assets/audio/sfx/skill_1.wav", 0.55, lambda t, d: (1.0 - t / d) * 0.75 * math.sin(2 * math.pi * (240 + 420 * (t / d)) * t) * (0.6 + 0.4 * math.sin(38 * t)))
    synth_wav("assets/audio/sfx/skill_2.wav", 0.50, lambda t, d: (1.0 - t / d) * 0.72 * (math.sin(2 * math.pi * (680 - 360 * (t / d)) * t) + 0.4 * math.sin(2 * math.pi * 1120 * t)))
    synth_wav("assets/audio/sfx/skill_3.wav", 0.85, lambda t, d: math.exp(-3.2 * t) * 0.9 * (math.sin(2 * math.pi * 92 * t) + 0.65 * math.sin(2 * math.pi * 184 * t + 4.0 * math.sin(55 * t))))
    synth_wav("assets/audio/sfx/monster_growl.wav", 0.52, lambda t, d: (1.0 - t / d) * 0.7 * math.sin(2 * math.pi * (88 - 24 * (t / d)) * t + 2.5 * math.sin(2 * math.pi * 29 * t)))
    synth_wav("assets/audio/sfx/boss_intro.wav", 1.15, lambda t, d: math.sin(math.pi * t / d) * 0.88 * (math.sin(2 * math.pi * 64 * t + 3.0 * math.sin(19 * t)) + 0.5 * math.sin(2 * math.pi * 128 * t)))
    synth_wav("assets/audio/sfx/boss_attack.wav", 0.65, lambda t, d: math.exp(-3.8 * t) * 0.85 * math.sin(2 * math.pi * (145 - 65 * (t / d)) * t + 2.2 * math.sin(42 * t)))
    synth_wav("assets/audio/sfx/level_up.wav", 0.95, lambda t, d: (1.0 - t / d) * 0.75 * math.sin(2 * math.pi * ([523.25, 659.25, 783.99, 1046.5][min(3, int(t / d * 4))]) * t))
    synth_wav("assets/audio/sfx/portal_warp.wav", 0.80, lambda t, d: math.sin(math.pi * t / d) * 0.72 * math.sin(2 * math.pi * (310 + 260 * math.sin(8 * t)) * t))

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(reg.values()), f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()
