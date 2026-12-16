-- Integration driver: uses the native player and packaged service scripts.
local mp=require 'mp'
local utils=require 'mp.utils'
local case=assert(os.getenv('ZPLAY_VERIFY_CASE'))
local fixture=assert(os.getenv('ZPLAY_VERIFY_MEDIA'))
local http=os.getenv('ZPLAY_VERIFY_HTTP')
local public=os.getenv('ZPLAY_VERIFY_PUBLIC')
local output=assert(os.getenv('ZPLAY_VERIFY_OUT'))
local done=false
local function finish(ok,why)
 if done then return end
 done=true
 print((ok and 'PASS: ' or 'FAIL: ')..case..' - '..why)
 mp.commandv('quit',ok and '0' or '1')
end
local function msg(script,action,...)
 return mp.commandv('script-message-to',script,action,...)
end
local function later(n,f) mp.add_timeout(n,function()
 if done then return end
 local ok,err=pcall(f);if not ok then finish(false,tostring(err)) end
end) end
local function poll(fn,attempts,label)
 local ok,v=pcall(fn)
 if not ok then finish(false,tostring(v))
 elseif v then finish(true,label)
 elseif attempts<1 then finish(false,'timed out: '..label)
 else later(.25,function()poll(fn,attempts-1,label)end) end
end
local function decoded()
 return (mp.get_property_number('time-pos',0) or 0)>.4
 and (mp.get_property_number('video-params/w',0) or 0)>0
end
local function playback()
 poll(decoded,160,'video decoded and playback clock advanced')
end
mp.register_event('end-file',function(e)
 if not done and e.reason=='error' then finish(false,'native playback reported an error') end
end)
if case=='storage' then
 -- The actual storage backend sends rows to media_library. This observer
 -- selects a real authenticated remote/file; no backend is mocked.
 local stage=0
 mp.register_script_message('storage-state',function(raw)
  local d=utils.parse_json(raw)
  if not d or type(d.rows)~='table' then return end
  if stage==0 then
   for i,r in ipairs(d.rows)do if r.name=='fixture' then stage=1;later(.15,function()msg('zplay_storage','hub-activate',tostring(i))end);return end end
  elseif stage==1 then
   for i,r in ipairs(d.rows)do if r.name=='fixture.mp4' then stage=2;later(.15,function()msg('zplay_storage','hub-activate',tostring(i))end);return end end
  end
 end)
 later(.5,function()msg('zplay_storage','hub-open');playback()end)
elseif case=='download' then
 later(.5,function()
  msg('online_video','hub-download',http,1)
  local queue=mp.command_native({'expand-path','~~/zplay-download-queue.json'})
  poll(function()
   local f=io.open(queue,'rb');if not f then return false end
   local q=utils.parse_json(f:read('*a'));f:close()
   if type(q)~='table' then return false end
   for _,e in ipairs(q)do
    if e.status=='Complete' then return true end
    if e.status=='Failed' or e.status=='Unavailable' then error('download backend reported '..e.status) end
   end
   return false
  end,240,'real download queue reached Complete')
 end)
elseif case=='visual' then
 local function shot(name)
  assert(mp.get_property_bool('vo-configured',false),'video output not configured')
  local w,h=mp.get_osd_size();assert(w and h and w>=320 and h>=180,'window unavailable')
  local ok=mp.commandv('screenshot-to-file',output..'/'..name..'.png','window')
  assert(ok,'window screenshot command failed')
 end
 mp.register_event('file-loaded',function()
  later(1.2,function()
   mp.set_property_bool('pause',true)
   msg('zplay_mode','pc')
   msg('media_library','gallery')
   later(1,function()
    local actual=mp.get_property_native('user-data/zplay/view-mode');assert(actual=='pc','PC mode not entered: '..tostring(actual))
    shot('pc-hub')
    msg('media_library','suspend');msg('zplay_panels','video')
    later(.8,function()
     shot('video-panel');msg('zplay_panels','close');msg('zplay_panels','audio')
     later(.8,function()
      shot('audio-panel');msg('zplay_panels','close');msg('zplay_mode','tv')
      msg('media_library','gallery')
      later(1.2,function()
       local actual=mp.get_property_native('user-data/zplay/view-mode');assert(actual=='tv','TV mode not entered: '..tostring(actual))
       assert(mp.get_property_bool('fullscreen',false),'TV fullscreen not enabled')
       shot('tv-hub')
       later(.5,function()finish(true,'native Windows window screenshot commands for PC, Video, Audio and TV')end)
      end)
     end)
    end)
   end)
  end)
 end)
 later(.5,function()mp.commandv('loadfile',fixture,'replace')end)
elseif case=='local' then
 later(.5,function()mp.commandv('loadfile',fixture,'replace');playback()end)
elseif case=='http' or case=='public-http' or case=='youtube' then
 later(.5,function()msg('online_video','hub-play',case=='http' and http or public,1);playback()end)
else finish(false,'unknown verification case')end
later(75,function()finish(false,'overall timeout')end)
