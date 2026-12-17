-- Exercise the shipping model instead of a second, simulated implementation.
local ns = {}
assert(loadfile("RaidReviewForever/Review.lua"))("RaidReviewForever", ns)
local R = ns.Review
local s = R.new()
local function pull(id, now)
    return s:start(id or 100, "练习首领", 4, now or 10, "12/17 20:00")
end

assert(not s:death(3))
assert(not s:finish(100, 1, 3))
assert(#s.history == 0)
assert(pull())
assert(#s.active.events == 0)
assert(not pull(100, 10.1))
assert(not s:fragment("12/17 20:00"))
s:cast(10, 1)
s:cast(11, 2)
s:cast(15.8, 3)
s:cast(15.8, 3)
assert(s:death(16))
assert(not s:death(16.1))
s:cast(17, 99)
s:revive(18.5)
s:revive(19)
s:cast(23, 4)
assert(s:death(24))
assert(not s:finish(999, 1, 25))
local a = s:finish(100, 0, 26)
assert(a.result == "failed" and a.seconds == 16)
assert(#a.events == 7)
assert(a.events[1].kind == "cast" and a.events[1].id == 1 and a.events[1].at == 0)
assert(a.events[4].kind == "death" and a.events[4].at == 6 and not a.events[4].id)
assert(a.events[5].kind == "revive" and a.events[5].at == 8.5 and not a.events[5].id)
assert(a.events[6].kind == "cast" and a.events[6].id == 4 and a.events[6].at == 13)
assert(a.events[7].kind == "death" and a.events[7].at == 14)
assert(not a.member and not a.lead and not a.memberNote and not a.leadNote and not a.wiped)
assert(#a.deaths == 2 and #a.deaths[1].casts == 2)
assert(a.deaths[1].casts[1].id == 2 and a.deaths[2].casts[1].id == 4)
assert(not s:finish(100, 0, 27) and #s.history == 1)
assert(s:pin(a))
assert(s.saved[1].deaths[1].casts == nil)
assert(not s.saved[1].events and #a.events == 7)
assert(a.deaths[1].casts[1].id == 2)
assert(pull(101, 30))
assert(#s.active.events == 0 and not s.active.truncated)
s:death(31)
s:revive()
s:cast(32, 5)
assert(#s.active.events == 2 and s.active.events[2].kind == "cast")
assert(s:finish(101, 1, 40).result == "kill")
assert(pull(100, 50))
assert(s:finish(100, nil, 57).result == "unknown")
assert(pull(102, 60))
assert(pull(103, 61))
assert(s.history[1].result == "gap")
assert(s:finish(103, 0, 62).result == "failed")
local fragment = s:fragment("12/17 20:05")
assert(fragment.result == "gap" and not fragment.seconds and not fragment.events)
assert(not s:previous(fragment))
assert(#s.saved == 1)
for i=1,25 do
    pull(200+i, i*100)
    s:pin(s:finish(200+i, 1, i*100+3))
end
assert(#s.history == 20 and #s.saved == 20)
assert(s.saved[1].id == 225 and s.saved[20].id == 206)
local restored = R.new(s.db)
assert(#restored.saved == 20 and #restored.history == 0)
assert(not restored.db.legacy and not restored.db.plans)
restored:clear()
assert(#restored.saved == 0 and #restored.history == 0)
assert(R.clean(" |cffff0000测试|r\n   ") == "cffff0000测试r")
assert(R.clean(string.rep("测", 100)) == string.rep("测", 48))
assert(#R.clean(string.rep(string.char(128), 5000)) <= 48*4)
assert(#R.new({saved=true,plans=1}).saved == 0)

local live = R.new()
live:boss(10, "boss1", "bossStart", 42)
assert(live:start(100, "练习首领", 4, 10, "12/17 20:00"))
local active = live.active
for _,unit in ipairs({"boss", "boss0", "boss6", "boss10", "target", "xboss1", 1}) do
    live:boss(11, unit, "bossStart", 42)
end
for _,kind in ipairs({"cast", "death", "bossCast", false}) do
    live:boss(11, "boss1", kind, 42)
end
for _,value in ipairs({"11", false, -1, math.huge, 0/0}) do
    live:boss(value, "boss1", "bossStart", 42)
    live:boss(11, "boss1", "bossStart", value)
end
live:boss(9, "boss1", "bossStart", 42)
live:boss(11, "boss1", "bossStart", 0)
live:boss(11, "boss1", "bossStart", 42.5)
assert(#active.events == 0 and #active.recentEvents == 0)
live:cast(11, 7)
live:boss(12, "boss1", "bossStart", 42)
live:boss(12, "boss5", "bossStart", 42)
live:boss(12, "boss1", "bossStart", 42) -- duplicate despite intervening unit
live:boss(12, "boss1", "bossSuccess", 42)
live:boss(12, "boss1", "bossSuccess", 43)
assert(#live.recent == 1 and live.recent[1].id == 7)
assert(live:death(13))
live:boss(14, "boss1", "bossStop", 42)
live:boss(14, "boss1", "bossStop", 42)
assert(#active.deaths[1].casts == 1 and active.deaths[1].casts[1].id == 7)
assert(#active.events == 7 and #active.recentEvents == 7)
for i,event in ipairs(active.events) do assert(active.recentEvents[i] == event) end
assert(active.events[2].unit == "boss1" and active.events[2].at == 2 and active.events[2].id == 42)
assert(active.events[3].unit == "boss5" and active.events[3].kind == "bossStart")
assert(active.events[4].kind == "bossSuccess" and active.events[5].id == 43)
assert(active.events[7].kind == "bossStop" and active.events[7].at == 4)
assert(live:pin(live:finish(100, 0, 16)))
assert(not active.recentEvents and #active.events == 7)
assert(not live.saved[1].events and not live.saved[1].recentEvents)

local stress=R.new()
for n=1,200 do
    local start=n*100
    stress:start(n,"模拟首领",4,start,"12/17 20:00")
    for i=1,500 do stress:cast(start+i/100,i) end
    assert(#stress.recent==3)
    stress:death(start+5)
    local d=stress.active.deaths[1]
    assert(#d.casts==3 and d.casts[1].id==498 and d.casts[3].id==500)
    for i=1,10 do
        stress:revive(start+4.5+i)
        if i==6 then assert(#stress.active.events==512 and not stress.active.truncated) end
        stress:death(start+5+i)
    end
    local latest=stress.active.recentEvents
    assert(#latest==64 and latest[1]==stress.active.events[458])
    assert(latest[64].kind=="death" and latest[64].at==15)
    stress:boss(start+17,"boss2","bossSuccess",123)
    stress:boss(start+16,"boss2","bossStart",123)
    stress:boss(start+17,"boss2","bossSuccess",123)
    assert(#latest==64 and latest[1]==stress.active.events[460])
    assert(latest[63].kind=="bossStart" and latest[64].kind=="bossSuccess")
    for i=2,#latest do assert(latest[i-1].at<=latest[i].at) end
    local item=stress:finish(n,0,start+99)
    assert(#item.deaths==8 and stress.recent==nil and not item.recentEvents)
    assert(#item.events==512 and item.truncated and item.events[512].kind=="bossSuccess")
    assert(item.events[1].id==1 and item.events[448].id==448)
    assert(item.events[449]==latest[1] and item.events[512].at==17)
    assert(stress:pin(item))
end
assert(#stress.history==20 and #stress.saved==20)
local function checkPrivate(t)
    for k,v in pairs(t) do
        assert(k~="casts" and k~="recent" and k~="history" and k~="bookmark")
        assert(k~="events" and k~="recentEvents" and k~="truncated")
        if type(v)=="table" then checkPrivate(v) end
    end
end
checkPrivate(live.db)
checkPrivate(stress.db)
local old = R.new({schema=1, saved={
    {result="manual", stamp="12/17 19:50", leadNote="旧记录", extra="drop", events={{}}, recentEvents={{}}},
    {result="failed", id=100, difficulty=4, memberNote="旧内容", member="旧安排",
        lead="旧任务", wiped=true, seconds=35, deaths={{at=20, casts={{}}}}},
    {result="kill", id=101, member="", leadNote="", wiped=false},
}, plans={lead={text="旧计划", id=100, difficulty=4, extra="drop"}, other={text="drop"}}})
local legacy = old.db.legacy
assert(old.db.schema == 2 and not old.db.plans and not old.plans and #old.saved == 2)
local row = old.saved[1]
assert(row.id == 100 and row.seconds == 35 and row.deaths[1].at == 20)
assert(not row.wiped and not row.memberNote and not row.member and not row.lead)
assert(#legacy.saved == 2 and legacy.saved[1].leadNote == "旧记录" and not legacy.saved[1].extra)
assert(legacy.saved[2].memberNote == "旧内容" and legacy.saved[2].wiped)
assert(legacy.saved[2].member == "旧安排" and legacy.saved[2].lead == "旧任务")
assert(legacy.plans.lead.text == "旧计划" and not legacy.plans.lead.extra and not legacy.plans.other)
assert(old:start(100, "练习首领", 4, 10, "12/17 20:10"))
assert(not old.active.lead and not old.active.memberNote)
old:clear()
assert(old.db.legacy == legacy)
assert(old:pin(old:finish(100, 1, 20)))
local again = R.new(old.db)
assert(#again.saved == 3 and #again.db.legacy.saved == 2)
assert(again.db.legacy.saved[1].leadNote == "旧记录" and again.db.legacy.plans.lead.text == "旧计划")
checkPrivate(again.db)
again:clear()
assert(not again.db.legacy and #R.new(again.db).saved == 0)
local excess = {}
for i=1,25 do excess[i] = {result="manual", leadNote=string.rep("测", 100)} end
local limited = R.new({schema=1, saved=excess})
assert(#limited.saved == 0 and #limited.db.legacy.saved == 20)
assert(limited.db.legacy.saved[1].leadNote == string.rep("测", 48))
assert(not limited:pin(limited.db.legacy.saved[1]))
print("Boss event validation, deduplication, live tail and personal isolation passed")
print("200 synthetic pulls, 100000 cast events and saved-data limits passed")
print("Review state, death windows, retention and legacy isolation passed")

dofile("tests/client.lua")
