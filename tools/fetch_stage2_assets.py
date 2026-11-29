#!/usr/bin/env python3
"""Downloads verified CC0 3D Hero & Weapon assets for Stage 2 (KayKit Adventurers + Quaternius Weapons)."""
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STAGE2_ASSETS = [
    {
        "dest": "assets/characters/Knight.glb",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/main/addons/kaykit_character_pack_adventures/Characters/gltf/Knight.glb",
        "name": "KayKit Knight 3D Rigged Character (76 Animations)",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0",
    },
    {
        "dest": "assets/characters/knight_texture.png",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/main/addons/kaykit_character_pack_adventures/Characters/gltf/knight_texture.png",
        "name": "KayKit Knight Albedo Texture",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0",
    },
    {
        "dest": "assets/weapons/Sword_Iron.glb",
        "url": "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/rpg_items_pack/Sword.glb",
        "name": "Quaternius RPG Iron Sword (.glb)",
        "author": "Tomás Laulhé (Quaternius)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://quaternius.com/packs/ultimaterpgitems.html",
    },
    {
        "dest": "assets/weapons/Sword_Golden.glb",
        "url": "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/rpg_items_pack/Sword_Golden.glb",
        "name": "Quaternius RPG Golden Greatsword (.glb)",
        "author": "Tomás Laulhé (Quaternius)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://quaternius.com/packs/ultimaterpgitems.html",
    },
    {
        "dest": "assets/weapons/Shield_Knight.glb",
        "url": "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/medieval_weapons_pack/Shield_Celtic_Golden.glb",
        "name": "Quaternius Medieval Celtic Golden Shield (.glb)",
        "author": "Tomás Laulhé (Quaternius)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://quaternius.com",
    },
]


def download_file(url: str, dest_path: str) -> str:
    os.makedirs(os.path.dirname(dest_path), exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-AssetFetcher/1.0"})
    with urllib.request.urlopen(req, timeout=45) as resp:
        data = resp.read()
    with open(dest_path, "wb") as f:
        f.write(data)
    return hashlib.sha256(data).hexdigest()


def main():
    manifest_path = os.path.join(ROOT, "settings", "asset_manifest.json")
    manifest = []
    if os.path.exists(manifest_path):
        with open(manifest_path, "r", encoding="utf-8") as f:
            manifest = json.load(f)
    existing = {m["dest"]: m for m in manifest}

    for item in STAGE2_ASSETS:
        full_dest = os.path.join(ROOT, item["dest"])
        sha = download_file(item["url"], full_dest)
        size_kb = os.path.getsize(full_dest) / 1024.0
        rec = dict(item)
        rec["sha256"] = sha
        rec["size_bytes"] = os.path.getsize(full_dest)
        existing[item["dest"]] = rec
        print(f"Downloaded {item['dest']} ({size_kb:.1f} KB) sha256={sha[:12]}")

    os.makedirs(os.path.dirname(manifest_path), exist_ok=True)
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(existing.values()), f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()
