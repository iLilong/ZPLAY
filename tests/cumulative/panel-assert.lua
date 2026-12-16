
local function index(label)
 for i,r in ipairs(rows)do if r.label==label then return i,r end end
end
local function has_arrow()
 for _,t in ipairs(draw)do if t:find('‹',1,true) or t:find('›',1,true) then return true end end
 return false
end
messages.audio()
assert(not index('Mute') and not index('Apply'))
assert(rows[#rows].label=='Reset' and rows[#rows].action)
assert(not has_arrow(),'Audio chevrons still rendered')
local i,r=index('Output device');assert(i and r.options)
selected=i;render();binds.RIGHT();assert(props['audio-device']=='speaker' and visible)
selected=index('Audio track');render();binds.ENTER();assert(props.aid=='1' and visible)
selected=index('Audio output');render();binds.RIGHT();assert(visible)
assert(not has_arrow(),'Audio chevrons still rendered')
props['user-data/zplay/eq/1']=6;props['user-data/cinema/dialogue']=12;props['audio-delay']=1
selected=index('Reset');render();binds.ENTER()
assert(props['user-data/zplay/eq/1']==0 and props['user-data/cinema/dialogue']==0 and tonumber(props['audio-delay'])==0 and props.volume==19 and visible)
assert(not has_arrow(),'Reset chevron still rendered')
if rows[1].label=='Audio Mode' then assert(rows[#rows].section=='Actions');local _,r=index('Volume');if r then assert(r.section=='Playback')end end
messages.video();assert(not index('Apply') and not index('Rendering quality'))

assert(rows[#rows].label=='Reset')
assert(not has_arrow())
binds.BS();assert(not visible)
messages.audio();assert(visible)
local v,r=index('Volume');assert(v and r.lo==0 and r.hi==100 and not r.action)
selected=v;render();binds.RIGHT();assert(props.volume==20)
binds.ESC();assert(not visible)
