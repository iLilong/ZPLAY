-- MPV ModernZ multi-page cinema picture sliders.
-- Pages: basic, advanced, hdr, theater, audio. C opens basic; TAB cycles.
local mp=require 'mp'
local assdraw=require 'mp.assdraw'
local ui_type = dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local names={'basic','advanced','hdr','theater','audio'}
local titles={basic='PICTURE',advanced='ADVANCED PICTURE',hdr='HDR / SHADOWS',theater='THEATER',audio='AUDIO'}
local full={
  {label='Brightness',prop='brightness',default=0},
  {label='Contrast',prop='contrast',default=3},
  {label='Gamma',prop='gamma',default=2},
  {label='Saturation',prop='saturation',default=2},
  {label='Hue',prop='hue',default=0},
  {label='Blackness',shader='Blackness',default=0},
  {label='CAS Sharpness',shader='CAS-scaled/Sharpness',default=0,cas=true},
  {label='TrueTheater-style',shader='TheaterStrength',default=0},
  {label='Shadow Detail',shader='ShadowDetail',default=0},
  {label='Highlight Recovery',shader='HighlightRecovery',default=0},
  {label='Clarity',shader='Clarity',default=0},
  {label='Color Temperature',shader='ColorTemperature',default=0},
  {label='Vibrance',shader='Vibrance',default=0},
  {label='Dialogue Enhancement',audio=true,default=0},
}
local pages={basic={1,2,3,4,5,6,7,8},advanced={9,10,11,12,13},hdr={9,10,6},theater={8,7,11},audio={14}}
local neutral_cas=0.70
-- Nominal 24px label widths in the bundled font; used only to avoid track overlap.
local label_width24={['Brightness']=88, ['Contrast']=70, ['Gamma']=68, ['Saturation']=85, ['Hue']=36, ['Blackness']=81, ['CAS Sharpness']=120, ['TrueTheater-style']=139, ['Shadow Detail']=116, ['Highlight Recovery']=153, ['Clarity']=52, ['Color Temperature']=151, ['Vibrance']=72, ['Dialogue Enhancement']=192}
local overlay=mp.create_osd_overlay('ass-events')
overlay.z=4100
local visible=false
local page='basic'
local selected=1
local dragging=false
local geom={}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function options()
  local values={}
  for token in (mp.get_property('glsl-shader-opts','') or ''):gmatch('[^,]+') do
    local k,v=token:match('^%s*([^=]+)=([^,]+)%s*$')
    if k then values[k]=v end
  end
  return values
end
local function cas_from_screen(v)
  if v<=0 then return neutral_cas*(1+v/100) end
  return neutral_cas+(1-neutral_cas)*v/100
end
local function cas_to_screen(v)
  if v<=neutral_cas then return 100*(v/neutral_cas-1) end
  return 100*(v-neutral_cas)/(1-neutral_cas)
end
local function current(c)
  if c.audio then return mp.get_property_number('user-data/cinema/dialogue',0) or 0 end
  if c.shader then
    local v=tonumber(options()[c.shader])
    if c.cas then return cas_to_screen(clamp(v or neutral_cas,0,1)) end
    return v or c.default
  end
  return mp.get_property_number(c.prop,c.default) or c.default
end
local function change(c,value)
  value=clamp(math.floor(value+0.5),-100,100)
  if c.audio then
    mp.commandv('script-message-to','cinema_controls','cinema-dialogue',tostring(value))
  elseif c.shader then
    local opts=options()
    opts[c.shader]=string.format('%.4f',c.cas and cas_from_screen(value) or value)
    local ks={}
    for k in pairs(opts) do ks[#ks+1]=k end
    table.sort(ks)
    local list={}
    for _,k in ipairs(ks) do list[#list+1]=k..'='..opts[k] end
    mp.set_property('glsl-shader-opts',table.concat(list,','))
  else
    mp.set_property_number(c.prop,value)
  end
end
local function evt(ass,x,y,style,text)
  ass:new_event();ass:an(7);ass:pos(x,y);ass:append(style);ass:append(tostring(text))
end
local function render()
  if not visible then return end
  local w,h=mp.get_osd_size()
  w=math.max(w or 1280,1);h=math.max(h or 720,1)
  local idxs=pages[page]; local n=#idxs
  local scale=clamp(math.min(w/620,h/660),0.66,1.16)
  local panelw=math.floor(540*scale)
  local rowh=math.floor(40*scale)
  local panelh=math.floor(112*scale)+n*rowh
  local x=math.max(5,math.floor((w-panelw)/2))
  local y=math.max(5,math.floor((h-panelh)/2))
  local rowtop=y+math.floor(74*scale)
  local barx=x+math.floor(195*scale)
  local barw=math.floor(248*scale)
  geom={x=x,y=y,w=panelw,h=panelh,top=rowtop,gap=rowh,bx=barx,bw=barw}
  local ass=assdraw.ass_new()
  ass:new_event();ass:an(7);ass:pos(x,y)
  ass:append('{\\bord1\\3c&H292932&\\1c&H24242A&\\1a&H4D&}')
  ass:draw_start();ass:rect_cw(0,0,panelw,panelh);ass:draw_stop()
  evt(ass,x+16*scale,y+13*scale,ui_type.ass(1,math.min(ui_type.px,30*scale+1)),titles[page]..'  -100 to +100')
  local help_size=math.min(28,24*(panelw-32*scale)/456,30*scale)
  evt(ass,x+16*scale,y+43*scale,ui_type.ass(1,(help_size)),'TAB switches sections   |   Zero = neutral for enhancements')
  for row,ci in ipairs(idxs) do
    local c=full[ci]; local value=clamp(current(c),-100,100)
    local cy=rowtop+(row-1)*rowh
    if selected==row then
      ass:new_event();ass:an(7);ass:pos(x+6*scale,cy-2*scale)
      ass:append('{\\bord0\\1c&H35313B&}')
      ass:draw_start();ass:rect_cw(0,0,panelw-12*scale,rowh);ass:draw_stop()
    end
    -- Use the shared nominal label size; fit long labels on the slider
    -- panel so they cannot overlap the original track or change its hitbox.
    local label_size = math.min(ui_type.px,24*(barx-x-16*scale-6)/(label_width24[c.label] or 185),(rowh-8*scale-2)/0.80)
    evt(ass,x+16*scale,cy+8*scale,ui_type.ass(1,label_size),c.label)
    local pct=(value+100)/200
    local track_y=cy+17*scale
    local track_h=1.7
    local thumb_w,thumb_h=7,12
    ass:new_event();ass:an(7);ass:pos(barx,track_y)
    ass:append('{\\bord0\\1c&H59616B&}')
    ass:draw_start();ass:rect_cw(0,0,barw,track_h);ass:draw_stop()
    if pct>0 then
      ass:new_event();ass:an(7);ass:pos(barx,track_y)
      ass:append('{\\bord0\\1c&HCEABE3&}')
      ass:draw_start();ass:rect_cw(0,0,barw*pct,track_h);ass:draw_stop()
    end
    -- Small tick marks under each track, without changing its range or hitbox.
    for i=0,20 do
      local tx=barx+i*barw/20
      ass:new_event();ass:an(7);ass:pos(tx-0.425,track_y+4)
      ass:append('{\\bord0\\1c&HD0D0D0&\\1a&H00&}')
      ass:draw_start();ass:rect_cw(0,0,0.85,(i%5==0 and 8.5 or 4.2));ass:draw_stop()
    end
    ass:new_event();ass:an(7);ass:pos(barx+barw*pct-thumb_w/2,track_y+track_h/2-thumb_h/2)
    ass:append('{\\bord0\\shad0\\1c&HD0D0D0&\\1a&H00&}')
    ass:draw_start();ass:round_rect_cw(0,0,thumb_w,thumb_h,3);ass:draw_stop()
    evt(ass,barx+barw+8*scale,cy+8*scale,ui_type.ass(1,math.min(ui_type.px,30*scale+1)),string.format('%+d',math.floor(value+0.5)))
  end
  local footer_size=math.min(28,24*(panelw-28*scale)/430,24*scale/0.9)
  evt(ass,x+14*scale,y+panelh-25*scale,ui_type.ass(1,(footer_size)),'Click/drag   |   arrows adjust   |   TAB next   |   C/ESC close')
  overlay.res_x,overlay.res_y=w,h;overlay.data=ass.text;overlay:update()
end
local function mouse_pos()
  local a,b=mp.get_mouse_pos();return a or -1,b or -1
end
local function hit()
  local x,y=mouse_pos()
  if x<geom.x or x>geom.x+geom.w then return nil end
  local n=math.floor((y-geom.top)/geom.gap)+1
  if n>=1 and n<=#pages[page] then return n end
end
local function mouse_apply()
  local i=hit(); if not i then return end
  selected=i
  local x=mouse_pos()
  local val=clamp((x-geom.bx)/geom.bw,0,1)*200-100
  change(full[pages[page][selected]],val)
  render()
end
local function close(no_resume)
  if not visible then return end
  visible=false;dragging=false
  for _,key in ipairs({'pro_left','pro_move','pro_up','pro_down','pro_next','pro_adjust_left','pro_adjust_right','pro_esc'}) do
    mp.remove_key_binding(key)
  end
  overlay.data='';overlay:update()
  if not no_resume then mp.commandv('script-message-to','media_library','resume') end
end
local function switch_page(p)
  if pages[p] then page=p else page='basic' end
  selected=1
  render()
end
local function open(p)
  mp.commandv('script-message-to','media_library','suspend')
  if visible then close(true) end
  mp.commandv('script-message-to','cinema_menu','close-no-resume')
  mp.commandv('script-message-to','playback_speed','close')
  mp.commandv('script-message-to','cinema_controls','cinema-ensure-enhanced')
  visible=true
  mp.add_forced_key_binding('MBTN_LEFT','pro_left',function(ev)
    if ev.event=='down' or ev.event=='press' then dragging=true;mouse_apply()
    elseif ev.event=='up' then dragging=false end
  end,{complex=true})
  mp.add_forced_key_binding('MOUSE_MOVE','pro_move',function() if dragging then mouse_apply() end end)
  mp.add_forced_key_binding('UP','pro_up',function() selected=clamp(selected-1,1,#pages[page]);render() end)
  mp.add_forced_key_binding('DOWN','pro_down',function() selected=clamp(selected+1,1,#pages[page]);render() end)
  mp.add_forced_key_binding('LEFT','pro_adjust_left',function() local c=full[pages[page][selected]];change(c,current(c)-1);render() end,{repeatable=true})
  mp.add_forced_key_binding('RIGHT','pro_adjust_right',function() local c=full[pages[page][selected]];change(c,current(c)+1);render() end,{repeatable=true})
  mp.add_forced_key_binding('TAB','pro_next',function()
    local i=1;for n,name in ipairs(names) do if name==page then i=n;break end end
    switch_page(names[(i % #names)+1])
  end)
  mp.add_forced_key_binding('ESC','pro_esc',close)
  switch_page(p)
end
mp.register_script_message('open-picture-page',function(p) mp.commandv('script-message-to','zplay_panels',p=='audio' and 'audio' or 'video') end)
mp.register_script_message('toggle-picture-sliders',function() mp.commandv('script-message-to','zplay_panels','video') end)
mp.register_script_message('hide-picture-sliders',function()close(true)end)
mp.register_event('shutdown',function()close(true)end)
