-- Authenticated, read-only media browsing using separately authorized rclone remotes.
-- OAuth/configuration is delegated to the official rclone GUI in the default browser.
-- A per-session loopback HTTP server with ephemeral Basic authentication provides range streaming.
local mp=require 'mp';local utils=require 'mp.utils';local assdraw=require 'mp.assdraw'
local ui=dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local exe=(os.getenv('LOCALAPPDATA') or '')..'\\Programs\\ZPLAY\\rclone.exe'
local cfg=mp.command_native({'expand-path','~~/storage.conf'})
local overlay=mp.create_osd_overlay('ass-events');overlay.z=4960
local page,rows,stack,remote,selected,first,keys,hits=nil,{},{},nil,1,1,{},{}
local generation,gui,server,loading=0,nil,nil,false
local notice='';local server_generation=0
local function msg(s,a,...)mp.commandv('script-message-to',s,a,...)end
local function exists()return utils.file_info(exe)~=nil end
local function async(args,cb)
 local a={exe,'--config',cfg};for _,v in ipairs(args)do a[#a+1]=v end
 return mp.command_native_async({name='subprocess',args=a,playback_only=false,capture_stdout=true,capture_stderr=true},cb)
end
local function safe(s)return type(s)=='string' and s~='' and not s:find('[%c]')end
local function safe_name(s)return safe(s) and s~='.' and s~='..' and not s:find('/',1,true) and not s:find('\\',1,true)end
local function encode(s)return (s:gsub('[^%w%-%._~]',function(c)return string.format('%%%02X',c:byte())end))end
local function b64(s)
 local chars='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
 return ((s:gsub('.',function(x)local n=x:byte();local r='';for i=8,1,-1 do r=r..(n%2^i-n%2^(i-1)>0 and '1' or '0')end;return r end)..'0000'):gsub('%d%d%d?%d?%d?%d?',function(x)if #x<6 then return ''end;local n=0;for i=1,6 do if x:sub(i,i)=='1' then n=n+2^(6-i)end end;return chars:sub(n+1,n+1)end)..({'','==','='})[#s%3+1])
end
local render,list_roots,list_files,activate,close
local function stop_server()
 server_generation=server_generation+1
 if server then local id=server;server=nil;mp.abort_async_command(id)end
end
local function stop_gui()if gui then local id=gui;gui=nil;mp.abort_async_command(id)end end
local function path()return table.concat(stack,'/')end
local function storage_path()return remote..':'..path()end
local function begin_load(name)
 if not safe_name(name) or not remote then return end
 stop_server();local epoch=server_generation;local target=storage_path();loading=true;notice='Opening media…';render()
 local ps="$l=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0);$l.Start();$p=$l.LocalEndpoint.Port;$l.Stop();$p.ToString()+'|'+[Guid]::NewGuid().ToString('N')+[Guid]::NewGuid().ToString('N')"
 mp.command_native_async({name='subprocess',args={'powershell.exe','-NoProfile','-NonInteractive','-Command',ps},playback_only=false,capture_stdout=true,capture_stderr=true},function(ok,r)
  if epoch~=server_generation then return end
  local port,secret=(r and r.stdout or ''):match('(%d+)|(%x+)');if not ok or not port or #secret~=64 then loading=false;notice='Unable to create secure streaming session';render();return end
  local endpoint='http://127.0.0.1:'..port..'/'..encode(name)
  server=async({'serve','http',target,'--addr','127.0.0.1:'..port,'--user','zplay','--pass',secret,'--vfs-cache-mode','off'},function(ok2,r2)
   if epoch==server_generation then server=nil;loading=false;notice='Storage streaming session ended';render() end
  end)
  if not server then loading=false;notice='Unable to start storage stream';render();return end
  local attempts=0
  local function ready()
   if epoch~=server_generation or not server then return end;attempts=attempts+1
   mp.command_native_async({name='subprocess',args={'curl.exe','--silent','--fail','--head','--max-time','3','--user','zplay:'..secret,'--noproxy','*',endpoint},playback_only=false,capture_stdout=true,capture_stderr=true},function(ok3,r3)
    if epoch~=server_generation then return end
    if ok3 and r3 and r3.status==0 then
     loading=false;close(false)
     mp.command_native({'loadfile',endpoint,'replace',-1,{['http-header-fields']='Authorization: Basic '..b64('zplay:'..secret),['ytdl']='no',['force-media-title']=name}})
    elseif attempts<12 and server then mp.add_timeout(.5,ready)else stop_server();loading=false;notice='Storage could not be opened; check access';render()end
   end)
  end
  mp.add_timeout(.4,ready)
 end)
end
local function configure()
 if not exists() then notice='Storage engine missing; install the full ZPLAY setup';render();return end
 if gui then notice='Finish sign-in in your browser, then select Refresh';render();return end
 notice='Sign in using the secure storage manager in your browser';render()
 gui=async({'gui'},function()gui=nil;if page then notice='Select Refresh to load connected storage';render()end end)
end
local function get_rows(args,callback)
 generation=generation+1;local g=generation;loading=true;notice='Loading…';rows={};selected=1;first=1;render()
 if not exists() then loading=false;notice='Storage engine missing; use full ZPLAY setup';render();return end
 async(args,function(ok,r)
  if not page or g~=generation then return end;loading=false
  if not ok or not r or r.status~=0 then notice='Connection unavailable. Sign in / Connect, then Refresh.';render();return end
  callback(r.stdout or '');notice=#rows==0 and 'No connected media found' or '';render()
 end)
end
list_roots=function()
 remote=nil;stack={};get_rows({'listremotes'},function(s)
  for l in s:gmatch('[^\r\n]+')do local name=l:match('^(.+):$');if safe(name) and not name:find(':',1,true) then rows[#rows+1]={name=name,root=true}end end
 end)
end
list_files=function()
 get_rows({'lsjson',storage_path(),'--no-modtime','--no-mimetype'},function(s)
  local data=utils.parse_json(s);if type(data)~='table'then return end
  for _,e in ipairs(data)do if type(e)=='table' and safe_name(e.Name) then rows[#rows+1]={name=e.Name,dir=e.IsDir==true}end end
  table.sort(rows,function(a,b)if a.dir~=b.dir then return a.dir end;return a.name:lower()<b.name:lower()end)
 end)
end
activate=function(i)local e=rows[i];if not e or loading then return end;if e.root then remote=e.name;stack={};list_files()elseif e.dir then stack[#stack+1]=e.name;list_files()else begin_load(e.name)end end
local function up()if #stack>0 then table.remove(stack);list_files()else list_roots()end end
render=function()
 if not page then return end
 local data=utils.format_json({rows=rows,crumb=remote and (remote..':/'..path()) or 'Connected accounts',notice=notice~='' and notice or 'Select a folder or media file'})
 if data then msg('media_library','storage-state',data) end
end
close=function(resume)
 if not page then return end;page=nil;generation=generation+1;loading=false;overlay:remove()
 if resume then msg('media_library','gallery')end
end
mp.register_script_message('open',function()msg('media_library','storage')end)
mp.register_script_message('hub-open',function()page=true;list_roots()end)
mp.register_script_message('hub-close',function()close(false)end)
mp.register_script_message('hub-configure',function()if page then configure()end end)
mp.register_script_message('hub-refresh',function()if page then if remote then list_files()else list_roots()end end end)
mp.register_script_message('hub-back',function()if page then up()end end)
mp.register_script_message('hub-activate',function(i)if page then activate(tonumber(i))end end)
mp.register_script_message('hub-drives',function()if page then msg('media_picker','storage-path','')end end)
mp.register_event('start-file',function()close(false)end)
mp.register_event('shutdown',function()close(false);stop_gui();stop_server()end)
