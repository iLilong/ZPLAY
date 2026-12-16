-- ZPLAY Online Video: persistent launcher, clean URL editing and quality caps.
local mp = require 'mp'
local qualities = {'Best','4320p','2160p','1440p','1080p','720p','480p','360p','240p'}
local request, loaded_url

local function url(s)
    s = (s or ''):match('^%s*(.-)%s*$')
    if #s > 8192 or s:find('[%s%c]') then return nil end
    local scheme,host = s:match('^([Hh][Tt][Tt][Pp][Ss]?)://([^/?#]+)')
    if not host or host:find('@',1,true) then return nil end
    return scheme:lower()..s:sub(#scheme+1)
end
local function current_url()
    local path = mp.get_property('path',''):gsub('^ytdl://','')
    return url(path)
end
local function format(index)
    if index == 1 then return 'bestvideo*+bestaudio/best' end
    local h = qualities[index]:match('^(%d+)')
    return 'bestvideo*[height<='..h..']+bestaudio/best[height<='..h..']'
end
local function hub_open(prefill) mp.commandv('script-message-to','media_library','online',prefill or '') end
local function hub_notice(msg) mp.commandv('script-message-to','media_library','online-notice',msg) end
mp.register_script_message('open',function()hub_open()end)
mp.register_script_message('storage',function()mp.commandv('script-message-to','media_library','storage')end)
mp.register_script_message('quick',function()hub_open()end)
mp.register_script_message('paste',function()hub_open('paste')end)
mp.register_script_message('close',function()end) -- compatibility with the mode selector; Hub owns its visibility
mp.register_script_message('failed',function()hub_open();hub_notice('Could not open video. Check the link or quality.')end)
mp.register_script_message('hub-play',function(raw,q)
 local u=url(raw);if not u then hub_notice('Paste a valid HTTP or HTTPS video URL, or select a search result.');return end
 local n=math.max(1,math.min(#qualities,math.floor(tonumber(q) or 1)))
 local same=loaded_url==u and current_url()==u
 request={url=u,quality=n,reload=same}
 if same then request.pause=mp.get_property_bool('pause',false);if mp.get_property_bool('seekable',false) then request.time=mp.get_property_number('time-pos') end end
 mp.commandv('script-message-to','media_library','suspend')
 local ok;if same then ok=mp.commandv('playlist-play-index','current') else ok=mp.commandv('loadfile',u,'replace') end
 if not ok then request=nil;hub_open();hub_notice('Could not open video.')end
end)
mp.register_script_message('hub-download',function(raw,q)
 local u=url(raw);if not u then hub_notice('Paste a valid HTTP or HTTPS video URL.');return end
 local n=math.max(1,math.min(#qualities,math.floor(tonumber(q) or 1)))
 mp.commandv('script-message-to','zplay_services','download',u,format(n));hub_notice('Download requested. See Downloads for progress.')
end)
-- The quality cap is file-local, never changes rendering or local playback.
mp.add_hook('on_load',5,function()
    mp.set_property_native('user-data/zplay/online-quality',false)
    if request and current_url()==request.url then
        request.loading=true
        mp.set_property_native('user-data/zplay/online-quality',true)
        mp.set_property('file-local-options/ytdl-format',format(request.quality))
        if request.reload then
            mp.set_property('file-local-options/vid','auto')
            mp.set_property('file-local-options/aid','auto')
        end
    end
end)
mp.register_event('file-loaded',function()
    loaded_url=current_url()
    if request and request.loading and loaded_url==request.url then
        local r=request;request=nil
        if r.reload then
            if r.time and mp.get_property_bool('seekable',false) then mp.commandv('seek',tostring(r.time),'absolute+exact') end
            mp.set_property_bool('pause',r.pause)
        end
        local actual=mp.get_property_number('video-params/h',0)
        if actual>0 and r.quality>1 and actual>tonumber(qualities[r.quality]:match('%d+')) then
            mp.msg.info('The source supplied a fixed rendition above the requested quality.')
        end
    end
end)
mp.register_event('end-file',function(e)
    loaded_url=nil
    if request and request.loading then
        local r=request;request=nil
        if e.reason=='error' then
            mp.add_timeout(0.15,function()
                if not mp.get_property_bool('idle-active',false) then return end
                hub_open();hub_notice('Could not play this link. Try Best or a lower quality.')
            end)
        end
    end
end)
