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
sys.path.insert(0, str(root / "cumulative-ui"))
from apply import expected_files
expected=expected_files(expected)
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


assert (release / "ZPLAY-UI-VERSION.txt").read_text().startswith("UI/configuration 1.0.9")
print("PASS: cumulative UI 1.0.9 configuration manifest verified.")
