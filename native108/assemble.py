"""Assemble cumulative verified 1.0.8 defaults with original migration hashes."""
import hashlib,json,re,shutil
from pathlib import Path
root=Path('release')
ui=Path('ui-update')
old=json.loads((root/'candidate-manifest.json').read_text(encoding='utf-8-sig'))
latest=json.loads((ui/'108-manifest.json').read_text(encoding='utf-8-sig'))
def raw(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def norm(p):return hashlib.sha256(p.read_text(encoding='utf-8-sig').encode('utf-8')).hexdigest()
entries={e['path']:e for e in old['files']}
for e in latest['files']:
    rel=e['path'];src=ui/'108'/rel;dst=root/'config'/rel
    assert raw(src)==e['sha256'],rel
    assert norm(dst) in e['allowed'] or raw(dst)==e['sha256'],rel
    prior=entries.get(rel,{})
    allowed=set(e['allowed'])
    allowed.update(v for v in (prior.get('sha256'),prior.get('normalized_sha256'),prior.get('baseline_sha256_normalized'),prior.get('preview_sha256')) if v)
    shutil.copyfile(src,dst)
    entries[rel]={**prior,'path':rel,'sha256':raw(dst),'normalized_sha256':norm(dst),'baseline_sha256_normalized':prior.get('baseline_sha256_normalized',e['baseline']),'preview_sha256':prior.get('preview_sha256',''),'allowed':sorted(allowed)}
old.update(release='1.0.8',files=list(entries.values()),subtitle=latest['subtitle'],window=latest['window'])
(root/'candidate-manifest.json').write_text(json.dumps(old,indent=2),encoding='utf-8')
p=root/'config/zplay.conf'
s=p.read_text(encoding='utf-8-sig')
m=re.search(r'(?m)^[ \t]*\[[^\]\r\n]+\]',s)
main,tail=(s[:m.start()],s[m.start():]) if m else (s,'')
style={**latest['subtitle'],**latest['window']}
for k in [*style,'sub-outline-size']:
    main=re.sub(r'(?im)^[ \t]*'+re.escape(k)+r'[ \t]*=.*(?:\n|$)','',main)
p.write_text(main.rstrip()+'\n\n# ZPLAY 1.0.8 subtitle and window defaults\n'+''.join(k+'='+v+'\n' for k,v in style.items())+'\n'+tail,encoding='utf-8')
for e in old['files']:
    assert raw(root/'config'/e['path'])==e['sha256'],e['path']
(root/'START_HERE.txt').write_text('ZPLAY 1.0.8 Windows x64. Install using ZPLAY_1.0.8_Setup_x64.exe. Close ZPLAY before upgrading. Existing settings and history are preserved; recognized UI files are upgraded. Native engine based on pinned mpv 0.42.0.\n',encoding='utf-8')
# The intermediate release artifact is installer input, not the older BAT installer.
for name in ('INSTALL_ZPLAY.cmd','INSTALL_ZPLAY.ps1'):
    (root/name).unlink(missing_ok=True)
print('PASS: exact cumulative payload assembled')
