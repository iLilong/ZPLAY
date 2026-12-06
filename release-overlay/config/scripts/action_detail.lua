-- ZPLAY opt-in Action Detail. Only the new shader is toggled; all other
-- picture and power-mode settings are left intact.
local mp = require 'mp'
local path = mp.command_native({'expand-path','~~/shaders/ActionDetail.glsl'})
local function toggle()
    if type(path) ~= 'string' or path == '' then
        mp.osd_message('Action Detail shader unavailable',3); return
    end
    local list = mp.get_property_native('glsl-shaders')
    if type(list) ~= 'table' then
        mp.osd_message('Action Detail requires the GPU renderer',3); return
    end
    local updated, found = {}, false
    for _,item in ipairs(list) do
        if item == path or item == '~~/shaders/ActionDetail.glsl' then
            found = true
        else
            updated[#updated+1] = item
        end
    end
    if not found then
        local f = io.open(path,'rb')
        if not f then mp.osd_message('Action Detail shader file missing',3); return end
        f:close()
        updated[#updated+1] = path
    end
    -- Native path list avoids quoting issues for spaces in user directories.
    local ok,err = mp.set_property_native('glsl-shaders',updated)
    if not ok then
        mp.osd_message('Action Detail could not be applied: '..tostring(err),3); return
    end
    mp.osd_message(found and 'Action Detail OFF' or 'Action Detail ON (detail enhancement)',2.5)
end
mp.register_script_message('toggle',toggle)
mp.add_key_binding('Ctrl+Alt+Shift+m','toggle-action-detail',toggle)
