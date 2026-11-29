#!/usr/bin/env python3
"""Downloads verified CC0 3D Forest & Cave Environment models (Quaternius) and 2K PBR Textures + HDRIs (Poly Haven)."""
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

QUAT_MODELS = [
    ("assets/environments/forest/PineTree_1.glb", "nature_pack/PineTree_1.glb", "Quaternius Pine Tree 1"),
    ("assets/environments/forest/PineTree_3.glb", "nature_pack/PineTree_3.glb", "Quaternius Pine Tree 3"),
    ("assets/environments/forest/CommonTree_1.glb", "nature_pack/CommonTree_1.glb", "Quaternius Oak Tree 1"),
    ("assets/environments/forest/CommonTree_3.glb", "nature_pack/CommonTree_3.glb", "Quaternius Oak Tree 3"),
    ("assets/environments/forest/BirchTree_1.glb", "nature_pack/BirchTree_1.glb", "Quaternius Birch Tree 1"),
    ("assets/environments/forest/Bush_1.glb", "nature_pack/Bush_1.glb", "Quaternius Forest Bush 1"),
    ("assets/environments/forest/BushBerries_1.glb", "nature_pack/BushBerries_1.glb", "Quaternius Berry Bush"),
    ("assets/environments/forest/Grass.glb", "nature_pack/Grass.glb", "Quaternius Forest Grass Clump"),
    ("assets/environments/forest/Flowers.glb", "nature_pack/Flowers.glb", "Quaternius Wild Flowers"),
    ("assets/environments/forest/Rock1.glb", "simple_nature_pack/Rock1.glb", "Quaternius Forest Boulder 1"),
    ("assets/environments/forest/Rock2.glb", "simple_nature_pack/Rock2.glb", "Quaternius Forest Boulder 2"),
    ("assets/environments/cave/Arch.glb", "modular_dungeon_1/Arch.glb", "Quaternius Stone Portal Arch"),
    ("assets/environments/cave/Column.glb", "modular_dungeon_1/Column.glb", "Quaternius Ancient Stone Column"),
    ("assets/environments/cave/Pedestal.glb", "modular_dungeon_1/Pedestal.glb", "Quaternius Altar Pedestal"),
    ("assets/environments/cave/Skull.glb", "modular_dungeon_1/Skull.glb", "Quaternius Cavern Skull Prop"),
    ("assets/environments/cave/Banner.glb", "modular_dungeon_1/Banner.glb", "Quaternius Torn Dungeon Banner"),
    ("assets/environments/cave/Column_Broken.glb", "modular_dungeon_pack/Column_Broken.glb", "Quaternius Broken Cavern Pillar"),
    ("assets/environments/cave/Torch.glb", "modular_dungeon_pack/Torch.glb", "Quaternius Standing Torch"),
    ("assets/environments/cave/Candelabrum_tall.glb", "modular_dungeon_pack/Candelabrum_tall.glb", "Quaternius Iron Candelabrum"),
    ("assets/environments/cave/Chest_gold.glb", "modular_dungeon_pack/Chest_gold.glb", "Quaternius Boss Treasure Chest"),
    ("assets/environments/cave/Rock3.glb", "modular_dungeon_pack/Rock3.glb", "Quaternius Cavern Spire Rock 3"),
    ("assets/environments/cave/Rock4.glb", "modular_dungeon_pack/Rock4.glb", "Quaternius Cavern Boulder Rock 4"),
    ("assets/environments/cave/WallRocks.glb", "modular_dungeon_pack/WallRocks.glb", "Quaternius Cavern Rock Wall"),
]

POLYHAVEN_PBR_SETS = [
    ("forest_leaves_02", "forest_ground"),
    ("mossy_rock", "mossy_rock"),
    ("aerial_rocks_02", "cave_rock"),
    ("medieval_blocks_05", "ancient_ruins"),
]

POLYHAVEN_HDRIS = [
    ("forest_slope", "forest_sky_2k.hdr"),
    ("kloppenheim_02", "cave_night_2k.hdr"),
]


def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-AssetFetcher/1.0"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def save_asset(dest_rel: str, url: str, name: str, author: str, license_str: str, source_page: str, registry: dict):
    full_path = os.path.join(ROOT, dest_rel)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    data = fetch_bytes(url)
    with open(full_path, "wb") as f:
        f.write(data)
    sha = hashlib.sha256(data).hexdigest()
    registry[dest_rel] = {
        "dest": dest_rel,
        "url": url,
        "name": name,
        "author": author,
        "license": license_str,
        "source_page": source_page,
        "sha256": sha,
        "size_bytes": len(data),
    }
    print(f"OK {dest_rel} ({len(data)/1024:.1f} KB)")


def main():
    manifest_path = os.path.join(ROOT, "settings", "asset_manifest.json")
    manifest = json.loads(open(manifest_path, "r", encoding="utf-8").read()) if os.path.exists(manifest_path) else []
    reg = {m["dest"]: m for m in manifest}

    for dest_rel, subpath, title in QUAT_MODELS:
        url = f"https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/{subpath}"
        save_asset(dest_rel, url, title, "Tomás Laulhé (Quaternius)", "CC0 1.0 Universal", "https://quaternius.com", reg)

    for ph_id, local_prefix in POLYHAVEN_PBR_SETS:
        info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{ph_id}").decode("utf-8"))
        authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
        files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{ph_id}").decode("utf-8"))

        for slot_candidates, suffix in [
            (["Diffuse", "col_1", "Albedo"], "albedo"),
            (["nor_gl"], "normal"),
            (["arm", "Rough"], "orm"),
        ]:
            chosen_url = None
            ext = "jpg"
            for sc in slot_candidates:
                if sc in files and "2k" in files[sc]:
                    fmt_dict = files[sc]["2k"]
                    if "png" in fmt_dict:
                        chosen_url = fmt_dict["png"]["url"]
                        ext = "png"
                    elif "jpg" in fmt_dict:
                        chosen_url = fmt_dict["jpg"]["url"]
                        ext = "jpg"
                    break
            if chosen_url:
                dest_rel = f"assets/textures/{local_prefix}_{suffix}_2k.{ext}"
                save_asset(
                    dest_rel,
                    chosen_url,
                    f"Poly Haven {ph_id} 2K ({suffix.upper()})",
                    authors,
                    "CC0 1.0 Universal",
                    f"https://polyhaven.com/a/{ph_id}",
                    reg,
                )

    for ph_id, filename in POLYHAVEN_HDRIS:
        info = json.loads(fetch_bytes(f"https://api.polyhaven.com/info/{ph_id}").decode("utf-8"))
        authors = ", ".join(info.get("authors", {}).keys()) or "Poly Haven Contributors"
        files = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{ph_id}").decode("utf-8"))
        hdr_url = files["hdri"]["2k"]["hdr"]["url"]
        save_asset(
            f"assets/textures/{filename}",
            hdr_url,
            f"Poly Haven HDRI {ph_id} (2K)",
            authors,
            "CC0 1.0 Universal",
            f"https://polyhaven.com/a/{ph_id}",
            reg,
        )

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(reg.values()), f, indent=2, ensure_ascii=False)
    total_mb = sum(v["size_bytes"] for v in reg.values()) / 1048576.0
    print(f"Manifest updated: {len(reg)} assets, {total_mb:.1f} MB total.")


if __name__ == "__main__":
    main()
