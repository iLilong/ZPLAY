-- ZPLAY: startup mode selector; TV uses the same library and history.
local mp=require 'mp';local assdraw=require 'mp.assdraw'
local ui=dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local ov=mp.create_osd_overlay('ass-events');ov.z=4950
local path=mp.command_native({'expand-path','~~/zplay-view-mode.txt'})
local mode='pc';local remember=false;local visible=false;local oldfs=nil;local selected=1;local hit={};local keys={}
local f=path and io.open(path,'rb');if f then local s=f:read('*a');f:close();if s=='pc' or s=='tv' then mode=s;remember=true end end
local function msg(s,a,...)mp.commandv('script-message-to',s,a,...)end
local function idle()return mp.get_property_bool('idle-active',false)end
local function render()
 if not visible then return end;local w,h=mp.get_osd_size();if not w or w<120 or h<120 then return end
 local sc=math.min(w/900,h/510,1.4);local W,H=w/sc,h/sc;local a=assdraw.ass_new();hit={}
 local function rect(x,y,ww,hh,c)a:new_event();a:pos(x,y);a:an(7);a:append('{\\bord0\\shad0\\1c&H'..c..'&}');a:draw_start();a:rect_cw(0,0,ww,hh);a:draw_stop()end
 local function text(x,y,s,cap)a:new_event();a:an(5);a:pos(x,y);a:append(ui.ass(sc,cap));a:append(s)end
 rect(0,0,W,H,'23170B');local cx,cy=W/2,H/2
 -- Existing white play/vertical-bar identity, no new logo.
 a:new_event();a:pos(cx-25,cy-179);a:an(7);a:append('{\\bord0\\1c&HECECEC&}');a:draw_start();a:move_to(0,0);a:line_to(35,20);a:line_to(0,40);a:line_to(0,0);a:draw_stop();rect(cx+18,cy-179,6,40,'ECECEC')
 text(cx,cy-114,'Z P L A Y',40);text(cx,cy-68,'Choose your viewing mode',32)
 for i,s in ipairs({'PC Mode','TV Mode'})do local x=cx-326+(i-1)*336;local y=cy-21;rect(x,y,316,116,selected==i and '534132' or '352419');text(x+158,y+40,s,32);text(x+158,y+80,i==1 and 'Study · Work · Media' or 'Cinema · Entertainment',26);hit[i]={x=x*sc,y=y*sc,w=316*sc,h=116*sc}end
 text(cx,cy+142,(remember and '[✓] ' or '[ ] ')..'Remember my selection',30);hit[3]={x=(cx-225)*sc,y=(cy+115)*sc,w=450*sc,h=58*sc}
 if selected==3 then rect(cx-135,cy+163,270,1,'D6BEEB')end
 ov.res_x=math.floor(W+.5);ov.res_y=math.floor(H+.5);ov.data=a.text;ov:update()
end
local function close()if not visible then return end;visible=false;for _,k in ipairs(keys)do mp.remove_key_binding(k)end;keys={};ov:remove();msg('modernz','library-active','no')end
local function choose(m)
 close();mode=m;mp.set_property('user-data/zplay/view-mode',m)
 if path then if remember then local out=io.open(path,'wb');if out then out:write(m);out:close()end else os.remove(path)end end
 if m=='tv' then if oldfs==nil then oldfs=mp.get_property_bool('fullscreen',false)end;mp.set_property_bool('fullscreen',true)
 elseif oldfs~=nil then mp.set_property_bool('fullscreen',oldfs);oldfs=nil end
 if idle() then msg('media_library','resume')end
end
local function activate(i)if i==3 then remember=not remember;render()else choose(i==2 and 'tv' or 'pc')end end
local function open()
 close();visible=true;selected=mode=='tv' and 2 or 1
 msg('cinema_menu','close-no-resume');msg('zplay_panels','close');msg('media_library','suspend');msg('online_video','close');msg('modernz','library-active','yes')
 mp.add_timeout(.1,function()if visible then msg('media_library','suspend');msg('modernz','library-active','yes')end end)
 local function bind(k,n,fn)n='zplay_mode_'..n;keys[#keys+1]=n;mp.add_forced_key_binding(k,n,fn)end
 bind('LEFT','left',function()selected=1;render()end);bind('RIGHT','right',function()selected=2;render()end);bind('UP','up',function()selected=mode=='tv' and 2 or 1;render()end);bind('DOWN','down',function()selected=3;render()end);bind('ENTER','enter',function()activate(selected)end);bind('ESC','esc',function()choose(mode)end)
 bind('MBTN_LEFT','click',function()local x,y=mp.get_mouse_pos();if not x then return end;for i,b in ipairs(hit)do if x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then selected=i;activate(i);return end end end);render()
end
mp.register_script_message('open',open);mp.register_script_message('pc',function()choose('pc')end);mp.register_script_message('tv',function()choose('tv')end)
mp.observe_property('osd-dimensions','native',render)
mp.register_event('start-file',function()if visible then close()end end)
mp.register_event('file-loaded',function()if mode=='tv' then mp.set_property_bool('fullscreen',true)end end)
mp.register_event('shutdown',close)
mp.add_timeout(.6,function()if remember then choose(mode)elseif idle() and mp.get_property_number('playlist-count',0)==0 then open()end end)
