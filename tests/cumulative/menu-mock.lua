
local keys={}
local W,H=1920,1080
local mx,my=100,100
package.loaded.mp={
 command_native=function()return '' end,
 create_osd_overlay=function()return {update=function()end}end,
 register_script_message=function()end,register_event=function()end,
 get_property=function(k,d)return d end,
 get_property_native=function(k,d)return d end,
 get_property_bool=function(k,d)return d end,
 get_property_number=function(k,d)return d end,
 get_osd_size=function()return W,H end,
 get_mouse_pos=function()return mx,my end,
 commandv=function()end,
 add_forced_key_binding=function(k,n,f)keys[k]=f end,
 remove_key_binding=function()end,
}
package.loaded['mp.assdraw']={ass_new=function()
 return setmetatable({text='',append=function(self,t)self.text=self.text..t end},{__index=function()return function()end end})
end}
dofile=function()return {px=32,ass=function()return ''end}end

local props={speed=1,pause=false,['play-direction']='forward',path='C:/movie.mp4',seekable=true}
local messages={}
local mp=package.loaded.mp
mp.get_property=function(k,d)return props[k]~=nil and tostring(props[k]) or d end
mp.get_property_number=function(k,d)return tonumber(props[k]) or d end
mp.get_property_bool=function(k,d)if props[k]==nil then return d end;return props[k]==true end
mp.set_property=function(k,v)props[k]=v;return true end
mp.set_property_number=function(k,v)props[k]=v;return true end
mp.set_property_bool=function(k,v)props[k]=v;return true end
mp.osd_message=function(t)props.osd=t end
mp.register_script_message=function(n,f)messages[n]=f end
mp.add_key_binding=function(k,n,f)keys[k]=f end
