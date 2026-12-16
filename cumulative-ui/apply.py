"""Build-time, exact-hash cumulative configuration overlay (not a user-config updater)."""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parent
def digest(data):
    return hashlib.sha256(data).hexdigest()

def validated_entries():
    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["ui_release"] == "1.0.9"
    entries = {}
    for e in manifest["files"]:
        rel = Path(e["path"])
        assert not rel.is_absolute() and ".." not in rel.parts
        assert e["path"] not in entries
        data = (ROOT / "config" / rel).read_bytes()
        assert digest(data) == e["sha256"], e["path"]
        entries[e["path"]] = (e, data)
    assert set(entries) == {p.relative_to(ROOT / "config").as_posix() for p in (ROOT / "config").rglob("*") if p.is_file()}
    return entries

def expected_files(base):
    # Verify all predecessor hashes before replacing a single file.
    entries = validated_entries()
    for rel, (entry, _) in entries.items():
        key = "config/" + rel
        observed = digest(base[key]) if key in base else None
        assert observed == entry["baseline_sha256"], ("Unexpected 1.0.2 baseline", rel, observed)
    return {**base, **{"config/" + rel: data for rel, (_, data) in entries.items()}}

def apply(release):
    config = release / "config"
    base = {p.relative_to(release).as_posix(): p.read_bytes() for p in config.rglob("*") if p.is_file()}
    merged = expected_files(base)
    for rel, data in merged.items():
        if base.get(rel) == data:
            continue
        target = release / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    (release / "ZPLAY-UI-VERSION.txt").write_text("UI/configuration 1.0.9\nNative engine 1.0.2 (unchanged)\n", encoding="utf-8")
    (release / "cumulative-ui-manifest.json").write_bytes((ROOT / "manifest.json").read_bytes())
