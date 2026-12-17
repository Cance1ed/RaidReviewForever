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
assert(s:setPlan("member", "先移动", nil))
assert(s:setPlan("lead", "提醒近战", nil))
assert(pull())
assert(not pull(100, 10.1))
assert(s.active.member == "先移动")
assert(not s:setPlan("member", "战中禁止", nil))
s:cast(10, 1)
s:cast(11, 2)
s:cast(15.8, 3)
s:cast(15.8, 3)
assert(s:death(16))
assert(not s:death(16.1))
s:revive()
s:cast(23, 4)
assert(s:death(24))
assert(not s:finish(999, 1, 25))
local a = s:finish(100, 0, 26)
assert(a.result == "failed" and a.seconds == 16)
assert(a.member == "先移动" and a.lead == "提醒近战")
assert(#a.deaths == 2 and #a.deaths[1].casts == 2)
assert(a.deaths[1].casts[1].id == 2 and a.deaths[2].casts[1].id == 4)
assert(not s:finish(100, 0, 27) and #s.history == 1)
assert(s:setPlan("member", "这把先走", a))
assert(s:pin(a))
assert(s.saved[1].deaths[1].casts == nil)
assert(a.deaths[1].casts[1].id == 2)
assert(pull(101, 30) and s.active.member == "")
assert(s:finish(101, 1, 40).result == "kill")
assert(pull(100, 50) and s.active.member == "这把先走")
assert(s:finish(100, nil, 57).result == "unknown")
assert(pull(102, 60))
assert(pull(103, 61))
assert(s.history[1].result == "gap")
assert(s:finish(103, 0, 62).result == "failed")
assert(s:manual("补记").result == "manual")
assert(#s.saved == 1)
for i=1,25 do
    pull(200+i, i*100)
    s:pin(s:finish(200+i, 1, i*100+3))
end
assert(#s.history == 20 and #s.saved == 20)
assert(s.saved[1].id == 225 and s.saved[20].id == 206)
local restored = R.new(s.db)
assert(#restored.saved == 20 and #restored.history == 0)
assert(restored:plan("member", {id=100, difficulty=4}) == "这把先走")
assert(restored:plan("member", {id=100, difficulty=7}) == "")
restored:clear()
assert(#restored.saved == 0 and #restored.history == 0)
assert(restored:plan("member") == "")
assert(R.clean(" |cffff0000测试|r\n   ") == "cffff0000测试r")
assert(R.clean(string.rep("测", 100)) == string.rep("测", 48))
assert(#R.new({saved=true,plans=1}).saved == 0)
local stress=R.new()
for n=1,200 do
    local start=n*100
    stress:start(n,"模拟首领",4,start,"12/17 20:00")
    for i=1,500 do stress:cast(start+i/100,i) end
    assert(#stress.recent<=32)
    stress:death(start+5)
    local d=stress.active.deaths[1]
    assert(#d.casts==3 and d.casts[1].id==498 and d.casts[3].id==500)
    for i=1,10 do
        stress:revive()
        stress:death(start+5+i)
    end
    local item=stress:finish(n,0,start+99)
    assert(#item.deaths==8 and stress.recent==nil)
    assert(stress:pin(item))
end
assert(#stress.history==20 and #stress.saved==20)
local function checkPrivate(t)
    for k,v in pairs(t) do
        assert(k~="casts" and k~="recent" and k~="history" and k~="bookmark")
        if type(v)=="table" then checkPrivate(v) end
    end
end
checkPrivate(stress.db)
print("200 synthetic pulls, 100000 cast events and saved-data limits passed")
print("Review state, private tasks, death windows and retention passed")

dofile("tests/client.lua")
