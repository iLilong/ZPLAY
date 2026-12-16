-- Run exact cumulative UI tests against the assembled runtime in native Lua.
local native_ok,native=pcall(require,'mp')
local function read_source(path)
 local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local function run()
 local original_dofile=dofile
 local compile=loadstring or load
 for _,entry in ipairs({{'menu','cinema_menu.lua'},{'panel','zplay_panels.lua'}}) do
  local prefix='tests/cumulative/'..entry[1]
  local source=read_source(prefix..'-mock.lua')..'\n'..
       read_source('release/config/scripts/'..entry[2])..'\n'..
       read_source(prefix..'-assert.lua')
  local ok,err=pcall(assert(compile(source,entry[1])))
  dofile=original_dofile
  assert(ok,err)
  print('PASS cumulative '..entry[1]..' controls')
 end
end
local ok,err=xpcall(run,debug.traceback)
if not ok then print(err)end
if native_ok then native.commandv('quit',ok and '0' or '1') elseif not ok then error(err)end
