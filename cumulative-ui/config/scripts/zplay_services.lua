-- ZPLAY local services: downloads of authorized media and user-initiated resolver updates.
-- No passwords, browser-cookie extraction, command-shell URL interpolation or DRM bypass.
local mp=require 'mp';local utils=require 'mp.utils'
local root=(os.getenv('LOCALAPPDATA') or '')..'\\Programs\\ZPLAY\\';local out=(os.getenv('USERPROFILE') or '')..'\\Downloads\\ZPLAY'
local queue={};local job=nil;local current=nil;local jobfile=nil;local progress_timer=nil;local serial=0;local output_format='mkv';local target_state='Cancelled';local updating=false;local visible=false;local selected=1;local first=1;local hits={};local keys={};local notice=''
local function msg(s,a,...)mp.commandv('script-message-to',s,a,...)end
local function valid(u)return type(u)=='string' and #u<=8192 and not u:find('[%s%c]') and u:match('^https?://[^/?#]+') and not u:match('^https?://[^/?#]*@') end
local function exists(p)return utils.file_info(p)~=nil end
local function tool(name)
 local p=root..name..'.exe';if exists(p) then return p end
 return nil
end
local function quality(f)
 local h=tostring(f or ''):match('height<=([0-9]+)')
 if h then return 'bestvideo*[height<='..h..']+bestaudio/best[height<='..h..']' end
 return 'bestvideo*+bestaudio/best'
end
local function format_label(e)return e.container or 'mkv'end
local function stop_job(e,state)
 if e and e==current and job then target_state=state;e.status='Stopping';if jobfile then local f=io.open(jobfile..'.stop','wb');if f then f:write('stop');f:close()else mp.abort_async_command(job)end else mp.abort_async_command(job)end end
end
local render,pump,close
local queuefile=mp.command_native({'expand-path','~~/zplay-download-queue.json'})
local function save_queue()
 if not queuefile or not utils.format_json then return end
 local data=utils.format_json(queue);if not data then return end
 local f=io.open(queuefile..'.tmp','wb');if not f then return end;f:write(data);f:close()
 -- Windows rename does not replace an existing file; retain old state until new state is written.
 os.remove(queuefile..'.previous');os.rename(queuefile,queuefile..'.previous')
 if not os.rename(queuefile..'.tmp',queuefile) then os.rename(queuefile..'.previous',queuefile) end
end
local function read_queue()
 if not queuefile then return end
 local f=io.open(queuefile,'rb') or io.open(queuefile..'.previous','rb');if not f then return end
 local data=utils.parse_json(f:read('*a'));f:close();if type(data)~='table' then return end
 for _,e in ipairs(data)do if type(e)=='table' and valid(e.url) then
  if e.status=='Running' or e.status=='Stopping' or e.status=='Queued' then e.status='Paused' end
  if e.container~='mkv' and e.container~='mp4' and e.container~='webm' and e.container~='audio' then e.container='mkv' end
  queue[#queue+1]=e
 end end
end
read_queue()
local function clean(s)return tostring(s or ''):gsub('[%c]',' '):sub(1,100)end
-- Media Hub owns the window and input bindings. Backend publishes display-only state.
render=function()
 if not visible then return end
 local rows={}
 for _,e in ipairs(queue) do rows[#rows+1]={title=clean(e.title or e.url),status=e.status,progress=e.progress,container=format_label(e)} end
 local payload=utils.format_json({rows=rows,format=output_format,notice=notice~='' and notice or 'Authorized downloads · highest available quality'})
 if payload then msg('media_library','downloads-state',payload) end
end
close=function()visible=false end
local function open()msg('media_library','downloads')end
mp.register_script_message('hub-open',function()visible=true;render()end)
mp.register_script_message('hub-close',close)
mp.register_script_message('hub-action',function(action,index)
 if not visible then return end
 local e=queue[tonumber(index) or 0]
 if action=='format' then
  local formats={'mkv','mp4','webm','audio'}
  for i,v in ipairs(formats)do if v==output_format then output_format=formats[i%#formats+1];break end end
 elseif action=='folder' then
  mp.command_native_async({name='subprocess',args={'explorer.exe',out},playback_only=false},function()end)
 elseif e then
  if action=='pause' then
   if e.status=='Running' then stop_job(e,'Paused') elseif e.status=='Queued' then e.status='Paused' end
  elseif action=='retry' then
   if e.status=='Paused' or e.status=='Failed' or e.status=='Cancelled' or e.status=='Unavailable' then e.status='Queued';e.progress=nil;save_queue();render();pump();return end
  elseif action=='cancel' then
   if e.status=='Running' then stop_job(e,'Cancelled') elseif e.status=='Queued' or e.status=='Paused' then e.status='Cancelled' end
  elseif action=='remove' and e~=current then table.remove(queue,tonumber(index));selected=math.max(1,math.min(selected,#queue))
  end
  save_queue()
 end
 render()
end)
pump=function()
 if job or updating then return end
 local e;for _,x in ipairs(queue)do if x.status=='Queued' then e=x;break end end;if not e then return end
 if not exists(root..'yt-dlp.exe') then e.status='Unavailable';notice='Bundled resolver not found';save_queue();render();return end
 local ffmpeg=tool('ffmpeg')
 if not ffmpeg then e.status='Unavailable';notice='FFmpeg required for full-quality downloads; install the verified setup';save_queue();render();return end
 local format=quality(e.format)
 if e.container=='audio' then format='bestaudio/best' end
 local args={root..'yt-dlp.exe','--ignore-config','--no-playlist','--no-overwrites','--continue','--windows-filenames','--no-warnings','--newline','--progress','--progress-template','download:ZPLAY_PROGRESS:%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s','--progress-template','postprocess:ZPLAY_MERGING','--ffmpeg-location',root,'--paths',out,'-o','%(title).120s [%(id)s].%(ext)s','-f',format}
 if e.container=='audio' then args[#args+1]='-x';args[#args+1]='--audio-format';args[#args+1]='m4a'
 elseif e.container=='mp4' then args[#args+1]='--merge-output-format';args[#args+1]='mp4';args[#args+1]='--remux-video';args[#args+1]='mp4'
 elseif e.container=='webm' then args[#args+1]='--merge-output-format';args[#args+1]='webm';args[#args+1]='--remux-video';args[#args+1]='webm';local h=tostring(e.format):match('height<=([0-9]+)');local cap=h and '[height<='..h..']' or '';for i,v in ipairs(args)do if v=='-f' then args[i+1]='bestvideo[ext=webm]'..cap..'+bestaudio[ext=webm]/best[ext=webm]'..cap end end
 else args[#args+1]='--merge-output-format';args[#args+1]='mkv';args[#args+1]='--remux-video';args[#args+1]='mkv' end
 if exists(root..'deno.exe') then args[#args+1]='--js-runtimes';args[#args+1]='deno:'..root..'deno.exe' end
 args[#args+1]='--';args[#args+1]=e.url;e.status='Running';e.progress=nil;current=e;save_queue();render()
 -- A private request file avoids command-shell quoting of URLs; the worker manages the child process tree.
 serial=serial+1;local base=mp.command_native({'expand-path','~~/zplay-dl-'..tostring(os.time())..'-'..tostring(utils.getpid and utils.getpid() or 0)..'-'..serial..'.json'})
 local request={};for i=2,#args do request[#request+1]=args[i]end
 local json=utils.format_json and utils.format_json({arguments=request});local f=base and json and io.open(base,'wb')
 if not f then current=nil;e.status='Failed';notice='Cannot write local download request';save_queue();render();return end
 f:write(json);f:close();jobfile=base
 local helper=mp.command_native({'expand-path','~~/script-opts/zplay_download_worker.ps1'})
 local function poll()
  if not jobfile then return end;local f=io.open(base..'.stdout','rb');if not f then return end
  local size=f:seek('end') or 0;f:seek('set',math.max(0,size-8192));local data=f:read('*a') or '';f:close()
  local percent,speed,eta;for a,b,c in data:gmatch('ZPLAY_PROGRESS:([^|\r\n]+)|([^|\r\n]+)|([^|\r\n]+)')do percent,speed,eta=a,b,c end
  if percent then e.progress=clean(percent):gsub('^%s+','');notice='Speed '..clean(speed)..' · ETA '..clean(eta) end
  if data:find('ZPLAY_MERGING',1,true)then e.progress='Merging' end;render()
 end
 if mp.add_periodic_timer then progress_timer=mp.add_periodic_timer(.5,poll)end
 job=mp.command_native_async({name='subprocess',args={'powershell.exe','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',helper,'-RequestFile',base},playback_only=false,capture_stdout=true,capture_stderr=true},function(ok,res)
  if progress_timer then progress_timer:kill();progress_timer=nil end
  job=nil;jobfile=nil;current=nil;if e.status=='Stopping' then e.status=target_state elseif ok and res and res.status==0 then e.status='Complete';e.progress='100%';notice='Saved to Downloads / ZPLAY' else e.status='Failed';notice='Download failed; check format, source availability or authorization';mp.msg.warn('Authorized download failed')end
  for _,suffix in ipairs({'','.stdout','.stderr','.stop'})do os.remove(base..suffix)end;save_queue();render();pump()
 end)
 if not job then current=nil;jobfile=nil;if progress_timer then progress_timer:kill();progress_timer=nil end;os.remove(base);e.status='Failed';save_queue();render()end
end
mp.register_script_message('download',function(u,f)
 if not valid(u) then mp.osd_message('Invalid video link',3);return end
 -- The explicit Download button is the user action; no automatic recording.
 queue[#queue+1]={url=u,title=u:match('^https?://([^/?#]+)') or 'Video',format=f or 'best',container=output_format,status='Queued'};selected=#queue;save_queue();render();pump();mp.osd_message('Download queued (authorized media only)',3)
end)
mp.register_script_message('downloads',open)
mp.register_script_message('storage-login',function(u)
 if not valid(u) then mp.osd_message('Enter a valid storage website',3);return end
 if not u:match('^https://') then mp.osd_message('Sign-in requires HTTPS',3);return end
 mp.command_native_async({name='subprocess',args={'rundll32.exe','url.dll,FileProtocolHandler',u},playback_only=false},function()end)
 mp.osd_message('Sign in using your browser. Then paste a playable shared media link.',5)
end)
mp.register_script_message('update',function()
 if updating or job then mp.osd_message('Stop active downloads before updating',3);return end
 if not exists(root..'yt-dlp.exe') then mp.osd_message('Bundled resolver missing',3);return end
 updating=true;mp.osd_message('Checking official streaming resolver updates',3)
 mp.command_native_async({name='subprocess',args={root..'yt-dlp.exe','--ignore-config','--update'},playback_only=false,capture_stdout=true,capture_stderr=true},function(ok,r)
 updating=false;mp.osd_message(ok and r and r.status==0 and 'Streaming resolver update check completed' or 'Streaming resolver update failed',5);msg('media_library','resume');pump()
 end)
end)
mp.observe_property('osd-dimensions','native',render);mp.register_event('start-file',function()close(false)end);mp.register_event('shutdown',function()close(false);if current and job then stop_job(current,'Paused');save_queue()end end)
