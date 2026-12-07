"""Build the launcher's content-addressed manifest and publish it without PowerShell."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import urllib.request

REPO = "IstikFramer/ASTRALIS-Game"
TAG = "civilization-current"
MANIFEST = "game-manifest.json"
REQUIRED = {"ASTRALIS.exe", "ASTRALIS.pck"}

def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

def gh(*args, parse=False, payload=None):
    cmd = ["gh", *args]
    p = subprocess.run(cmd, input=json.dumps(payload) if payload is not None else None,
                       text=True, capture_output=True, check=False)
    if p.returncode:
        raise RuntimeError(f"GitHub CLI failed ({p.returncode}): {' '.join(args)}\n{p.stderr}")
    return json.loads(p.stdout) if parse else p.stdout

def api(endpoint, method="GET", payload=None):
    args = ["api", "--method", method, endpoint]
    if payload is not None:
        args += ["--input", "-"]
    return gh(*args, parse=True, payload=payload)

def pack(build, output, version):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("Invalid version")
    build, output = build.resolve(), output.resolve()
    if not build.is_dir() or output == build or build in output.parents:
        raise ValueError("Invalid input or output directory")
    output.mkdir(parents=True, exist_ok=True)
    records = []
    for path in sorted(build.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(build).as_posix()
        if path.is_symlink() or rel.lower() == ".installed.json" or path.stat().st_size >= 2**31:
            raise ValueError(f"Unsupported file: {rel}")
        sha = digest(path)
        asset = sha + ".bin"
        shutil.copyfile(path, output / asset)
        records.append(dict(path=rel, size=path.stat().st_size, sha256=sha, asset=asset))
    if not REQUIRED.issubset({r["path"] for r in records}):
        raise ValueError("Incomplete tested Windows game")
    manifest = dict(schema=1, version=version, entrypoint="ASTRALIS.exe", files=records)
    (output / MANIFEST).write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Packaged {len(records)} files.", flush=True)
    return manifest

def releases():
    pages = gh("api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100", parse=True)
    return [release for page in pages for release in page]

def assets(release_id):
    pages = gh("api", "--paginate", "--slurp",
               f"repos/{REPO}/releases/{release_id}/assets?per_page=100", parse=True)
    return {a["name"]: a for page in pages for a in page}

def fetch_asset(asset, target):
    with target.open("wb") as stream:
        p = subprocess.run(["gh", "api", "-H", "Accept: application/octet-stream",
                            f"repos/{REPO}/releases/assets/{asset['id']}"],
                           stdout=stream, stderr=subprocess.PIPE, check=False)
    if p.returncode:
        raise RuntimeError(p.stderr.decode("utf-8", "replace"))

def upload(release, path):
    from urllib.parse import urlencode
    url = release["upload_url"].split("{", 1)[0] + "?" + urlencode({"name": path.name})
    # Token is sent only to the official GitHub upload endpoint.
    if not url.startswith("https://uploads.github.com/"):
        raise ValueError("Unexpected upload host")
    print(f"Uploading {path.name} ({path.stat().st_size} bytes)", flush=True)
    with path.open("rb") as stream:
        request = urllib.request.Request(url, data=stream, method="POST", headers={
            "Authorization": "Bearer " + os.environ["GH_TOKEN"],
            "Content-Type": "application/octet-stream",
            "Content-Length": str(path.stat().st_size),
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "ASTRALIS-Civilization-CI",
        })
        with urllib.request.urlopen(request, timeout=180) as response:
            result = json.load(response)
    if result["size"] != path.stat().st_size:
        raise RuntimeError("Uploaded asset size mismatch")

def version_key(version):
    return tuple(map(int, version.split(".")))

def fingerprint(manifest):
    return (manifest["schema"], manifest["version"], manifest["entrypoint"],
            sorted((r["path"], r["size"], r["sha256"], r["asset"]) for r in manifest["files"]))

def publish(build, version):
    if os.environ.get("GITHUB_REPOSITORY") != REPO:
        raise RuntimeError("Wrong release repository")
    with tempfile.TemporaryDirectory(prefix="astralis-") as directory:
        out = Path(directory)
        manifest = pack(build, out, version)
        release = next((r for r in releases() if r["tag_name"] == TAG), None)
        if release is None:
            release = api(f"repos/{REPO}/releases", "POST", {
                "tag_name": TAG, "target_commitish": os.environ["GITHUB_SHA"],
                "name": "ASTRALIS Civilization delivery", "draft": True,
                "prerelease": False, "make_latest": "false",
                "body": "Verified civilization files and launcher manifest."
            })
        release_id = release["id"]
        existing = assets(release_id)
        same = False
        if MANIFEST in existing:
            previous_path = out / "previous.json"
            fetch_asset(existing[MANIFEST], previous_path)
            previous = json.loads(previous_path.read_text(encoding="utf-8-sig"))
            if version_key(previous["version"]) > version_key(version):
                raise RuntimeError("Refusing to downgrade the release")
            if previous["version"] == version:
                if fingerprint(previous) != fingerprint(manifest):
                    raise RuntimeError("Same version already published with different content. Increase the version.")
                same = True
        binaries = sorted(out.glob("*.bin"))
        if len(existing) + sum(p.name not in existing for p in binaries) + int(MANIFEST not in existing) > 1000:
            raise RuntimeError("Release asset limit exceeded")
        for path in binaries:
            if path.name in existing:
                if existing[path.name]["size"] != path.stat().st_size:
                    raise RuntimeError(f"Existing asset size mismatch: {path.name}")
            else:
                upload(release, path)
        current = assets(release_id)
        for record in manifest["files"]:
            asset = current.get(record["asset"])
            if not asset or asset["size"] != record["size"]:
                raise RuntimeError(f"Incomplete release: {record['path']}")
            remote_digest = asset.get("digest")
            if remote_digest and remote_digest != "sha256:" + record["sha256"]:
                raise RuntimeError(f"Remote hash mismatch: {record['path']}")
        if not same:
            if MANIFEST in current:
                gh("api", "--method", "DELETE", f"repos/{REPO}/releases/assets/{current[MANIFEST]['id']}")
            upload(release, out / MANIFEST)
        if release["draft"]:
            api(f"repos/{REPO}/releases/{release_id}", "PATCH",
                {"draft": False, "make_latest": "false"})
        verify_public(manifest)
        print(f"ASTRALIS_PUBLIC_GAME_READY {version}", flush=True)

def public_download(name, target):
    url = f"https://github.com/{REPO}/releases/download/{TAG}/{name}"
    for attempt in range(5):
        try:
            subprocess.run(["curl", "-fLsS", "--connect-timeout", "20", "--max-time", "180",
                            url, "-o", str(target)], check=True)
            return
        except subprocess.CalledProcessError:
            if attempt == 4:
                raise
            time.sleep(3 * (attempt + 1))

def verify_public(expected):
    with tempfile.TemporaryDirectory(prefix="astralis-verify-") as directory:
        folder = Path(directory)
        public_download(MANIFEST, folder / MANIFEST)
        actual = json.loads((folder / MANIFEST).read_text(encoding="utf-8-sig"))
        if fingerprint(actual) != fingerprint(expected):
            raise RuntimeError("Public manifest does not match the tested build")
        for record in actual["files"]:
            target = folder / record["asset"]
            if not target.exists():
                public_download(record["asset"], target)
            if target.stat().st_size != record["size"] or digest(target) != record["sha256"]:
                raise RuntimeError(f"Public SHA-256 verification failed: {record['path']}")

def self_test():
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        build = root / "build"
        build.mkdir()
        (build / "ASTRALIS.exe").write_bytes(b"fixture executable")
        (build / "ASTRALIS.pck").write_bytes(b"fixture package")
        out = root / "out"
        m = pack(build, out, "0.1.0")
        assert len(m["files"]) == 2
        for record in m["files"]:
            assert digest(out / record["asset"]) == record["sha256"]
        assert fingerprint(m) == fingerprint(json.loads((out / MANIFEST).read_text()))
        print("PASS: launcher manifest packaging and SHA-256 checks")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--build", type=Path)
    parser.add_argument("--version", default="0.1.0")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    elif args.build and args.output:
        pack(args.build, args.output, args.version)
    elif args.build:
        publish(args.build, args.version)
    else:
        parser.error("--build is required")
