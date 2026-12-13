"""Ensure only documented changes were made to the approved runtime payload."""
from pathlib import Path
import json
import sys
import zipfile

release=Path(sys.argv[1])
baseline=Path(sys.argv[2]) if len(sys.argv)>2 else Path("setup.zip")
root=Path(__file__).resolve().parent.parent
rules=json.loads((root/"migration-rules.json").read_text(encoding="utf-8"))
expected={}
with zipfile.ZipFile(baseline) as z:
    for n in z.namelist():
        if n.startswith("config/") and not n.endswith("/"):
            path=n.replace("config/mpv.conf","config/zplay.conf")
            data=z.read(n)
            for rule in rules:
                if path=="config/"+rule["path"]:
                    old=rule["from"].encode()
                    new=rule["to"].encode()
                    if b"\r\n" in data:
                        old=old.replace(b"\n",b"\r\n")
                        new=new.replace(b"\n",b"\r\n")
                    assert data.count(old)==1, (path,old)
                    data=data.replace(old,new)
            expected[path]=data
for item in (root/"release-overlay/config").rglob("*"):
    if item.is_file():
        expected[str(item.relative_to(root/"release-overlay")).replace("\\","/")]=item.read_bytes()
import importlib.util
spec=importlib.util.spec_from_file_location("candidate_apply",root/"candidate/apply.py")
candidate=importlib.util.module_from_spec(spec);spec.loader.exec_module(candidate)
expected=candidate.overlay(expected)
actual={p.relative_to(release).as_posix():p.read_bytes()
        for p in (release/"config").rglob("*") if p.is_file()}
assert actual.keys()==expected.keys(), (actual.keys()-expected.keys(),expected.keys()-actual.keys())
for p,d in expected.items():
    assert actual[p]==d, f"Unexpected config change: {p}"
assert (release/"ZPLAY-source.patch").read_bytes()==(root/"zplay-source.patch").read_bytes()
main=(release/"config/zplay.conf").read_text(encoding="utf-8").split("[Picture - Suggested Adjustments]")[0]
for line in ["scale=spline36","cscale=bilinear","dscale=mitchell","interpolation=no","hwdec=auto-safe","glsl-shaders="]:
    assert line in main.splitlines(),line
print(f"PASS: {len(actual)} config files; approved content retained except exact documented updates and the cumulative release overlay.")
