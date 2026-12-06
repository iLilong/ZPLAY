-- Mock the mpv Lua public API. Validate shader toggle and preserving others.
local shader = arg[1]
local current = {'base.glsl'}
local pressed, handler, message
package.loaded.mp = {
  command_native=function(cmd) assert(cmd[1]=='expand-path'); return shader end,
  get_property_native=function(prop) assert(prop=='glsl-shaders'); return current end,
  set_property_native=function(prop, value) assert(prop=='glsl-shaders'); current=value; return true end,
  osd_message=function(msg) message=msg end,
  register_script_message=function(name,fn) assert(name=='toggle'); handler=fn end,
  add_key_binding=function(key,name,fn) assert(key=='Ctrl+Alt+Shift+m'); pressed=fn end
}
dofile(arg[2])
assert(pressed==handler)
pressed();assert(#current==2 and current[1]=='base.glsl' and current[2]==shader and message:find('ON'))
pressed();assert(#current==1 and current[1]=='base.glsl' and message:find('OFF'))
current={};pressed();assert(#current==1 and current[1]==shader)
pressed();assert(#current==0)
current={'original.glsl',shader,'third.glsl'};pressed()
assert(#current==2 and current[1]=='original.glsl' and current[2]=='third.glsl')
print('PASS: Action Detail on/off; other shaders and ordering preserved.')
