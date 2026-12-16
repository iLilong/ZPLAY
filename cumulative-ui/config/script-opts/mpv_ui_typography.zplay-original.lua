-- MPV Update 48: larger interface typography, with existing fit limits.
-- Nominal ASS size is 32 screen pixels; Montserrat Thin weight 100,
-- 0.25px stroke, alpha 0x0D (approximately 95% opacity), same soft gray.
-- Scale only to fit existing bounds.
-- This module does not change subtitles, vector icons, or panel geometry.
local M={px=32,family='Montserrat Thin',weight=100,stroke=0,alpha=13,color='D0D0D0'}

-- scale = screen pixels per unit in the caller's ASS coordinate space.
function M.size(scale,cap)
    scale=math.max(0.001,scale or 1)
    return math.max(1,math.min(M.px/scale,cap or math.huge))
end

function M.ass(scale,cap,color)
    scale=math.max(0.001,scale or 1)
    -- Retain the functional orange active-value accent, not competing
    -- sizes/weights/opacities for primary and secondary gray text.
    color=color=='008CFB' and color or M.color
    return string.format(
        '{\\fn%s\\fs%.6f\\b%d\\bord%.6f\\3c&H%s&\\3a&H%02X&\\shad0\\blur0\\1c&H%s&\\1a&H%02X&}',
        M.family,M.size(scale,cap),M.weight,M.stroke/scale,color,M.alpha,color,M.alpha)
end

return M
