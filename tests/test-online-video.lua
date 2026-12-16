-- Runs in the native ZPLAY Lua runtime (or standalone Lua) with a mocked
-- player API. Verify editing, quality caps, queue retention and error recovery.
local native_ok, native_mp = pcall(require,'mp')
local function run()
    local bindings, messages, events, hooks, timers, calls, props = {},{},{},{},{},{},{}
    local last_data
    local overlay={update=function(self) last_data=self.data end,remove=function() last_data=nil end}
    local function set(k,v) props[k]=v;return true end
    props['clipboard/text']='https://www.youtube.com/watch?v=example&x=1'
    local mp={
        create_osd_overlay=function()return overlay end,
        register_script_message=function(k,v) messages[k]=v end,
        add_forced_key_binding=function(_,name,fn)bindings[name]=fn end,
        remove_key_binding=function(name)bindings[name]=nil end,
        get_osd_size=function()return 1280,720 end,
        get_mouse_pos=function()return 0,0 end,
        get_property=function(k,d)return props[k]~=nil and props[k] or d end,
        get_property_bool=function(k,d)if props[k]==nil then return d end;return props[k]end,
        get_property_number=function(k,d)return props[k]~=nil and props[k] or d end,
        set_property=set,set_property_native=set,set_property_bool=set,
        command_native=function(a)if a[1]=='escape-ass' then return a[2] end end,
        commandv=function(...)calls[#calls+1]={...};return true end,
        add_timeout=function(_,fn)timers[#timers+1]=fn end,
        register_event=function(k,v)events[k]=v end,
        add_hook=function(k,p,v)assert(p==5);hooks[k]=v end,
        observe_property=function()end,
        msg={info=function()end}
    }
    package.loaded.mp=mp
    package.loaded['mp.assdraw']={ass_new=function()
        local a={text=''}
        for _,k in ipairs({'new_event','pos','an','draw_start','rect_cw','round_rect_cw','draw_stop'}) do a[k]=function()end end
        a.append=function(self,s)self.text=self.text..s end
        return a
    end}
    dofile('release-overlay/config/scripts/online_video.lua')
    local function press(name,...)assert(bindings['zplay_online_'..name],name)(...)end
    local function has_command(name,...)
        local args={...}
        for _,c in ipairs(calls) do
            if c[1]==name then
                local match=true
                for i,v in ipairs(args) do if v~=c[i+1] then match=false end end
                if match then return true end
            end
        end
        return false
    end
    messages.open()
    assert(last_data:find('Online video',1,true) and last_data:find('Montserrat Thin',1,true))
    assert(last_data:find('\\bord0\\shad0\\blur0',1,true))
    press('submit')
    assert(last_data:find('Enter a valid HTTP',1,true))
    press('paste')
    assert(last_data:find('https://',1,true))
    press('quality_next');press('quality_next');press('quality_next');press('quality_next')
    press('submit')
    assert(has_command('loadfile',props['clipboard/text'],'replace') and not last_data)
    props.path=props['clipboard/text']
    hooks.on_load()
    assert(props['file-local-options/ytdl-format']=='bestvideo*[height<=720]+bestaudio/best[height<=720]')
    assert(props['user-data/zplay/online-quality']==true)
    props['video-params/h']=720
    events['file-loaded']()
    props['seekable']=true;props['time-pos']=123.25;props['pause']=true
    messages.open()
    assert(last_data:find('720p',1,true))
    press('quality_prev')
    calls={}
    press('submit')
    assert(has_command('playlist-play-index','current') and not has_command('loadfile'))
    hooks.on_load()
    assert(props['file-local-options/ytdl-format']=='bestvideo*[height<=1080]+bestaudio/best[height<=1080]')
    assert(props['file-local-options/vid']=='auto')
    events['file-loaded']()
    assert(has_command('seek','123.25','absolute+exact') and props.pause==true)
    messages.open();press('cancel');assert(not last_data and next(bindings)==nil)
    props.path='C:/local.mp4';hooks.on_load()
    assert(props['user-data/zplay/online-quality']==false)
    props['clipboard/text']='https://vk.com/video-1_2'
    messages.paste();press('submit')
    assert(has_command('loadfile',props['clipboard/text'],'replace'))
    props.path=props['clipboard/text'];hooks.on_load();props['idle-active']=true
    events['end-file']({reason='error'})
    -- Timer registered by end-file restores a useful retry panel.
    timers[#timers]()
    assert(last_data:find('Could not play this link',1,true))
    press('select');press('text',{event='press',key_text='x'});press('submit')
    assert(last_data:find('Enter a valid HTTP',1,true))
    press('cancel')
    print('PASS: online URL launcher, thin text, cap selection, same-entry reload, seek/pause, error retry and local-file isolation.')
end
local function read_source(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local function run_cumulative()
    -- Run all mocks separately; restore global dofile after each mocked panel.
    local original_dofile=dofile
    local compile=loadstring or load
    assert(compile(read_source('tests/cumulative/hub.lua'),'cumulative-hub'))()
    for _,entry in ipairs({{'menu','cinema_menu.lua'},{'panel','zplay_panels.lua'}}) do
        local prefix='tests/cumulative/'..entry[1]
        local source=read_source(prefix..'-mock.lua')..'\n'..
            read_source('cumulative-ui/config/scripts/'..entry[2])..'\n'..
            read_source(prefix..'-assert.lua')
        local ok,err=pcall(assert(compile(source,entry[1])))
        dofile=original_dofile
        assert(ok,err)
        print('PASS cumulative '..entry[1]..' controls')
    end
end
local ok,err=xpcall(function()run();run_cumulative()end,debug.traceback)
if not ok then print(err) end
if native_ok then native_mp.commandv('quit',ok and '0' or '1')
elseif not ok then error(err) end
