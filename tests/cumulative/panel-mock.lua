
local props={['glsl-shaders']={},['glsl-shader-opts']='',['audio-spdif']='',['audio-channels']='stereo',['video-params']={gamma='bt.1886',primaries='bt.709'}}
local binds,messages,events={},{},{}
local calls={}
local size={1026,825};local mouse={0,0};local draw={};local drawn={}
local mp={}
mp.create_osd_overlay=function()return {update=function(self)drawn=draw end,remove=function()end}end
mp.command_native=function(t) if t[1]=='escape-ass' then return t[2] end return t[2] end
mp.commandv=function(...)local a={...};calls[#calls+1]=a
 if a[1]=='script-message-to' and a[2]=='audio_equalizer' then
  if a[3]=='set-band' then props['user-data/zplay/eq/'..a[4]]=tonumber(a[5]) elseif a[3]=='reset-bands' then for i=1,10 do props['user-data/zplay/eq/'..i]=0 end end
 elseif a[1]=='script-message-to' and a[2]=='cinema_controls' and a[3]=='cinema-dialogue' then props['user-data/cinema/dialogue']=tonumber(a[4]) end
 return true end
mp.get_property=function(k,d)return props[k] or d end
mp.get_property_number=function(k,d)return tonumber(props[k]) or d end
mp.get_property_native=function(k,d)return props[k] or d end
mp.set_property=function(k,v)props[k]=v end
mp.set_property_native=function(k,v)props[k]=v end
mp.get_osd_size=function()return size[1],size[2]end
mp.get_mouse_pos=function()return mouse[1],mouse[2]end
mp.add_forced_key_binding=function(k,n,f,o)binds[k]=f end
mp.remove_key_binding=function()end
mp.register_script_message=function(n,f)messages[n]=f end
mp.register_event=function(n,f)events[n]=f end
mp.observe_property=function()end
mp.osd_message=function(t)props.osd=t end
mp.add_timeout=function(_,f)f()end
package.loaded.mp=mp
package.loaded['mp.assdraw']={ass_new=function()
 draw={}
 return {text='',new_event=function()end,pos=function()end,an=function()end,append=function(self,t)draw[#draw+1]=t end,draw_start=function()end,rect_cw=function()end,draw_stop=function()end}
end}
dofile=function()return {ass=function()return ''end}end

mp.get_property_bool=function(k,d)if props[k]==nil then return d end;return props[k]==true or props[k]=='yes'end
mp.set_property_number=function(k,v)props[k]=v;return true end
mp.set_property_bool=function(k,v)props[k]=v;return true end
props['volume-max']=100;props.volume=19
props['audio-device-list']={{name='speaker',description='Speakers'}}
props['track-list']={{type='audio',id=1,lang='en'}}
props['audio-device']='auto';props.aid='auto'
