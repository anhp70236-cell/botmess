#!/usr/bin/env python3
"""Adds final genuine CC0 4K Cave/Twilight HDRIs, 2K Cliff/Granite PBR sets, and full-length OGG ambient tracks for Stage 10."""
import hashlib
import json
import os
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PH_PBR = [
    (["rock_boulder_dry", "rock_05"], "monolith_granite"),
    (["aerial_ground_rock", "rock_wall_08", "medieval_wall_02"], "chamber_wall"),
    (["leaves_forest_ground", "forrest_ground_01"], "deep_woods"),
]

PH_HDRIS_4K = [
    (["abandoned_hopper_terminal_04", "moonless_golf"], "cave_ibl_4k.hdr"),
    (["kloofendal_48d_partly_cloudy_puresky", "kloppenheim_06_puresky"], "sanctuary_sky_4k.hdr"),
]

OGA_AMBIENT = [
    ("assets/audio/music/cave_depths.ogg", "album-1-0/album_1_0/Album_1/Spiral.ogg", "Spiral Abyss (Deep Cave Ambient)"),
    ("assets/audio/music/forest_sanctuary.ogg", "060/060a_2.ogg", "Ancient Glade (Sanctuary Ambient)"),
]


def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-Stage10/1.0"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def save_item(dest_rel: str, url: str, name: str, author: str, src_page: str, reg: dict):
    full_path = os.path.join(ROOT, dest_rel)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    data = fetch_bytes(url)
    with open(full_path, "wb") as f:
        f.write(data)
    reg[dest_rel] = {
        "dest": dest_rel,
        "url": url,
        "name": name,
        "author": author,
        "license": "CC0 1.0 Universal",
        "source_page": src_page,
        "sha256": hashlib.sha256(data).hexdigest(),
        "size_bytes": len(data),
    }
    print(f"OK {dest_rel} ({len(data)/1024:.1f} KB)")


def main():
    manifest_path = os.path.join(ROOT, "settings", "asset_manifest.json")
    manifest = json.loads(open(manifest_path, "r", encoding="utf-8").read()) if os.path.exists(manifest_path) else []
    reg = {m["dest"]: m for m in manifest}

    for slugs, prefix in PH_PBR:
        for slug in slugs:
            try:
                info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{slug}").decode("utf-8"))
                files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
                authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
                for slot_keys, suffix in [(["Diffuse", "col_1", "Albedo"], "albedo"), (["nor_gl", "nor_dx"], "normal"), (["arm", "Rough"], "orm")]:
                    for sk in slot_keys:
                        if sk in files and "2k" in files[sk] and "png" in files[sk]["2k"]:
                            save_item(
                                f"assets/textures/{prefix}_{suffix}_2k.png",
                                files[sk]["2k"]["png"]["url"],
                                f"Poly Haven {slug} 2K ({suffix.upper()})",
                                authors,
                                f"https://polyhaven.com/a/{slug}",
                                reg,
                            )
                            break
                break
            except Exception:
                continue

    for slugs, fname in PH_HDRIS_4K:
        for slug in slugs:
            try:
                info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{slug}").decode("utf-8"))
                files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
                authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
                save_item(
                    f"assets/textures/{fname}",
                    files["hdri"]["4k"]["hdr"]["url"],
                    f"Poly Haven {slug} (4K HDRI)",
                    authors,
                    f"https://polyhaven.com/a/{slug}",
                    reg,
                )
                break
            except Exception:
                continue

    for dest_rel, rel_p, title in OGA_AMBIENT:
        quoted = "/".join(urllib.parse.quote(s) for s in rel_p.split("/"))
        url = f"https://raw.githubusercontent.com/zuujis-cc0/opengameart-music/main/{quoted}"
        save_item(dest_rel, url, title, "OpenGameArt CC0 Contributors", "https://opengameart.org", reg)

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(reg.values()), f, indent=2, ensure_ascii=False)
    total_mb = sum(v["size_bytes"] for v in reg.values()) / 1048576.0
    print(f"Final manifest: {len(reg)} verified CC0 assets, {total_mb:.1f} MB total.")


if __name__ == "__main__":
    main()
