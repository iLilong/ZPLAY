"""Checksum-verified overlay on the 1.0.2 runtime, before installation."""
import hashlib,json,re,zipfile
from pathlib import Path,PurePosixPath
ROOT=Path(__file__).resolve().parent
HASH="074afda850276b27c7b67322bdb68e25b9974cf0504c174ef02778a7f9a70869"
def sha(b):return hashlib.sha256(b).hexdigest()
def normalized(b):return sha(b.decode("utf-8-sig").replace("\r\n","\n").encode())
def bundle():
    zpath=ROOT/"source.zip"
    assert sha(zpath.read_bytes())==HASH, "Source archive checksum mismatch"
    with zipfile.ZipFile(zpath) as z:
        manifest=json.loads(z.read("candidate-manifest.json"))
        assert manifest["release"]=="1.0.3" and manifest["base"]=="1.0.2"
        changes={}
        for e in manifest["files"]:
            p=PurePosixPath(e["path"])
            assert not p.is_absolute() and ".." not in p.parts and len(p.parts)<=2
            assert p.parts[0] in ("scripts","script-opts") or str(p) in ("input.conf","menu.conf")
            b=z.read("payload/"+str(p))
            assert sha(b)==e["sha256"] and normalized(b)==e["normalized_sha256"],p
            changes[str(p)]=b
        tests={n:z.read(n) for n in ("test-candidate.lua","test-services.py")}
    return manifest,changes,tests
STYLE={"osd-font":'"Montserrat Thin"',"osd-font-size":"32","osd-bold":"no","osd-border-size":"0","osd-shadow-offset":"0","sub-font":'"Montserrat Thin"',"sub-font-size":"32","sub-scale-by-window":"no","sub-scale":"1","sub-bold":"no","sub-border-size":"0.35","sub-shadow-offset":"0","sub-color":'"#FFF5EFDB"',"sub-ass-override":"strip","secondary-sub-ass-override":"strip"}
def style(b):
    text=b.decode("utf-8-sig").replace("\r\n","\n")
    m=re.search(r"(?m)^[ \t]*\[[^\]\r\n]+\]",text)
    main,tail=(text[:m.start()],text[m.start():]) if m else (text,"")
    for k in STYLE:main=re.sub(r"(?im)^[ \t]*"+re.escape(k)+r"[ \t]*=.*(?:\n|$)","",main)
    main=main.rstrip()+"\n\n# ZPLAY 1.0.3 unified typography\n"+"".join(f"{k}={v}\n" for k,v in STYLE.items())
    return (main+"\n"+tail).encode()
def overlay(files):
    manifest,changes,_=bundle()
    for e in manifest["files"]:
        p="config/"+e["path"]; old=e.get("baseline_sha256_normalized")
        if old:assert p in files and normalized(files[p])==old, f"Unknown baseline: {p}"
        else:assert p not in files,f"Unexpected collision: {p}"
        files[p]=changes[e["path"]]
    files["config/zplay.conf"]=style(files["config/zplay.conf"])
    return files
def apply_to_release(release):
    release=Path(release)
    data={p.relative_to(release).as_posix():p.read_bytes() for p in (release/"config").rglob("*") if p.is_file()}
    output=overlay(data)
    for k,v in output.items():
        p=release/k;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(v)
    manifest,_,tests=bundle()
    (release/"candidate-manifest.json").write_text(json.dumps(manifest,indent=2),encoding="utf-8")
    td=ROOT/"generated-tests";td.mkdir(exist_ok=True)
    # Windows FFmpeg DASH muxer must receive a relative manifest path in its
    # own working directory. Keep the test real; preflight its served fragments.
    fixture=tests["test-services.py"].decode("utf-8")
    old=",'-seg_duration','1',dash/'test.mpd'])"
    new=",'-seg_duration','1','-init_seg_name','init-stream$RepresentationID$.m4s','-media_seg_name','chunk-stream$RepresentationID$-$Number%05d$.m4s','test.mpd'],cwd=dash)"
    assert fixture.count(old)==1, "Unexpected DASH fixture baseline"
    fixture=fixture.replace(old,new)
    old="        # Worker locates yt-dlp under per-user Programs/ZPLAY. Create a fixture install."
    new="""        # Fail early with the exact missing fixture path rather than mistaking
        # a broken test server for a downloader regression.
        names=['test.mpd','init-stream0.m4s','init-stream1.m4s','chunk-stream0-00001.m4s','chunk-stream1-00001.m4s']
        print('DASH fixture files:', sorted(p.name for p in dash.iterdir()),flush=True)
        for name in names:
            assert (dash/name).is_file(), f'Missing DASH fixture: {name}'
            with request(f'http://127.0.0.1:{http.server_address[1]}/{name}') as response:
                assert response.status==200 and response.read(),name
        # Worker locates yt-dlp under per-user Programs/ZPLAY. Create a fixture install."""
    assert fixture.count(old)==1
    fixture=fixture.replace(old,new)
    old="        merged=out/'merged.mkv';assert merged.is_file()"
    new="""        merged=out/'merged.mkv'
        if not merged.is_file():
            for suffix in ('.stdout','.stderr'):
                log=pathlib.Path(str(request_file)+suffix)
                if log.exists():print(log.read_text(encoding='utf-8',errors='replace')[-12000:],flush=True)
            raise AssertionError('Download worker did not create merged.mkv')"""
    assert fixture.count(old)==1
    tests["test-services.py"]=fixture.replace(old,new).encode("utf-8")
    for k,v in tests.items():(td/k).write_bytes(v)
