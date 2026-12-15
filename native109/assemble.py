"""Apply only the approved preset selector to the verified full 1.0.8 release."""
import hashlib,json,shutil
from pathlib import Path
root=Path('release')
def raw(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def norm(p):return hashlib.sha256(p.read_text(encoding='utf-8-sig').encode('utf-8')).hexdigest()
manifest=root/'candidate-manifest.json'
m=json.loads(manifest.read_text(encoding='utf-8-sig'))
assert m['release']=='1.0.8'
rel='scripts/zplay_panels.lua'
dst=root/'config'/rel
src=Path('native109/zplay_panels.lua')
assert raw(dst)=='b78686f2a75edabac28fedcb6f91d2cf80aabd80727dc3e6b80e32e33dc0b84b'
assert raw(src)=='5c83d4df8da77a2b957d24e905a646854e5995176adfb1ffe22f315a5ea464b7'
for e in m['files']:
    assert raw(root/'config'/e['path'])==e['sha256'],e['path']
    if e['path']==rel:
        e['allowed']=sorted(set(e.get('allowed',[])+[norm(dst),raw(dst)]))
        e['sha256']=raw(src);e['normalized_sha256']=norm(src)
shutil.copyfile(src,dst)
shutil.copyfile(src,Path('ui-update/108')/rel)
m['release']='1.0.9'
manifest.write_text(json.dumps(m,indent=2),encoding='utf-8')
for e in m['files']:assert raw(root/'config'/e['path'])==e['sha256'],e['path']
p=root/'START_HERE.txt'
p.write_text(p.read_text(encoding='utf-8').replace('1.0.8','1.0.9'),encoding='utf-8')
print('PASS: only the approved preset script changed; all other runtime files retained')
