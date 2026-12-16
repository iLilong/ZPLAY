-- MPV media library: idle gallery, playlist, chapter list, local playback history.
local mp = require 'mp'
local utils = require 'mp.utils'
local assdraw = require 'mp.assdraw'
local ui_type = dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local input_ok, input = pcall(require, 'mp.input')
local osd = mp.create_osd_overlay('ass-events'); osd.z=4500
local statefile = mp.command_native({'expand-path','~~/media-history.json'})
local history, current, pending = {}, nil, nil
-- Custom chapter metadata is separate from history and the media itself.
local chapterfile = mp.command_native({'expand-path','~~/media-chapters.json'})
local chapter_session
local delete_armed
local chapter_busy = false
-- This single playback-mode button controls repeat OR shuffle.
local shuffle_active, shuffle_applied, shuffle_signature = false, false, nil
local page, active, suspended, search, sel, first, clear_armed = 'gallery',false,false,'',1,1,false
local hits, items, slots, cols, capacity = {},{}, {},1,1
local hub_actions,hub_focus={},0
-- One shared search field and page state, independent of playback.
local hub={quality=1,qualities={'Best','4320p','2160p','1440p','1080p','720p','480p','360p','240p'},storage={},downloads={},online={},notice='',editing=false,select_all=false,query='',generation=0}
local function send(target,action,...) return mp.commandv('script-message-to',target,action,...) end
local context_actions,context_busy={},false
local last_click,last_click_time=nil,0
local thumb_cache_dir=utils.join_path(os.getenv("LOCALAPPDATA") or os.getenv("TEMP") or "/tmp","ZPLAY/thumbnail-cache")
local image_ids, cache, thumb_job, tempfiles = {},{},nil,{}
local thumbnail_helper = mp.command_native({'expand-path','~~/script-opts/gallery_thumbnail.ps1'})
local thumb_seq = 0
local thumb_failures = {}
local idle = mp.get_property_bool('idle-active',true)
local dead = false
local closing_video = false
local keys = {'library_click','library_up','library_down','library_left','library_right','library_enter','library_esc','library_wu','library_wd','library_pgup','library_pgdown','library_search','library_hubtab','library_context','library_context_key','library_text','library_paste','library_select','library_bs','library_delete'}
local redraw, open, close, pump, go, play_saved, refresh_library
local selected_saved, picker_return, picker_catalog, scan_timer
local library_cache={music={},video={},photos={}}
local catalogfile=mp.command_native({'expand-path','~~/media-library.json'})
local catalog={music={},video={},photos={},playlists={},remember=true}
local catalog_readable=true
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function norm(path)
 if type(path)~='string' or path=='' then return nil end
 if path:find('://',1,true) then return path end
 return mp.command_native({'normalize-path',path}) or path
end
local function basename(p) return tostring(p or ''):match('([^/\\]+)$') or tostring(p or '') end
local function esc(s)
 s=tostring(s or ''):gsub('[\r\n\t]',' ')
 return (mp.command_native({'escape-ass',s}) or s:gsub('[{}]',''))
end
local function clock(n)
 n=math.max(0,math.floor(tonumber(n) or 0))
 return n>=3600 and string.format('%d:%02d:%02d',math.floor(n/3600),math.floor(n/60)%60,n%60) or string.format('%02d:%02d',math.floor(n/60),n%60)
end
local function read(path)
 local f=io.open(path,'rb'); if not f then return nil end
 local data=f:read('*a');f:close();return data
end
-- Library data contains paths only; its independent JSON never changes media files.
local function load_catalog()
 local raw=read(catalogfile);local bak=read(catalogfile..'.bak')
 if not raw and not bak then return end
 local db=utils.parse_json(raw or '') or utils.parse_json(bak or '')
 if type(db)~='table' then catalog_readable=false;mp.msg.warn('Cannot read media-library.json; it will not be overwritten.');return end
 for _,kind in ipairs({'music','video','photos'}) do
  for _,path in ipairs(type(db[kind])=='table' and db[kind] or {}) do
   if type(path)=='string' and path~='' then catalog[kind][#catalog[kind]+1]=path end
  end
 end
 for _,entry in ipairs(type(db.playlists)=='table' and db.playlists or {}) do
  if type(entry)=='table' and type(entry.name)=='string' and type(entry.paths)=='table' then
   local paths={}
   for _,path in ipairs(entry.paths) do if type(path)=='string' and path~='' then paths[#paths+1]=path end end
   catalog.playlists[#catalog.playlists+1]={name=entry.name,paths=paths}
  end
 end
 catalog.remember=db.remember~=false
end
local function save_catalog()
 if not catalog_readable then mp.osd_message('Library data could not be read; nothing saved.',4);return false end
 local raw=utils.format_json(catalog)
 local tmp=catalogfile..'.tmp.'..tostring(utils.getpid())
 local f=raw and io.open(tmp,'wb')
 if not f then mp.osd_message('Could not save library data.',4);return false end
 local ok=f:write(raw);local closed=f:close()
 if not ok or not closed then os.remove(tmp);mp.osd_message('Could not save library data.',4);return false end
 local old=read(catalogfile)
 if old then
  if type(utils.parse_json(old))=='table' then
   os.remove(catalogfile..'.bak')
   if not os.rename(catalogfile,catalogfile..'.bak') then os.remove(tmp);mp.osd_message('Could not save library data.',4);return false end
  elseif not os.remove(catalogfile) then os.remove(tmp);return false end
 end
 if not os.rename(tmp,catalogfile) then
  if not read(catalogfile) then os.rename(catalogfile..'.bak',catalogfile) end
  os.remove(tmp);mp.osd_message('Could not save library data.',4);return false
 end
 os.remove(catalogfile..'.bak');return true
end
load_catalog()
local audio_ext={mp3=true,flac=true,wav=true,aac=true,m4a=true,ogg=true,opus=true,wma=true,alac=true,aiff=true,aif=true,ape=true,mka=true,ac3=true,mp2=true}
local video_ext={mp4=true,mkv=true,webm=true,avi=true,mov=true,wmv=true,m4v=true,mpg=true,mpeg=true,ts=true,mts=true,m2ts=true,flv=true,vob=true,['3gp']=true,ogv=true,asf=true,mxf=true}
local image_ext={png=true,jpg=true,jpeg=true,webp=true,bmp=true,gif=true,tif=true,tiff=true}
local function file_kind(path)
 local ext=tostring(path):lower():match('%.([^./\\]+)$')
 return audio_ext[ext] and 'music' or (video_ext[ext] and 'video' or (image_ext[ext] and 'photos' or nil))
end
local function path_key(path)
 local p=norm(path) or path
 return package.config:sub(1,1)=='\\' and p:lower() or p
end
local function native_paths()
 local paths={}
 for _,e in ipairs(mp.get_property_native('playlist',{}) or {}) do if type(e.filename)=='string' then paths[#paths+1]=norm(e.filename) or e.filename end end
 return paths
end
local scanning=false
refresh_library=function()
 if scan_timer then scan_timer:kill();scan_timer=nil end
 local jobs,head,seen,found,keys_by_kind={},1,{},{music={},video={},photos={}},{music={},video={},photos={}}
 for _,kind in ipairs({'music','video','photos'}) do
  for _,path in ipairs(catalog[kind]) do jobs[#jobs+1]={path=path,kind=kind,depth=0} end
 end
 scanning=true
 if active then redraw() end
 local dirs,files=0,0
 local function step()
  scan_timer=nil
  for _=1,4 do
   local job=jobs[head]
   if not job or dirs>=3000 or files>=20000 then
    for _,kind in ipairs({'music','video','photos'}) do
     table.sort(found[kind],function(a,b)return a.title:lower()<b.title:lower() end)
    end
    library_cache=found;scanning=false
    if active then redraw() end
    return
   end
   head=head+1;dirs=dirs+1
   local key=job.kind..':'..path_key(job.path)
   if not seen[key] then
    seen[key]=true
    for _,name in ipairs(utils.readdir(job.path,'files') or {}) do
     if files>=20000 then break end
     files=files+1
     if file_kind(name)==job.kind then
      local path=utils.join_path(job.path,name);local k=path_key(path)
      if not keys_by_kind[job.kind][k] then
       keys_by_kind[job.kind][k]=true
       found[job.kind][#found[job.kind]+1]={path=path,title=name}
      end
     end
    end
    if job.depth<12 then
     for _,name in ipairs(utils.readdir(job.path,'dirs') or {}) do
      if #jobs>=3000 then break end
      if name~='.' and name~='..' then jobs[#jobs+1]={path=utils.join_path(job.path,name),kind=job.kind,depth=job.depth+1} end
     end
    end
   end
  end
  scan_timer=mp.add_timeout(0.025,step)
 end
 scan_timer=mp.add_timeout(0.01,step)
end
local function chapter_error(message)
 mp.osd_message(message,4)
end
local function clean_title(title)
 return tostring(title or ''):gsub('[%c]',' '):match('^%s*(.-)%s*$')
end
local function valid_time(n)
 return type(n)=='number' and n>=0 and n<math.huge
end
local function chapter_list()
 return mp.get_property_native('chapter-list',{}) or {}
end
local function load_chapter_db()
 -- Recover interrupted writes from backup; refuse to overwrite corrupt data.
 local raw=read(chapterfile)
 local backup=read(chapterfile..'.bak')
 if not raw and not backup then return {} end
 for _,data in ipairs({raw or '',backup or ''}) do
  local t=utils.parse_json(data)
  if type(t)=='table' then return t end
 end
 return nil
end
local function save_chapter_db(db)
 local raw=utils.format_json(db)
 if not raw then return false end
 local tmp=chapterfile..'.tmp.'..tostring(utils.getpid())
 local f=io.open(tmp,'wb')
 if not f then return false end
 local ok=f:write(raw);local closed=f:close()
 if not ok or not closed then os.remove(tmp);return false end
 -- Keep the last complete file until its replacement succeeds (Windows-safe).
 local previous=read(chapterfile)
 if previous then
  if type(utils.parse_json(previous))=='table' then
   os.remove(chapterfile..'.bak')
   if not os.rename(chapterfile,chapterfile..'.bak') then os.remove(tmp);return false end
  else
   -- A readable backup was used; don't replace it with a corrupt primary.
   if not os.remove(chapterfile) then os.remove(tmp);return false end
  end
 end
 if not os.rename(tmp,chapterfile) then
  if not read(chapterfile) then os.rename(chapterfile..'.bak',chapterfile) end
  os.remove(tmp);return false
 end
 os.remove(chapterfile..'.bak')
 return true
end
local function copy_chapters(list)
 -- mpv uses the JSON/native array marker to distinguish an empty array.
 local out=utils.parse_json('[]')
 for _,e in ipairs(list or {}) do
  if type(e)=='table' and valid_time(e.time) then
   out[#out+1]={time=e.time,title=tostring(e.title or '')}
  end
 end
 return out
end
local function merged_chapters(session, custom)
 local merged=copy_chapters(session.embedded)
 for _,e in ipairs(custom) do merged[#merged+1]={time=e.time,title=e.title} end
 table.sort(merged,function(a,b)return a.time<b.time end)
 return merged
end
local function apply_chapters(session, custom)
 local ok,err=mp.set_property_native('chapter-list',merged_chapters(session,custom))
 if not ok then
  mp.msg.warn('Could not update chapters: '..tostring(err))
  chapter_error('This ZPLAY build could not update the chapter list.')
  return false
 end
 return true
end
local function chapter_ready()
 local session=chapter_session
 return session and not idle and norm(mp.get_property('path'))==session.path
end
local function can_edit_chapters()
 local duration=mp.get_property_number('duration',0)
 return chapter_ready() and mp.get_property_bool('seekable',false) and valid_time(duration) and duration>0
end
local function load_custom_chapters(path)
 local session={path=path,embedded=copy_chapters(chapter_list()),custom={}}
 chapter_session=session
 local db=load_chapter_db()
 if not db then chapter_error('Chapter data could not be read. Existing data was preserved.');return end
 local entries=db[path]
 if type(entries)=='table' then
  local duration=mp.get_property_number('duration',0) or 0
  for _,e in ipairs(entries) do
   if type(e)=='table' and valid_time(e.time) and (duration==0 or e.time<duration) and type(e.title)=='string' and clean_title(e.title)~='' then
    session.custom[#session.custom+1]={time=e.time,title=e.title}
   end
  end
  if #session.custom>0 and not apply_chapters(session,session.custom) then session.custom={} end
 end
end
local function save_custom_chapters(session,custom)
 if chapter_session~=session or not can_edit_chapters() then chapter_error('The media changed. Chapter was not saved.');return false end
 local db=load_chapter_db()
 if not db then chapter_error('Chapter data could not be read. Existing data was preserved.');return false end
 -- Apply first; roll back playback state if disk write fails.
 if not apply_chapters(session,custom) then return false end
 if #custom>0 then db[session.path]=custom else db[session.path]=nil end
 if not save_chapter_db(db) then
  apply_chapters(session,session.custom)
  chapter_error('Could not save chapter data. Check the ZPLAY config folder permissions.')
  return false
 end
 session.custom=custom
 return true
end
local function custom_index(entry)
 if not chapter_session or not valid_time(entry.time) then return nil end
 for i,e in ipairs(chapter_session.custom) do
  if math.abs(e.time-entry.time)<0.001 and e.title==entry.title then return i end
 end
end
local function load_history()
 local raw=read(statefile) or read(statefile..'.bak')
 if raw then
  local t=utils.parse_json(raw)
  if type(t)=='table' then for _,e in ipairs(t) do
   if type(e)=='table' and type(e.path)=='string' and e.path~='' then
    history[#history+1]={path=e.path,title=e.title or basename(e.path),pos=tonumber(e.pos) or 0,duration=tonumber(e.duration) or 0,time=tonumber(e.time) or 0}
    if #history>=250 then break end
   end
  end end
 else
  -- One-time import of existing native mpv history, if available.
  local native=mp.command_native({'expand-path','~~state/watch_history.jsonl'})
  local data=native and read(native)
  if data then
   local seen={}
   local records={}
   for line in data:gmatch('[^\r\n]+') do
    local e=utils.parse_json(line)
    if type(e)=='table' and type(e.path)=='string' then records[#records+1]=e end
   end
   for i=#records,1,-1 do
    local e=records[i]
    if not seen[e.path] then
     seen[e.path]=true; history[#history+1]={path=e.path,title=e.title or basename(e.path),pos=0,duration=0,time=e.time or 0}
     if #history>=250 then break end
    end
   end
  end
 end
end
local function save()
 local raw=utils.format_json(history); if not raw then return end
 local tmp=statefile..'.tmp'
 local f=io.open(tmp,'wb');if not f then mp.msg.warn('Cannot save media history');return end
 local ok=f:write(raw);local closed=f:close();if not ok or not closed then os.remove(tmp);return end
 os.remove(statefile..'.bak')
 if read(statefile) then os.rename(statefile,statefile..'.bak') end
 if not os.rename(tmp,statefile) then os.rename(statefile..'.bak',statefile);return end
 os.remove(statefile..'.bak')
end
load_history()
local function track_position()
 if not current then return end
 local p=mp.get_property_number('time-pos')
 local d=mp.get_property_number('duration')
 if p then current.pos=p end
 if d then current.duration=d end
 if mp.get_property_bool('eof-reached',false) then current.pos=0 end
end
local function file_loaded()
 local path=norm(mp.get_property('path'));if not path then return end
 load_custom_chapters(path)
 if not catalog.remember then pending=nil;current=nil;return end
 local e
 for i,v in ipairs(history) do if v.path==path then e=v;table.remove(history,i);break end end
 e=e or {path=path,pos=0,duration=0}
 e.title=mp.get_property('media-title',basename(path)); e.time=os.time()
 e.duration=mp.get_property_number('duration',e.duration or 0)
 table.insert(history,1,e);while #history>250 do table.remove(history) end;current=e
 if pending and pending.path==path then
  local pos=pending.pos;pending=nil
  if pos and pos>0 and (e.duration<=0 or pos<e.duration-1) then mp.commandv('seek',pos,'absolute','exact') end
 else pending=nil end
 save()
end
local function load_entry(e)
 if not e then return end
 if page=='chapters' then mp.set_property_number('chapter',e.index);close();return end
 if page=='playlist' then mp.commandv('playlist-play-index',e.index);close();return end
 if page=='playlists' then selected_saved=e.index;go('saved-playlist');return end
 if page=='storage' then send('zplay_storage','hub-activate',tostring(e.index));return end
 if page=='downloads' then return end
 if page=='online' then hub.query=e.path or '';search=hub.query;send('online_video','hub-play',hub.query,tostring(hub.quality));return end
 if page=='saved-playlist' then play_saved(e.index);return end
 if page=='settings' then return end
 if not e.path then return end
 if not e.path:find('://',1,true) and not utils.file_info(e.path) then
  mp.osd_message('File no longer exists: '..basename(e.path),3);return
 end
 local pos=tonumber(e.pos) or 0
 if e.duration and e.duration>0 and pos/e.duration>=0.99 then pos=0 end
 pending={path=norm(e.path),pos=pos}
 close(true)
 mp.commandv('loadfile',e.path,'replace')
end
local function home_rows(query)
 local resume,recent,seen={}, {},{}
 local function matches(e) return query=='' or tostring(e.title or ''):lower():find(query,1,true) or tostring(e.path or ''):lower():find(query,1,true) end
 local function add(e)
  if not e.path or seen[path_key(e.path)] or not matches(e) then return end
  local info=not e.path:find('://',1,true) and utils.file_info(e.path)
  if not info or not info.is_file then return end
  seen[path_key(e.path)]=true
  recent[#recent+1]={path=e.path,title=e.title or basename(e.path),pos=e.pos,duration=e.duration,mtime=info.mtime or 0}
 end
 for _,e in ipairs(history) do
  if #resume<4 and matches(e) and (e.pos or 0)>0 and (e.duration or 0)>0 and e.pos/e.duration<0.99 and (e.path:find('://',1,true) or utils.file_info(e.path)) then resume[#resume+1]=e end
  add(e)
 end
 for _,kind in ipairs({'video','music','photos'}) do for _,e in ipairs(library_cache[kind]) do add(e) end end
 for _,e in ipairs(mp.get_property_native('playlist',{}) or {}) do add({path=e.filename,title=e.title or basename(e.filename)}) end
 table.sort(recent,function(a,b) if a.mtime==b.mtime then return a.title:lower()<b.title:lower() end;return a.mtime>b.mtime end)
 return resume,recent
end
local function getitems()
 local out={};local query=search:lower()
 local function add(e)
  if query=='' or tostring(e.title or ''):lower():find(query,1,true) or tostring(e.path or ''):lower():find(query,1,true) then out[#out+1]=e end
 end
 if page=='playlist' then
  local pos=mp.get_property_number('playlist-pos',-1)
  for i,e in ipairs(mp.get_property_native('playlist',{}) or {}) do
   add({title=e.title or basename(e.filename),path=e.filename,index=i-1,playing=i-1==pos})
  end
 elseif page=='chapters' then
  local pos=mp.get_property_number('chapter',-1)
  for i,e in ipairs(mp.get_property_native('chapter-list',{}) or {}) do
   add({title=e.title and e.title~='' and e.title or ('Chapter '..i),time=e.time,index=i-1,playing=i-1==pos,custom=custom_index(e)})
  end
 elseif page=='gallery' then
  local resume,recent=home_rows(query)
  for _,e in ipairs(resume) do add(e) end
  for _,e in ipairs(recent) do add(e) end
 elseif page=='music' or page=='video' or page=='photos' or page=='movies' or page=='tv' then
  local kind=(page=='movies' or page=='tv') and 'video' or page
  local function in_category(e)
   if page~='movies' and page~='tv' then return true end
   local title=tostring(e.path or e.title):lower()
   local episodic=title:match('s%d%d?e%d%d?') or title:match('%d%d?x%d%d') or title:match('season[%s._%-]*%d')
   return (page=='tv' and episodic~=nil) or (page=='movies' and episodic==nil)
  end
  local seen={}
  for _,e in ipairs(history) do
   if file_kind(e.path)==kind and in_category(e) then seen[path_key(e.path)]=true;add(e) end
  end
  for _,e in ipairs(library_cache[kind]) do if not seen[path_key(e.path)] and in_category(e) then add(e) end end
  table.sort(out,function(a,b)return a.title:lower()<b.title:lower() end)
 elseif page=='playlists' then
  for i,e in ipairs(catalog.playlists) do add({title=e.name,index=i,count=#e.paths}) end
 elseif page=='saved-playlist' then
  local entry=catalog.playlists[selected_saved]
  if entry then for i,path in ipairs(entry.paths) do add({title=basename(path),path=path,index=i}) end end
 elseif page=='storage' then
  for i,e in ipairs(hub.storage.rows or {}) do add({title=e.name,index=i,storage=true}) end
 elseif page=='downloads' then
  for i,e in ipairs(hub.downloads.rows or {}) do add({title=e.title,index=i,status=e.status,progress=e.progress,container=e.container}) end
 elseif page=='online' then
  for _,e in ipairs(hub.online) do out[#out+1]=e end
 elseif page=='settings' then
  for _,kind in ipairs({'music','video','photos'}) do
   for i,path in ipairs(catalog[kind]) do add({title=path,index=i,kind=kind}) end
  end
 else
  for _,e in ipairs(history) do add(e) end
 end
 return out
end
local function remove_images()
 for id in pairs(image_ids) do mp.commandv('overlay-remove',id) end
 image_ids={}
end
local function show_image(id,x,y,tw,th,path)
 if not path then return end
 local ok=mp.commandv('overlay-add',id,x,y,path,0,'bgra',tw,th,tw*4)
 if ok then image_ids[id]=true else mp.msg.warn('ZPLAY thumbnail overlay failed: '..tostring(id)) end
end
local function grid_page()
 return page=='gallery' or page=='video' or page=='movies' or page=='tv' or page=='photos' or page=='playlist' or page=='saved-playlist'
end
local function thumb_key(s)
 local info=utils.file_info(s.path) or {}
 return 'ffmpeg-v2|'..s.path..'|'..s.tw..'x'..s.th..'|'..tostring(info.size)..'|'..tostring(info.mtime)
end
local function cache_path(key)
 local a,b=5381,2166136261
 for i=1,#key do local c=key:byte(i);a=(a*33+c)%4294967291;b=(b*65599+c)%4294967279 end
 return utils.join_path(thumb_cache_dir,string.format('%08x%08x.bgra',a,b))
end
local function cached_thumb(s)
 local key=thumb_key(s);local p=cache[key]
 if p==nil then local f=cache_path(key);local info=utils.file_info(f);if info and info.size==s.tw*s.th*4 then cache[key]=f;p=f end end
 return p
end
-- Decode previews asynchronously. Failed/cancelled requests never poison the cache.
pump=function()
 if dead or thumb_job or not active or not grid_page() or context_busy then return end
 for _,s in ipairs(slots) do
  local key=thumb_key(s)
  local failed=thumb_failures[key] or {count=0,after=0}
  if not cached_thumb(s) and failed.count<2 and mp.get_time()>=failed.after and not s.path:find('://',1,true) and utils.file_info(s.path) then
   thumb_seq=thumb_seq+1
   local tmpdir=os.getenv('TEMP') or os.getenv('TMPDIR') or '/tmp'
   local dest=utils.join_path(tmpdir,'zplay-media-thumb-'..tostring(utils.getpid())..'-'..thumb_seq..'.bgra')
   tempfiles[#tempfiles+1]=dest
   local args
   if package.config:sub(1,1)=='\\' then
    args={'powershell.exe','-NoProfile','-NonInteractive','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',thumbnail_helper,'-MediaPath',s.path,'-OutputPath',dest,'-Width',tostring(s.tw),'-Height',tostring(s.th)}
   else
    args={'ffmpeg','-nostdin','-v','error','-y','-ss','0','-i',s.path,'-map','0:V:0','-frames:v','1','-vf','scale='..s.tw..':'..s.th..':force_original_aspect_ratio=decrease,pad='..s.tw..':'..s.th..':(ow-iw)/2:(oh-ih)/2','-pix_fmt','bgra','-threads','1','-f','rawvideo',dest}
   end
   local token={};thumb_job=token
   local function finish(success,res)
    if thumb_job==token then thumb_job=nil end
    if token.timer then token.timer:kill() end
    local info=utils.file_info(dest)
    if not dead and not token.cancelled and success and res and res.status==0 and info and info.size==s.tw*s.th*4 then
     local final=cache_path(key);local existing=utils.file_info(final)
     if existing and existing.size==info.size then os.remove(dest);cache[key]=final
     elseif os.rename(dest,final) then cache[key]=final else cache[key]=dest end
     thumb_failures[key]=nil
    else
     os.remove(dest)
     if not token.cancelled and not dead then
      local count=failed.count+1
      thumb_failures[key]={count=count,after=mp.get_time()+2}
      mp.msg.warn('ZPLAY thumbnail decode failed ('..count..'/2): '..tostring(res and res.status or 'subprocess error'))
      if count<2 then mp.add_timeout(2.1,function()if active and not dead then pump() end end) end
     end
    end
    if not dead and active and grid_page() then redraw() end
   end
   token.id=mp.command_native_async({name='subprocess',args=args,playback_only=false,capture_stdout=true,capture_stderr=true},finish)
   if token.id then
    token.timer=mp.add_timeout(45,function()if thumb_job==token then mp.abort_async_command(token.id) end end)
    return
   else
    thumb_job=nil;thumb_failures[key]={count=2,after=0};os.remove(dest)
   end
  end
 end
end
local function cancel_thumb()
 if thumb_job and thumb_job.id then thumb_job.cancelled=true;mp.abort_async_command(thumb_job.id) end
end
go=function(p)
 if p=='movies' or p=='tv' then p='video' end
 if page=='storage' and p~='storage' then send('zplay_storage','hub-close') end
 if page=='downloads' and p~='downloads' then send('zplay_services','hub-close') end
 if page=='online' and p~='online' then hub.generation=hub.generation+1 end
 hub.editing=false;hub.select_all=false
 page=p;search=p=='online' and hub.query or '';sel=1;first=1;clear_armed=false;delete_armed=nil;last_click=nil;hub_focus=0;thumb_failures={}
 redraw()
 if p=='storage' then hub.storage={};send('zplay_storage','hub-open') end
 if p=='downloads' then send('zplay_services','hub-open') end
end
local function prompt(label,initial,fn)
 if not input_ok then mp.osd_message('Text entry needs an ZPLAY build with mp.input',4);return end
 local ret=page
 close(true)
 local submitted=false
 input.get({prompt=label,default_text=initial or '',submit=function(v)
  submitted=true;mp.add_timeout(0,function() fn(v,ret) end)
 end,closed=function() if not submitted and not dead then mp.add_timeout(0,function() open(ret) end) end end})
end
local function chapter_prompt(label,initial,session,fn)
 if not input_ok then chapter_error('Chapter editing needs a recent ZPLAY build with mp.input.');return end
 if chapter_busy then return end
 chapter_busy=true
 local had_panel=active and page=='chapters'
 close(true)
 mp.commandv('script-message-to','cinema_menu','close-no-resume')
 mp.commandv('script-message','hide-picture-sliders')
 mp.commandv('script-message-to','playback_speed','close')
 mp.commandv('script-message-to','mpv_style_editor','close')
 mp.commandv('script-message-to','modernz','osc-hide')
 local submitted=false
 local function still_current()return not dead and chapter_session==session and chapter_ready() end
 input.get({prompt=label,default_text=initial,submit=function(v)
  submitted=true
  mp.add_timeout(0,function()
   chapter_busy=false
   if not still_current() then return end
   local title=clean_title(v)
   if title=='' then chapter_error('Enter a chapter title. No change made.')
   else fn(title) end
   if had_panel then open('chapters') end
  end)
 end,closed=function()
  chapter_busy=false
  if not submitted and still_current() and had_panel then mp.add_timeout(0,function()if still_current() then open('chapters') end end) end
 end})
end
local function add_chapter()
 if not can_edit_chapters() then chapter_error('Open a seekable video or audio file before adding chapters.');return end
 local session=chapter_session
 local time=mp.get_property_number('time-pos')
 local duration=mp.get_property_number('duration',0)
 if not valid_time(time) or time>=duration then chapter_error('Choose a valid playback position.');return end
 time=math.floor(time*1000+0.5)/1000
 if time>=duration then chapter_error('Choose a position before the end of the file.');return end
 for _,e in ipairs(chapter_list()) do
  if math.abs(e.time-time)<0.25 then chapter_error('A chapter already exists at this position.');return end
 end
 chapter_prompt('New chapter at '..clock(time)..' - enter title','',session,function(title)
  local custom=copy_chapters(session.custom)
  custom[#custom+1]={time=time,title=title}
  if save_custom_chapters(session,custom) then chapter_error('Chapter saved: '..title..'  ('..clock(time)..')') end
 end)
end
local function rename_chapter()
 local e=items[sel]
 if page~='chapters' or not e or not e.custom or not can_edit_chapters() then chapter_error('Select a custom chapter to rename. Embedded chapters are protected.');return end
 local session=chapter_session
 local index=e.custom
 chapter_prompt('Rename chapter at '..clock(e.time),e.title,session,function(title)
  local custom=copy_chapters(session.custom)
  if not custom[index] then return end
  custom[index].title=title
  if save_custom_chapters(session,custom) then chapter_error('Chapter renamed: '..title) end
 end)
end
local function delete_chapter()
 local e=items[sel]
 if page~='chapters' or not e or not e.custom or not can_edit_chapters() then chapter_error('Select a custom chapter to delete. Embedded chapters are protected.');return end
 if delete_armed~=e.custom then delete_armed=e.custom;redraw();return end
 delete_armed=nil
 local custom=copy_chapters(chapter_session.custom)
 table.remove(custom,e.custom)
 if save_custom_chapters(chapter_session,custom) then chapter_error('Custom chapter deleted.') end
 redraw()
end
local function picker(mode)
 picker_return=page;picker_catalog=(mode=='library-music' or mode=='library-video' or mode=='library-photos' or mode=='saved-add');close(true);mp.commandv('script-message-to','media_picker',mode)
end
local function open_url() go('online') end
-- Search field is drawn with the same typography helper as every other Hub label.
-- No console or secondary URL entry window is used.
function hub.edit()
 hub.editing=true;hub.select_all=true;hub.original=search;redraw()
end
function hub.change(v)
 search=v:sub(1,8192);sel=1;first=1
 if page=='online' then if hub.query~=search then hub.generation=hub.generation+1;hub.online={};hub.notice='' end;hub.query=search end
 redraw()
end
function hub.insert(v)
 v=(v or ''):gsub('[%c]','');local base=hub.select_all and '' or search;hub.select_all=false
 hub.change(base..v)
end
function hub.paste()
 pcall(mp.commandv,'update-clipboard','text');hub.insert(mp.get_property('clipboard/text',''))
end
function hub.submit()
 hub.editing=false;hub.select_all=false
 local q=search:match('^%s*(.-)%s*$')
 if q:match('^[Hh][Tt][Tt][Pp][Ss]?://') then
  if page~='online' then go('online') end
  hub.query=q;search=q;hub.online={};hub.generation=hub.generation+1;hub.notice='Choose quality, then Play or Download.';redraw();return
 end
 if page=='online' then
  hub.query=q;hub.online={};hub.generation=hub.generation+1;local gen=hub.generation
  if q=='' then hub.notice='';redraw();return end
  hub.notice='Searching online videos…';redraw()
  local exe=(os.getenv('LOCALAPPDATA') or '')..'/Programs/ZPLAY/yt-dlp.exe'
  local args={exe,'--ignore-config','--flat-playlist','--dump-single-json','--no-warnings','--','ytsearch10:'..q}
  mp.command_native_async({name='subprocess',args=args,playback_only=false,capture_stdout=true,capture_stderr=true},function(ok,r)
   if gen~=hub.generation or page~='online' or not active then return end
   local data=ok and r and r.status==0 and utils.parse_json(r.stdout or '')
   for _,e in ipairs(type(data)=='table' and data.entries or {}) do
    local u=e.webpage_url or e.url
    if type(u)=='string' and u:match('^https?://') then hub.online[#hub.online+1]={title=e.title or u,path=u,duration=tonumber(e.duration) or 0} end
   end
   hub.notice=#hub.online>0 and 'Search results — select a video to play' or 'No results. Try a different search or paste a video link.';redraw()
  end)
 else redraw() end
end
local function activate_search() hub.edit() end
local function add_folder(kind,path)
 path=clean_title(path)
 if path=='' then return end
 path=norm(path)
 local info=path and utils.file_info(path)
 if not info or not info.is_dir then mp.osd_message('Select an existing folder.',3);return end
 for _,v in ipairs(catalog[kind]) do if path_key(v)==path_key(path) then return end end
 table.insert(catalog[kind],path)
 if not save_catalog() then table.remove(catalog[kind]);return end
 refresh_library()
end
local function choose_folder(kind)
 if package.config:sub(1,1)=='\\' then picker('library-'..kind)
 else prompt('Folder path','',function(v,ret)add_folder(kind,v);open(ret)end) end
end
local function play_paths(paths,start)
 if #paths==0 then return end
 -- Only valid media paths are used; retain the order in the saved list.
 local queue,target={},1
 for i,path in ipairs(paths) do
  if path:find('://',1,true) or utils.file_info(path) then
   queue[#queue+1]=path
   if i==start then target=#queue end
  end
 end
 if #queue==0 then mp.osd_message('No available media.',3);return end
 close(true)
 mp.commandv('loadfile',queue[1],'replace')
 for i=2,#queue do mp.commandv('loadfile',queue[i],'append') end
 if target>1 then mp.commandv('playlist-play-index',target-1) end
end
play_saved=function(start)
 local entry=catalog.playlists[selected_saved]
 if entry then play_paths(entry.paths,start or 1) end
end
local function play_visible()
 local paths={}
 for _,e in ipairs(items) do if e.path then paths[#paths+1]=e.path end end
 play_paths(paths,1)
end
local function new_playlist()
 prompt('Playlist name','',function(v,ret)
  local name=clean_title(v)
  if name~='' then
   catalog.playlists[#catalog.playlists+1]={name=name,paths=native_paths()}
   if save_catalog() then selected_saved=#catalog.playlists;open('saved-playlist');return end
   table.remove(catalog.playlists)
  end
  open(ret)
 end)
end
local function rename_saved()
 local entry=catalog.playlists[selected_saved];if not entry then return end
 prompt('Playlist name',entry.name,function(v,ret)
  local name=clean_title(v)
  if name~='' then local old=entry.name;entry.name=name;if not save_catalog() then entry.name=old end end
  open(ret)
 end)
end
local function add_paths_to_saved(paths)
 local entry=catalog.playlists[selected_saved];if not entry then return end
 local n=#entry.paths;local seen={}
 for _,path in ipairs(entry.paths) do seen[path_key(path)]=true end
 for _,path in ipairs(paths or {}) do
  if type(path)=='string' and path~='' and not seen[path_key(path)] then
   seen[path_key(path)]=true;entry.paths[#entry.paths+1]=path
  end
 end
 if not save_catalog() then while #entry.paths>n do table.remove(entry.paths) end end
end
local function choose_saved_files()
 if package.config:sub(1,1)=='\\' then picker('saved-add')
 else prompt('Media path','',function(v,ret)
  local path=norm(clean_title(v))
  if path and (path:find('://',1,true) or utils.file_info(path)) then add_paths_to_saved({path}) end
  open(ret)
 end) end
end
local function add_queue_to_saved()
 add_paths_to_saved(native_paths());redraw()
end
local function remove_catalog_item()
 local e=items[sel]
 if not e then return end
 local list
 if page=='settings' then list=catalog[e.kind]
 elseif page=='playlists' then list=catalog.playlists
 elseif page=='saved-playlist' then local entry=catalog.playlists[selected_saved];list=entry and entry.paths end
 if not list then return end
 local token=page..':'..tostring(e.kind)..':'..e.index
 if delete_armed~=token then delete_armed=token;redraw();return end
 delete_armed=nil
 local old=table.remove(list,e.index)
 if not save_catalog() then table.insert(list,e.index,old)
 elseif page=='settings' then refresh_library() end
 redraw()
end
local function toggle_remember()
 catalog.remember=not catalog.remember
 if not save_catalog() then catalog.remember=not catalog.remember
 elseif not catalog.remember then current=nil end
 redraw()
end
local function clear_list()
 if not clear_armed then clear_armed=true;redraw();return end
 clear_armed=false
 if page=='playlist' then mp.commandv('playlist-clear') elseif page=='history' or page=='gallery' then
  history={};current=nil;save()
 end
 sel=1;first=1;redraw()
end
local function reorder(delta)
 local e=items[sel]; if page~='playlist' or not e then return end
 local count=mp.get_property_number('playlist-count',0)
 if delta<0 and e.index>0 then mp.commandv('playlist-move',e.index,e.index-1)
 elseif delta>0 and e.index<count-1 then mp.commandv('playlist-move',e.index,e.index+2)
 else return end
 sel=clamp(sel+delta,1,#items);redraw()
end
local function remove_selected()
 if page~='playlist' or not items[sel] then return end
 mp.commandv('playlist-remove',items[sel].index);redraw()
end
local function repeat_mode()
 if mp.get_property('loop-file','no')~='no' then return 'One' end
 if mp.get_property('loop-playlist','no')~='no' then return 'All' end
 if shuffle_active then return 'Shuffle' end
 return 'Off'
end
local function publish_mode()
 mp.set_property('user-data/modernz/playback-mode',repeat_mode())
end
local function queue_signature(list)
 -- An order-independent fingerprint avoids reshuffling in response to our
 -- own playlist-shuffle event. Include duplicate entries individually.
 local ids={}
 for _,e in ipairs(list) do ids[#ids+1]=tostring(e.id or e.filename or '') end
 table.sort(ids)
 return table.concat(ids,'\0')
end
local function sync_shuffle(list)
 if not shuffle_active then return end
 list=list or mp.get_property_native('playlist',{}) or {}
 local signature=queue_signature(list)
 if signature==shuffle_signature then return end
 shuffle_signature=signature
 if #list<2 then shuffle_applied=false;return end
 local ok,err=mp.commandv('playlist-shuffle')
 if not ok then
  shuffle_active=false;shuffle_applied=false;shuffle_signature=nil
  mp.msg.warn('Could not shuffle playlist: '..tostring(err))
  mp.osd_message('Could not shuffle playlist.',3)
 else shuffle_applied=true end
 publish_mode()
end
local function stop_shuffle()
 shuffle_active=false;shuffle_signature=nil
 if shuffle_applied then
  local ok,err=mp.commandv('playlist-unshuffle')
  if not ok then
   mp.msg.warn('Could not restore playlist order: '..tostring(err))
   mp.osd_message('Could not restore the original playlist order.',3)
  end
 end
 shuffle_applied=false
end
local function cycle_repeat()
 local mode=repeat_mode()
 if mode=='Shuffle' then
  stop_shuffle()
 elseif mode=='All' then
  -- Shuffle is a mutually exclusive fourth mode, not a second button.
  mp.set_property('loop-file','no')
  mp.set_property('loop-playlist','no')
  shuffle_active=true;shuffle_signature=nil
  sync_shuffle()
 else
  mp.set_property('loop-file',mode=='Off' and 'inf' or 'no')
  mp.set_property('loop-playlist',mode=='One' and 'inf' or 'no')
 end
 publish_mode()
 redraw()
end
local function loop_changed()
 -- If another binding activates repeat, leave shuffle mode.
 if shuffle_active and repeat_mode()~='Shuffle' then stop_shuffle() end
 publish_mode()
 if active and page=='playlist' then redraw() end
end
-- Keep native Lua 5.1/LuaJIT closures below the 60-upvalue limit.
local function build_context_actions()
 local actions={}
 local function action(name,fn,chosen,alert)actions[#actions+1]={name,fn,chosen,alert}end
 if page=='gallery' then
  action('file',function()picker('open')end);action('folder',function()picker('folder')end);action('history',function()go('history')end)
 elseif page=='music' or page=='video' or page=='photos' or page=='movies' or page=='tv' then
  local kind=(page=='movies' or page=='tv') and 'video' or page
  action('add-folder',function()choose_folder(kind)end);action('play-all',play_visible);action('refresh',refresh_library,scanning)
 elseif page=='playlist' then
  action('add-file',function()picker('append')end);action('plus',new_playlist);action('play',function()load_entry(items[sel])end)
  action('up',function()reorder(-1)end);action('down',function()reorder(1)end);action('trash',remove_selected)
  local mode=repeat_mode();action(mode=='Shuffle' and 'shuffle' or (mode=='One' and 'repeat-one' or 'repeat'),cycle_repeat,mode~='Off')
  action('clear',clear_list,false,clear_armed)
 elseif page=='history' then
  action('back',function()go('gallery')end);action('trash',clear_list,false,clear_armed)
 elseif page=='chapters' then
  action('plus',add_chapter);action('pencil',rename_chapter);action('trash',delete_chapter,false,delete_armed~=nil);action('play',function()load_entry(items[sel])end)
 elseif page=='playlists' then
  action('plus',new_playlist);action('trash',remove_catalog_item,false,delete_armed~=nil)
 elseif page=='saved-playlist' then
  action('back',function()go('playlists')end);action('play-all',function()play_saved(1)end);action('add-file',choose_saved_files);action('queue',add_queue_to_saved);action('pencil',rename_saved);action('trash',remove_catalog_item,false,delete_armed~=nil)
 elseif page=='settings' then
  action('music-folder',function()choose_folder('music')end)
  action('video-folder',function()choose_folder('video')end)
  action('photo',function()choose_folder('photos')end)
  action('refresh',refresh_library,scanning)
  action('trash',remove_catalog_item,false,delete_armed~=nil)
  action('history',toggle_remember,catalog.remember)
  action('gpu',function()
   local hw=mp.get_property('hwdec','no')
   mp.commandv('script-message-to','power_modes',hw=='no' and 'gpu-on' or 'gpu-off')
   mp.add_timeout(0.1,function()if active then redraw()end end)
  end,mp.get_property('hwdec','no')~='no')
 end
 -- No standalone toolbars or empty-state buttons. Preserve operations in a context menu.
 if page=='gallery' then
  action('link',function()open_url();hub.edit()end)
  action('online',open_url)
  action('storage',function()go('storage')end)
  action('download',function()go('downloads')end)
 elseif page=='settings' then
  action('download',function()close(true);mp.commandv('script-message-to','zplay_services','update')end)
 end
 context_actions=actions;hub_actions={}
end
redraw=function()
 if not active or dead then return end
 local w,h=mp.get_osd_size();if not w or w<80 or h<80 then return end
 local sc=math.max(0.25,math.min(w/920,h/520,1.65))
 local W,H=w/sc,h/sc
 local a=assdraw.ass_new()
 hits={};slots={}
 local function rect(x,y,ww,hh,color)
  if ww<=0 or hh<=0 then return end
  a:new_event();a:pos(0,0);a:an(7);a:append('{\\bord0\\shad0\\blur0\\alpha&H00&\\1c&H'..color..'&}');a:draw_start();a:rect_cw(x,y,x+ww,y+hh);a:draw_stop()
 end
 local function label(x,y,str,size,col,maxw,align,cell_height,cell_cap)
  a:new_event();a:pos(x,y);a:an(align or 7)
  size=ui_type.size(sc,math.min(math.max(size,ui_type.px),cell_height and cell_height/0.90 or math.huge,cell_cap or math.huge))
  a:append(ui_type.ass(sc,size,col)..(maxw and ('{\\clip('..math.floor(x)..','..math.floor(y)..','..math.floor(x+maxw)..','..math.ceil(y+size*1.5)..')}') or ''))
  a:append(esc(str))
 end
 local function hit(x,y,ww,hh,fn) hits[#hits+1]={x=x*sc,y=y*sc,w=ww*sc,h=hh*sc,fn=fn} end
 local mx,my=mp.get_mouse_pos();mx=(mx or -1)/sc;my=(my or -1)/sc
 local function icon(name,cx,cy,color,sz)
  local unit=(sz or 24)/24
  local function pt(x,y)return cx+(x-12)*unit,cy+(y-12)*unit end
  local function polygon(points)
   a:new_event();a:pos(0,0);a:an(7);a:append('{\\bord0\\shad0\\blur0\\alpha&H00&\\1c&H'..color..'&}');a:draw_start()
   a:move_to(pt(points[1][1],points[1][2]))
   for i=2,#points do a:line_to(pt(points[i][1],points[i][2])) end
   a:line_to(pt(points[1][1],points[1][2]));a:draw_stop()
  end
  local function line(x1,y1,x2,y2,width)
   local dx,dy=x2-x1,y2-y1;local l=math.sqrt(dx*dx+dy*dy);if l==0 then return end
   local nx,ny=-dy/l*(width or 1.55)/2,dx/l*(width or 1.55)/2
   polygon({{x1+nx,y1+ny},{x2+nx,y2+ny},{x2-nx,y2-ny},{x1-nx,y1-ny}})
  end
  local function stroke(points,width)
   for i=1,#points-1 do line(points[i][1],points[i][2],points[i+1][1],points[i+1][2],width) end
  end
  local function box(x1,y1,x2,y2)
   stroke({{x1,y1},{x2,y1},{x2,y2},{x1,y2},{x1,y1}})
  end
  local function circle(x,y,r,filled)
   local points={}
   for i=0,20 do local t=i*math.pi/10;points[#points+1]={x+r*math.cos(t),y+r*math.sin(t)} end
   if filled then polygon(points) else stroke(points) end
  end
  local function folder()
   stroke({{2,6},{9,6},{11,8},{22,8},{22,20},{2,20},{2,6}})
  end
  local function plus(x,y,r)
   line(x-r,y,x+r,y);line(x,y-r,x,y+r)
  end
  if name=='home' then stroke({{2,11},{12,3},{22,11}});stroke({{5,9},{5,21},{10,21},{10,15},{14,15},{14,21},{19,21},{19,9}})
  elseif name=='music' then circle(7,18,3.1,true);circle(18,15,3.1,true);stroke({{10,18},{10,5},{21,2},{21,15}});line(10,9,21,6)
  elseif name=='video' then box(3,3,21,21);line(7,3,7,21);line(17,3,17,21);for _,y in ipairs({7,12,17})do line(3,y,7,y);line(17,y,21,y)end
  elseif name=='movie' then box(3,9,21,21);stroke({{3,9},{1,4},{19,0},{21,5},{3,9}});line(6,3,10,7);line(12,2,16,6);line(4,13,20,13)
  elseif name=='tv' then box(2,6,22,21);stroke({{7,1},{12,6},{17,1}})
  elseif name=='globe' then circle(12,12,10);stroke({{12,2},{8,5},{6,12},{8,19},{12,22}});stroke({{12,2},{16,5},{18,12},{16,19},{12,22}});line(2,12,22,12);line(4,7,20,7);line(4,17,20,17)
  elseif name=='logo' then polygon({{3,2},{17,12},{3,22}});line(20,3,20,21,2)
  elseif name=='photo' then box(3,3,21,21);circle(15,8,2);stroke({{4,19},{10,11},{15,16},{18,13},{21,19}})
  elseif name=='queue' then polygon({{2,4},{8,8},{2,12}});line(10,7,22,7);line(2,15,22,15);line(2,20,22,20)
  elseif name=='playlists' then line(6,2,18,2);box(3,5,21,22);circle(12,13.5,5.2);circle(12,13.5,1.4,true)
  elseif name=='settings' then
   local pts={};for i=0,31 do local t=i*math.pi/16;local r=(i%4==1 or i%4==2) and 10 or 7.8;pts[#pts+1]={12+r*math.cos(t),12+r*math.sin(t)} end;pts[#pts+1]=pts[1];stroke(pts);circle(12,12,3.7)
  elseif name=='search' then circle(10,10,6.3);line(14.8,14.8,21,21,1.8)
  elseif name=='close' then line(6,6,18,18);line(18,6,6,18)
  elseif name=='min' then line(5,12,19,12)
  elseif name=='max' then box(5,5,19,19)
  elseif name=='folder' then folder()
  elseif name=='add-folder' then stroke({{2,6},{9,6},{11,8},{21,8},{21,13}});stroke({{2,6},{2,20},{12,20}});plus(18,18,4)
  elseif name=='music-folder' or name=='video-folder' then
   stroke({{2,5},{9,5},{11,7},{22,7},{22,21},{2,21},{2,5}})
   if name=='music-folder' then circle(10,16,2.2,true);stroke({{12,16},{12,10},{16,11}}) else polygon({{10,10},{16,14},{10,18}}) end
  elseif name=='file' or name=='add-file' then
   stroke({{5,3},{14,3},{19,8},{19,21},{5,21},{5,3}});stroke({{14,3},{14,8},{19,8}})
   if name=='add-file' then plus(12,15,3.2) else polygon({{9,11},{15,15},{9,19}}) end
  elseif name=='link' then stroke({{11,5},{15,2},{19,2},{22,5},{22,9},{17,14}});stroke({{13,19},{9,22},{5,22},{2,19},{2,15},{7,10}});line(8,16,16,8)
  elseif name=='storage' then stroke({{5,18},{2,15},{3,10},{7,8},{10,3},{16,3},{20,8},{23,11},{22,16},{19,18},{5,18}})
  elseif name=='download' then stroke({{6,10},{12,16},{18,10}});line(12,2,12,16);stroke({{3,18},{3,22},{21,22},{21,18}})
  elseif name=='history' then circle(12,12,9);stroke({{12,6},{12,12},{17,15}})
  elseif name=='chapters' then box(4,4,20,20);line(8,4,8,20);for _,y in ipairs({8,12,16})do line(10,y,17,y)end
  elseif name=='play' then polygon({{6,3},{21,12},{6,21}})
  elseif name=='play-all' then polygon({{3,4},{15,12},{3,20}});line(19,4,19,20);line(22,4,22,20)
  elseif name=='refresh' then stroke({{20,8},{18,4},{13,2.5},{8,3.5},{4,7},{3,12}});stroke({{15,8},{20,8},{20,3}});stroke({{4,16},{6,20},{11,21.5},{16,20.5},{20,17},{21,12}});stroke({{9,16},{4,16},{4,21}})
  elseif name=='plus' then plus(12,12,8)
  elseif name=='pencil' then stroke({{4,20},{5,14},{17,2},{22,7},{10,19},{4,20}});line(14,5,19,10)
  elseif name=='clear' then box(3,4,21,20);line(7,8,13,8);line(7,12,11,12);line(7,16,10,16);line(15,11,19,15);line(19,11,15,15)
  elseif name=='trash' then stroke({{3,6},{21,6}});stroke({{8,6},{8,3},{16,3},{16,6}});stroke({{5,6},{6,21},{18,21},{19,6}});line(10,10,10,18);line(14,10,14,18)
  elseif name=='up' then stroke({{5,12},{12,5},{19,12}});line(12,5,12,21)
  elseif name=='down' then stroke({{5,12},{12,19},{19,12}});line(12,3,12,19)
  elseif name=='back' then stroke({{12,5},{4,12},{12,19}});line(4,12,21,12)
  elseif name=='save' then box(4,3,20,21);box(8,3,16,9);box(8,14,16,21)
  elseif name=='gpu' then box(5,5,19,19);box(9,9,15,15);for _,v in ipairs({8,12,16}) do line(v,1,v,5);line(v,19,v,23);line(1,v,5,v);line(19,v,23,v) end
  elseif name=='repeat' or name=='repeat-one' then
   stroke({{3,10},{3,7},{5,5},{20,5}});stroke({{16,1},{20,5},{16,9}})
   stroke({{21,14},{21,17},{19,19},{4,19}});stroke({{8,15},{4,19},{8,23}})
   if name=='repeat-one' then stroke({{10,10},{12,8.5},{12,15.5}},1.35);line(10,15.5,14,15.5,1.35) end
  elseif name=='shuffle' then
   stroke({{3,6},{6,6},{18,18},{21,18}});stroke({{3,18},{6,18},{18,6},{21,6}});stroke({{17,2},{21,6},{17,10}});stroke({{17,14},{21,18},{17,22}})
  end
 end
 local function button(x,y,ww,hh,name,fn,chosen,alert,flat)
  local hover=mx>=x and mx<=x+ww and my>=y and my<=y+hh
  if chosen or alert or hover or not flat then
   rect(x,y,ww,hh,alert and '364D86' or (chosen and '504329' or (hover and '444444' or '2E2E34')))
  end
  icon(name,x+ww/2,y+hh/2,chosen and '008CFB' or 'D0D0D0',24)
  hit(x,y,ww,hh,fn)
 end
 local rail=W>=780 and 176 or 66;local margin=rail+20;local right=20
 rect(0,0,math.ceil(W)+1,math.ceil(H)+1,'23170B');rect(0,0,rail,H,'23170B')
 rect(rail-1,0,1,H,'353535')
 local wide=rail>66
 if wide then icon('logo',25,26,'D0D0D0',25);label(47,10,'ZPLAY',24,'D0D0D0',rail-52,nil,27);label(47,37,'Media Hub',16,'D0D0D0',rail-52,nil,19) end
 local nav={{'home','gallery','Home'},{'music','music','Music'},{'video','video','Videos'},{'queue','playlist','Playlists'},{'photo','photos','Photos'},
 {'globe','online','Online Video'},{'storage','storage','Storage'},{'download','downloads','Downloads'}}
 if not idle then table.insert(nav,6,{'chapters','chapters','Chapters'}) end
 local ny=wide and 65 or 8;local navstep=math.min(42,math.max(23,(H-ny-55)/#nav));local navh=navstep-3
 local function nav_action(p)
  if p=='online' then open_url()
  elseif p=='storage' then go('storage')
  elseif p=='downloads' then go('downloads')
  else go(p) end
 end
 for _,n in ipairs(nav) do
  local p=n[2];local chosen=page==p or (p=='playlist' and (page=='playlists' or page=='saved-playlist')) or (p=='gallery' and page=='history')
  if wide then
   if chosen then rect(8,ny,rail-16,navh,'443526');rect(8,ny,3,navh,'CE9B50') end
   icon(n[1],26,ny+navh/2,'D0D0D0',21);label(47,ny+2,n[3],19,'D0D0D0',rail-53,nil,navh-3,20)
   hit(8,ny,rail-16,navh,function()nav_action(p)end)
  else button(8,ny,50,navh,n[1],function()nav_action(p)end,chosen,false,true)end
  ny=ny+navstep
 end
 if wide then icon('settings',26,H-28,'D0D0D0',23);label(47,H-42,'Settings',19,'D0D0D0',rail-53,nil,32,20);hit(8,H-50,rail-16,44,function()go('settings')end)
 else button(8,H-50,50,42,'settings',function()go('settings')end,page=='settings',false,true)end
 -- Search gets a dedicated field, not a cramped navigation button.
 local sy=20;local sh=42;local reserved=idle and 152 or 54
 local sw=math.max(100,W-margin-right-reserved-12)
 rect(margin,sy,sw,sh,'2E2E34')
 icon('search',margin+22,sy+sh/2,'D0D0D0',19)
 if hub.editing and hub.select_all and search~='' then rect(margin+40,sy+5,sw-82,sh-10,'443526') end
 local shown=search
 if hub.editing then
  local lim=math.max(8,math.floor((sw-90)/12));local start=math.max(1,#shown-lim+1)
  while start<=#shown and (shown:byte(start) or 0)>=128 and shown:byte(start)<=191 do start=start+1 end
  shown=shown:sub(start)..'|'
 end
 label(margin+43,sy+12,shown~='' and shown or (page=='online' and 'Search online videos or paste a URL…' or 'Search media or paste a web URL…'),17,search~='' and 'D0D0D0' or '999999',sw-82)
 hit(margin,sy,sw-(search~='' and 40 or 0),sh,activate_search)
 if search~='' then button(margin+sw-40,sy,40,sh,'close',function()hub.change('');hub.online={};hub.notice='';hub.generation=hub.generation+1;redraw()end,false,false,true)end
 if idle then
  button(W-142,sy,38,sh,'min',function()mp.set_property_bool('window-minimized',true)end,false,false,true)
  button(W-98,sy,38,sh,'max',function()mp.commandv('cycle',mp.get_property_bool('fullscreen',false) and 'fullscreen' or 'window-maximized')end,false,false,true)
  button(W-54,sy,38,sh,'close',function()mp.commandv('quit')end,false,false,true)
 else button(W-54,sy,38,sh,'close',function()close()end,false,false,true)end
 build_context_actions()
 local top=78
 -- One Playlists destination: current queue and saved lists remain independent views.
 if page=='playlist' or page=='playlists' or page=='saved-playlist' then
  local cw=(W-margin-right-8)/2
  rect(margin,top,cw,36,page=='playlist' and '443526' or '302218');label(margin+10,top+5,'Current Queue',20,'D0D0D0',cw-20,nil,28);hit(margin,top,cw,36,function()go('playlist')end)
  rect(margin+cw+8,top,cw,36,page~='playlist' and '443526' or '302218');label(margin+cw+18,top+5,'Saved Playlists',20,'D0D0D0',cw-20,nil,28);hit(margin+cw+8,top,cw,36,function()go('playlists')end)
  top=top+44
 end
 if page=='saved-playlist'  and catalog.playlists[selected_saved] then
  label(margin,top,catalog.playlists[selected_saved].name,24,'D0D0D0',W-margin-right);top=top+40
 end
 items=getitems();sel=clamp(sel,1,math.max(1,#items))
 local footer=H-30
 if page=='online' or page=='storage' or page=='downloads' then
  local function service_page()
   local content=W-margin-right
   local function tile(x,y,ww,caption,fn,chosen)
    rect(x,y,ww,36,chosen and '443526' or '302218');label(x+7,y+6,caption,19,'D0D0D0',ww-14,nil,25,18);hit(x,y,ww,36,fn)
   end
   label(margin,top,page=='online' and 'Online Video' or (page=='downloads' and 'Downloads' or 'Connected Storage'),26,'D0D0D0',content,nil,30)
   local y=top+42
   if page=='online' then
    local tw=(content-16)/3
    tile(margin,y,tw,'Paste Link',function()hub.edit();hub.paste();hub.submit()end)
    tile(margin+tw+8,y,tw,'Play',function()send('online_video','hub-play',search,tostring(hub.quality))end)
    tile(margin+2*(tw+8),y,tw,'Download',function()send('online_video','hub-download',search,tostring(hub.quality))end)
    y=y+45;label(margin,y,'Video quality',20,'D0D0D0',content,nil,25);y=y+30
    local qw=(content-8*5)/9
    for i,q in ipairs(hub.qualities) do local n=i;tile(margin+(i-1)*(qw+5),y,qw,q,function()hub.quality=n;redraw()end,i==hub.quality) end
    y=y+45;label(margin,y,hub.notice~='' and hub.notice or 'Use the search bar for video links or keywords.',18,'D0D0D0',content,nil,27);y=y+40
    elseif page=='downloads' then
     local bw=(content-24)/4
     local actions={{'Pause','pause'},{'Resume / Retry','retry'},{'Cancel','cancel'},{'Remove','remove'},
      {'Format: '..tostring(hub.downloads.format or 'mkv'):upper(),'format'},{'Open folder','folder'},{'Add link','add'}}
     for i,t in ipairs(actions) do
      local act=t[2];local xx=margin+((i-1)%4)*(bw+8);local yy=y+math.floor((i-1)/4)*42
      tile(xx,yy,bw,t[1],function()
       local e=items[sel]
       if act=='add' then go('online');hub.edit()
       else send('zplay_services','hub-action',act,tostring(e and e.index or 0)) end
      end)
     end
     y=y+90;label(margin,y,hub.downloads.notice or 'Loading downloads…',18,'D0D0D0',content,nil,26);y=y+32
     if #items==0 then label(margin,y,'No downloads',20,'D0D0D0',content,nil,28);y=y+30 end
    else
     local bw=(content-24)/4
     local actions={{'Sign in / Connect','hub-configure'},{'Refresh','hub-refresh'},{'Back','hub-back'},{'Browse drives','hub-drives'}}
    for i,t in ipairs(actions) do local action=t[2];tile(margin+(i-1)*(bw+8),y,bw,t[1],function()if action=='hub-drives' then picker_return='storage';picker_catalog=true end;send('zplay_storage',action)end) end
    y=y+45;label(margin,y,hub.storage.crumb or 'Connected accounts',20,'D0D0D0',content,nil,26);y=y+32
    label(margin,y,hub.storage.notice or 'Loading…',18,'D0D0D0',content,nil,26);y=y+35
   end
   cols=1;capacity=math.max(1,math.floor((footer-y)/42));first=math.max(1,math.min(first,math.max(1,#items-capacity+1)))
   if sel<first then first=sel elseif sel>=first+capacity then first=sel-capacity+1 end
    for i=first,math.min(#items,first+capacity-1) do
     local e=items[i];local yy=y+(i-first)*42;local index=i
     if page=='downloads' then
      rect(margin,yy,content,36,index==sel and '443526' or '302218')
      label(margin+8,yy+6,e.title or '',19,'D0D0D0',content*0.55-16,nil,25,18)
      local status=tostring(e.status or '')..(e.progress and (' '..e.progress) or '')..' · '..tostring(e.container or 'mkv'):upper()
      label(margin+content*0.56,yy+6,status,18,'D0D0D0',content*0.44-10,nil,25,18)
      hit(margin,yy,content,36,function()sel=index;redraw()end)
     else tile(margin,yy,content,e.title,function()sel=index;load_entry(e)end,index==sel) end
    end
  end
  service_page()
 elseif page=='gallery' and search=='' then
  local function home_layout()
   local content=W-margin-right
   local hour=tonumber(os.date('%H')) or 12
   local greeting=hour<12 and 'Good Morning' or (hour<18 and 'Good Afternoon' or 'Good Evening')
   label(margin,76,greeting..', Imtiaz Khan',32,'D0D0D0',content,nil,34,30)
   label(margin,111,'Your Personal Media Experience',17,'D0D0D0',content,nil,23,18)
   local tiles={{'file','Open File',1},{'folder','Open Folder',2},{'link','Open URL',4},{'globe','Online Video',5},{'storage','Storage',6},{'download','Downloads',7}}
   local tw=(content-5*8)/6;local ty=143;local tileh=math.min(70,math.max(48,H*0.11))
   hub_actions={}
   for i,t in ipairs(tiles) do
    local xx=margin+(i-1)*(tw+8);local fn=context_actions[t[3]] and context_actions[t[3]][2]
    local index=i
    if fn then
     rect(xx,ty,tw,tileh,hub_focus==i and '443526' or '3A2B20');rect(xx+1,ty+1,tw-2,tileh-2,'302218')
     icon(t[1],xx+tw/2,ty+tileh*0.33,'D0D0D0',24)
     label(xx+5,ty+tileh*0.60,t[2],18,'D0D0D0',tw-10,nil,tileh*0.38,math.min(19,(tw-10)/math.max(1,#t[2])*1.65))
     hit(xx,ty,tw,tileh,fn);hub_actions[index]={t[1],t[2],fn}
    end
   end
   local resume,recent=home_rows('');items={}
   local start=ty+tileh+12
   local usable=math.max(80,footer-start);local rowh=usable/2
   local function section(title,entries,y,n,offset)
    label(margin,y,title,24,'D0D0D0',content,nil,27,24)
    local cw=(content-(n-1)*10)/n;local th=math.max(18,math.min((cw-8)*9/16,rowh-84))
    if #entries==0 then label(margin,y+40,offset==0 and 'No unfinished media yet' or 'Add a folder or open a file',20,'D0D0D0',content,nil,25,20) end
    for k=1,math.min(#entries,n) do
     local e=entries[k];items[#items+1]=e;local index=#items;local xx=margin+(k-1)*(cw+10);local yy=y+29
     rect(xx,yy,cw,th+30,index==sel and '443526' or '23170B');rect(xx+2,yy+2,cw-4,th,'352419')
     icon(file_kind(e.path)=='music' and 'music' or 'play',xx+cw/2,yy+th/2,'AAAAAA',28)
     if e.path and not e.path:find('://',1,true) and file_kind(e.path)~='music' then slots[#slots+1]={path=norm(e.path) or e.path,x=math.floor((xx+2)*sc),y=math.floor((yy+2)*sc),tw=math.floor((cw-4)*sc),th=math.floor(th*sc)} end
     if (e.duration or 0)>0 then
      local progress=clamp((e.pos or 0)/e.duration,0,1)
      rect(xx+2,yy+th+3,cw-4,2,'555555');rect(xx+2,yy+th+3,(cw-4)*progress,2,'CE9B50')
     end
     label(xx+3,yy+th+7,e.title,18,'D0D0D0',cw-6,nil,23,18)
     if (e.duration or 0)>0 then label(xx+3,yy+th+29,clock(e.pos)..' / '..clock(e.duration),14,'AAAAAA',cw-6,nil,16,14) end
     hit(xx,yy,cw,th+44,function()load_entry(e)end);hits[#hits].item=index
    end
   end
   section('Continue Watching',resume,start,4,0)
   section('Recent Additions ('..#recent..')',recent,start+rowh,6,1)
   cols=4;capacity=math.max(1,#items);sel=clamp(sel,1,capacity);first=1
  end
  home_layout()
 elseif grid_page() then
  cols=math.max(1,math.min(mp.get_property('user-data/zplay/view-mode','pc')=='tv' and 3 or 5,math.floor((W-margin-right+12)/206)))
  local cw=(W-margin-right-(cols-1)*12)/cols
  local th=(cw-10)*9/16+6;local ch=th+48
  capacity=math.max(1,math.min(math.floor((footer-top)/ch),math.floor(23/cols)))*cols
  if sel<first then first=math.floor((sel-1)/cols)*cols+1 end
  if sel>=first+capacity then first=math.floor((sel-1)/cols)*cols+1-capacity+cols end
  first=clamp(first,1,math.max(1,math.floor((math.max(1,#items)-1)/cols)*cols+1))
  for i=first,math.min(#items,first+capacity-1) do
   local e=items[i];local k=i-first
   local xx=margin+(k%cols)*(cw+12);local yy=top+math.floor(k/cols)*ch
   rect(xx,yy,cw,ch-8,i==sel and '443526' or '23170B')
   local px,py=math.floor((xx+5)*sc),math.floor((yy+5)*sc)
   local tw,hh=math.max(1,math.floor((cw-10)*sc)),math.max(1,math.floor((th-6)*sc))
   rect(xx+5,yy+5,cw-10,th-6,'352419')
   icon(file_kind(e.path)=='music' and 'music' or 'play',xx+cw/2,yy+th/2,'AAAAAA',34)
   if e.path and not e.path:find('://',1,true) and file_kind(e.path)~='music' then slots[#slots+1]={path=norm(e.path) or e.path,x=px,y=py,tw=tw,th=hh} end
   label(xx+8,yy+th+3,e.playing and ('▶ '..e.title) or e.title,17,'D0D0D0',cw-16,nil,(e.duration or 0)>0 and 22 or 44)
   if (e.duration or 0)>0 then
    local progress=clamp((e.pos or 0)/e.duration,0,1)
    rect(xx+8,yy+th+26,cw-16,1.7/sc,'555555');rect(xx+8,yy+th+26,(cw-16)*progress,1.7/sc,'008CFB')
    label(xx+8,yy+th+30,clock(e.pos)..' / '..clock(e.duration),13,'AAAAAA',cw-16,nil,18)
   end
   local entry,index=e,i;hit(xx,yy,cw,ch-8,function()
    if page=='playlist' or page=='saved-playlist' then
     local now=mp.get_time();local key=page..':'..tostring(entry.index)..':'..tostring(entry.path)
     if last_click==key and now-last_click_time<=0.45 then last_click=nil;load_entry(entry)
     else last_click=key;last_click_time=now;sel=index;delete_armed=nil;clear_armed=false;redraw() end
    else load_entry(entry) end
   end);hits[#hits].item=index
  end
 else
  cols=1;local rowh=54
  capacity=math.max(1,math.floor((footer-top)/rowh))
  if sel<first then first=sel end;if sel>=first+capacity then first=sel-capacity+1 end
  first=clamp(first,1,math.max(1,#items-capacity+1))
  for i=first,math.min(#items,first+capacity-1) do
   local e=items[i];local yy=top+(i-first)*rowh
   rect(margin,yy,W-margin-right,rowh-4,i==sel and '504329' or '292932')
   local glyph=e.playing and 'play' or (page=='settings' and e.kind..'-folder' or (page=='playlists' and 'playlists' or (page=='chapters' and (e.custom and 'pencil' or 'chapters') or (file_kind(e.path)=='music' and 'music' or 'video'))))
   icon(glyph,margin+21,yy+25,e.playing and '008CFB' or 'D0D0D0',20)
   label(margin+42,yy+(e.path and 5 or 15),e.title,18,'D0D0D0',W-margin-right-(page=='history' and 200 or 125),nil,e.path and 23 or 34)
   local suffix=page=='chapters' and clock(e.time) or (page=='history' and clock(e.pos)..((e.duration or 0)>0 and (' / '..clock(e.duration)) or '') or (page=='playlists' and tostring(e.count) or ((page=='playlist' or page=='saved-playlist') and tostring(page=='playlist' and e.index+1 or e.index) or ((e.duration or 0)>0 and clock(e.duration) or ''))))
   if suffix~='' then
    -- Right-aligned numeric columns must not intrude into the title/path.
    local units=0
    for ch in suffix:gmatch('.') do
     units=units+(ch:match('%d') and 0.43 or (ch==':' or ch=='.') and 0.13 or (ch==' ' or ch=='/') and 0.21 or 0.45)
    end
    local suffix_cap=((page=='history' and 200 or 125)-59)/math.max(1,units)
    label(W-right-11,yy+15,suffix,15,'AAAAAA',nil,9,34,suffix_cap)
   end
   if e.path then label(margin+42,yy+29,e.path,12,'999999',W-margin-right-(suffix~='' and (page=='history' and 200 or 125) or 60),nil,20) end
   local index=i;hit(margin,yy,W-margin-right,rowh-4,function()
    if page=='settings' then sel=index;delete_armed=nil;redraw()
    elseif sel==index or page=='music' or page=='history' then load_entry(items[index])
    else sel=index;delete_armed=nil;clear_armed=false;redraw() end
   end)
  end
 end
 label(margin+5,footer+11,tostring(#items),15,'999999')
 osd.res_x,osd.res_y=math.floor(W),math.floor(H);osd.data=a.text;osd:update()
 remove_images()
 for id,s in ipairs(slots) do local path=cached_thumb(s);if path then show_image(id+40,s.x,s.y,s.tw,s.th,path) end end
 pump()
end
local action_names={file='Open file',folder='Open folder',history='History / Remember playback',
 ['add-folder']='Add folder',['play-all']='Play all',['add-file']='Add files',plus='Create / Add',play='Play selected',
 up='Move up',down='Move down',trash='Remove selected / Clear history',repeat_one='Repeat one',
 ['repeat-one']='Repeat one',['repeat']='Repeat / Shuffle',shuffle='Shuffle',clear='Clear playlist',
 back='Back',pencil='Rename',queue='Add current queue', ['music-folder']='Add music folder',
 ['video-folder']='Add video folder',photo='Add photo folder',refresh='Refresh',gpu='Toggle GPU',
 link='Open URL',online='Online Video',storage='Storage Login',download='Downloads'}
 local function context_menu()
  if not active or context_busy or #context_actions==0 or not input_ok or not input.select then return end
  local x,y=mp.get_mouse_pos()
  if x and y then for _,b in ipairs(hits) do if b.item and x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then sel=b.item;break end end end
  local ret,query,index,offset=page,search,sel,first
  local actions,names={},{}
  for _,t in ipairs(context_actions)do actions[#actions+1]=t[2];names[#names+1]=(ret=='settings' and t[1]=='download') and 'Update streaming components' or (action_names[t[1]] or t[1]) end
  context_busy=true;close(true)
  local chosen=false
  local function restore() if dead then return end;open(ret);search=query;sel=index;first=offset;redraw() end
  input.select({prompt='ZPLAY',items=names,submit=function(i)chosen=true;context_busy=false;mp.add_timeout(0,function()restore();if actions[i] and active then actions[i]()end end)end,
  closed=function()context_busy=false;if not chosen and not dead then mp.add_timeout(0,restore)end end})
 end
local function move(d)
 clear_armed=false;delete_armed=nil;sel=clamp(sel+d,1,math.max(1,#items));redraw()
end
close=function(suspend)
 if not active then if suspend then suspended=true end;return end
 if page=='downloads' then send('zplay_services','hub-close') end
 active=false;suspended=suspend==true;hub.editing=false
 for _,key in ipairs(keys) do mp.remove_key_binding(key) end
 cancel_thumb();remove_images();osd:remove()
 mp.commandv('script-message-to','modernz','library-active','no')
end
open=function(p)
 if dead then return end
 if active then go(p or page);return end
 suspended=false;page=p or 'gallery';if page=='movies' or page=='tv' then page='video' end;search=page=='online' and hub.query or '';hub.editing=false;sel=1;first=1;clear_armed=false;delete_armed=nil;thumb_failures={}
 mp.commandv('script-message-to','cinema_menu','close-no-resume')
 mp.commandv('script-message','hide-picture-sliders')
 mp.commandv('script-message-to','playback_speed','close')
 mp.commandv('script-message-to','mpv_style_editor','close')
 mp.commandv('script-message-to','modernz','library-active','yes')
 active=true
 mp.add_forced_key_binding('MBTN_LEFT','library_click',function()
  local x,y=mp.get_mouse_pos();if not x or not y then return end;for _,b in ipairs(hits) do if x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then b.fn();return end end
 end)
 local bind=function(key,name,fn)mp.add_forced_key_binding(key,'library_'..name,fn,{repeatable=true})end
 mp.add_forced_key_binding('MBTN_RIGHT','library_context',context_menu)
 mp.add_forced_key_binding('Shift+F10','library_context_key',context_menu)
 local function hub_move(d)if page=='gallery' and hub_focus>0 then hub_focus=(hub_focus-1+d)%math.max(1,#hub_actions)+1;redraw();return true end end
 bind('UP','up',function()if not hub_move(-3)then move(-cols)end end);bind('DOWN','down',function()if not hub_move(3)then move(cols)end end)
 bind('LEFT','left',function()if not hub_move(-1)then move(-1)end end);bind('RIGHT','right',function()if not hub_move(1)then move(1)end end)
 bind('WHEEL_UP','wu',function()move(-cols)end);bind('WHEEL_DOWN','wd',function()move(cols)end)
 bind('ENTER','enter',function()if hub.editing then hub.submit();return end;if page=='gallery' and hub_focus>0 and hub_actions[hub_focus]then hub_actions[hub_focus][3]()else load_entry(items[sel])end end)
 bind('TAB','hubtab',function()if page=='gallery' then hub_focus=hub_focus>0 and 0 or 1;redraw()end end)
 bind('Ctrl+f','search',activate_search)
 mp.add_forced_key_binding('any_unicode','library_text',function(e)if hub.editing and e.key_text and (e.event=='press' or e.event=='down' or e.event=='repeat') then hub.insert(e.key_text) end end,{complex=true,repeatable=true})
 bind('Ctrl+v','paste',function()if hub.editing then hub.paste()else hub.edit();hub.paste()end end)
 bind('Ctrl+a','select',function()if hub.editing then hub.select_all=true;redraw()end end)
 bind('BS','bs',function()if hub.editing then if hub.select_all then hub.select_all=false;hub.change('') else hub.change((search:gsub('[\128-\191]*$',''):sub(1,-2))) end end end)
 bind('DEL','delete',function()if hub.editing and hub.select_all then hub.select_all=false;hub.change('')end end)
 bind('PGUP','pgup',function()move(-capacity)end);bind('PGDWN','pgdown',function()move(capacity)end)
 bind('ESC','esc',function()if hub.editing then hub.editing=false;hub.select_all=false;hub.change(hub.original or '');return end;if page=='saved-playlist' then go('playlists') elseif idle then if page~='gallery' then go('gallery') elseif mp.get_property_bool('fullscreen',false) then mp.set_property_bool('fullscreen',false) end else close() end end)
 redraw()
 if page=='storage' then hub.storage={};send('zplay_storage','hub-open') end
 if page=='downloads' then send('zplay_services','hub-open') end
end
local function resume()
 suspended=false
 if idle and not active and not dead then open('gallery') end
end
-- Keep the process and queue alive when the playback window is closed.
-- In persistent idle mode the native stop command does not save watch-later state.
-- Write it explicitly before stopping, while respecting the existing save preference.
local function close_video()
 if dead or closing_video then return end
 if mp.get_property_bool('idle-active',idle) then resume();return end
 closing_video=true;suspended=false
 track_position();if current then save() end
 if mp.get_property_bool('save-position-on-quit',true) then
  local saved,err=mp.commandv('write-watch-later-config')
  if not saved then mp.msg.warn('Could not save native playback position: '..tostring(err)) end
 end
 local ok,err=mp.commandv('stop','keep-playlist')
 if not ok then closing_video=false;mp.msg.warn('Could not close video: '..tostring(err));return end
end
local function close_window()
 if dead or closing_video then return end
 if mp.get_property_bool('idle-active',idle) then mp.commandv('quit') else close_video() end
end
mp.register_script_message('close-video',close_video)
mp.register_script_message('close-window',close_window)
mp.add_forced_key_binding('CLOSE_WIN','zplay_window_close',close_window)
mp.register_script_message('cycle-mode',cycle_repeat)
mp.register_script_message('gallery',function()open('gallery')end)
mp.register_script_message('online',function(prefill)local u=mp.get_property('path',''):gsub('^ytdl://','');if u:match('^https?://') and hub.query=='' then hub.query=u end;open('online');if prefill=='paste' then hub.edit();hub.paste();hub.submit()end end)
mp.register_script_message('storage',function()open('storage')end)
mp.register_script_message('downloads',function()open('downloads')end)
mp.register_script_message('downloads-state',function(raw)if active and page=='downloads' then local data=utils.parse_json(raw or '');if type(data)=='table' then hub.downloads=data;redraw()end end end)
mp.register_script_message('storage-state',function(raw)if page=='storage' and active then local data=utils.parse_json(raw or '');if type(data)=='table' then hub.storage=data;redraw()end end end)
mp.register_script_message('online-notice',function(msg)if active and page=='online' then hub.notice=msg or '';redraw()end end)
mp.register_script_message('playlist',function()if active and not idle and page=='playlist' then close() else open('playlist') end end)
mp.register_script_message('history',function()if active and not idle and page=='history' then close() else open('history') end end)
mp.register_script_message('chapters',function()
 if idle then chapter_error('Open a media file to manage chapters.');resume();return end
 if active and page=='chapters' then close() else open('chapters') end
end)
mp.register_script_message('add-chapter',function()
 if idle then chapter_error('Open a media file to add a chapter.');resume();return end
 add_chapter()
end)
mp.register_script_message('suspend',function()close(true)end)
mp.register_script_message('resume',resume)
mp.register_script_message('picker-done',function()
 local ret,was_catalog=picker_return,picker_catalog;picker_return=nil;picker_catalog=nil;suspended=false
 if ret and (idle or was_catalog) and not active and not dead then open(ret) else resume() end
end)
mp.register_script_message('saved-add-done',function(raw)
 picker_return=nil;picker_catalog=nil
 local paths=utils.parse_json(raw or '[]')
 if type(paths)=='table' then add_paths_to_saved(paths) end
 open('saved-playlist')
end)
mp.register_script_message('library-folder',function(kind,path)
 local ret=picker_return or kind;picker_return=nil;picker_catalog=nil
 if kind=='music' or kind=='video' or kind=='photos' then add_folder(kind,path or '');open(ret) else resume() end
end)
for _,p in ipairs({'music','video','movies','tv','photos','playlists','settings'}) do
 local target=p;mp.register_script_message(target,function()open(target)end)
end
mp.observe_property('idle-active','bool',function(_,v)
 idle=v==true
 if idle then
  if closing_video then closing_video=false;suspended=false;open('gallery')
  elseif not suspended then open('gallery') end
 else close();suspended=false end
end)
mp.observe_property('osd-dimensions','native',function()if active then redraw()end end)
mp.observe_property('loop-file','string',loop_changed)
mp.observe_property('loop-playlist','string',loop_changed)
mp.observe_property('playlist','native',function(_,list)
 sync_shuffle(list)
 if active and page=='playlist' then redraw() end
end)
mp.observe_property('chapter-list','native',function()if active then delete_armed=nil;redraw() end end)
mp.observe_property('chapter','number',function()if active and page=='chapters' then redraw() end end)
mp.register_event('start-file',function()
 chapter_session=nil;delete_armed=nil
 if chapter_busy and input_ok then input.terminate();chapter_busy=false end
 close();suspended=false
end)
mp.register_event('end-file',function()
 chapter_session=nil;delete_armed=nil
 if chapter_busy and input_ok then input.terminate();chapter_busy=false end
end)
mp.register_event('file-loaded',file_loaded)
mp.add_hook('on_unload',40,function()track_position();if current then save()end;current=nil end)
mp.add_periodic_timer(12,function()if current then track_position();save()end end)
refresh_library()
mp.register_event('shutdown',function()if scan_timer then scan_timer:kill();scan_timer=nil end;track_position();if current then save()end;dead=true;close();for _,p in ipairs(tempfiles) do os.remove(p)end end)
