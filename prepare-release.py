"""Transform the SHA-verified approved 1.0.0 payload into 1.0.1."""
import json
import shutil
import sys
from pathlib import Path

root=Path(__file__).resolve().parent
release=Path(sys.argv[1])
config=release / "config"
assert (config/"mpv.conf").is_file()
assert not (config/"zplay.conf").exists()
(config/"mpv.conf").rename(config/"zplay.conf")
for rule in json.loads((root/"migration-rules.json").read_text(encoding="utf-8")):
    f=config/rule["path"]
    old=rule["from"].encode("utf-8")
    new=rule["to"].encode("utf-8")
    data=f.read_bytes()
    if b"\r\n" in data:
        old=old.replace(b"\n",b"\r\n")
        new=new.replace(b"\n",b"\r\n")
    assert data.count(old)==1, f"Unexpected baseline in {f}"
    f.write_bytes(data.replace(old,new))
for src in (root/"release-overlay").rglob("*"):
    if src.is_file():
        target=release/src.relative_to(root/"release-overlay")
        assert not target.exists(), f"Unexpected collision: {target}"
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src,target)
shutil.copyfile(root/"zplay-source.patch",release/"ZPLAY-source.patch")
# Keep the previous portable command installer compatible for fresh installs.
p=release/"INSTALL_ZPLAY.ps1"
data=p.read_bytes().replace(b"1.0.0",b"1.0.1")
needle=b" $shipped=Join-Path $root 'config'"
assert data.count(needle)==1
data=data.replace(needle,b""" # Do not install an active MPV-named config. Preserve imported legacy data as backup.
 $legacy=Join-Path $configStage 'mpv.conf'
 if(Test-Path -LiteralPath $legacy -PathType Leaf){
  [IO.File]::Move($legacy,(Join-Path $configStage ('zplay.conf.imported-'+[Guid]::NewGuid().ToString('N')+'.bak')))
 }
"""+needle)
p.write_bytes(data)
(release/"START_HERE.txt").write_text(
"""ZPLAY 1.0.1 | Windows x64

Existing installations: use the separate ZPLAY_Setup.exe from the same
GitHub build to upgrade. Close ZPLAY first. The graphical installer migrates
%APPDATA%\\ZPLAY\\mpv.conf to zplay.conf and preserves custom settings and history.
Fresh installations may use the graphical installer or INSTALL_ZPLAY.cmd.

ZPLAY now natively loads zplay.conf; Ctrl+Alt+G opens it.
Custom portable/config-dir installations must rename their own config file.
The format and Lua API are unchanged. Original MPV files are untouched.

Default video scalers: spline36 / bilinear / mitchell, no frame blending or
extra shader effects by default. Ctrl+Alt+8 restores the minimum-load mode.
Action Detail: Ctrl+Alt+Shift+M toggles a lightweight, bounded local deblur
approximation; also available under Video/Picture > Motion clarity.
It enhances residual detail only, and may not help severe source motion blur.
Ctrl+Shift+M selects Clear Action (frame blending off).
No video files are modified.

No Docker, compiler or original MPV required on your computer.
GPL upstream source pinned to b0841e8c4d156b8403dc1876c4cbd9011eb583f3.
See ZPLAY-source.patch and build-output/LICENSE.GPL for licensing.
""",encoding="utf-8")
# Historical receipts in the approved payload remain historical, not release proof.
(release/"UPDATE_1.0.1.txt").write_text(
"Native config filename, conditional default scaling migration and optional Action Detail shader. All other approved runtime files retained. See BUILD_VERIFICATION.txt for this build's verification.\n",encoding="utf-8")
