-- MPV + mpv.net-inspired menu for ORIGINAL mpv, no mpv.net required.
-- Preserves all existing script-message names and Lua slider tools.
local mp = require 'mp'
local assdraw = require 'mp.assdraw'
local ui_type = dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local overlay = mp.create_osd_overlay('ass-events')
overlay.z = 3600

local visible, page, selected, scroll = false, 'main', 1, 1
local xy = {x=50,y=44,w=420,h=400,top=100,row=33,visible_rows=11}
local anchor_x,anchor_y=50,44
local choices = {}
local stack = {}
local hit = {}

local function row(title, action, extra) return {title=title, action=action, extra=extra} end
local function child(title, target) return row(title, 'page', target) end
local function cmd(title, str) return row(title, 'command', str) end
local function profile(title, name) return row(title, 'profile', name) end
local function pick(id, name) return row(name, 'track', id) end
local function safe(s) return tostring(s or ''):gsub('\\','\\\\'):gsub('{','\\{'):gsub('}','\\}') end
local function trim(s, n) s=tostring(s or ''); if #s > n then return s:sub(1,n-3)..'...' end return s end
local function clamp(a,low,high) return math.max(low, math.min(high,a)) end
local function getprop(n, fallback) return mp.get_property(n, fallback or '') or (fallback or '') end
local function status(label, value) return row(label..': '..tostring(value), 'info', label..': '..tostring(value)) end
local function mouse() local x,y=mp.get_mouse_pos(); return x or 80, y or 80 end
local function label_num(v, divisor)
 if not v then return nil end
 v=tonumber(v)
 if not v then return nil end
 return divisor and string.format('%.0f',v/divisor) or string.format('%.0f',v)
end
local function track_name(t)
 local prefix = ({video='V',audio='A',sub='S'})[t.type] or '?'
 local mark = t.selected and '[x] ' or '[ ] '
 local parts={}
 local lang = t.lang and t.lang ~= '' and t.lang or nil
 if lang then table.insert(parts, lang) end
 if t.codec and t.codec ~= '' then table.insert(parts, string.upper(t.codec)) end
 if t['demux-w'] and t['demux-h'] then table.insert(parts, tostring(t['demux-w'])..'x'..tostring(t['demux-h'])) end
 local fps=tonumber(t['demux-fps'] or t.fps)
 if fps and fps > 0 then table.insert(parts,string.format('%.3f FPS',fps)) end
 local bitrate=label_num(t['demux-bitrate'], 1000)
 if bitrate then table.insert(parts,bitrate..' kb/s') end
 local channel=t['demux-channel-count'] or t['audio-channels'] or t['demux-channel-layout']
 if channel then table.insert(parts,tostring(channel)..' ch') end
 local sr=label_num(t['demux-samplerate'],1000)
 if sr then table.insert(parts,sr..' kHz') end
 if t.title and t.title ~= '' then table.insert(parts,t.title) end
 return mark..prefix..': '..table.concat(parts,', ')
end
local function dynamic_tracks(kind)
 local a={}
 if kind=='video' then
   table.insert(a,status('Current video',getprop('video-codec','unknown')))
 elseif kind=='audio' then
   table.insert(a,status('Output',getprop('audio-out-params/hr-channels','unknown')))
 end
 if kind=='audio' or kind=='sub' or kind=='video' then
  if kind=='audio' then table.insert(a, pick('aid=no','[ ] Disable audio')) end
  if kind=='sub' then table.insert(a, pick('sid=no',(getprop('sid')=='no' and '[x] ' or '[ ] ')..'No subtitles')) end
  if kind=='video' then table.insert(a, pick('vid=no','[ ] Disable video')) end
  for _,t in ipairs(mp.get_property_native('track-list',{}) or {}) do
   if t.type==kind then table.insert(a, pick(({audio='aid',sub='sid',video='vid'})[kind]..'='..tostring(t.id),track_name(t))) end
  end
 elseif kind=='editions' then
  local edition=mp.get_property_number('edition',0) or 0
  for i,e in ipairs(mp.get_property_native('edition-list',{}) or {}) do
   local number=i-1
   table.insert(a,pick('edition='..number,(number==edition and '[x] ' or '[ ] ')..'E: '..(e.title or ('Edition '..number))))
  end
 end
 if #a==0 then table.insert(a,row('No tracks found','info','No applicable tracks in current file')) end
 return a
end

local function media_properties()
 local a={}
 local function field(label,value)
  if value==nil or value==false or value=='' then value='Not available' end
  local text=label..': '..tostring(value)
  a[#a+1]=row(text,'property-value',text)
 end
 if mp.get_property_bool('idle-active',false) or getprop('path','')=='' then
  field('Media','No media currently open')
  return a
 end
 local function positive(name)
  local value=mp.get_property_number(name,0)
  return value and value>0 and value or nil
 end
 local function kbps(name)
  local value=positive(name)
  return value and string.format('%.0f kb/s',value/1000) or nil
 end
 local duration=positive('duration')
 local size=positive('file-size')
 local width,height=positive('width'),positive('height')
 local fps=positive('container-fps')
 local sample=positive('audio-params/samplerate')
 local selected_video=fps
 if not selected_video then
  for _,track in ipairs(mp.get_property_native('track-list',{}) or {}) do
   if track.type=='video' and track.selected then
    selected_video=tonumber(track['demux-fps'])
    break
   end
  end
 end
 field('Title',getprop('media-title'))
 field('File name',getprop('filename'))
 field('Location',getprop('path'))
 field('Duration',duration and mp.format_time(duration))
 field('Size',size and string.format('%.2f MiB',size/1048576))
 field('Container',getprop('file-format'))
 field('Video codec',getprop('video-codec'))
 field('Resolution',width and height and string.format('%d x %d',width,height) or nil)
 field('Frame rate',selected_video and selected_video>0 and string.format('%.3f FPS',selected_video) or nil)
 field('Video bitrate',kbps('video-bitrate'))
 field('Audio codec',getprop('audio-codec-name',getprop('audio-codec')))
 field('Audio channels',getprop('audio-params/hr-channels'))
 field('Sample rate',sample and string.format('%g Hz',sample))
 field('Audio bitrate',kbps('audio-bitrate'))
 field('Chapters',mp.get_property_number('chapters',0))
 return a
end

-- ZPLAY_PLAYBACK_INLINE_SPEED_V1
local speed_drag=nil
local function speed_direction()
 local d=getprop('play-direction','forward')
 return (d=='backward' or d=='-') and 'backward' or 'forward'
end
local function inline_speed_value()
 if mp.get_property_bool('pause',false) then return 0 end
 local v=mp.get_property_number('speed',1) or 1
 return clamp(speed_direction()=='backward' and -v or v,-3,3)
end
local function speed_text(v)
 return string.format('%.2f',v):gsub('0+$',''):gsub('%.$','')..'x'
end
local function inline_speed_set(value)
 value=clamp(math.floor(value*10+.5)/10,-3,3)
 if math.abs(value-inline_speed_value())<.0001 then return end
 local function fail(t)mp.osd_message(t,3)end
 if math.abs(value)<.05 then
  if not mp.set_property_bool('pause',true) then fail('Could not pause playback.')end
  return
 end
 local want=value<0 and 'backward' or 'forward'
 local path=getprop('path','')
 if value<0 and (path=='' or path:match('^%a[%w+.-]*://') or not mp.get_property_bool('seekable',false)) then
  fail('Reverse unavailable: use a seekable local file.');return
 end
 local olddir=speed_direction();local oldspeed=mp.get_property_number('speed',1) or 1
 if olddir~=want and not mp.set_property('play-direction',want) then fail('Could not change playback direction.');return end
 if not mp.set_property_number('speed',math.abs(value)) then
  if olddir~=want then mp.set_property('play-direction',olddir)end
  fail('Could not change playback speed.');return
 end
 if not mp.set_property_bool('pause',false) then
  mp.set_property_number('speed',oldspeed)
  if olddir~=want then mp.set_property('play-direction',olddir)end
  fail('Could not resume playback.')
 end
end
local function inline_speed_draw(a,x,yy,width,rowh,scale)
 local bx,bw=x+width*.43,width*.37
 local cy=yy+rowh*.5;local speed=inline_speed_value()
 local fraction=(speed+3)/6
 local function rect(xx,y,w,h,color)
  if w<=0 or h<=0 then return end
  a:new_event();a:pos(xx,y);a:an(7)
  a:append('{\\bord0\\shad0\\1c&H'..color..'&}')
  a:draw_start();a:rect_cw(0,0,w,h);a:draw_stop()
 end
 rect(bx,cy,bw,math.max(1,1.2*scale),'766A62')
 rect(bx,cy,bw*fraction,math.max(1,1.2*scale),'D8B9D5')
 rect(bx+bw*fraction-1.5*scale,cy-4*scale,3*scale,9*scale,'D0D0D0')
 a:new_event();a:pos(x+width-18*scale,cy);a:an(6)
 a:append(ui_type.ass(1,math.min(24*scale,width*.16/3)))
 a:append(safe(speed_text(speed)))
 return bx,bw
end
local function inline_speed_at(bx,bw,mx)
 inline_speed_set(-3+6*clamp((mx-bx)/math.max(1,bw),0,1))
end
local function getitems(p)
 if p=='main' then return {
  child('Playback','playback'),row('Video','unified','video'),row('Audio','unified','audio'),
  child('Subtitle','subtitle'),child('Tools','tools')
 } end
 if p=='playback-tools' then return {
  {title='Main menu',icon='equalizer',action='page',extra='main'}
 } end
 if p=='properties' then return media_properties() end
 if p=='playback' then return {
  cmd('Play / Pause','cycle pause'),cmd('Restart from beginning','seek 0 absolute'),
  cmd('Stop playback','script-message-to media_library close-video'),cmd('Reload current video','playlist-play-index ${playlist-pos}'),
  row('Speed','speed-inline')
 } end
 if p=='chapters' then return {
  cmd('Open chapter manager','script-message-to media_library chapters'),
  cmd('Add chapter at current time','script-message-to media_library add-chapter'),
  cmd('Next chapter','add chapter 1'),cmd('Previous chapter','add chapter -1')
 } end
 if p=='pan' then return {
  cmd('Aspect: automatic','set video-aspect-override -1'),
  cmd('Aspect: 16:9','set video-aspect-override 16:9'),
  cmd('Aspect: 2.35:1','set video-aspect-override 2.35:1'),
  cmd('Aspect: 4:3','set video-aspect-override 4:3'),
  cmd('Zoom in','add video-zoom 0.1'),cmd('Zoom out','add video-zoom -0.1'),
  cmd('Reset zoom and pan','set video-zoom 0; set video-pan-x 0; set video-pan-y 0'),
  cmd('Pan left','add video-pan-x -0.05'),cmd('Pan right','add video-pan-x 0.05'),
  cmd('Pan up','add video-pan-y -0.05'),cmd('Pan down','add video-pan-y 0.05')
 } end
 if p=='video' then return {
  row('Picture sliders','sliders','basic'),row('Advanced picture sliders','sliders','advanced'),
  row('HDR / Shadow controls','sliders','hdr'),row('TrueTheater-style slider','sliders','theater'),
  row('Compare original / enhanced','compare'),child('Motion clarity / True Motion >','motion'),
  child('Picture presets >','profile'),child('Saved picture slots >','slots'),
  child('Pan & Scan / Aspect / Zoom >','pan'),
  child('Video track information >','videos'),row('Detailed video statistics','stats'),
  child('Video configuration >','settings')
 } end
 if p=='audio' then return {
  row('10-band audio equalizer','equalizer'),child('Audio tracks >','audios'),row('Dialogue enhancement slider','sliders','audio'),
  cmd('Mute / unmute','cycle mute'),cmd('Select audio output device','script-binding select/select-audio-device'),
  profile('Auto headphones / Bluetooth','Audio - Auto Headphones'),profile('Stereo PCM','Audio - Stereo'),
  profile('5.1 PCM','Audio - 5.1 PCM'),profile('7.1 PCM','Audio - 7.1 PCM'),
  profile('Dolby HDMI bitstream (AVR)','Audio - Dolby HDMI Bitstream'),
  cmd('Audio delay -0.1 s','add audio-delay -0.1'),cmd('Audio delay +0.1 s','add audio-delay 0.1')
 } end
 if p=='subtitle' then return {
  row('Load subtitle file...', 'picker','subtitle'),child('Subtitle tracks >','subs'),
  cmd('Show / hide subtitles','cycle sub-visibility'),
  cmd('Subtitles earlier by 0.1 s','add sub-delay -0.1'),cmd('Subtitles later by 0.1 s','add sub-delay 0.1'),
  cmd('Larger subtitles','add sub-scale 0.1'),cmd('Smaller subtitles','add sub-scale -0.1')
 } end
 if p=='track' then return {
  child('Video streams / codec / FPS >','videos'),child('Audio streams / language / channels >','audios'),
  child('Subtitle tracks >','subs'),child('Editions >','editions'),
  row('Full current-file info','stats')
 } end
 if p=='videos' then return dynamic_tracks('video') end
 if p=='audios' then return dynamic_tracks('audio') end
 if p=='subs' then return dynamic_tracks('sub') end
 if p=='editions' then return dynamic_tracks('editions') end
 if p=='volume' then return {
  status('Current volume', getprop('volume','100')),
  cmd('Volume +5','add volume 5'),cmd('Volume -5','add volume -5'),
  cmd('Volume 25%','set volume 25'),cmd('Volume 50%','set volume 50'),
  cmd('Volume 75%','set volume 75'),cmd('Volume 100%','set volume 100'),cmd('Mute','cycle mute')
 } end
 if p=='view' then return {
  row('Playback statistics','stats'),row('Currently playing path','info',getprop('path','Not playing')),cmd('Toggle fullscreen','cycle fullscreen'),
  cmd('Always-on-top on/off','cycle ontop'),
  row('Show ModernZ bar','modernz','always'),row('Auto-hide ModernZ bar','modernz','auto'),
  cmd('Fullscreen / window','cycle fullscreen')
 } end
 if p=='window' then return {
  cmd('Fullscreen / window','cycle fullscreen'),cmd('Stay on top','cycle ontop'),
  cmd('Maximize / restore','cycle window-maximized'),
  cmd('Borders on/off','cycle border'),
  cmd('Display size (original)','set video-zoom 0'),
 } end
 if p=='profile' then return {
  profile('Bright','Picture - Bright'),profile('Balanced','Picture - Balanced'),
  profile('Sharp Cinema','Picture - Sharp Cinema'),
  profile('Suggested picture settings','Picture - Suggested Adjustments'),
  child('Surround audio profiles >','audio'),
  child('Saved picture slots >','slots')
 } end
 if p=='power' then return {
  row('GPU ON','power','gpu-on'),
  row('GPU OFF','power','gpu-off'),
  row('Battery Saver - GPU shaders OFF','power','battery'),
  row('CPU Decode - video decoder OFF','power','cpu'),
  row('Restore previous quality','power','restore'),
  row('Show decoder / GPU status','power','status'),
  status('HW decode setting',getprop('hwdec','unknown')),
  status('Active decoder',getprop('hwdec-current','unavailable')),
  status('Video renderer',getprop('current-vo','unknown'))
 } end
 if p=='motion' then return {
  child('Battery / CPU decoder options >','power'),
  profile('Smooth Playback (recommended)', 'Performance - Smooth Playback'),
  profile('Minimum Load (lowest picture quality)', 'Performance - Minimum Load Test'),
  profile('Restore Cinema HQ', 'Performance - Restore Cinema HQ'),
  profile('Clear Action (no blending)','Motion - Clear Action'),
  cmd('Action Detail (deblur approximation)','script-message-to action_detail toggle'),
  profile('True Motion / Smooth Cinema (frame blending)','Motion - Smooth Cinema'),
  status('Interpolation',getprop('interpolation','?')),
  status('Video sync',getprop('video-sync','?'))
 } end
 if p=='slots' then return {
  row('Save picture slot 1','save','1'),row('Load picture slot 1','load','1'),
  row('Save picture slot 2','save','2'),row('Load picture slot 2','load','2'),
  row('Save picture slot 3','save','3'),row('Load picture slot 3','load','3'),
  row('Back','back')
 } end
 if p=='settings' then return {
  row('Graphical Config Editor (MPV-compatible)','editor'),
  row('Current input shortcuts','shortcuts'),
  row('Show engine properties','all-properties'),
  row('Show current video and audio settings','stats'),
  row('Open advanced ZPLAY sliders','sliders','advanced')
 } end
 if p=='tools' then return {
  child('Properties','properties'),row('Playlist','playlist'),
  row('Config Editor','editor'),row('Load subtitle file...', 'picker','subtitle'),
  child('Window  >','window'),child('Power / Battery  >','power'),child('Help  >','help'),
  cmd('PC / TV Mode','script-message-to zplay_mode open'),cmd('Exit ZPLAY','quit'),
  row('Detailed track information','page','track'),
  cmd('Screenshot (with subtitles)','screenshot'),cmd('Screenshot clean (no subtitles)','screenshot video'),
  row('Active settings and shaders','shader-status'),
  row('Menu','main-menu')
 } end
 if p=='help' then return {
  row('Keyboard shortcuts and controls','shortcuts'),
  row('ZPLAY engine statistics','stats'),
  row('About ZPLAY','info','ZPLAY standalone media player; based on the open-source MPV engine.')
 } end
 return {row('Back', 'back')}
end

-- Vector icons keep the original gray icon color without requiring any
-- Windows symbol font, third-party glyph pack, or text labels.
local function overflow_icon(a,kind,cx,cy,size)
 local k=size/24
 local function point(x,y)return cx+(x-12)*k,cy+(y-12)*k end
 local function poly(points)
  a:move_to(point(points[1][1],points[1][2]))
  for i=2,#points do a:line_to(point(points[i][1],points[i][2])) end
  a:line_to(point(points[1][1],points[1][2]))
 end
 local function line(x1,y1,x2,y2,width)
  local dx,dy=x2-x1,y2-y1
  local len=math.sqrt(dx*dx+dy*dy)
  if len==0 then return end
  local nx,ny=-dy/len*(width or 1.7)/2,dx/len*(width or 1.7)/2
  poly({{x1+nx,y1+ny},{x2+nx,y2+ny},{x2-nx,y2-ny},{x1-nx,y1-ny}})
 end
 local function arc(x,y,r,first,last,n)
  local px,py
  for i=0,n do
   local theta=math.rad(first+(last-first)*i/n)
   local xx,yy=x+r*math.cos(theta),y+r*math.sin(theta)
   if px then line(px,py,xx,yy) end
   px,py=xx,yy
  end
 end
 a:new_event();a:pos(0,0);a:an(7)
 a:append('{\\bord0\\shad0\\1c&HD0D0D0&\\1a&H00&}')
 a:draw_start()
 if kind=='playlist' then
  -- Match the gallery's play-queue symbol: triangle and list strokes.
  poly({{2,4},{8,8},{2,12}})
  line(10,8,22,8)
  line(2,15,22,15)
  line(2,20,22,20)
 elseif kind=='info' then
  arc(12,12,9.4,0,360,28)
  line(12,10.2,12,16.8,1.9)
  poly({{11,6.7},{13,6.7},{13,8.7},{11,8.7}})
 elseif kind=='equalizer' then
  for _,v in ipairs({{5,9},{12,16},{19,7}}) do
   local yy,knob=v[1],v[2]
   line(2.9,yy,knob-1.3,yy)
   line(knob+1.3,yy,21.1,yy)
   line(knob,yy-3,knob,yy+3,2.2)
  end
 elseif kind=='speed' then
  arc(12,15,9,180,360,18)
  line(3,15,3,17);line(21,15,21,17)
  line(12,6,12,8.2);line(6.1,9,7.5,10.4);line(17.9,9,16.5,10.4)
  line(12,15,17.1,9.7,2)
  arc(12,15,1.1,0,360,10)
 elseif kind=='link' then
  line(11,5,15,2);line(15,2,19,2);line(19,2,22,5);line(22,5,22,9);line(22,9,17,14)
  line(13,19,9,22);line(9,22,5,22);line(5,22,2,19);line(2,19,2,15);line(2,15,7,10)
  line(8,16,16,8)
 elseif kind=='speaker' then
  poly({{2,9},{6,9},{12,4},{12,20},{6,15},{2,15}})
  if mp.get_property_bool('mute',false) then
   line(16,8,22,16);line(22,8,16,16)
  else
   line(15,8,17,10);line(17,10,17,14);line(17,14,15,16)
   line(18,4,21,7);line(21,7,22,10);line(22,10,22,14)
   line(22,14,21,17);line(21,17,18,20)
  end
 end
 a:draw_stop()
end

-- Dedicated compact overflow: icon-only rows, no heading or footer.
-- Other menu pages (especially actual media Properties) are untouched.
local function draw_overflow(w,h)
 local rows=#choices
 local scale=math.min(clamp(h/850,0.77,1.48),(h-16)/(42*rows+10),(w-16)/52)
 if scale<=0 then return end
 local rowh=math.max(1,math.floor(42*scale))
 local padding=math.max(1,math.floor(5*scale))
 local width=math.min(math.floor(52*scale),w-16)
 local height=rows*rowh+2*padding
 local x=clamp(anchor_x-width/2,8,math.max(8,w-width-8))
 local y=clamp(anchor_y-height-8>=8 and anchor_y-height-8 or anchor_y+8,8,math.max(8,h-height-8))
 xy={x=x,y=y,w=width,h=height,scale=scale,row=rowh,top=y+padding,visible_rows=rows}
 scroll=1
 local a=assdraw.ass_new();hit={}
 a:new_event();a:pos(x,y);a:an(7)
 a:append('{\\bord1\\3c&H443728&\\1c&H23170B&\\1a&H00&\\3a&H00&}')
 a:draw_start();a:round_rect_cw(0,0,width,height,12*scale);a:draw_stop()
 for idx,it in ipairs(choices) do
  local yy=xy.top+(idx-1)*rowh
  hit[#hit+1]={index=idx,y0=yy,y1=yy+rowh}
  if idx==selected then
   a:new_event();a:pos(x+8*scale,yy);a:an(7)
   a:append('{\\bord0\\1c&H3C3C3C&}')
   a:draw_start();a:round_rect_cw(0,0,width-16*scale,rowh,4*scale);a:draw_stop()
  end
  local icon_size=math.min(28,rowh-6*scale)
  overflow_icon(a,it.icon,x+width/2,yy+rowh/2,icon_size)
 end
 overlay.res_x,overlay.res_y=w,h;overlay.data=a.text;overlay:update()
end

local function redraw()
 if not visible then return end
 if page~='playback' then speed_drag=nil end
 choices=getitems(page)
 if selected > #choices then selected=#choices end
 if selected < 1 then selected=1 end
 local w,h=mp.get_osd_size();w=math.max(1,w or 1280);h=math.max(1,h or 720)
 if page=='playback-tools' then draw_overflow(w,h);return end
 local scale=clamp(h/850,0.77,1.48)
 local rowh=math.floor(33*scale)
 local width=math.min(math.floor(540*scale),w-16)
 local rows=math.max(3, math.floor((h-110*scale)/rowh))
 rows=math.min(rows,13,#choices)
 if selected<scroll then scroll=selected end
 if selected>scroll+rows-1 then scroll=selected-rows+1 end
 scroll=clamp(scroll,1,math.max(1,#choices-rows+1))
 local height=math.floor((#choices>rows and 88 or 64)*scale)+rowh*rows
 local x=clamp(page=='playback-tools' and anchor_x or xy.x,8,math.max(8,w-width-8))
 local menu_y=xy.y
 if page=='playback-tools' then
  menu_y=anchor_y-height-8>=8 and anchor_y-height-8 or anchor_y+8
 end
 local y=clamp(menu_y,8,math.max(8,h-height-8))
 xy={x=x,y=y,w=width,h=height,scale=scale,row=rowh,top=y+math.floor(52*scale),visible_rows=rows}
 local a=assdraw.ass_new();hit={}
 a:new_event();a:pos(x,y);a:an(7)
 a:append('{\\bord1\\3c&H443728&\\1c&H23170B&\\1a&H00&\\3a&H00&}')
 a:draw_start();a:round_rect_cw(0,0,width,height,12*scale);a:draw_stop()
 a:new_event();a:an(7);a:pos(x+18*scale,y+12*scale)
 local names={['playback-tools']='Playback tools',properties='Properties',main='Main Menu',video='Video',motion='Motion Clarity / True Motion',pan='Pan & Scan',profile='Picture Profiles',slots='Saved Picture Slots'}
 local heading=names[page] or page:sub(1,1):upper()..page:sub(2)
 a:append(ui_type.ass(1,math.min((width-36*scale)/math.max(1,#heading*0.45),40*scale/0.90)))
 a:append(safe(heading))
 for j=1,rows do
  local idx=scroll+j-1
  local it=choices[idx]
  local yy=xy.top+(j-1)*rowh
  hit[#hit+1]={index=idx,y0=yy,y1=yy+rowh}
  if idx==selected then
   a:new_event();a:pos(x+8*scale, yy);a:an(7)
   a:append('{\\bord0\\1c&H3C3C3C&}')
   a:draw_start();a:round_rect_cw(0,0,width-16*scale,rowh,4*scale);a:draw_stop()
  end
  a:new_event();a:pos(x+20*scale, yy+6*scale);a:an(7)
  local text=trim(it.title,78)
  local hintwidth=it.action=='speed-inline' and width*.57 or (it.shortcut and math.min(width*0.46,150*scale) or 0)
  local size=math.min(ui_type.px,(width-40*scale-hintwidth)/math.max(1,#text*0.40),(rowh-6*scale-1)/0.80)
  a:append(ui_type.ass(1,(size)))
  a:append(safe(text))
  if it.action=='speed-inline' then
   local bx,bw=inline_speed_draw(a,x,yy,width,rowh,scale)
   hit[#hit].bx=bx;hit[#hit].bw=bw
  end
  if it.shortcut then
   a:new_event();a:pos(x+width-20*scale,yy+6*scale);a:an(9)
   local hintsize=math.min(size,22,(hintwidth-8*scale)/math.max(1,#it.shortcut*0.52))
  a:append(ui_type.ass(1,(hintsize)))
   a:append(safe(it.shortcut))
  end
 end
 if #choices>rows then
  a:new_event();a:pos(x+width-18*scale,y+height-27*scale);a:an(9)
  a:append(ui_type.ass(1,math.min(28,26*scale/0.83)))
  a:append(tostring(scroll)..'-'..tostring(scroll+rows-1)..'/'..tostring(#choices))
 end
 overlay.res_x,overlay.res_y=w,h;overlay.data=a.text;overlay:update()
end

local forced_keys={'cm2_up','cm2_down','cm2_enter','cm2_esc','cm2_bs','cm2_left','cm2_right','cm2_click','cm2_move','cm2_wu','cm2_wd'}
local function close(no_resume)
 if not visible then return end
 visible=false;speed_drag=nil
 for _,k in ipairs(forced_keys) do mp.remove_key_binding(k) end
 overlay.data='';overlay:update()
 if not no_resume then mp.commandv('script-message-to','media_library','resume') end
end
local function back()
 if page=='main' or (#stack==0 and (page=='playback-tools' or page=='properties')) then close() else local previous=table.remove(stack);page=previous and previous.page or 'main';selected=previous and previous.selected or 1;scroll=previous and previous.scroll or 1;redraw() end
end
local function activate(it)
 if not it then return end
 if it.action=='speed-inline' then inline_speed_set(inline_speed_value()+.1);redraw();return end
 if it.action=='page' then stack[#stack+1]={page=page,selected=selected,scroll=scroll};page=it.extra;selected=1;scroll=1;redraw();return end
 if it.action=='main-menu' then page='main';selected=1;scroll=1;stack={};redraw();return end
 if it.action=='back' then back();return end
 if it.action=='property-value' then mp.osd_message(tostring(it.extra),7);return end
 close(true)
 if it.action=='command' then
  local ok,err=pcall(mp.command,it.extra)
  if not ok then mp.osd_message('Command error: '..tostring(err),4) end
 elseif it.action=='track' then
  local property,value=tostring(it.extra):match('^(%w+)=(.+)$')
  if property and value then
   local ok,err=pcall(mp.set_property,property,value)
   if not ok then mp.osd_message('Track selection error: '..tostring(err),3) end
  end
 elseif it.action=='profile' then
  mp.commandv('script-message-to','cinema_controls','cinema-ensure-enhanced')
  if it.extra=='Motion - Smooth Cinema' and getprop('audio-spdif','')~='' then mp.osd_message('True Motion requires decoded PCM audio, not Dolby bitstream.',4);return end
  local ok,err=pcall(mp.commandv,'apply-profile',it.extra)
  mp.osd_message(ok and ('Applied: '..it.title) or ('Profile error: '..tostring(err)),3)
 elseif it.action=='power' then
  mp.commandv('script-message-to','power_modes',it.extra)
 elseif it.action=='unified' or it.action=='sliders' then
  mp.commandv('script-message-to','zplay_panels',it.extra=='audio' and 'audio' or 'video')
 elseif it.action=='editor' then
  mp.commandv('script-message-to','mpv_style_editor','open')
 elseif it.action=='shortcuts' then
  mp.commandv('script-message-to','mpv_style_editor','shortcuts')
 elseif it.action=='picker' then
  mp.commandv('script-message-to',it.extra=='subtitle' and 'subtitle_picker' or 'media_picker','open')
 elseif it.action=='compare' then
  mp.commandv('script-message-to','cinema_controls','cinema-compare')
 elseif it.action=='save' or it.action=='load' then
  mp.commandv('script-message-to','cinema_controls',it.action=='save' and 'cinema-save' or 'cinema-load',it.extra)
 elseif it.action=='playlist' then
  mp.commandv('script-message-to','media_library','playlist')
 elseif it.action=='equalizer' then
  mp.commandv('script-message-to','zplay_panels','audio')
 elseif it.action=='speed-slider' then
  mp.commandv('script-message-to','playback_speed','open')
 elseif it.action=='online' then
  mp.commandv('script-message-to','online_video','open')
 elseif it.action=='volume-slider' then
  mp.commandv('script-message-to','playback_speed','open-volume')
 elseif it.action=='stats' then
  mp.commandv('script-binding','stats/display-page-5-toggle')
 elseif it.action=='all-properties' then
  mp.commandv('script-binding','select/show-properties')
 elseif it.action=='modernz' then
  mp.commandv('script-message-to','modernz','osc-visibility',it.extra)
 elseif it.action=='shader-status' then
  mp.osd_message('Shaders: '..getprop('glsl-shaders','none')..'\nShader parameters: '..getprop('glsl-shader-opts','none'),10)
 elseif it.action=='info' then
  mp.osd_message(tostring(it.extra),7)
 end
 if mp.get_property_bool('idle-active',false) and (it.action=='command' or it.action=='profile' or it.action=='info' or it.action=='power' or it.action=='shader-status') then
  mp.commandv('script-message-to','media_library','resume')
 end
end
local function click_index()
 local x,y=mouse()
 if x<xy.x or x>xy.x+xy.w then return nil end
 for _,h in ipairs(hit) do if y>=h.y0 and y<h.y1 then return h.index end end
 return nil
end
local function open(initial_page)
 if visible then return end
 mp.commandv('script-message-to','media_library','suspend')
 mp.commandv('script-message-to','audio_equalizer','close-no-resume')
 mp.commandv('script-message','hide-picture-sliders')
 mp.commandv('script-message-to','playback_speed','close')
 mp.commandv('script-message-to','mpv_style_editor','close')
 visible=true;page=initial_page or 'main';selected=1;scroll=1;stack={}
 xy.x,xy.y=mouse();anchor_x,anchor_y=xy.x,xy.y
 mp.add_forced_key_binding('UP','cm2_up',function()selected=selected>1 and selected-1 or #choices;redraw()end,{repeatable=true})
 mp.add_forced_key_binding('DOWN','cm2_down',function()selected=selected<#choices and selected+1 or 1;redraw()end,{repeatable=true})
 mp.add_forced_key_binding('ENTER','cm2_enter',function()activate(choices[selected])end)
 mp.add_forced_key_binding('RIGHT','cm2_right',function()activate(choices[selected])end)
 mp.add_forced_key_binding('ESC','cm2_esc',close)
 mp.add_forced_key_binding('BS','cm2_bs',back)
 mp.add_forced_key_binding('LEFT','cm2_left',function()
  local it=choices[selected]
  if it and it.action=='speed-inline' then inline_speed_set(inline_speed_value()-.1);redraw() else back() end
 end,{repeatable=true})
 mp.add_forced_key_binding('MBTN_LEFT','cm2_click',function(e)
  local event=e and e.event or 'press'
  if event=='up' then speed_drag=nil;return end
  if event~='down' and event~='press' then return end
  local i=click_index()
  if not i then close();return end
  selected=i
  if choices[i].action=='speed-inline' then
   local mx=mouse()
   for _,b in ipairs(hit)do
    if b.index==i and b.bx then
     if mx>=b.bx-8*(xy.scale or 1) and mx<=b.bx+b.bw+8*(xy.scale or 1) then
      if event=='down' then speed_drag={bx=b.bx,bw=b.bw} end
      inline_speed_at(b.bx,b.bw,mx)
     end
     break
    end
   end
   redraw();return
  end
  activate(choices[i])
 end,{complex=true})
 mp.add_forced_key_binding('MOUSE_MOVE','cm2_move',function()
  if speed_drag and page=='playback' then
   local mx=mouse();inline_speed_at(speed_drag.bx,speed_drag.bw,mx);redraw();return
  end
  local i=click_index();if i and i~=selected then selected=i;redraw() end
 end)
 mp.add_forced_key_binding('WHEEL_UP','cm2_wu',function()selected=math.max(1,selected-1);redraw()end)
 mp.add_forced_key_binding('WHEEL_DOWN','cm2_wd',function()selected=math.min(#choices,selected+1);redraw()end)
 redraw()
end
local function toggle_main_menu()
 if visible then close() else open() end
end
mp.register_script_message('toggle',toggle_main_menu)
-- Default shortcuts only: user input.conf bindings retain priority.
mp.add_key_binding('MBTN_RIGHT','zplay_main_menu_mouse',toggle_main_menu)
mp.add_key_binding('Ctrl+m','zplay_main_menu_keyboard',toggle_main_menu)
mp.register_script_message('open',function()open()end)
mp.register_script_message('close',close)
mp.register_script_message('close-no-resume',function()close(true)end)
mp.register_event('shutdown',function()close(true)end)

mp.register_script_message('open-playback-tools', function()
 if visible and page=='main' then close();return end
 if visible then close(true) end
 open()
end)
mp.register_script_message('toggle-properties', function()
 if visible and page=='properties' then close();return end
 if visible then close(true) end
 open('properties')
end)
mp.register_script_message('open-track', function() if visible then close(true) end; open(); page='track'; selected=1; scroll=1; redraw() end)
mp.register_script_message('open-profile', function() if visible then close(true) end; mp.commandv('script-message-to','zplay_panels','video') end)

mp.register_script_message('true-motion',function()
 if getprop('audio-spdif','')~='' then mp.osd_message('True Motion requires decoded PCM audio, not Dolby bitstream.',4);return end
 mp.commandv('apply-profile','Motion - Smooth Cinema')
 mp.osd_message('True Motion / Smooth Cinema: temporal blending enabled',3)
end)
