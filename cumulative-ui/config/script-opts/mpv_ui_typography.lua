-- ZPLAY_UI_READABILITY_V1
-- Preserve the original module API, layout, font sizes and non-text rendering.
local mp = require 'mp'
local original = mp.command_native({'expand-path', '~~/script-opts/mpv_ui_typography.zplay-original.lua'})
local ui = dofile(original)
if type(ui) ~= 'table' or type(ui.ass) ~= 'function' then
    error('ZPLAY typography: original module does not expose ass()')
end
local original_ass = ui.ass
local bright = [[{\fnMontserrat\b300\1c&HFFFFFF&\1a&H00&}]]
function ui.ass(...)
    local tags = original_ass(...)
    if type(tags) ~= 'string' or tags == '' then return tags end
    local font = tags:match('\\fn([^\\}]+)')
    if font then
        font = font:lower()
        -- Do not replace dedicated icon/symbol fonts with Montserrat.
        if font:find('symbol', 1, true) or font:find('icon', 1, true)
            or font:find('awesome', 1, true) or font:find('material', 1, true)
            or font:find('wingdings', 1, true) or font:find('webdings', 1, true)
            or font:find('nerd', 1, true) then return tags end
    end
    return tags .. bright
end
return ui
