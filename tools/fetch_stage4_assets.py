#!/usr/bin/env python3
"""Downloads verified CC0 3D Enemy & Boss models + textures for Stage 4 (KayKit Skeletons, Adventurers & Quaternius Monsters)."""
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STAGE4_ASSETS = [
    {
        "dest": "assets/enemies/Skeleton_Warrior.glb",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0/main/addons/kaykit_character_pack_skeletons/Characters/gltf/Skeleton_Warrior.glb",
        "name": "KayKit Skeleton Warrior 3D Rigged Enemy",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0",
    },
    {
        "dest": "assets/enemies/Skeleton_Rogue.glb",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0/main/addons/kaykit_character_pack_skeletons/Characters/gltf/Skeleton_Rogue.glb",
        "name": "KayKit Skeleton Rogue 3D Rigged Enemy",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0",
    },
    {
        "dest": "assets/enemies/Skeleton_Mage.glb",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0/main/addons/kaykit_character_pack_skeletons/Characters/gltf/Skeleton_Mage.glb",
        "name": "KayKit Skeleton Mage 3D Rigged Enemy",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0",
    },
    {
        "dest": "assets/enemies/Spider.glb",
        "url": "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/easy_enemies_pack/Spider.glb",
        "name": "Quaternius Giant Forest Spider (.glb)",
        "author": "Tomás Laulhé (Quaternius)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://quaternius.com",
    },
    {
        "dest": "assets/enemies/Barbarian_Boss.glb",
        "url": "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/main/addons/kaykit_character_pack_adventures/Characters/gltf/Barbarian.glb",
        "name": "KayKit Forest Guardian Boss Base (.glb)",
        "author": "Kay Lousberg (KayKit)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0",
    },
    {
        "dest": "assets/weapons/Axe_Double.glb",
        "url": "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/medieval_weapons_pack/Axe_Double.glb",
        "name": "Quaternius Double Battle Axe (.glb)",
        "author": "Tomás Laulhé (Quaternius)",
        "license": "CC0 1.0 Universal",
        "source_page": "https://quaternius.com",
    },
]


def download_file(url: str, dest_path: str) -> str:
    os.makedirs(os.path.dirname(dest_path), exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "FantasyRPG-AssetFetcher/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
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

    for item in STAGE4_ASSETS:
        full_dest = os.path.join(ROOT, item["dest"])
        sha = download_file(item["url"], full_dest)
        rec = dict(item)
        rec["sha256"] = sha
        rec["size_bytes"] = os.path.getsize(full_dest)
        existing[item["dest"]] = rec
        print(f"Downloaded {item['dest']} ({rec['size_bytes']/1024:.1f} KB)")

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(list(existing.values()), f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()
