-- Original MPV graphic equalizer, using a single named FFmpeg filter.
-- Does not replace dialogue enhancement or other user audio filters.
local mp=require 'mp'
local assdraw=require 'mp.assdraw'
local ui_type = dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local overlay=mp.create_osd_overlay('ass-events')
overlay.z=4200
local freq={31,63,125,250,500,1000,2000,4000,8000,16000}
local names={'31','63','125','250','500','1k','2k','4k','8k','16k'}
local presets={
 {'Flat',{0,0,0,0,0,0,0,0,0,0}},
 {'Bass boost',{5,6,5,3,1,0,0,0,0,0}},
 {'Treble boost',{0,0,0,0,0,1,2,4,5,5}},
 {'Headphones',{2,3,1,0,-1,0,2,2,1,0}},
 {'Laptop',{-3,-2,0,2,2,1,1,2,1,0}},
 {'Portable speakers',{-2,1,3,2,0,0,1,2,1,0}},
 {'Home stereo',{3,3,1,0,-1,0,1,2,2,1}},
 {'TV',{-3,-2,0,1,3,4,3,1,0,-1}},
 {'Car',{3,3,1,-1,-1,0,2,2,1,0}},
 {'Custom',nil},
}
local gains={0,0,0,0,0,0,0,0,0,0}
local custom={0,0,0,0,0,0,0,0,0,0}
local preset,selected,enabled,visible,drag=1,1,false,false,nil
local last_spec,status
local geo={}
local function copy(a)local b={} for i,v in ipairs(a) do b[i]=v end return b end
local function clamp(a,l,h)return math.max(l,math.min(h,a))end
local function own_filter()
 for _,f in ipairs(mp.get_property_native('af',{}) or {}) do
  if f.label=='modernz_eq' or f.label=='@modernz_eq' then return true end
 end
 return false
end
local function command(...)
 local ok,result,err=pcall(mp.commandv,...)
 return ok and result~=nil and result~=false, ok and err or result
end
local function apply()
 status=nil
 if not enabled then
  if own_filter() then local ok,err=command('af','remove','@modernz_eq');if not ok then status='Could not remove equalizer: '..tostring(err);return false end end
  last_spec=nil;return true
 end
 if mp.get_property('audio-spdif','')~='' then
  status='Equalizer needs decoded PCM audio; select a PCM audio profile.'
  return false
 end
 local sr=mp.get_property_number('audio-params/samplerate',48000) or 48000
 local filters,maxboost={},0
 for i,g in ipairs(gains) do
  if g~=0 and freq[i]<sr/2 then
   filters[#filters+1]=string.format('equalizer=f=%d:t=o:w=1:g=%d',freq[i],g)
   if g>0 then maxboost=maxboost+g end
  end
 end
 -- Reserve headroom for boosting; do not change the player volume property.
 if maxboost>0 then table.insert(filters,1,string.format('volume=-%ddB',math.min(24,maxboost))) end
 if #filters==0 then
  if own_filter() then local ok,err=command('af','remove','@modernz_eq');if not ok then status='Could not remove previous equalizer: '..tostring(err);return false end end
  last_spec=nil;return true
 end
 local spec='@modernz_eq:lavfi=['..table.concat(filters,',')..']'
 if spec==last_spec and own_filter() then return true end
 local old=last_spec
 if own_filter() then local ok,err=command('af','remove','@modernz_eq');if not ok then status='Could not replace equalizer: '..tostring(err);return false end end
 local ok,err=command('af','add',spec)
 if not ok then
  if old then command('af','add',old) end
  status='Equalizer filter unavailable: '..tostring(err)
  return false
 end
 last_spec=spec;return true
end
local function render()
 if not visible then return end
 local w,h=mp.get_osd_size()
 if not w or w<100 or h<100 then return end
 local sc=math.min(w/760,h/460,1.5)
 local W,H=w/sc,h/sc
 local pw,ph=720,400
 local x,y=(W-pw)/2,(H-ph)/2
 geo={sc=sc,x=x,y=y,w=pw,h=ph,top=y+116,bottom=y+305,first=x+112,step=60}
 local a=assdraw.ass_new()
 local function rect(x1,y1,x2,y2,color,r,alpha)
  a:new_event();a:an(7);a:pos(x1,y1);a:append('{\\bord0\\shad0\\1c&H'..color..'&'..(alpha and ('\\1a&H'..alpha..'&') or '')..'}');a:draw_start()
  if r and r>0 then a:round_rect_cw(0,0,x2-x1,y2-y1,r) else a:rect_cw(0,0,x2-x1,y2-y1) end
  a:draw_stop()
 end
 local function txt(xx,yy,t,size,align,color,cap)
  a:new_event();a:an(align or 4);a:pos(xx,yy)
  -- The two preset navigation glyphs are controls, not interface wording.
  if t=='‹' or t=='›' then
   a:append('{\\fnMontserrat Thin\\fs'..size..'\\b100\\bord0.25\\3c&HD0D0D0&\\shad0\\1c&HD0D0D0&}')
  else
   a:append(ui_type.ass(sc,math.min(math.max(size,ui_type.px),cap or math.huge),color))
  end
  a:append(mp.command_native({'escape-ass',t}) or t)
 end
 rect(x,y,x+pw,y+ph,'24242A',11,'4D')
 rect(x+20,y+20,x+25,y+45,'008CFB',2)
 txt(x+36,y+33,'Audio equalizer',26)
 rect(x+pw-116,y+15,x+pw-20,y+52,enabled and '24482A' or '2E2E34',7)
 txt(x+pw-68,y+34,enabled and 'ON' or 'OFF',18,5)
 rect(x+26,y+64,x+70,y+100,'2E2E34',6);txt(x+48,y+82,'‹',24,5)
 rect(x+74,y+64,x+320,y+100,'35313B',6);txt(x+197,y+82,presets[preset][1],19,5)
 rect(x+324,y+64,x+368,y+100,'2E2E34',6);txt(x+346,y+82,'›',24,5)
 txt(x+pw-22,y+82,'±12 dB / 10 bands',15,6,'D0D0D0')
 local ty,by=geo.top,geo.bottom
 for _,g in ipairs({12,6,0,-6,-12}) do
  local yy=ty+(12-g)/24*(by-ty)
  txt(x+79,yy,string.format('%+d',g),14,6)
  rect(x+92,yy,x+676,yy+1,g==0 and '59616B' or '35313B')
 end
 for i,g in ipairs(gains) do
  local cx=geo.first+(i-1)*geo.step
  local cy=ty+(12-g)/24*(by-ty)
  rect(cx-2,ty,cx+2,by,'4F7594',2)
  local mid=(ty+by)/2
  rect(cx-2,math.min(cy,mid),cx+2,math.max(cy,mid)+0.1,'008CFB',2)
  rect(cx-8,cy-7,cx+8,cy+7,i==selected and '008CFB' or 'D0D0D0',5)
  -- The two rows sit 19 virtual units apart; nominal font height is
  -- greater than ink height. Keep them separated at every scale.
  local band_cap=19/0.80
  txt(cx,by+17,names[i],15,5,nil,band_cap)
  txt(cx,by+36,string.format('%+d',g),14,5,i==selected and '008CFB' or 'D0D0D0',band_cap)
 end
 -- Keep the normal footer blank; show only genuine audio-filter errors.
 if status then txt(x+24,y+372,status:sub(1,57),13,4,nil,math.min(32,672/(math.max(1,#status:sub(1,57))*0.47))) end
 overlay.res_x,overlay.res_y=math.floor(W),math.floor(H);overlay.data=a.text;overlay:update()
end
local function change(i,v)
 selected=i;gains[i]=clamp(math.floor(v+0.5),-12,12);custom=copy(gains);preset=#presets
end
local function choose(delta)
 preset=((preset-1+delta)%#presets)+1
 gains=copy(presets[preset][2] or custom)
 apply();render()
end
local function toggle()
 enabled=not enabled
 if not apply() then enabled=not enabled end
 render()
end
local keys={'eq_click','eq_move','eq_left','eq_right','eq_up','eq_down','eq_tab','eq_esc'}
local function close(no_resume)
 if not visible then return end
 if drag then drag=nil;apply() end
 visible=false
 for _,k in ipairs(keys) do mp.remove_key_binding(k) end
 overlay.data='';overlay:update()
 if not no_resume then mp.commandv('script-message-to','media_library','resume') end
end
local function mouse()
 local x,y=mp.get_mouse_pos()
 if x==nil or y==nil or not geo.sc then return nil,nil end
 return x/geo.sc,y/geo.sc
end
local function adjust_mouse()
 if not drag then return end
 local _,y=mouse()
 if y==nil then return end
 local v=clamp(math.floor(12-(y-geo.top)/(geo.bottom-geo.top)*24+0.5),-12,12)
 -- Avoid rebuilding the same overlay when multiple pointer events map
 -- to an identical 1 dB value. Initial custom selection still works.
 if gains[drag]==v and selected==drag and preset==#presets then return end
 change(drag,v);render()
end
local function click(ev)
 if ev.event=='up' then if drag then adjust_mouse();drag=nil;apply();render() end;return end
 if ev.event~='down' and ev.event~='press' then return end
 local x,y=mouse()
 if not geo.x or x==nil or y==nil then return end
 local px,py=x-geo.x,y-geo.y
 -- A touch/mouse press on the video outside the panel dismisses it.
 -- A slider drag is committed on release, not dismissed by movement.
 if px<0 or px>geo.w or py<0 or py>geo.h then close();return end
 if py>=15 and py<=52 and px>=geo.w-116 and px<=geo.w-20 then toggle()
 elseif py>=64 and py<=100 and px>=26 and px<=368 then choose(px<=70 and -1 or 1)
 elseif py>=108 and py<=314 then
  local i=math.floor((x-geo.first)/geo.step+0.5)+1
  if i>=1 and i<=10 and math.abs(x-(geo.first+(i-1)*geo.step))<=26 then
   drag=i;adjust_mouse()
   if ev.event=='press' then drag=nil;apply();render() end
  end
 end
end
local function open()
 if visible then return end
 mp.commandv('script-message-to','media_library','suspend')
 mp.commandv('script-message-to','cinema_menu','close-no-resume')
 mp.commandv('script-message','hide-picture-sliders')
 mp.commandv('script-message-to','playback_speed','close')
 mp.commandv('script-message-to','mpv_style_editor','close')
 mp.commandv('script-message-to','modernz','osc-hide')
 visible=true
 mp.add_forced_key_binding('MBTN_LEFT','eq_click',click,{complex=true})
 mp.add_forced_key_binding('MOUSE_MOVE','eq_move',adjust_mouse)
 mp.add_forced_key_binding('LEFT','eq_left',function()choose(-1)end)
 mp.add_forced_key_binding('RIGHT','eq_right',function()choose(1)end)
 mp.add_forced_key_binding('UP','eq_up',function()change(selected,gains[selected]+1);apply();render()end,{repeatable=true})
 mp.add_forced_key_binding('DOWN','eq_down',function()change(selected,gains[selected]-1);apply();render()end,{repeatable=true})
 mp.add_forced_key_binding('TAB','eq_tab',function()selected=selected%10+1;render()end)
 mp.add_forced_key_binding('ESC','eq_esc',close)
 render()
end
mp.register_script_message('open',open)
mp.register_script_message('toggle',function()if visible then close() else open() end end)
mp.register_script_message('close-no-resume',function()close(true)end)
mp.observe_property('osd-dimensions','native',render)
mp.register_event('file-loaded',function()if enabled then apply();render()end end)
mp.register_event('shutdown',function()close(true)end)

-- Unified panel bridge: keep existing filter and headroom implementation.
local function publish_bands()
 for i,g in ipairs(gains) do mp.set_property_number('user-data/zplay/eq/'..i,g) end
end
mp.register_script_message('set-band',function(i,v)
 i=tonumber(i);v=tonumber(v);if not i or i%1~=0 or i<1 or i>10 or not v then return end
 if mp.get_property('audio-spdif','')~='' then mp.osd_message('Equalizer requires PCM audio',3);return end
 local old=copy(gains);local was=enabled;change(i,v);enabled=true
 if not apply() then gains=old;enabled=was;apply();mp.osd_message(status or 'Equalizer unavailable',3)end
 publish_bands()
end)
mp.register_script_message('reset-bands',function()
 gains={0,0,0,0,0,0,0,0,0,0};custom=copy(gains);preset=1;enabled=false;apply();publish_bands()
end)
publish_bands()
