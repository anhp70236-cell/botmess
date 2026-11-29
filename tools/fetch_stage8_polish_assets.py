#!/usr/bin/env python3
"""Downloads verified CC0 2K PBR material sets, 4K HDRIs (Poly Haven), and 3D Dungeon props (KayKit) for Stage 8 Visual Polish."""
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Distinct Poly Haven CC0 2K PBR sets mapped to specific in-game surfaces (courtyard, ruins wall, bark shrines, iron altars, stream bed, battleground, cavern vault, armor trim)
PH_PBR_CANDIDATES = [
    (["cobblestone_floor_08", "cobblestone_large_01"], "sanctuary_cobble"),
    (["castle_brick_broken_06", "stone_brick_wall_001"], "ruins_brick"),
    (["bark_willow", "bark_brown_02"], "sacred_bark"),
    (["rusty_metal_02", "corrugated_iron"], "abyss_iron"),
    (["coast_sand_rocks_02", "river_small_rocks"], "stream_bed"),
    (["mud_forest", "brown_mud_leaves_01"], "forest_trail"),
    (["rock_face_03", "rock_wall_10"], "cavern_vault"),
    (["metal_plate", "factory_brick"], "royal_steel"),
]

PH_4K_HDRIS = [
    (["spruit_sunrise", "kloofendal_48d_partly_cloudy_puresky"], "menu_sunrise_4k.hdr", "4k"),
    (["autumn_forest_04", " snowy_forest_path_01"], "forest_ibl_4k.hdr", "4k"),
]

KAYKIT_PROPS = [
    ("assets/environments/cave/altar_wood.glb", "addons/kaykit_dungeon_remastered/Assets/gltf/chest_large_gold.gltf.glb", "KayKit Dungeon Gold Boss Chest"),
    ("assets/environments/cave/pillar_decorated.glb", "addons/kaykit_dungeon_remastered/Assets/gltf/pillar_decorated.gltf.glb", "KayKit Decorated Sanctuary Pillar"),
    ("assets/environments/cave/torch_lit.glb", "addons/kaykit_dungeon_remastered/Assets/gltf/torch_lit.gltf.glb", "KayKit Lit Dungeon Torch"),
    ("assets/environments/cave/Floor_Tile_Large.glb", "addons/kaykit_dungeon_remastered/Assets/gltf/floor_tile_large.gltf.glb", "KayKit Sanctuary Stone Floor Tile"),
]


def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-Stage8Polish/1.0"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def save_entry(dest_rel: str, url: str, name: str, author: str, src_page: str, reg: dict):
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

    for slug_list, prefix in PH_PBR_CANDIDATES:
        resolved_id = None
        files = None
        info = None
        for slug in slug_list:
            slug = slug.strip()
            try:
                info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{slug}").decode("utf-8"))
                files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
                resolved_id = slug
                break
            except Exception:
                continue
        if not resolved_id or not files:
            print(f"WARN: Skipped {prefix}")
            continue
        authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
        for slot_keys, suffix in [
            (["Diffuse", "col_1", "Albedo"], "albedo"),
            (["nor_gl"], "normal"),
            (["arm", "Rough"], "orm"),
        ]:
            chosen_url = None
            ext = "png"
            for sk in slot_keys:
                if sk in files and "2k" in files[sk]:
                    fmt = files[sk]["2k"]
                    if "png" in fmt:
                        chosen_url = fmt["png"]["url"]
                        ext = "png"
                    elif "jpg" in fmt:
                        chosen_url = fmt["jpg"]["url"]
                        ext = "jpg"
                    break
            if chosen_url:
                save_entry(
                    f"assets/textures/{prefix}_{suffix}_2k.{ext}",
                    chosen_url,
                    f"Poly Haven {resolved_id} 2K ({suffix.upper()})",
                    authors,
                    f"https://polyhaven.com/a/{resolved_id}",
                    reg,
                )

    for slug_list, fname, res in PH_4K_HDRIS:
        for slug in slug_list:
            slug = slug.strip()
            try:
                info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{slug}").decode("utf-8"))
                files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
                authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
                hdr_url = files["hdri"][res]["hdr"]["url"]
                save_entry(
                    f"assets/textures/{fname}",
                    hdr_url,
                    f"Poly Haven {slug} ({res.upper()} HDRI)",
                    authors,
                    f"https://polyhaven.com/a/{slug}",
                    reg,
                )
                break
            except Exception:
                continue

    for dest_rel, rel_p, title in KAYKIT_PROPS:
        try:
            url = f"https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/main/{rel_p}"
            save_entry(
                dest_rel,
                url,
                title,
                "Kay Lousberg (KayKit)",
                "https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0",
                reg,
            )
        except Exception as e:
            print(f"Prop skip {dest_rel}: {e}")

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(reg.values()), f, indent=2, ensure_ascii=False)
    total_mb = sum(v["size_bytes"] for v in reg.values()) / 1048576.0
    print(f"Stage 8 manifest complete: {len(reg)} assets, {total_mb:.1f} MB raw game assets.")


if __name__ == "__main__":
    main()
