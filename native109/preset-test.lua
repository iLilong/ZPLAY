local native_ok,native=pcall(require,'mp')
local function run()
 local p={brightness=0,contrast=0,gamma=0,saturation=0,hue=0,['glsl-shader-opts']='Clarity=54',panscan=.25};local bindings,messages,labels={},{},{};local mx,my,w,h=0,0,1280,720
 local mp={}
 function mp.get_property(k,d)return p[k]==nil and d or tostring(p[k]) end
 function mp.get_property_number(k,d)return tonumber(p[k]) or d end
 function mp.get_property_native(k,d)return p[k] or d end
 function mp.set_property(k,v)p[k]=v;return true end
 function mp.commandv()return true end
 function mp.command_native(a)if a[1]=='expand-path' then return 'release/config/script-opts/mpv_ui_typography.lua' end;return a[2] end
 function mp.create_osd_overlay()return {update=function()end,remove=function()end}end
 function mp.get_osd_size()labels={};return w,h end
 function mp.get_mouse_pos()return mx,my end
 function mp.add_forced_key_binding(k,n,f)bindings[n]=f end
 function mp.remove_key_binding(n)bindings[n]=nil end
 function mp.register_script_message(n,f)messages[n]=f end
 function mp.observe_property()end;function mp.register_event()end;function mp.add_timeout()end
 function mp.osd_message(s)error(s)end
 package.loaded.mp=mp
 package.loaded['mp.assdraw']={ass_new=function()local a={text=''};for _,k in ipairs({'new_event','an','draw_start','rect_cw','draw_stop'})do a[k]=function()end end;a.pos=function(self,x,y)self.x=x;self.y=y end;a.append=function(self,s)if s=='Vivid' or s=='Standard' or s=='Cinema' or s=='Professional' or s:find('Picture Mode',1,true) then labels[s]={self.x,self.y} end end;return a end}
 dofile('native109/zplay_panels.lua');messages.video()
 local function click(name)local a=assert(labels[name],name);mx,my=a[1],a[2];bindings.zplay_panel_click({event='press'})end
 local values={Vivid={4,12,0,12,0},Standard={0,3,2,2,0},Cinema={-3,2,-2,0,0},Professional={0,0,0,0,0}}
 local keys={'brightness','contrast','gamma','saturation','hue'}
 local function check(n)for i,k in ipairs(keys)do assert(tonumber(p[k])==values[n][i],n..' '..k)end;assert(p['glsl-shader-opts']=='Clarity=54' and p.panscan==.25,'advanced settings changed')end
 for _,n in ipairs({'Vivid','Standard','Cinema','Professional'})do click(n);check(n)end
 bindings.zplay_panel_right();check('Vivid');bindings.zplay_panel_down();bindings.zplay_panel_right();assert(labels['Picture Mode · Custom'],'Custom not shown');for i=1,20 do bindings.zplay_panel_down()end;assert(labels.Vivid and labels.Professional,'Preset controls scrolled off screen');click('Cinema');check('Cinema')
 w,h=420,620;messages.video();click('Standard');check('Standard');messages.audio();assert(not labels.Vivid,'Video presets leaked into audio');messages.close();print('PASS: direct preset clicks, unchanged profile values, keyboard, custom state, sticky row, compact layout, audio isolation')
end
local ok,err=xpcall(run,debug.traceback);if not ok then print(err) end;if native_ok then native.commandv('quit',ok and '0' or '1') elseif not ok then error(err) end
