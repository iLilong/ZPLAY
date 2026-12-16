-- Ctrl+O native Windows media file picker for MPV.
-- Local-only; reuses the same trust boundaries as subtitle_picker.lua.
local mp = require 'mp'
local utils = require 'mp.utils'
local busy = false
local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function decode_base64(s)
    s = (s or ''):gsub('%s+', '')
    if s == '' or #s % 4 ~= 0 or s:find('[^A-Za-z0-9+/=]') then return nil end
    local out = {}
    for i = 1, #s, 4 do
        local c1, c2, c3, c4 = s:sub(i, i+3):byte(1, 4)
        local p1 = B64:find(string.char(c1), 1, true)
        local p2 = B64:find(string.char(c2), 1, true)
        local p3 = c3 == 61 and 1 or B64:find(string.char(c3), 1, true)
        local p4 = c4 == 61 and 1 or B64:find(string.char(c4), 1, true)
        if not p1 or not p2 or not p3 or not p4 then return nil end
        local num = (p1-1)*262144 + (p2-1)*4096 + (p3-1)*64 + (p4-1)
        out[#out+1] = string.char(math.floor(num / 65536) % 256)
        if c3 ~= 61 then out[#out+1] = string.char(math.floor(num / 256) % 256) end
        if c4 ~= 61 then out[#out+1] = string.char(num % 256) end
    end
    return table.concat(out)
end
local function open_file(mode)
    mode=mode or "open"
    if busy then return end
    if package.config:sub(1,1) ~= '\\' then
        mp.osd_message('Native file picker requires Windows', 4)
        mp.commandv('script-message-to','media_library','picker-done')
        return
    end
    local script = mp.command_native({'expand-path','~~/script-opts/media_file_dialog.ps1'})
    if not script or not utils.file_info(script) then
        mp.osd_message('Missing media_file_dialog.ps1', 4)
        mp.commandv('script-message-to','media_library','picker-done')
        return
    end
    local current = mp.get_property('path','')
    local initial_dir = ''
    if current ~= '' and not current:find('://',1,true) then
        local expanded = mp.command_native({'normalize-path',current}) or current
        initial_dir = select(1,utils.split_path(expanded)) or ''
    end
    busy = true
    mp.commandv('script-message-to','media_library','suspend')
    local was_paused = mp.get_property_bool('pause', false)
    local was_fullscreen = mp.get_property_bool('fullscreen', false)
    mp.set_property_bool('pause',true)
    if was_fullscreen then mp.set_property_bool('fullscreen',false) end
    local function restore()
        if was_fullscreen then mp.set_property_bool('fullscreen',true) end
        mp.set_property_bool('pause',was_paused)
        busy = false
    end
    local job, start_error = mp.command_native_async({
        name='subprocess',
        args={'powershell.exe','-NoLogo','-NoProfile','-NonInteractive','-STA','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',script,'-InitialDirectory',initial_dir,'-Mode',mode},
        playback_only=false,capture_stdout=true,capture_stderr=true
    }, function(success,result,err)
        restore()
        if not success or type(result) ~= 'table' or result.status ~= 0 then
            mp.msg.error('Media picker failed: '..tostring(result and result.stderr or err))
            mp.osd_message('Open Media failed; check ZPLAY log',3)
            mp.commandv('script-message-to','media_library','picker-done')
            return
        end
        local paths={}
        for token in (result.stdout or ''):gmatch('MPV_MEDIA:([A-Za-z0-9+/=]+)') do
            local path=decode_base64(token)
            if path and path~='' then paths[#paths+1]=path end
        end
        if mode=='saved-add' then
            mp.commandv('script-message-to','media_library','saved-add-done',utils.format_json(paths) or '[]')
            return
        end
        if mode=='library-music' or mode=='library-video' or mode=='library-photos' then
            mp.commandv('script-message-to','media_library','library-folder',mode:sub(9),paths[1] or '')
            return
        end
        if #paths==0 then mp.commandv('script-message-to','media_library','picker-done');return end
        for i,path in ipairs(paths) do
            mp.commandv('loadfile',path,(i==1 and mode~='append') and 'replace' or 'append-play')
        end
        -- A file load closes the panel automatically; appending while playing leaves playback intact.
        mp.commandv('script-message-to','media_library','picker-done')
    end)
    if not job and start_error then
        restore()
        mp.msg.error('Could not launch media file dialog: '..tostring(start_error))
        mp.commandv('script-message-to','media_library','picker-done')
    end
end
mp.register_script_message('open',function()open_file('open')end)
mp.register_script_message('folder',function()open_file('folder')end)
mp.register_script_message('append',function()open_file('append')end)

mp.register_script_message('library-music',function()open_file('library-music')end)
mp.register_script_message('library-video',function()open_file('library-video')end)
mp.register_script_message('saved-add',function()open_file('saved-add')end)

mp.register_script_message('library-photos',function()open_file('library-photos')end)
