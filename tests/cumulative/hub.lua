local function run()
local root='cumulative-ui/config/'
for _,name in ipairs({'media_library.lua','cinema_menu.lua','playback_speed.lua','zplay_panels.lua','modernz.lua','online_video.lua','zplay_storage.lua','zplay_services.lua'}) do
 local compiled,err=loadfile(root..'scripts/'..name);assert(compiled,err)
end
print('PASS: all eight Lua scripts compile in the native Lua runtime')
local observers={}
local bindings,messages,timers,events,commands,async,drawn,chooser={},{},{},{},{},{},nil,nil
local mousex,mousey,now=0,0,0
local props={['idle-active']=false,playlist={{filename='C:/media/A.mp4',title='Alpha'},{filename='C:/media/B.mkv',title='Beta'}},['playlist-pos']=0,['playlist-count']=2,volume=75,speed=1}
local mp={}
function mp.get_property(k,d)return props[k]~=nil and tostring(props[k]) or d end
function mp.get_property_number(k,d)return tonumber(props[k]) or d end
function mp.get_property_bool(k,d)if props[k]==nil then return d end;return props[k]==true end
function mp.get_property_native(k,d)return props[k]~=nil and props[k] or d end
function mp.set_property(k,v)props[k]=v;return true end
mp.set_property_bool=mp.set_property;mp.set_property_number=mp.set_property;mp.set_property_native=mp.set_property
function mp.commandv(...)commands[#commands+1]={...};return true end
function mp.command_native(a)if a[1]=='expand-path' then if a[2]:find('mpv_ui_typography',1,true) then return root..(a[2]:find('zplay-original',1,true) and 'script-opts/mpv_ui_typography.zplay-original.lua' or 'script-opts/mpv_ui_typography.lua') end;return '/tmp/zplay104-test-'..a[2]:gsub('[~/]','_') elseif a[1]=='escape-ass' or a[1]=='normalize-path' then return a[2] end;return true end
function mp.command_native_async(a,cb)async[#async+1]={a=a,cb=cb};return #async end
function mp.abort_async_command()end
function mp.get_osd_size()return 1280,720 end
function mp.get_mouse_pos()return mousex,mousey end
function mp.get_time()return now end
function mp.create_osd_overlay()return {update=function(s)drawn=s.data end,remove=function()drawn=nil end}end
function mp.register_script_message(n,f)messages[n]=f end
function mp.register_event(n,f)events[n]=f end
function mp.observe_property(k,t,f)observers[k]=f end
function mp.add_hook()end
function mp.add_timeout(t,f)timers[#timers+1]=f;return {kill=function()end,resume=function()end,is_enabled=function()return false end}end
mp.add_periodic_timer=mp.add_timeout
function mp.add_forced_key_binding(k,n,f)bindings[n]=f end
function mp.remove_key_binding(n)bindings[n]=nil end
function mp.osd_message()end
mp.msg={warn=function()end,error=function()end,info=function()end}
package.loaded.mp=mp;package.loaded['mp.msg']=mp.msg
package.loaded['mp.utils']={join_path=function(a,b)return a..'/'..b end,file_info=function(p)if p:find('C:/media/',1,true) then return {is_file=true,size=1024,mtime=1} end end,parse_json=function()return {}end,format_json=function()return '{}'end,getpid=function()return 12345 end,readdir=function()return {}end}
package.loaded['mp.input']={select=function(t)chooser=t end,get=function(t)chooser=t end,terminate=function()end}
package.loaded['mp.assdraw']={ass_new=function()local a={text='',x=0,y=0};for _,k in ipairs({'new_event','an','draw_start','rect_cw','round_rect_cw','move_to','line_to','draw_stop'})do a[k]=function()end end;a.pos=function(s,x,y)s.x=x;s.y=y end;a.append=function(s,v)s.text=s.text..v end;return a end}
local function has(name,arg)for _,c in ipairs(commands)do if c[1]==name and (arg==nil or c[2]==arg)then return true end end;return false end
local function reset()bindings={};messages={};timers={};events={};commands={};async={};drawn=nil;chooser=nil end
-- Playlist remains visible during active playback; real thumbnail jobs are queued.
dofile(root..'scripts/media_library.lua');messages.playlist()
assert(drawn and drawn:find('Alpha',1,true) and drawn:find('Beta',1,true),'Missing playlist titles')
assert(not drawn:find('C:/media/',1,true),'File paths unexpectedly visible')
assert(drawn:find('\\alpha&H00&',1,true),'Playlist background not opaque')
assert(#async==1,'Expected exactly one asynchronous thumbnail request, got '..#async)
local args=async[1].a.args
assert(async[1].a.name=='subprocess' and async[1].a.playback_only==false,'Thumbnail request should survive active playback')
local function arg_after(name)
 for i,v in ipairs(args) do if v==name then return args[i+1] end end
end
if package.config:sub(1,1)=='\\' then
 assert(args[1]=='powershell.exe','Windows thumbnail helper not selected')
 assert(arg_after('-File'):find('gallery_thumbnail.ps1',1,true),'Wrong helper path')
 assert(arg_after('-MediaPath')=='C:/media/A.mp4','Wrong media input')
 assert(arg_after('-OutputPath'):match('%.bgra$'),'Wrong thumbnail output path')
 assert(tonumber(arg_after('-Width'))>0 and tonumber(arg_after('-Height'))>0,'Invalid thumbnail size')
else
 assert(args[1]=='ffmpeg' and arg_after('-i')=='C:/media/A.mp4','Wrong FFmpeg input')
 assert(arg_after('-pix_fmt')=='bgra' and args[#args]:match('%.bgra$'),'Wrong FFmpeg output')
end
print('PASS: platform-specific thumbnail request arguments')
async[1].cb(false,{status=1})
assert(#async==2,'Failed preview must not block the next item')
now=3;async[2].cb(false,{status=1})
assert(#async==3,'Failed first item must be retried after cooldown')
assert(async[3].a.args[1]==args[1],'Retry must use the same decoder')
print('PASS: failed thumbnail requests do not block other items and retry after cooldown')
mousex,mousey=320,215;now=4;bindings.library_click();assert(not has('playlist-play-index'));now=4.2;bindings.library_click();assert(has('playlist-play-index',0));assert(drawn==nil)
messages.playlist();bindings.library_context();assert(chooser and chooser.items[1]=='Add files');assert(#chooser.items==8);chooser.submit(3);timers[#timers]();assert(has('playlist-play-index',0));
print('PASS: opaque playlist, no file paths, local asynchronous thumbnails during playback, double-click and contextual operations')
messages.gallery();assert(drawn:find('Continue Watching',1,true) and drawn:find('Recent Additions',1,true),'Missing home rows');assert(drawn:find('Open File',1,true) and drawn:find('Open Folder',1,true) and drawn:find('Online Video',1,true),'Missing home actions');assert(drawn:find('Montserrat Thin',1,true),'Original font lost');assert(drawn:find('Alpha',1,true) and drawn:find('Beta',1,true),'Real queue items absent');assert(not drawn:find('Movies',1,true) and not drawn:find('TV Shows',1,true),'Duplicate sidebar labels');print('PASS: Home labels, actual queue thumbnails and original typography')
-- Hub services stay rendered, share the original search field and expose one playlist destination.
local function sent(target,action,arg)
 for _,c in ipairs(commands) do if c[1]=='script-message-to' and c[2]==target and c[3]==action and (arg==nil or c[4]==arg) then return true end end;return false
end
messages.playlist();assert(drawn:find('Current Queue',1,true) and drawn:find('Saved Playlists',1,true),'Missing merged playlist views')
messages.playlists();assert(drawn:find('Saved Playlists',1,true),'Saved lists inaccessible')
messages.movies();assert(not drawn:find('TV Shows',1,true),'Legacy category not merged')
commands={};messages.storage();assert(drawn:find('Connected Storage',1,true) and drawn:find('Search media',1,true) and drawn:find('Montserrat Thin',1,true),'Storage did not stay inside Hub');assert(sent('zplay_storage','hub-open'))
local old_parse=package.loaded['mp.utils'].parse_json
package.loaded['mp.utils'].parse_json=function(raw)if raw=='storage-fixture' then return {rows={{name='Test storage'}},crumb='Connected accounts',notice='Ready'} end;return old_parse(raw)end
messages['storage-state']('storage-fixture');assert(drawn:find('Test storage',1,true));bindings.library_enter();assert(sent('zplay_storage','hub-activate','1'))
messages.online();assert(drawn:find('Video quality',1,true) and drawn:find('4320p',1,true) and drawn:find('Search online videos',1,true),'Online page not integrated');assert(sent('zplay_storage','hub-close'))
bindings.library_search();bindings.library_text({key_text='https://example.com/movie.mp4',event='press'});bindings.library_enter();assert(drawn:find('https://example.com/movie.mp4',1,true),'Shared URL entry not rendered');assert(drawn:find('Montserrat Thin',1,true),'Search font changed')
messages.gallery();bindings.library_search();bindings.library_text({key_text='https://example.com/test.mp4',event='press'});bindings.library_enter();assert(drawn:find('Video quality',1,true) and drawn:find('https://example.com/test.mp4',1,true),'URL in global search did not route to online page')
bindings.library_search();bindings.library_text({key_text='test query',event='press'});bindings.library_enter();local request=async[#async];assert(request.a.args[#request.a.args]=='ytsearch10:test query','Keyword query not dispatched through resolver')
package.loaded['mp.utils'].parse_json=function(raw)if raw=='online-fixture' then return {entries={{title='Example result',url='https://example.com/test.mp4'}}} end;return old_parse(raw)end
request.cb(true,{status=0,stdout='online-fixture'});assert(drawn:find('Example result',1,true),'Online results not rendered');bindings.library_enter();assert(sent('online_video','hub-play','https://example.com/test.mp4'))
package.loaded['mp.utils'].parse_json=old_parse
print('PASS: merged navigation, integrated storage, shared thin search, URL routing and mocked keyword results')
-- Downloads uses the same Hub canvas and search field; no suspend or external overlay.
commands={};messages.downloads()
assert(drawn and drawn:find('Resume / Retry',1,true) and drawn:find('Search media',1,true) and drawn:find('Montserrat Thin',1,true) and drawn:find('23170B',1,true),'Downloads not integrated')
assert(sent('zplay_services','hub-open') and not sent('media_library','suspend'))
package.loaded['mp.utils'].parse_json=function(raw)
 if raw=='download-fixture' then return {rows={{title='Example download',status='Running',progress='35%',container='mkv'}},format='mkv',notice='Ready'} end
 return old_parse(raw)
end
messages['downloads-state']('download-fixture');assert(drawn:find('Example download',1,true) and drawn:find('35%',1,true))
-- At 1280x720, first action is the Pause tile.
local scale=math.min(1280/920,720/520,1.65)
mousex,mousey=220*scale,135*scale;bindings.library_click()
assert(sent('zplay_services','hub-action','pause'),'Pause not routed to backend')
messages.gallery();assert(sent('zplay_services','hub-close') and drawn:find('Continue Watching',1,true))
package.loaded['mp.utils'].parse_json=old_parse
print('PASS: Downloads integrated with shared background, search, state, progress and action routing')
-- Actual routing logic for the native CLOSE_WIN binding and playback X message.
commands={};props['idle-active']=false;messages['close-window']();assert(has('stop','keep-playlist') and not has('quit'),'Playback X must keep queue and process')
local save_index,stop_index
for i,c in ipairs(commands) do if c[1]=='write-watch-later-config' then save_index=i elseif c[1]=='stop' then stop_index=i end end
assert(save_index and stop_index and save_index<stop_index,'Watch-later state must be saved before persistent-idle stop')
print('PASS: save native resume state before stop')
local n=#commands;bindings.zplay_window_close();assert(#commands==n,'Repeated X during stop must not exit')
props['idle-active']=true;observers['idle-active']('idle-active',true);assert(drawn and drawn:find('Continue Watching',1,true),'Hub did not return after stop')
commands={};bindings.zplay_window_close();assert(has('quit'),'Idle Hub X must exit')
commands={};props['idle-active']=false;observers['idle-active']('idle-active',false);bindings.zplay_window_close();assert(has('stop','keep-playlist') and not has('quit'),'Windows close during playback must stop only')
assert(has('write-watch-later-config'),'Native close must explicitly save position')
props['idle-active']=true;observers['idle-active']('idle-active',true)
commands={};props['idle-active']=false;props['save-position-on-quit']=false;observers['idle-active']('idle-active',false);bindings.zplay_window_close();assert(has('stop','keep-playlist') and not has('write-watch-later-config'),'Respect disabled position saving')
props['save-position-on-quit']=nil;props['idle-active']=true;observers['idle-active']('idle-active',true)
local f=assert(io.open(root..'scripts/modernz.lua','rb'));local osc=f:read('*a');f:close();assert(osc:find('mp.commandv("script-message-to", "media_library", "close-window")',1,true),'ModernZ X not wired')
print('PASS: playback X and CLOSE_WIN preserve queue, duplicate close guarded, Hub returns and idle X exits')
reset();dofile(root..'scripts/online_video.lua');messages.open();assert(sent('media_library','online'),'Online legacy open not routed to Hub');commands={};messages['hub-play']('https://example.com/sample.mp4','5');assert(has('loadfile','https://example.com/sample.mp4'),'Valid online URL not dispatched');commands={};messages['hub-play']('file:///secret','1');assert(not has('loadfile'),'Invalid scheme accepted');messages['hub-download']('https://example.com/sample.mp4','5');assert(sent('zplay_services','download','https://example.com/sample.mp4'));print('PASS: integrated online backend URL validation and download routing')
reset();dofile(root..'scripts/zplay_storage.lua');messages.open();assert(sent('media_library','storage'),'Storage legacy open not routed to Hub');commands={};messages['hub-open']();assert(sent('media_library','storage-state'),'Storage backend did not publish Hub state');assert(not sent('media_library','suspend'),'Storage still suspends Hub');print('PASS: storage backend state bridge without Hub suspension')
reset();dofile(root..'scripts/zplay_services.lua')
messages.downloads();assert(sent('media_library','downloads') and not sent('media_library','suspend'),'Legacy Downloads must open Hub')
commands={};messages['hub-open']();assert(sent('media_library','downloads-state'),'Download backend state not published')
assert(drawn==nil and next(bindings)==nil,'Download backend owns an overlay or input bindings')
commands={};messages['hub-action']('format','0');assert(sent('media_library','downloads-state'))
commands={};messages['hub-close']();messages['hub-action']('format','0');assert(not sent('media_library','downloads-state'),'Hidden backend accepts actions')
print('PASS: download backend state bridge, no competing overlay or bindings')
reset();dofile(root..'scripts/playback_speed.lua');messages['open-volume']();assert(drawn:find('23170B',1,true) and drawn:find('D8B9D5',1,true));bindings.ps_up();assert(props.volume==76);messages.open();assert(drawn:find('23170B',1,true));print('PASS: shared vertical sliders and volume adjustment')

end
run()
