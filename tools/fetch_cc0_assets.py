#!/usr/bin/env python3
"""Universal verified CC0 asset fetcher fallback for GitHub Actions if Git LFS quota is ever reached."""
import hashlib
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def is_lfs_pointer(path: str) -> bool:
    if not os.path.exists(path) or os.path.getsize(path) > 1024:
        return False
    try:
        with open(path, "rb") as f:
            head = f.read(64)
        return head.startswith(b"version https://git-lfs.github.com/spec/")
    except OSError:
        return False


def main():
    manifest_path = os.path.join(ROOT, "settings", "asset_manifest.json")
    if not os.path.exists(manifest_path):
        print("No asset_manifest.json found; nothing to fetch.")
        return
    items = json.loads(open(manifest_path, "r", encoding="utf-8").read())
    restored = 0
    for item in items:
        dest = os.path.join(ROOT, item["dest"])
        if os.path.exists(dest) and not is_lfs_pointer(dest) and os.path.getsize(dest) == item.get("size_bytes", -1):
            continue
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        req = urllib.request.Request(item["url"], headers={"User-Agent": "FantasyRPG-CIFallback/1.0"})
        with urllib.request.urlopen(req, timeout=90) as r:
            data = r.read()
        sha = hashlib.sha256(data).hexdigest()
        if item.get("sha256") and sha != item["sha256"]:
            raise RuntimeError(f"SHA256 mismatch for {item['dest']}: expected {item['sha256']}, got {sha}")
        with open(dest, "wb") as f:
            f.write(data)
        restored += 1
        print(f"Restored {item['dest']} ({len(data)/1024:.1f} KB)")
    print(f"Fallback verification complete: {restored} files fetched.")


if __name__ == "__main__":
    main()
