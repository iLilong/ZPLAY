"""Apply the cumulative, validated 1.0.9 UI delta to the verified 1.0.8 release."""
import hashlib,json,re,shutil
from pathlib import Path
root=Path('release');ui=Path('ui-update/108');source=Path('cumulative-ui/config')
def raw(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def norm(p):return hashlib.sha256(p.read_text(encoding='utf-8-sig').encode('utf-8')).hexdigest()
manifest=root/'candidate-manifest.json'
m=json.loads(manifest.read_text(encoding='utf-8-sig'))
assert m['release']=='1.0.8'
entries={e['path']:e for e in m['files']}
for e in m['files']:assert raw(root/'config'/e['path'])==e['sha256'],e['path']
latest=json.loads(Path('cumulative-ui/manifest.json').read_text(encoding='utf-8'))
assert latest['ui_release']=='1.0.9'
delta={'scripts/cinema_menu.lua','scripts/modernz.lua','scripts/zplay_panels.lua','script-opts/mpv_ui_typography.lua','script-opts/mpv_ui_typography.zplay-original.lua'}
delta.update(e['path'] for e in latest['files'] if e['path'].startswith('shaders/'))
plans=[]
for e in latest['files']:
    rel=e['path']
    if rel not in delta:continue
    src=source/rel;dst=root/'config'/rel
    assert raw(src)==e['sha256'],rel
    prior=entries.get(rel,{})
    if dst.exists():
        assert rel in entries and raw(dst)==prior['sha256'],rel
    else:assert rel not in entries,rel
    allow=set(prior.get('allowed',[]))|set(e['known_normalized_sha256'])
    allow.update(v for v in (prior.get('sha256'),prior.get('normalized_sha256'),prior.get('baseline_sha256_normalized'),prior.get('preview_sha256')) if v)
    plans.append((rel,src,dst,{**prior,'path':rel,'sha256':raw(src),'normalized_sha256':norm(src),'allowed':sorted(allow)}))
assert {p[0] for p in plans}==delta
for rel,src,dst,e in plans:
    dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src,dst)
    local=ui/rel;local.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src,local)
    entries[rel]=e
m.update(release='1.0.9',files=list(entries.values()))
m['subtitle'].update({'sub-font-size':'50','sub-use-margins':'yes','sub-ass-force-margins':'yes'})
manifest.write_text(json.dumps(m,indent=2),encoding='utf-8')
p=root/'config/zplay.conf';s=p.read_text(encoding='utf-8-sig')
split=re.search(r'(?m)^[ \t]*\[[^\]\r\n]+\]',s);main,tail=(s[:split.start()],s[split.start():]) if split else (s,'')
for k,v in m['subtitle'].items():
    main=re.sub(r'(?im)^[ \t]*'+re.escape(k)+r'[ \t]*=.*(?:\n|$)','',main)
p.write_text(main.rstrip()+'\n\n# ZPLAY cumulative subtitle defaults\n'+''.join(k+'='+v+'\n' for k,v in m['subtitle'].items())+'\n'+tail,encoding='utf-8')
for e in m['files']:assert raw(root/'config'/e['path'])==e['sha256'],e['path']
# Keep the existing native workflow intact: update its extracted interaction fixture.
test=Path('tests/cumulative/hub.lua').read_text(encoding='utf-8').replace("local root='cumulative-ui/config/'","local root='108/'")
test="local native_ok,native=pcall(require,'mp')\nlocal ok,err=xpcall(function()\n"+test+"\nend,debug.traceback)\nif not ok then print(err) end\nif native_ok then native.commandv('quit',ok and '0' or '1') elseif not ok then error(err) end\n"
Path('ui-update/tests/native-test108.lua').write_text(test,encoding='utf-8')
(root/'START_HERE.txt').write_text('ZPLAY 1.0.9 Windows x64. Cumulative UI 1.0.9: strong V3 grain reduction, grouped Audio, direct Volume, clean menus and inline Playback speed. Close ZPLAY before installing ZPLAY_1.0.9_Setup_x64.exe. Custom scripts are preserved by the installer preflight; existing configuration and history remain.\n',encoding='utf-8')
print('PASS: cumulative 1.0.9 UI manifest, all 1.0.8 runtime files verified and retained except intended updates')
