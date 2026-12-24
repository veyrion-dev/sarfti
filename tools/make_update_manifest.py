#!/usr/bin/env python3
"""Build update-manifest.json for a Sarfti GitHub Release.

Usage:
  make_update_manifest.py --version 1.1.0 --base-url https://github.com/OWNER/REPO/releases/download/v1.1.0 \
      --min-supported 1 --notes-ar "..." --notes-en "..." \
      --abi arm64-v8a:1002:dist/sarfti-v1.1.0-arm64-v8a.apk[:dist/sarfti-v1.1.0-arm64-v8a.patch:1001] \
      --abi armeabi-v7a:1002:... --abi x86_64:1002:... \
      --out update-manifest.json

Each --abi is abi:versionCode:fullApkPath[:patchPath:patchFromVersionCode].
Hashes and sizes are computed from the actual files; URLs are
base-url + file name. The in-app updater verifies every byte against
this manifest before offering install.
"""
import argparse, hashlib, json, os, sys


def artifact(base_url, path):
    h = hashlib.sha256()
    size = 0
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
            size += len(chunk)
    return {
        "url": base_url.rstrip("/") + "/" + os.path.basename(path),
        "size": size,
        "sha256": h.hexdigest(),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", required=True)
    ap.add_argument("--base-url", required=True)
    ap.add_argument("--min-supported", type=int, default=0)
    ap.add_argument("--notes-ar", default="")
    ap.add_argument("--notes-en", default="")
    ap.add_argument("--abi", action="append", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    abis = {}
    for spec in args.abi:
        parts = spec.split(":")
        if len(parts) not in (3, 5):
            sys.exit(f"bad --abi spec: {spec}")
        abi, version_code, apk = parts[0], int(parts[1]), parts[2]
        entry = {
            "versionCode": version_code,
            "fullApk": artifact(args.base_url, apk),
        }
        if len(parts) == 5:
            entry["patch"] = artifact(args.base_url, parts[3])
            entry["patchFromVersionCode"] = int(parts[4])
        abis[abi] = entry

    manifest = {
        "version": args.version,
        "minSupportedVersionCode": args.min_supported,
        "releaseNotes": {"ar": args.notes_ar, "en": args.notes_en},
        "abis": abis,
    }
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    print(f"wrote {args.out} for {args.version}: {', '.join(abis)}")


if __name__ == "__main__":
    main()
