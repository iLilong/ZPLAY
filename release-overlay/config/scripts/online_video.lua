-- ZPLAY Online Video: persistent launcher, clean URL editing and quality caps.
local mp = require 'mp'
local assdraw = require 'mp.assdraw'
local overlay = mp.create_osd_overlay('ass-events')
overlay.z = 4800
local qualities = {'Best','2160p','1440p','1080p','720p','480p','360p','240p'}
local selected = 1
local active, text, cursor, all_selected, notice = false,'',1,false,''
local keys,hits = {},{}
local request, loaded_url
local font = 'Montserrat Thin'

local function url(s)
    s = (s or ''):match('^%s*(.-)%s*$')
    if #s > 8192 or s:find('[%s%c]') then return nil end
    local scheme,host = s:match('^([Hh][Tt][Tt][Pp][Ss]?)://([^/?#]+)')
    if not host or host:find('@',1,true) then return nil end
    return scheme:lower()..s:sub(#scheme+1)
end
local function current_url()
    local path = mp.get_property('path',''):gsub('^ytdl://','')
    return url(path)
end
local function format(index)
    if index == 1 then return 'bestvideo*+bestaudio/best' end
    local h = qualities[index]:match('^(%d+)')
    return 'bestvideo*[height<='..h..']+bestaudio/best[height<='..h..']'
end
local function prev(p)
    p=math.max(1,p-1)
    while p>1 and (text:byte(p) or 0)>=128 and text:byte(p)<=191 do p=p-1 end
    return p
end
local function next_char(p)
    p=math.min(#text+1,p+1)
    while p<=#text and text:byte(p)>=128 and text:byte(p)<=191 do p=p+1 end
    return p
end
local function clean(s)
    return (s or ''):gsub('[%z\r\n\t%c]','')
end
local function escaping(s)
    return mp.command_native({'escape-ass',s}) or s:gsub('[{}]','')
end
local function render()
    if not active then return end
    local w,h=mp.get_osd_size()
    if not w or not h or w<100 or h<100 then return end
    -- Geometry in screen pixels; the popup never changes the bottom OSC.
    local sc=math.max(0.24,math.min(1,w/744,h/360))
    local W,H=w/sc,h/sc
    local pw,ph=700,315
    local x,y=(W-pw)/2,(H-ph)/2
    local a=assdraw.ass_new()
    hits={}
    local function rect(xx,yy,ww,hh,c,alpha,r)
        a:new_event();a:pos(xx,yy);a:an(7)
        a:append(string.format('{\\bord0\\shad0\\1c&H%s&\\1a&H%02X&}',c,alpha or 0))
        a:draw_start()
        if r and r>0 then a:round_rect_cw(0,0,ww,hh,r) else a:rect_cw(0,0,ww,hh) end
        a:draw_stop()
    end
    local function label(xx,yy,s,size,align,c,clip)
        a:new_event();a:pos(xx,yy);a:an(align or 7)
        a:append(string.format('{\\fn%s\\fs%d\\b0\\bord0\\shad0\\blur0\\1c&H%s&\\1a&H00&}',font,size,c or 'EEEEEE'))
        if clip then a:append(string.format('{\\clip(%d,%d,%d,%d)}',math.floor(clip[1]),math.floor(clip[2]),math.ceil(clip[3]),math.ceil(clip[4]))) end
        a:append(escaping(s))
    end
    local function hit(xx,yy,ww,hh,fn)
        hits[#hits+1]={x=xx*sc,y=yy*sc,w=ww*sc,h=hh*sc,fn=fn}
    end
    local function button(xx,yy,ww,hh,caption,fn,chosen)
        rect(xx,yy,ww,hh,chosen and '54442D' or '3A393C',chosen and 8 or 35,6)
        if chosen then rect(xx+8,yy+hh-3,ww-16,2,'008CFB',0,1) end
        label(xx+ww/2,yy+hh/2,caption,22,5,chosen and 'D0E8FF' or 'EEEEEE')
        hit(xx,yy,ww,hh,fn)
    end
    rect(x,y,pw,ph,'292628',44,13)
    label(x+24,y+20,'Online video',32)
    button(x+pw-55,y+16,38,36,'×',function() mp.commandv('script-message-to','online_video','close') end,false)
    local fx,fy,fw,fh=x+24,y+67,pw-48,53
    rect(fx,fy,fw,fh,'171719',10,7)
    rect(fx+8,fy+fh-2,fw-16,1.5,'008CFB',0,1)
    local cap=math.floor((fw-42)/12)
    local before=text:sub(1,cursor-1)
    local start=math.max(1,#before-cap+1)
    while start<=#text and (text:byte(start) or 0)>=128 and text:byte(start)<=191 do start=start+1 end
    local clip={fx+13,fy+2,fx+fw-13,fy+fh-2}
    if all_selected and text~='' then rect(fx+8,fy+6,fw-16,fh-12,'67563B',15,4) end
    if text=='' then
        label(fx+14,fy+9,'Paste or type a video URL',27,7,'B7B7B7',clip)
    else
        -- Keep the insertion point visible for long URLs. A separate thin caret
        -- avoids the console's bold outline and preserves the unmodified URL.
        local leading=text:sub(start,cursor-1)
        local trailing=text:sub(cursor)
        label(fx+14,fy+9,leading..(all_selected and '' or '|')..trailing,26,7,'FFFFFF',clip)
    end
    hit(fx,fy,fw,fh,function() all_selected=false;cursor=#text+1;render() end)
    label(x+24,y+133,'Video quality',23)
    local bw=(pw-48-7*5)/8
    for i,q in ipairs(qualities) do
        local index=i
        button(x+24+(i-1)*(bw+5),y+165,bw,42,q,function() selected=index;notice='';render() end,i==selected)
    end
    local playing=current_url()
    local vh=mp.get_property_number('video-params/h',0)
    local valid=url(text)
    local same=playing and valid==playing and loaded_url==playing
    local hint=notice~='' and notice or
        (same and vh>0 and ('Playing: '..math.floor(vh)..'p  ·  Choose quality and apply') or
         'YouTube  ·  VK  ·  Direct video links')
    label(x+24,y+224,hint,21,7,'DADADA',{x+24,y+221,x+pw-24,y+255})
    button(x+24,y+262,100,36,'Paste',function() mp.commandv('script-message-to','online_video','paste') end,false)
    button(x+pw-180,y+262,156,36,same and 'Apply quality' or 'Play',function() mp.commandv('script-message-to','online_video','submit') end,true)
    overlay.res_x,overlay.res_y=math.floor(W+0.5),math.floor(H+0.5)
    overlay.data=a.text;overlay:update()
end
local function close(resume)
    if not active then return end
    active=false
    for _,key in ipairs(keys) do mp.remove_key_binding(key) end
    keys={};hits={};overlay:remove()
    mp.commandv('script-message-to','modernz','library-active','no')
    if resume then mp.commandv('script-message-to','media_library','resume') end
end
local function insert(s)
    s=clean(s)
    if all_selected then text='';cursor=1;all_selected=false end
    if #text+#s>8192 then notice='URL is too long';render();return end
    text=text:sub(1,cursor-1)..s..text:sub(cursor)
    cursor=cursor+#s;notice='';render()
end
local function paste()
    pcall(mp.commandv,'update-clipboard','text')
    local s=mp.get_property('clipboard/text','')
    if s=='' then notice='Clipboard is empty';render();return end
    s=s:match('^%s*(.-)%s*$')
    if s:find('[%c]') then notice='Paste one video URL at a time';render();return end
    insert(s)
end
local function submit()
    if not active then return end
    local u=url(text)
    if not u then notice='Enter a valid HTTP or HTTPS video URL';render();return end
    local same=loaded_url==u and current_url()==u
    local r={url=u,quality=selected,reload=same}
    if same then
        r.pause=mp.get_property_bool('pause',false)
        if mp.get_property_bool('seekable',false) then r.time=mp.get_property_number('time-pos') end
    end
    request=r
    close(false)
    local ok
    if same then
        -- Restart this entry, not the whole queue. The on_load hook selects the
        -- new rendition before yt-dlp; file-loaded restores position and pause.
        ok=pcall(mp.commandv,'playlist-play-index','current')
    else
        ok=pcall(mp.commandv,'loadfile',u,'replace')
    end
    if not ok then
        request=nil
        mp.commandv('script-message-to','online_video','failed')
    end
end
local function open(prefill)
    if active then if prefill then paste() end;return end
    text=current_url() or '';cursor=#text+1;all_selected=text~='';notice=''
    active=true
    mp.commandv('script-message-to','cinema_menu','close-no-resume')
    mp.commandv('script-message-to','media_library','suspend')
    mp.commandv('script-message','hide-picture-sliders')
    mp.commandv('script-message-to','playback_speed','close')
    mp.commandv('script-message-to','mpv_style_editor','close')
    mp.commandv('script-message-to','modernz','library-active','yes')
    -- Library suspension can itself emit a library-active=no message.
    mp.add_timeout(0.08,function() if active then mp.commandv('script-message-to','modernz','library-active','yes') end end)
    local function bind(key,name,fn,opts)
        name='zplay_online_'..name;keys[#keys+1]=name
        mp.add_forced_key_binding(key,name,fn,opts or {repeatable=true})
    end
    bind('any_unicode','text',function(info)
        if info.key_text and (info.event=='press' or info.event=='down' or info.event=='repeat') then insert(info.key_text) end
    end,{complex=true,repeatable=true})
    bind('Ctrl+v','paste',function() paste() end)
    bind('Ctrl+a','select',function() all_selected=true;render() end)
    bind('Ctrl+c','copy',function() pcall(mp.set_property,'clipboard/text',text) end)
    bind('Ctrl+x','cut',function() pcall(mp.set_property,'clipboard/text',text);text='';cursor=1;all_selected=false;render() end)
    bind('BS','backspace',function()
        if all_selected then text='';cursor=1;all_selected=false
        elseif cursor>1 then local p=prev(cursor);text=text:sub(1,p-1)..text:sub(cursor);cursor=p end
        render()
    end)
    bind('DEL','delete',function()
        if all_selected then text='';cursor=1;all_selected=false
        elseif cursor<=#text then text=text:sub(1,cursor-1)..text:sub(next_char(cursor)) end
        render()
    end)
    bind('LEFT','left',function() cursor=all_selected and 1 or prev(cursor);all_selected=false;render() end)
    bind('RIGHT','right',function() cursor=all_selected and #text+1 or next_char(cursor);all_selected=false;render() end)
    bind('HOME','home',function() cursor=1;all_selected=false;render() end)
    bind('END','end',function() cursor=#text+1;all_selected=false;render() end)
    bind('TAB','quality_next',function() selected=selected%#qualities+1;render() end)
    bind('Shift+TAB','quality_prev',function() selected=(selected-2)%#qualities+1;render() end)
    bind('ENTER','submit',submit,{repeatable=false})
    bind('ESC','cancel',function() close(true) end,{repeatable=false})
    bind('MBTN_RIGHT','rightclick',function() close(true) end)
    bind('MBTN_LEFT','click',function()
        local x,y=mp.get_mouse_pos()
        if not x or not y then return end
        for _,b in ipairs(hits) do if x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then b.fn();return end end
    end)
    if prefill then paste() else render() end
end
mp.register_script_message('open',function() open(false) end)
mp.register_script_message('paste',function() open(true) end)
mp.register_script_message('close',function() close(true) end)
mp.register_script_message('submit',submit)
mp.register_script_message('failed',function()
    open(false);notice='Could not open video. Check the link or quality.';render()
end)
-- The quality cap is file-local, never changes rendering or local playback.
mp.add_hook('on_load',5,function()
    mp.set_property_native('user-data/zplay/online-quality',false)
    if request and current_url()==request.url then
        request.loading=true
        mp.set_property_native('user-data/zplay/online-quality',true)
        mp.set_property('file-local-options/ytdl-format',format(request.quality))
        if request.reload then
            mp.set_property('file-local-options/vid','auto')
            mp.set_property('file-local-options/aid','auto')
        end
    end
end)
mp.register_event('start-file',function() if active then close(false) end end)
mp.register_event('file-loaded',function()
    loaded_url=current_url()
    if request and request.loading and loaded_url==request.url then
        local r=request;request=nil
        if r.reload then
            if r.time and mp.get_property_bool('seekable',false) then mp.commandv('seek',tostring(r.time),'absolute+exact') end
            mp.set_property_bool('pause',r.pause)
        end
        local actual=mp.get_property_number('video-params/h',0)
        if actual>0 and r.quality>1 and actual>tonumber(qualities[r.quality]:match('%d+')) then
            mp.msg.info('The source supplied a fixed rendition above the requested quality.')
        end
    end
end)
mp.register_event('end-file',function(e)
    loaded_url=nil
    if request and request.loading then
        local r=request;request=nil
        if e.reason=='error' then
            mp.add_timeout(0.15,function()
                if not mp.get_property_bool('idle-active',false) then return end
                open(false);text=r.url;cursor=#text+1;all_selected=false
                notice='Could not play this link. Try Best or a lower quality.';render()
            end)
        end
    end
end)
mp.observe_property('osd-dimensions','native',function() if active then render() end end)
mp.register_event('shutdown',function() close(false) end)
