
assert(speed_text(1)=='1x' and speed_text(1.2)=='1.2x' and speed_text(1.3)=='1.3x' and speed_text(-1.2)=='-1.2x' and speed_text(0)=='0x')
open('playback');assert(visible and #choices==5)
assert(choices[5].action=='speed-inline')
assert(overlay.data:find('1x',1,true) and not overlay.data:find('Current speed',1,true))
selected=5;redraw()
local function getbar()
 for _,b in ipairs(hit)do if b.index==5 then assert(b.bx and b.bw);return b end end
 error('missing speed bar')
end
local b=getbar();mx,my=b.bx+b.bw*.7,(b.y0+b.y1)/2
keys.MBTN_LEFT({event='press'});assert(visible and page=='playback' and math.abs(props.speed-1.2)<.0001)
assert(overlay.data:find('1.2x',1,true))
keys.RIGHT();assert(math.abs(props.speed-1.3)<.0001 and visible)
keys.LEFT();assert(math.abs(props.speed-1.2)<.0001 and page=='playback')
b=getbar();mx,my=b.bx+b.bw*.5,(b.y0+b.y1)/2
keys.MBTN_LEFT({event='down'});assert(props.pause==true and speed_drag)
mx=b.bx+b.bw*.25;keys.MOUSE_MOVE();assert(props['play-direction']=='backward' and math.abs(props.speed-1.5)<.0001 and not props.pause)
keys.MBTN_LEFT({event='up'});assert(not speed_drag)
mx=b.bx+b.bw*(2/3);keys.MBTN_LEFT({event='press'});assert(props['play-direction']=='forward' and math.abs(props.speed-1)<.0001)
props.path='https://example.com/movie';mx=b.bx+b.bw*.25
keys.MBTN_LEFT({event='press'});assert(props['play-direction']=='forward' and props.osd:find('Reverse unavailable'))
assert(visible)
keys.BS();assert(page=='main' or not visible)
if visible then keys.ESC()end
assert(not visible)

open();assert(#choices==5)
for i,t in ipairs({'Playback','Video','Audio','Subtitle','Tools'})do assert(choices[i].title==t)end
selected=5;redraw();keys.ENTER();assert(page=='tools')
local p,pl,mn
for i,r in ipairs(choices)do if r.title=='Properties' then p=i elseif r.title=='Playlist' then pl=i elseif r.title=='Menu' then mn=i end;assert(r.title~='Speed')end
assert(p and pl and mn);selected=mn;redraw();keys.ENTER();assert(page=='main')
keys.ESC();assert(not visible)
