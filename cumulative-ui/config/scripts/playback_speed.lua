-- MPV ModernZ - shared vertical speed and volume sliders
-- No third-party plugins; MPV's own playback properties are the source of truth.
local mp = require 'mp'
local assdraw = require 'mp.assdraw'
local ui_type = dofile(mp.command_native({'expand-path','~~/script-opts/mpv_ui_typography.lua'}))
local MIN_SPEED, MAX_SPEED, STEPS = -3.0, 3.0, 60
local ZERO_INDEX, NORMAL_INDEX = 30, 40
local visible, dragging = false, false
local panel_mode = "speed"
local overlay = mp.create_osd_overlay('ass-events')
overlay.z = 4200
local dimensions = {}
local draw
local redraw_timer
local value_timer, value_visible
local VALUE_HOLD = 0.9
-- Coalesce high-frequency pointer and property notifications into one
-- overlay refresh per display step. Opening stays immediate.
local function request_draw()
    if not visible or not draw then return end
    if not redraw_timer then
        redraw_timer=mp.add_timeout(1/60,function() if visible then draw() end end)
    elseif not redraw_timer:is_enabled() then
        redraw_timer.timeout=1/60
        redraw_timer:resume()
    end
end

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function direction()
    local value=mp.get_property('play-direction','forward')
    return (value=='backward' or value=='-') and 'backward' or 'forward'
end
local function signed_speed()
    if mp.get_property_bool('pause',false) then return 0 end
    local magnitude=mp.get_property_number('speed',1) or 1
    return clamp(direction()=='backward' and -magnitude or magnitude,MIN_SPEED,MAX_SPEED)
end
local function speed_index()
    return clamp(math.floor((signed_speed()-MIN_SPEED)*10+0.5),0,STEPS)
end
local function get_speed()
    return MIN_SPEED + speed_index()/10
end
local function set_direction(desired)
    if direction()==desired then return true end
    return mp.set_property('play-direction',desired)
end
local function can_reverse()
    local path=mp.get_property('path','')
    return path~='' and not path:match('^%a[%w+.-]*://') and mp.get_property_bool('seekable',false)
end
local function apply_speed(value, keep_paused)
    value=clamp(value,MIN_SPEED,MAX_SPEED)
    local function fail(text)
        mp.osd_message(text,3)
        return false
    end
    if math.abs(value)<0.05 then
        if not mp.set_property_bool('pause',true) then return fail('Could not pause playback.') end
        return true
    end
    local wanted=value<0 and 'backward' or 'forward'
    if value<0 and not can_reverse() then
        return fail('Reverse unavailable: use a seekable local file.')
    end
    local old_direction=direction()
    local old_speed=mp.get_property_number('speed',1) or 1
    if not set_direction(wanted) then
        return fail('This ZPLAY build cannot change playback direction.')
    end
    -- MPV speed is a positive magnitude; sign is the real playback direction.
    if not mp.set_property_number('speed',math.abs(value)) then
        set_direction(old_direction)
        return fail('Could not change playback speed.')
    end
    if not keep_paused and not mp.set_property_bool('pause',false) then
        mp.set_property_number('speed',old_speed)
        set_direction(old_direction)
        return fail('Could not resume playback.')
    end
    return true
end
local function set_index(index)
    index=clamp(math.floor(index+0.5),0,STEPS)
    -- Avoid redundant reconfiguration when a mouse-move repeats a step.
    if index~=speed_index() then apply_speed(MIN_SPEED+index/10,false) end
    request_draw()
end
local function normal()
    apply_speed(1,true)
    request_draw()
end
local function step(delta)
    -- Legacy speed shortcuts continue to adjust forward playback speed.
    local speed=mp.get_property_number('speed',1) or 1
    apply_speed(clamp(math.floor((speed+delta)*10+0.5)/10,0.1,3),true)
    request_draw()
end
local function signed_label(value)
    if math.abs(value)<0.05 then return '0' end
    return string.format('%+.1f',value):gsub('%.0$','')
end

-- Volume uses MPV's existing limit; never enable amplification or change
-- volume-max. Muted playback reads as zero; explicit positive adjustment
-- restores sound. The 1% increments preserve precise mouse/keyboard input.
local function volume_max()
    return math.max(1, math.floor(mp.get_property_number('volume-max',100) or 100))
end
local function volume_index()
    if mp.get_property_bool('mute',false) then return 0 end
    return clamp(math.floor((mp.get_property_number('volume',0) or 0)+0.5),0,volume_max())
end
local function slider_steps()
    return panel_mode=='volume' and volume_max() or STEPS
end
local function slider_index()
    return panel_mode=='volume' and volume_index() or speed_index()
end
local function reset_index()
    return panel_mode=='volume' and math.min(volume_max(),100) or NORMAL_INDEX
end
local function set_slider_index(index)
    if panel_mode~='volume' then set_index(index);return end
    local value=clamp(math.floor(index+0.5),0,volume_max())
    if value~=mp.get_property_number('volume',0) then
        if not mp.set_property_number('volume',value) then return end
    end
    if value>0 and mp.get_property_bool('mute',false) then
        mp.set_property_bool('mute',false)
    end
    request_draw()
end
-- Show only the actual current value during an explicit interaction.
-- The readout is drawn on the video, outside the charcoal panel.
local function clear_value()
    value_visible=false
    if value_timer then value_timer:kill() end
end
local function show_value()
    value_visible=true
    if not value_timer then
        value_timer=mp.add_timeout(VALUE_HOLD,function()
            if dragging then return end
            value_visible=false
            request_draw()
        end)
    else
        value_timer:kill()
        value_timer.timeout=VALUE_HOLD
        value_timer:resume()
    end
    request_draw()
end

-- Exactly the equalizer's ASS palette, rounded shapes and shared Montserrat typography.
local function box(a,x1,y1,x2,y2,color,r,alpha)
    a:new_event();a:an(7);a:pos(x1,y1)
    a:append('{\\bord0\\shad0\\1c&H'..color..'&'..(alpha and ('\\1a&H'..alpha..'&') or '')..'}')
    a:draw_start()
    if r and r>0 then a:round_rect_cw(0,0,x2-x1,y2-y1,r)
    else a:rect_cw(0,0,x2-x1,y2-y1) end
    a:draw_stop()
end
local function label(a,x,y,text,size,anchor,color)
    a:new_event();a:an(anchor or 4);a:pos(x,y)
    a:append(ui_type.ass(dimensions.sc,size,color))
    a:append(text)
end
local function measure()
    local w,h=mp.get_osd_size()
    if not w or not h or w<100 or h<100 then return nil end
    -- Narrow the background to 40 virtual units; preserve height and track length.
    -- Center the track both horizontally and vertically. Match the floating seekbar's
    -- nominal screen-pixel thickness (2.2) and round handle radius (4.2).
    -- The caps keep the control proportional on very small windows.
    local sc=math.min(w/760,h/460,1.5)
    local W,H=w/sc,h/sc
    local pw,ph=40,400
    local x,y=(W-pw)/2,(H-ph)/2
    local track_half=math.min(0.75/sc,1.5)
    local handle_radius=math.min(4.2/sc,8.4)
    local track_length=292
    local top=y+(ph-track_length)/2
    return {W=W,H=H,sc=sc,x=x,y=y,w=pw,h=ph,tx=x+pw/2,top=top,bottom=top+track_length,
        track_half=track_half,handle_radius=handle_radius}
end

local function draw_track(a,l,y1,y2,color,alpha)
    if y2<=y1 then return end
    local r=l.track_half
    box(a,l.tx-r,y1,l.tx+r,y2,color,math.min(r,(y2-y1)/2),alpha)
end

-- Tick marks only: restore familiar half-speed / percentage reference
-- points without restoring any text. One ASS vector event for both sides.
local function volume_ticks(maximum)
    local desired=maximum/5
    local step=1
    for _,candidate in ipairs({1,2,5,10,20,25,50,100,200,250,500,1000}) do
        if math.abs(candidate-desired)<math.abs(step-desired) then step=candidate end
    end
    if desired>1000 then step=math.max(1,math.floor(desired+0.5)) end
    local result={0}
    for i=step,maximum-1,step do
        if maximum-i>=step*0.45 then result[#result+1]=i end
    end
    result[#result+1]=maximum
    return result
end

local function draw_ticks(a,l,count)
    local ticks={}
    if panel_mode=='volume' then
        ticks=volume_ticks(count)
    else
        for i=0,STEPS,5 do ticks[#ticks+1]=i end
    end
    local inner=l.track_half+math.min(1.4/l.sc,2.8)
    local outer=math.max(inner+1,math.min(6.2/l.sc,10))
    local half=math.min(0.5/l.sc,1)
    -- Match the charcoal interface's muted gray without altering the rail.
    a:new_event();a:an(7);a:pos(l.x,l.y)
    a:append('{\\bord0\\shad0\\1c&HD0D0D0&\\1a&H80&}')
    a:draw_start()
    for _,v in ipairs(ticks) do
        local y=l.top-l.y+(count-v)/count*(l.bottom-l.top)
        local x=l.tx-l.x
        a:rect_cw(x-outer,y-half,x-inner,y+half)
        a:rect_cw(x+inner,y-half,x+outer,y+half)
    end
    a:draw_stop()
end

local function draw_handle(a,l,cy)
    local r=l.handle_radius
    box(a,l.tx-r*1.4,cy-1.6/l.sc,l.tx+r*1.4,cy+1.6/l.sc,'D0D0D0',0,'00')
end

draw=function()
    if not visible then return end
    local l=measure()
    if not l then return end
    dimensions=l
    local a=assdraw.ass_new()
    local count=slider_steps()
    local index=slider_index()
    local cy=l.top+(count-index)/count*(l.bottom-l.top)
    box(a,l.x,l.y,l.x+l.w,l.y+l.h,'23170B',11,'00')
    -- Both modes share the seekbar's fine bronze line and round orange
    -- handle. Keep the previous equalizer-style charcoal surface.
    draw_track(a,l,l.top,l.bottom,'766A62','00')
    draw_ticks(a,l,count)
    if panel_mode=='volume' then
        draw_track(a,l,cy,l.bottom,'D8B9D5','00')
    else
        local zero=(l.top+l.bottom)/2
        draw_track(a,l,math.min(cy,zero),math.max(cy,zero),'D8B9D5','00')
    end
    draw_handle(a,l,cy)
    if value_visible then
        local value=panel_mode=='volume' and (tostring(index)..'%') or (signed_label(get_speed())..'x')
        label(a,l.x+l.w+14,cy,value,nil,4,'008CFB')
    end
    local rx,ry=math.floor(l.W),math.floor(l.H)
    if overlay.res_x~=rx or overlay.res_y~=ry or overlay.data~=a.text then
        overlay.res_x,overlay.res_y=rx,ry
        overlay.data=a.text;overlay:update()
    end
end

local function close(no_resume)
    if not visible then return end
    visible = false
    dragging = false
    clear_value()
    if redraw_timer then redraw_timer:kill() end
    for _, key in ipairs({'ps_mouse','ps_move','ps_left','ps_right','ps_up',
        'ps_down','ps_reset','ps_enter','ps_escape','ps_wheel_up','ps_wheel_down'}) do
        mp.remove_key_binding(key)
    end
    overlay.data = ''
    overlay:update()
  if not no_resume then mp.commandv('script-message-to','media_library','resume') end
end

local function mouse()
    local x,y=mp.get_mouse_pos()
    local l=dimensions
    if not x or not y or not l.sc then return nil,nil end
    return x/l.sc,y/l.sc
end
local function mouse_index()
    local _,y=mouse()
    local l=dimensions
    if not y then return nil end
    local count=slider_steps()
    return clamp(math.floor((l.bottom-y)/(l.bottom-l.top)*count+0.5),0,count)
end
local function click_inside_track()
    local x,y=mouse()
    local l=dimensions
    -- The active width follows the narrowed panel. Touching outside it
    -- must dismiss the overlay, not silently change speed or volume.
    return x and y and x>=l.x and x<=l.x+l.w
        and y>=l.top-13 and y<=l.bottom+13
end

local function open(requested)
    panel_mode=requested=='volume' and 'volume' or 'speed'
    clear_value()
    mp.commandv('script-message-to','media_library','suspend')
    if visible then dragging=false;if redraw_timer then redraw_timer:kill() end;draw();return end
    -- The Cinema Menu can be reopened after the slider closes; avoid overlapping both.
    mp.commandv('script-message-to', 'cinema_menu', 'close-no-resume')
    mp.commandv('script-message', 'hide-picture-sliders')
    mp.commandv('script-message-to','audio_equalizer','close-no-resume')
    visible = true
    dragging = false
    draw()
    mp.add_forced_key_binding('MBTN_LEFT', 'ps_mouse', function(e)
        if e.event == 'down' or e.event == 'press' then
            if click_inside_track() then
                -- A single touch-generated press must not leave drag active.
                dragging = e.event == 'down'
                set_slider_index(mouse_index() or reset_index())
                show_value()
            else
                local mx, my = mouse()
                local l = dimensions
                if mx and my and (mx < l.x or mx > l.x+l.w or my < l.y or my > l.y+l.h) then
                    close()
                end
            end
        elseif e.event == 'up' then
            if dragging then
                local v=mouse_index()
                if v then set_slider_index(v) end
                show_value()
            end
            dragging = false
        end
    end, {complex=true})
    mp.add_forced_key_binding('MOUSE_MOVE', 'ps_move', function()
        if dragging then
            local v = mouse_index()
            if v then set_slider_index(v);show_value() end
        end
    end)
    mp.add_forced_key_binding('LEFT', 'ps_left', function() set_slider_index(slider_index()-1);show_value() end, {repeatable=true})
    mp.add_forced_key_binding('RIGHT', 'ps_right', function() set_slider_index(slider_index()+1);show_value() end, {repeatable=true})
    mp.add_forced_key_binding('UP', 'ps_up', function() set_slider_index(slider_index()+1);show_value() end, {repeatable=true})
    mp.add_forced_key_binding('DOWN', 'ps_down', function() set_slider_index(slider_index()-1);show_value() end, {repeatable=true})
    mp.add_forced_key_binding('r', 'ps_reset', function() set_slider_index(reset_index());show_value() end)
    mp.add_forced_key_binding('ENTER', 'ps_enter', close)
    mp.add_forced_key_binding('ESC', 'ps_escape', close)
    mp.add_forced_key_binding('WHEEL_UP', 'ps_wheel_up', function() set_slider_index(slider_index()+1);show_value() end)
    mp.add_forced_key_binding('WHEEL_DOWN', 'ps_wheel_down', function() set_slider_index(slider_index()-1);show_value() end)
end

mp.register_script_message('open', function() open('speed') end)
mp.register_script_message('open-volume', function() open('volume') end)
mp.register_script_message('close', close)
mp.register_script_message('toggle', function() if visible and panel_mode=='speed' then close() else open('speed') end end)
mp.register_script_message('reset',normal)
mp.register_script_message('forward',function(v)
    local n=tonumber(v)
    if n then apply_speed(clamp(n,0.1,3),true);request_draw() end
end)
mp.register_script_message('step',function(v)step(tonumber(v) or 0)end)
mp.observe_property('volume', 'number', function() if visible and panel_mode=='volume' then request_draw() end end)
mp.observe_property('volume-max', 'number', function() if visible and panel_mode=='volume' then request_draw() end end)
mp.observe_property('mute', 'bool', function() if visible and panel_mode=='volume' then request_draw() end end)
mp.observe_property('speed', 'number', request_draw)
mp.observe_property('play-direction', 'string', request_draw)
mp.observe_property('pause', 'bool', request_draw)
mp.observe_property('osd-dimensions', 'native', request_draw)
mp.register_event('shutdown', close)
