"""Post-publication native Windows testing against the verified 1.0.9 runtime.

Only synthetic credentials, locally generated media and public media URLs are
used. No user files, cloud accounts or cookies are accessed.
"""
from pathlib import Path
import hashlib, json, os, shutil, socket, subprocess, sys, time, urllib.request, urllib.error
from contextlib import contextmanager

ROOT=Path.cwd()
ART=ROOT/'runtime'
OUT=ROOT/'verification-evidence'
OUT.mkdir(exist_ok=True)
REPORT=OUT/'results.json'
FIX=Path(os.environ['RUNNER_TEMP'])/'zplay109-post-release'
FIX.mkdir(exist_ok=True)
APP=FIX/'Local'/'Programs'/'ZPLAY'
CFG=FIX/'Roaming'/'ZPLAY'
PROFILE=FIX/'Profile'
WEB=FIX/'web'
for p in (APP,PROFILE,WEB): p.mkdir(parents=True,exist_ok=True)
MEDIA=WEB/'fixture.mp4'
ENV=os.environ.copy()
ENV.update(LOCALAPPDATA=str(FIX/'Local'),APPDATA=str(FIX/'Roaming'),USERPROFILE=str(PROFILE))
res={}
def record(n,status,detail):
    res[n]={'status':status,'detail':detail}
    REPORT.write_text(json.dumps(res,indent=2),encoding='utf-8')
    print(f'{status}: {n}: {detail}',flush=True)
def run(args,timeout=45,env=ENV,check=True):
    p=subprocess.run(list(map(str,args)),env=env,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=timeout)
    if check and p.returncode:
        raise RuntimeError(f'{Path(str(args[0])).name} exited {p.returncode}')
    return p
def sha(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''): h.update(b)
    return h.hexdigest()
def case(n,fn,external=False):
    try:
        detail=fn()
        record(n,'PASS',detail)
    except Exception as e:
        record(n,'UNVERIFIED' if external else 'FAIL',str(e))
def port():
    with socket.socket() as s:
        s.bind(('127.0.0.1',0));return s.getsockname()[1]
@contextmanager
def daemon(args,hostport):
    p=subprocess.Popen(list(map(str,args)),env=ENV,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
        for i in range(80):
            if p.poll() is not None: raise RuntimeError('local fixture service exited')
            try:
                with socket.create_connection(('127.0.0.1',hostport),.2): break
            except OSError: time.sleep(.2)
        else: raise RuntimeError('local fixture service not ready')
        yield
    finally:
        p.terminate()
        try:p.wait(timeout=5)
        except subprocess.TimeoutExpired:p.kill();p.wait()
def verify_files():
    native=ART/'build-output'
    assert sha(native/'ZPLAY.exe')==(native/'ZPLAY.sha256').read_text().strip().lower(),'native executable hash mismatch'
    for name in ('ZPLAY.exe','ZPLAY.com','ffmpeg.exe','ffprobe.exe','rclone.exe','yt-dlp.exe','deno.exe'):
        shutil.copy2(native/name,APP/name)
    shutil.copytree(ART/'config',CFG,dirs_exist_ok=True)
    setup=ROOT/'published'/'ZPLAY_1.0.9_Setup_x64.exe'
    checksum=(ROOT/'published'/'ZPLAY_1.0.9_Setup_x64.sha256').read_text().split()[0].lower()
    assert sha(setup)==checksum,'published setup checksum mismatch'
    assert checksum=='d9f9b43f757372264ece41d084128186e142a46946257c44d40403148d494a70','public release differs from verified published asset'
    return 'public installer SHA-256 and original native binary SHA-256 match expected receipts'
def licenses():
    names=['LICENSE.GPL','Copyright','upstream-commit.txt','yt-dlp-LICENSES.txt','deno-LICENSE.md','FFmpeg-LICENSE.txt','rclone-LICENSE.txt']
    for name in names:
        assert (ART/'build-output'/name).stat().st_size>0,'missing '+name
    for name in ['ZPLAY-source.patch','THIRD_PARTY_LICENSES.txt']:
        assert (ART/name).stat().st_size>0,'missing '+name
    assert 'b0841e8c4d156b8403dc1876c4cbd9011eb583f3' in (ART/'build-output'/'upstream-commit.txt').read_text(),'wrong pinned revision'
    return 'GPL notice, pinned upstream revision, source patch and listed third-party license files present; not a legal compliance opinion'
def prepare():
    run([APP/'ffmpeg.exe','-nostdin','-v','error','-f','lavfi','-i','testsrc2=size=640x360:rate=24','-f','lavfi','-i','sine=frequency=440:sample_rate=48000','-t','12','-c:v','mpeg4','-q:v','4','-c:a','aac','-movflags','+faststart','-y',MEDIA])
def player(n,**kw):
    env=ENV.copy();env.update(ZPLAY_VERIFY_CASE=n,ZPLAY_VERIFY_MEDIA=str(MEDIA),ZPLAY_VERIFY_OUT=str(OUT),**kw)
    drive=ROOT/'verification/post-release-driver.lua'
    if n=='storage':
        drive=FIX/'media_library.lua';shutil.copy2(ROOT/'verification/post-release-driver.lua',drive)
    options=['--config-dir='+str(CFG),'--idle=yes','--loop-file=no','--loop-playlist=no','--keep-open=no','--hwdec=no','--ao=null','--msg-level=all=warn','--script='+str(drive)]
    options+=['--msg-level=all=warn,post_release_driver=info,media_library=info']
    if n=='visual':
        options+=['--load-scripts=no','--force-window=yes','--vo=gpu-next','--gpu-api=d3d11','--gpu-context=d3d11','--d3d11-warp=yes','--geometry=1280x720','--fullscreen=no']
        for script in ('media_library','zplay_mode','zplay_panels','modernz','cinema_menu'):
            options+=['--script='+str(CFG/'scripts'/(script+'.lua'))]
        options+=['--msg-level=all=warn,post_release_driver=info,zplay_mode=debug,zplay_panels=debug,media_library=info,vo=info']
    else:
        options+=['--load-scripts=no','--force-window=no','--vo=null']
        for script in ({'http':['online_video'],'public-http':['online_video'],'youtube':['online_video'],'download':['online_video','zplay_services'],'storage':['zplay_storage']}.get(n,[])):
            options+=['--script='+str(CFG/'scripts'/(script+'.lua'))]
    options+=['--script-opts=ytdl_hook-ytdl_path='+str(APP/'yt-dlp.exe')]
    if n=='youtube':options+=['--msg-level=all=warn,post_release_driver=info,ytdl_hook=debug']
    p=run([APP/'ZPLAY.com',*options],timeout=95,env=env,check=False)
    if n in ('visual','youtube'):
        # Only synthetic and unauthenticated public test media; exclude header/cookie lines.
        diagnostic='\n'.join(line for line in (p.stdout+'\n'+p.stderr).splitlines() if not any(secret in line.lower() for secret in ('authorization:', 'cookie:', 'http-header-fields','--cookies','access_token','signature=')))
        (OUT/(n+'-diagnostic.txt')).write_text(diagnostic,encoding='utf-8')
        for line in diagnostic.splitlines():
            if any(term in line.lower() for term in ('error','failed','not found','warn','sign in','bot','invalid','no video','pc mode','tv mode','view-mode')): print(line[:400],flush=True)
    marker=[line.strip() for line in (p.stdout+'\n'+p.stderr).splitlines() if 'PASS: '+n+' - ' in line or 'FAIL: '+n+' - ' in line]
    if p.returncode!=0:
        # Never upload unfiltered logs: storage uses ephemeral Basic-auth headers.
        raise RuntimeError(marker[-1] if marker else f'native exit {p.returncode}')
    if not any('PASS: '+n+' - ' in line for line in marker):raise RuntimeError('native test produced no pass marker')
    return marker[-1].split('PASS: ',1)[-1]
def verify_visual():
    detail=player('visual')
    hashes=set()
    for name in ('pc-hub','video-panel','audio-panel','tv-hub'):
        p=OUT/(name+'.png')
        assert p.stat().st_size>5000,'missing or empty screenshot '+name
        hashes.add(sha(p))
        # Probe actual PNG dimensions and pixel variation, not subjective quality.
        raw=subprocess.run([str(APP/'ffmpeg.exe'),'-nostdin','-v','error','-i',str(p),'-vf','scale=64:36','-frames:v','1','-f','rawvideo','-pix_fmt','rgb24','pipe:1'],capture_output=True,timeout=15,check=True).stdout
        assert len(raw)==64*36*3 and len(set(zip(raw[::3],raw[1::3],raw[2::3])))>40,'blank or uniform screenshot '+name
    assert len(hashes)==4,'duplicate screen captures'
    return detail+'; four non-uniform distinct PNGs captured (virtual Windows D3D11 WARP, not physical display)'
def network():
    p=port();url=f'http://127.0.0.1:{p}/fixture.mp4'
    with daemon([sys.executable,'-m','http.server',str(p),'--bind','127.0.0.1','--directory',WEB],p):
        case('Local HTTP via Online Video',lambda:player('http',ZPLAY_VERIFY_HTTP=url))
        def download():
            detail=player('download',ZPLAY_VERIFY_HTTP=url)
            files=list((PROFILE/'Downloads'/'ZPLAY').glob('*.mkv'))
            assert files and files[0].stat().st_size>10000,'no completed MKV found'
            probe=run([APP/'ffprobe.exe','-v','error','-show_streams','-of','json',files[0]])
            streams=json.loads(probe.stdout)['streams']
            assert any(s['codec_type']=='video' for s in streams),'download has no video stream'
            return detail+'; downloaded MKV contains video confirmed by bundled FFprobe'
        case('Authorized download via native queue',download)
def storage():
    p=port();pwd='fixture-only-'+os.urandom(8).hex();user='fixture-user'
    with daemon([APP/'rclone.exe','serve','webdav',WEB,'--addr',f'127.0.0.1:{p}','--user',user,'--pass',pwd],p):
        # Verify the server rejects unauthenticated access; use real rclone config.
        try:
            urllib.request.urlopen(f'http://127.0.0.1:{p}/fixture.mp4',timeout=5).close()
            raise RuntimeError('unauthenticated WebDAV request succeeded')
        except urllib.error.HTTPError as e:
            assert e.code==401,'wrong unauthenticated response'
        obscured=run([APP/'rclone.exe','obscure',pwd]).stdout.strip()
        (CFG/'storage.conf').write_text(f'[fixture]\ntype = webdav\nurl = http://127.0.0.1:{p}/\nvendor = other\nuser = {user}\npass = {obscured}\n',encoding='utf-8')
        listed=run([APP/'rclone.exe','--config',CFG/'storage.conf','lsjson','fixture:'])
        assert any(x['Name']=='fixture.mp4' for x in json.loads(listed.stdout)),'authenticated listing missing fixture'
        return player('storage')+'; authenticated WebDAV listing and native read-only stream, no external provider account'
if __name__=='__main__':
    case('Release and native file integrity',verify_files)
    case('License and source inventory',licenses)
    if res['Release and native file integrity']['status']!='PASS':sys.exit(1)
    prepare()
    case('Native local video playback',lambda:player('local'))
    network()
    case('Authenticated WebDAV browse and playback',storage)
    case('Windows PC/TV interface rendering',verify_visual)
    case('Public HTTPS media playback (MDN CC0 sample)',lambda:player('public-http',ZPLAY_VERIFY_PUBLIC='https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4'),external=True)
    case('Public YouTube playback (Big Buck Bunny)',lambda:player('youtube',ZPLAY_VERIFY_PUBLIC='https://www.youtube.com/watch?v=aqz-KE-bpKQ'),external=True)
    record('Physical PC / TV output','UNVERIFIED','Hosted Windows runner cannot verify physical display, GPU driver, HDMI or colour calibration')
    record('Individual cloud-provider sign-ins','UNVERIFIED','No personal accounts or credentials used; authenticated WebDAV is a controlled integration test')
    # Status is truthful; external/physical checks do not fail the automated build.
    sys.exit(1 if any(x['status']=='FAIL' for x in res.values()) else 0)
