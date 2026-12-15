-- ZPLAY unified live settings; existing shader and audio engines are reused.
local mp=require 'mp'
local assdraw=require 'mp.assdraw'
local ui=dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local overlay=mp.create_osd_overlay('ass-events'); overlay.z=4900
local visible,kind,rows,selected,first,hits,drag=false,'video',{},1,1,{},nil
local keys={};local slot=1
local render,close
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function msg(s,a,...)mp.commandv('script-message-to',s,a,...)end
local function prop(k,d)return mp.get_property(k,d) or d end
local function num(k,d)return mp.get_property_number(k,d) or d end
local function set(k,v)mp.set_property(k,tostring(v))end
local function command(...)local ok,r=pcall(mp.commandv,...);return ok and r~=nil end
local function shaders()
 local t={};for kv in prop('glsl-shader-opts',''):gmatch('[^,]+')do local k,v=kv:match('^%s*([^=]+)=([^,]+)%s*$');if k then t[k]=v end end;return t
end
local function ensure_shader(file)
 local path=mp.command_native({'expand-path','~~/shaders/'..file})
 local list=mp.get_property_native('glsl-shaders',{}) or {}
 for _,s in ipairs(list)do if tostring(s):gsub('\\','/'):lower():match('/([^/]+)$')==file:lower() then return end end
 command('change-list','glsl-shaders','append',path)
end
local function shader(k,v,file)
 ensure_shader(file);local t=shaders();t[k]=tostring(v);local a={};for key,val in pairs(t)do a[#a+1]=key..'='..val end;table.sort(a);set('glsl-shader-opts',table.concat(a,','))
end
local function slider(label,get,put,lo,hi,step,fmt)return {label=label,get=get,put=put,lo=lo,hi=hi,step=step or 1,fmt=fmt}end
local function nslider(label,k,lo,hi,step,fmt)return slider(label,function()return num(k,0)end,function(v)set(k,v)end,lo,hi,step,fmt)end
local function sslider(label,k,file,lo,hi,step,default)return slider(label,function()return tonumber(shaders()[k]) or default or 0 end,function(v)shader(k,v,file)end,lo or -100,hi or 100,step or 1)end
local function choice(label,get,put,options)return {label=label,get=get,put=put,options=options}end
local function action(label,fn)return {label=label,action=fn}end
local function options_property(label,k,options)return choice(label,function()return prop(k,'')end,function(v)set(k,v)end,options)end
local function pair(label,value)return {label=label,value=value}end
local presets={Vivid={4,12,0,12,0},Standard={0,3,2,2,0},Cinema={-3,2,-2,0,0},Professional={0,0,0,0,0}}
local preset_order={'Vivid','Standard','Cinema','Professional'}
local preset_keys={'brightness','contrast','gamma','saturation','hue'}
local function active_preset()
 for _,p in ipairs(preset_order)do
  local matches=true
  for i,k in ipairs(preset_keys)do if num(k,0)~=presets[p][i] then matches=false;break end end
  if matches then return p end
 end
 return 'Custom'
end
local function apply_preset(p)
 local v=assert(presets[p],'Unknown picture preset');for i,k in ipairs(preset_keys)do set(k,v[i])end
end
local function video()
 local r={choice('Picture Mode',active_preset,apply_preset,preset_order)}
 for _,v in ipairs({{'Brightness','brightness'},{'Contrast','contrast'},{'Saturation','saturation'},{'Gamma','gamma'},{'Hue','hue'}})do r[#r+1]=nslider(v[1],v[2],-100,100)end
 r[#r+1]=sslider('Sharpness','CAS-scaled/Sharpness','CAS-scaled.glsl',0,1,.01,.70)
 for _,v in ipairs({{'Shadow Detail','ShadowDetail'},{'Highlight Recovery','HighlightRecovery'},{'Clarity','Clarity'},{'Color Temperature','ColorTemperature'},{'Vibrance','Vibrance'}})do r[#r+1]=sslider(v[1],v[2],'AdvancedPicture.glsl')end
 r[#r+1]=sslider('Blackness','Blackness','BlackLevel.glsl')
 r[#r+1]=options_property('HDR tone mapping','tone-mapping',{'auto','bt.2390','reinhard','hable','mobius','clip'})
 r[#r+1]=nslider('HDR contrast recovery','hdr-contrast-recovery',0,2,.05,'%.2f')
 r[#r+1]=sslider('Theater enhancement','TheaterStrength','TheaterStyle.glsl')
 r[#r+1]=options_property('Smooth gradation','deband',{'no','yes'})
 r[#r+1]=nslider('Gradation threshold','deband-threshold',0,100,1)
 r[#r+1]=choice('Motion clarity',function()
  if prop('interpolation','no')=='yes' then return 'Smooth Cinema' end
  for _,path in ipairs(mp.get_property_native('glsl-shaders',{}) or {}) do if tostring(path):lower():find('actiondetail.glsl',1,true) then return 'Clear Detail' end end
  return 'Clear Action'
 end,function(v)
  if v=='Smooth Cinema' and prop('audio-spdif','')~='' then mp.osd_message('Motion smoothing needs PCM audio',3);return end
  command('apply-profile',v=='Smooth Cinema' and 'Motion - Smooth Cinema' or 'Motion - Clear Action')
  local paths={};for _,path in ipairs(mp.get_property_native('glsl-shaders',{}) or {}) do if not tostring(path):lower():find('actiondetail.glsl',1,true) then paths[#paths+1]=path end end
  if v=='Clear Detail' then paths[#paths+1]=mp.command_native({'expand-path','~~/shaders/ActionDetail.glsl'}) end
  mp.set_property_native('glsl-shaders',paths)
 end,{'Clear Action','Clear Detail','Smooth Cinema'})
 r[#r+1]=nslider('Pan & Scan','panscan',0,1,.05,'%.2f')
 r[#r+1]=options_property('Aspect ratio','video-aspect-override',{'-1','16:9','2.35:1','4:3'})
 r[#r+1]=nslider('Zoom','video-zoom',-2,2,.05,'%.2f')
 r[#r+1]=nslider('Pan X','video-pan-x',-1,1,.05,'%.2f')
 r[#r+1]=nslider('Pan Y','video-pan-y',-1,1,.05,'%.2f')
 r[#r+1]=choice('Picture slot',function()return tostring(slot)end,function(v)slot=tonumber(v)end,{'1','2','3','4','5'})
 r[#r+1]=action('Save picture slot',function()msg('cinema_controls','cinema-save',tostring(slot))end)
 r[#r+1]=action('Load picture slot',function()msg('cinema_controls','cinema-load',tostring(slot))end)
 r[#r+1]=choice('Rendering quality',function()return prop('scale','')=='bilinear' and 'Minimum load' or 'Balanced / custom'end,function(v)command('apply-profile',v=='Minimum load' and 'Performance - Minimum Load Test' or v=='High quality' and 'Performance - Restore Cinema HQ' or 'Performance - Smooth Playback')end,{'Minimum load','Balanced / custom','High quality'})
 r[#r+1]=choice('Hardware decoding',function()return prop('hwdec','no')=='no' and 'Off' or 'On'end,function(v)msg('power_modes',v=='On' and 'gpu-on' or 'gpu-off')end,{'Off','On'})
 r[#r+1]=action('Reset all',function()apply_preset('Professional');set('glsl-shader-opts','CAS-scaled/Sharpness=0.70,Blackness=0,TheaterStrength=0,ShadowDetail=0,HighlightRecovery=0,Clarity=0,ColorTemperature=0,Vibrance=0');set('glsl-shaders','');set('deband','no');set('tone-mapping','bt.2390');set('hdr-contrast-recovery',0);set('panscan',0);set('video-aspect-override',-1);set('video-zoom',0);set('video-pan-x',0);set('video-pan-y',0);command('apply-profile','Motion - Clear Action')end)
 r[#r+1]=action('Apply',function()close(true)end)
 return r
end
local function audio()
 local r={};local bands={'31 Hz','63 Hz','125 Hz','250 Hz','500 Hz','1 kHz','2 kHz','4 kHz','8 kHz','16 kHz'}
 for i,label in ipairs(bands)do local j=i;r[#r+1]=slider(label,function()return num('user-data/zplay/eq/'..j,0)end,function(v)msg('audio_equalizer','set-band',tostring(j),tostring(v))end,-12,12,1)end
 r[#r+1]=slider('Dialogue enhancement',function()return num('user-data/cinema/dialogue',0)end,function(v)msg('cinema_controls','cinema-dialogue',tostring(v))end,-100,100,1)
 local tr={pair('Auto','auto')};for _,t in ipairs(mp.get_property_native('track-list',{}) or {})do if t.type=='audio' then tr[#tr+1]=pair(tostring(t.id)..' '..(t.lang or t.title or ''),tostring(t.id))end end
 r[#r+1]=options_property('Audio track','aid',tr)
 local devices={pair('Automatic','auto')};for _,d in ipairs(mp.get_property_native('audio-device-list',{})or{})do if d.name~='auto' then devices[#devices+1]=pair(d.description or d.name,d.name)end end
 r[#r+1]=options_property('Output device','audio-device',devices)
 local profiles={'Auto Headphones','Stereo','5.1 PCM','7.1 PCM','Dolby HDMI Bitstream'}
 r[#r+1]=choice('Audio output',function()local c=prop('audio-channels','');return prop('audio-spdif','')~='' and 'Dolby HDMI Bitstream' or c:find('7.1',1,true) and '7.1 PCM' or c:find('5.1',1,true) and '5.1 PCM' or c=='stereo' and 'Stereo' or 'Auto Headphones'end,function(v)command('apply-profile','Audio - '..v)end,profiles)
 r[#r+1]=nslider('Audio delay','audio-delay',-5,5,.1,'%.1f s')
 r[#r+1]=options_property('Mute','mute',{'no','yes'})
 r[#r+1]=action('Reset equalizer and dialogue',function()msg('audio_equalizer','reset-bands');msg('cinema_controls','cinema-dialogue','0');set('audio-delay',0);set('mute','no')end)
 r[#r+1]=action('Apply',function()close(true)end)
 return r
end
local function fmt(v,r)if r.fmt then return string.format(r.fmt,v) end;return string.format(r.step and r.step<1 and '%.2f' or '%d',math.floor(v*100+.5)/100)end
local function opt(o)return type(o)=='table' and o.value or o end
local function current_option(r)local v=tostring(r.get());for i,o in ipairs(r.options)do if tostring(opt(o))==v then return i,type(o)=='table' and o.label or o end end;return 0,v end
local function adjust(i,d,fraction)
 local r=rows[i];if not r then return end;selected=i
 local ok,err=pcall(function()
  if r.lo then local v=fraction and (r.lo+fraction*(r.hi-r.lo)) or (r.get()+d*r.step);v=clamp(math.floor(v/r.step+.5)*r.step,r.lo,r.hi);r.put(v)
  elseif r.options then local n=current_option(r);if n==0 and r.label=='Picture Mode' then n=d<0 and 1 or 0 end;local o=r.options[(n-1+d)%#r.options+1];r.put(opt(o))
  elseif r.action then r.action() end
 end)
 if not ok then mp.osd_message('Setting unavailable: '..tostring(err),3)end
 if visible then render();mp.add_timeout(.1,function()if visible then render()end end) end
end
render=function()
 if not visible then return end
 local w,h=mp.get_osd_size();if not w or w<100 or h<100 then return end
 rows=kind=='video' and video() or audio();selected=clamp(selected,1,#rows)
 local a=assdraw.ass_new();hits={};local pw=math.min(w-20,940);local rh=38
 local isvideo=kind=='video';local fixed=isvideo and 1 or 0;local modeh=isvideo and (pw<460 and 92 or 58) or 0
 local count=math.max(1,math.min(#rows-fixed,math.floor((h-125-modeh)/rh)));local ph=76+modeh+rh*count;local x=(w-pw)/2;local y=(h-ph)/2
 if selected>fixed then if selected<first then first=selected elseif selected>=first+count then first=selected-count+1 end end;first=clamp(first,1+fixed,math.max(1+fixed,#rows-count+1))
 local function rect(xx,yy,ww,hh,c,alpha)if ww<=0 or hh<=0 then return end;a:new_event();a:pos(xx,yy);a:an(7);a:append('{\\bord0\\shad0\\1c&H'..c..'&\\1a&H'..(alpha or '00')..'&}');a:draw_start();a:rect_cw(0,0,ww,hh);a:draw_stop()end
 local function txt(xx,yy,s,cap,an,bright) a:new_event();a:pos(xx,yy);a:an(an or 4);a:append(ui.ass(1,cap));if bright then a:append('{\\1c&HFFFFFF&\\1a&H00&}')end;a:append(mp.command_native({'escape-ass',tostring(s)}) or tostring(s):gsub('[{}]',''))end
 rect(x,y,pw,ph,'23170B','00');txt(x+18,y+26,kind=='video' and 'Video' or 'Audio',32);txt(x+pw-20,y+26,'×',30,6);hits[#hits+1]={close=true,x=x+pw-55,y=y,w=55,h=48}
 if isvideo then
  local yy=y+52;local compact=pw<460;local active=active_preset();local title=active=='Custom' and 'Picture Mode · Custom' or 'Picture Mode'
  rect(x+6,yy,pw-12,modeh-4,'302317');if selected==1 then rect(x+6,yy,3,modeh-4,'E9A855')end
  local labelw=compact and 0 or pw*.28;local left=x+12+labelw;local gap=6;local width=(pw-24-labelw-gap*3)/4
  txt(x+16,yy+(compact and 15 or (modeh-4)/2),title,math.min(25,(compact and pw-32 or labelw-20)/math.max(1,#title*.5)),4,true)
  for i,name in ipairs(preset_order)do
   local bx=left+(i-1)*(width+gap);local by=yy+(compact and 34 or 7);local bh=modeh-(compact and 42 or 18);local on=active==name
   rect(bx,by,width,bh,on and 'E9A855' or '65594C');rect(bx+1,by+1,width-2,bh-2,on and '57351B' or '35271B')
   txt(bx+width/2,by+bh/2,name,math.min(25,(width-6)/math.max(1,#name*.56)),5,true)
   hits[#hits+1]={i=1,preset=name,x=bx,y=by,w=width,h=bh}
  end
 end
 local bx=x+pw*.48;local bw=pw*.35
 for j=1,count do local i=first+j-1;local r=rows[i];local yy=y+52+modeh+(j-1)*rh;if selected==i then rect(x+6,yy,pw-12,rh-2,'3D332B','18')end
  txt(x+16,yy+rh/2,r.label,math.min(32,(pw*.44-25)/math.max(1,#r.label*.47)))
  if r.lo then local v=clamp(r.get(),r.lo,r.hi);local p=(v-r.lo)/(r.hi-r.lo);rect(bx,yy+18,bw,1.5,'766A62');rect(bx,yy+18,bw*p,1.5,'D8B9D5');rect(bx+bw*p-2,yy+13,4,11,'D0D0D0');txt(x+pw-16,yy+rh/2,fmt(v,r),23,6)
  elseif r.options then local _,s=current_option(r);txt(x+pw-17,yy+rh/2,'‹  '..s..'  ›',math.min(32,pw*.48/math.max(1,#s*.5+4)),6)
  else txt(x+pw-17,yy+rh/2,'›',27,6) end
  hits[#hits+1]={i=i,x=x,y=yy,w=pw,h=rh,bx=bx,bw=bw,slide=r.lo~=nil}
 end
 overlay.res_x=w;overlay.res_y=h;overlay.data=a.text;overlay:update()
end
close=function(resume)if not visible then return end;visible=false;drag=nil;for _,k in ipairs(keys)do mp.remove_key_binding(k)end;keys={};overlay:remove();msg('modernz','library-active','no');if resume then msg('media_library','resume')end end
local function open(p)
 if visible then close(false)end;kind=p=='audio' and 'audio' or 'video';selected=1;first=1
 msg('media_library','suspend');msg('cinema_menu','close-no-resume');msg('audio_equalizer','close-no-resume');mp.commandv('script-message','hide-picture-sliders');msg('playback_speed','close');msg('mpv_style_editor','close');msg('modernz','library-active','yes');visible=true
 local function bind(k,n,f,o)n='zplay_panel_'..n;keys[#keys+1]=n;mp.add_forced_key_binding(k,n,f,o)end
 local function move(d)selected=clamp(selected+d,1,#rows);render()end
 bind('UP','up',function()move(-1)end,{repeatable=true});bind('DOWN','down',function()move(1)end,{repeatable=true});bind('WHEEL_UP','wu',function()move(-3)end);bind('WHEEL_DOWN','wd',function()move(3)end)
 bind('LEFT','left',function()adjust(selected,-1)end,{repeatable=true});bind('RIGHT','right',function()adjust(selected,1)end,{repeatable=true});bind('ENTER','enter',function()adjust(selected,1)end);bind('ESC','esc',function()close(true)end)
 bind('MBTN_LEFT','click',function(e)if e.event=='up' then drag=nil;return end;if e.event~='down' and e.event~='press' then return end;local x,y=mp.get_mouse_pos();if not x then return end;for _,b in ipairs(hits)do if x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then if b.close then close(true);return end;if b.preset then selected=1;local ok,err=pcall(apply_preset,b.preset);if not ok then mp.osd_message('Setting unavailable: '..tostring(err),3)end;render();return end;if b.slide and x>=b.bx-8 and x<=b.bx+b.bw+8 then drag=e.event=='down' and b or nil;adjust(b.i,0,clamp((x-b.bx)/b.bw,0,1))elseif not b.slide then adjust(b.i,x<b.x+b.w*.75 and -1 or 1)else selected=b.i;render()end;return end end;close(true)end,{complex=true})
 bind('MOUSE_MOVE','drag',function()if drag then local x=mp.get_mouse_pos();if x then adjust(drag.i,0,clamp((x-drag.bx)/drag.bw,0,1))end end end)
 render()
end
mp.register_script_message('standard',function()apply_preset('Standard')end);mp.register_script_message('video',function()open('video')end);mp.register_script_message('audio',function()open('audio')end);mp.register_script_message('close',function()close(false)end)
mp.observe_property('osd-dimensions','native',render);mp.register_event('start-file',function()close(false)end);mp.register_event('shutdown',function()close(false)end)
