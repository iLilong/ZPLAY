-- MPV: comparison, three persistent picture slots, dialogue EQ.
-- Picture effects are display-side approximations, not source restoration.
local msg = require 'mp.msg'
local vars = {'brightness','contrast','gamma','saturation','hue','deband','glsl-shaders','glsl-shader-opts'}
local snapshots = {}
local compare_state = nil
local slots_path = mp.command_native({'expand-path','~~/script-opts/cinema-pro-slots.txt'})
local dialogue_level = 0

local function shader_values()
    local raw = mp.get_property('glsl-shader-opts','') or ''
    local result = {}
    for token in raw:gmatch('[^,]+') do
        local k,v = token:match('^%s*([^=]+)=([^,]+)%s*$')
        if k and v then result[k]=v end
    end
    return result
end
local function snapshot()
    local s = {}
    for _,k in ipairs(vars) do s[k]=mp.get_property(k,'') end
    return s
end
local function restore(s)
    for _,k in ipairs(vars) do
        if s[k] ~= nil and s[k] ~= '' then
            local ok,err=pcall(mp.set_property,k,s[k])
            if not ok then msg.warn(k..': '..tostring(err)) end
        end
    end
end
local function compare_off()
    if not compare_state then return end
    restore(compare_state)
    compare_state=nil
    mp.osd_message('Enhanced picture restored',2)
end
mp.register_script_message('cinema-compare',function()
    if compare_state then compare_off(); return end
    compare_state=snapshot()
    for _,k in ipairs({'brightness','contrast','gamma','saturation','hue'}) do mp.set_property_number(k,0) end
    mp.set_property('glsl-shaders','')
    mp.set_property('deband','no')
    mp.osd_message('Original-style comparison (processing off) - toggle to restore',3)
end)
mp.register_script_message('cinema-ensure-enhanced',compare_off)

-- Slots store simple numeric values and known shader parameter values only.
-- Never evaluate a file as Lua or allow arbitrary properties/commands from file.
local shader_keys={'CAS-scaled/Sharpness','Blackness','TheaterStrength','ShadowDetail','HighlightRecovery','Clarity','ColorTemperature','Vibrance'}
local slot_store={}
local function load_store()
    local f=io.open(slots_path,'r')
    if not f then return end
    for line in f:lines() do
        local slot,k,val=line:match('^(%d+)\t([%w%-/]+)\t([%+%-%.%d]+)$')
        slot=tonumber(slot)
        if slot and slot>=1 and slot<=5 and tonumber(val) then
            slot_store[slot]=slot_store[slot] or {}
            slot_store[slot][k]=tonumber(val)
        end
    end
    f:close()
end
load_store()
local function write_store()
    local f,err=io.open(slots_path,'w')
    if not f then mp.osd_message('Could not save: '..tostring(err),4);return false end
    for i=1,5 do
        local s=slot_store[i]
        if s then
            local ks={}
            for k in pairs(s) do ks[#ks+1]=k end
            table.sort(ks)
            for _,k in ipairs(ks) do f:write(string.format('%d\t%s\t%.4f\n',i,k,s[k])) end
        end
    end
    f:close()
    return true
end
local function safe_slot(s)
    local n=tonumber(s)
    if not n or n~=math.floor(n) or n<1 or n>5 then return nil end
    return n
end
mp.register_script_message('cinema-save',function(s)
    local i=safe_slot(s); if not i then return end
    compare_off()
    local record={}
    for _,k in ipairs({'brightness','contrast','gamma','saturation','hue'}) do
        record[k]=mp.get_property_number(k,0)
    end
    local shaders=shader_values()
    for _,k in ipairs(shader_keys) do record[k]=tonumber(shaders[k]) or 0 end
    slot_store[i]=record
    if write_store() then mp.osd_message('Saved custom picture slot '..i,2) end
end)
mp.register_script_message('cinema-load',function(s)
    local i=safe_slot(s);if not i then return end
    local record=slot_store[i]
    if not record then mp.osd_message('Slot '..i..' is empty - save first',3);return end
    compare_off()
    for _,k in ipairs({'brightness','contrast','gamma','saturation','hue'}) do
        if record[k] then mp.set_property_number(k,math.max(-100,math.min(100,record[k]))) end
    end
    local opts=shader_values()
    for _,k in ipairs(shader_keys) do
        if record[k] then
            local hi=k=='CAS-scaled/Sharpness' and 1 or 100
            local lo=k=='CAS-scaled/Sharpness' and 0 or -100
            opts[k]=string.format('%.3f',math.max(lo,math.min(hi,record[k])))
        end
    end
    local keys={}
    for k in pairs(opts) do keys[#keys+1]=k end
    table.sort(keys)
    local strings={}
    for _,k in ipairs(keys) do strings[#strings+1]=k..'='..opts[k] end
    mp.set_property('glsl-shader-opts',table.concat(strings,','))
    mp.osd_message('Loaded custom picture slot '..i,2)
end)

-- Dialog presence EQ requires decoded PCM; passthrough output will bypass filters.
-- -100 = -4 dB at 2.5 kHz, 0 = off, +100 = +6 dB.
local function set_dialogue(value)
    local n=tonumber(value) or 0
    n=math.max(-100,math.min(100,math.floor(n+0.5)))
    -- Only remove our labeled filter. Do not reset other audio processing.
    pcall(mp.commandv,'af','remove','@cinema_dialogue')
    dialogue_level=n
    mp.set_property_number('user-data/cinema/dialogue',n)
    if n==0 then return end
    if (mp.get_property('audio-spdif','') or '') ~= '' then
        dialogue_level=0
        mp.set_property_number('user-data/cinema/dialogue',0)
        mp.osd_message('Dialogue EQ requires PCM audio; disable HDMI bitstream first',3)
        return
    end
    local db = n>0 and n*0.06 or n*0.04
    local eq=string.format('@cinema_dialogue:lavfi=[equalizer=f=2500:t=q:w=1.3:g=%.2f]',db)
    local ok,err=pcall(mp.commandv,'af','add',eq)
    if not ok then mp.osd_message('Dialogue EQ unavailable: '..tostring(err),3) end
end
mp.register_script_message('cinema-dialogue',set_dialogue)
mp.register_script_message('cinema-dialogue-off',function() set_dialogue(0);mp.osd_message('Dialogue EQ disabled',2) end)
mp.register_event('file-loaded',function()
    -- Maintain the selected dialogue setting when new tracks or media load.
    if dialogue_level~=0 then set_dialogue(dialogue_level) end
end)

mp.observe_property('audio-spdif','string',function(_,value)
    if value and value~='' and dialogue_level~=0 then set_dialogue(0) end
end)
