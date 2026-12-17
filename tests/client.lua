-- A small, strict subset of the WoW frame API. Load the actual TOC in order.
local function client(db, limited)
    local c = {now=0, combat=false, boss=false, timers={}, objects={}, secret={}}
    local methods = {}
    for name in ("SetFrameStrata SetClampedToScreen SetMovable RegisterForDrag SetJustifyH " ..
        "StartMoving StopMovingOrSizing SetScale SetAllPoints"):gmatch("%S+") do
        methods[name] = function() end
    end
    function methods:SetSize(w,h) self.w, self.h = w,h end
    function methods:GetWidth() return self.w end
    function methods:GetHeight() return self.h end
    function methods:SetPoint(_,_,_,x,y) self.x,self.y = x or 0,-(y or 0) end
    function methods:SetColorTexture(...) self.color = {...} end
    function methods:SetTextColor(...) self.color = {...} end
    function methods:SetScript(k,f) self[k]=f end
    function methods:RegisterEvent(k)
        if k==limited then return false end
        self.events[k]=true
        return true
    end
    function methods:RegisterUnitEvent(k,unit)
        assert(unit=="player" or unit:match("^boss[1-5]$"))
        self.unit=unit
        return self:RegisterEvent(k)
    end
    function methods:EnableMouse(status) self.mouse=status end
    function methods:SetText(value)
        assert(type(value)=="string")
        self.labelText=value
    end
    function methods:GetText() return self.labelText or "" end
    function methods:SetShown(visible)
        if not visible and self.shown and self.OnHide then self:OnHide() end
        self.shown=visible
    end
    function methods:Hide() self:SetShown(false) end
    function methods:Show() self:SetShown(true) end
    function methods:IsShown() return self.shown end
    function methods:click()
        assert(self.shown and self.OnClick and self.mouse~=false,"hidden or disabled")
        self:OnClick()
    end
    local function make(kind,name,parent)
        local f=setmetatable({kind=kind,parent=parent,shown=true,events={}}, {__index=methods})
        if parent then table.insert(c.objects,f) end
        return f
    end
    function methods:CreateFontString(_,_,font)
        local t=make("FontString",nil,self)
        t.font=font
        return t
    end
    function methods:CreateTexture() return make("Texture",nil,self) end
    UIParent=make("Frame")
    UIParent:SetSize(1280,720)
    CreateFrame=function(kind,name,parent)
        assert(kind~="EditBox","the review panel must not create text inputs")
        local f=make(kind,name,parent)
        if not parent then c.events=f end
        return f
    end
    SlashCmdList, UISpecialFrames = {}, {}
    GameFontHighlight = {}
    RaidReviewForeverDB=db
    GetTime=function() return c.now end
    GetBuildInfo=function() return "1.60.1","12345","synthetic",16001 end
    date=function() return "12/17 20:00" end
    InCombatLockdown=function() return c.combat end
    UnitIsGroupLeader=function(unit) assert(unit=="player"); return c.leader end
    UnitIsDeadOrGhost=function() return false end
    C_InstanceEncounter=nil
    IsEncounterInProgress=function() return c.boss end
    issecretvalue=function(x) return rawequal(x,c.secret) end
    canaccessvalue=function(x) return not rawequal(x,c.secret) end
    C_Timer={After=function(delay,fn) table.insert(c.timers,{c.now+delay,fn}) end}
    C_Spell={GetSpellName=function(id)
        assert(id~=c.secret)
        if id==1 then return "模拟施法" end
        if id==2 then return c.secret end
        error("unavailable")
    end}
    function c:tick(t)
        self.now=t
        for i=#self.timers,1,-1 do
            if self.timers[i][1]<=t then table.remove(self.timers,i)[2]() end
        end
    end
    function c:send(event,...)
        assert(self.events.events[event],event)
        self.events:OnEvent(event,...)
    end
    function c:slash()
        assert(SLASH_RAIDREVIEWFOREVER1=="/rrf")
        SlashCmdList.RAIDREVIEWFOREVER("")
    end
    function c:pull(id)
        self.boss=true
        self:send("ENCOUNTER_START", id or 1, "模拟首领", 4, 20)
        self.combat=true
        self:send("PLAYER_REGEN_DISABLED")
    end
    function c:finish(id,code)
        self.boss=false
        self:send("ENCOUNTER_END",id,"模拟首领",4,20,code)
    end
    function c:leave()
        self.combat=false
        self:send("PLAYER_REGEN_ENABLED")
    end
    function c:attempt(id,code)
        self:pull(id)
        self:tick(self.now+10)
        self:finish(id,code)
        self:leave()
    end
    local ns={}
    local dir="RaidReviewForever/"
    for line in io.lines(dir.."RaidReviewForever.toc") do
        if line:match("%.lua$") then assert(loadfile(dir..line))("RaidReviewForever",ns) end
    end
    local create=ns.newView
    ns.newView=function(state)
        c.model, c.ui=state,create(state)
        return c.ui
    end
    c:send("ADDON_LOADED","Other")
    assert(c.ui==nil)
    c:send("ADDON_LOADED","RaidReviewForever")
    c:send("PLAYER_ENTERING_WORLD")
    return c
end

local c=client()
local v,s=c.ui,c.model
assert(not v.frame:IsShown() and not v.bar:IsShown())
c:slash()
assert(v.frame:IsShown() and not v.evidence:IsShown())
v.lead:click()
assert(v.role=="lead")
v.member:click()
assert(v.role=="member")
c:send("PLAYER_REGEN_DISABLED")
assert(not v.frame:IsShown() and not v.bar:IsShown())
c:leave()
assert(#s.history==0 and v.frame:IsShown())
c:pull()
assert(not v.bar:IsShown() and not v.frame:IsShown())
c:send("UNIT_SPELLCAST_SUCCEEDED","raid1",nil,777)
c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,c.secret)
c:send("UNIT_SPELLCAST_SUCCEEDED",c.secret,nil,777)
c:tick(12)
for i=1,3 do c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,i) end
c:tick(13)
c:send("PLAYER_DEAD")
c:send("PLAYER_DEAD")
c:leave()
c:tick(17)
assert(s.active and not v.frame:IsShown())
c:finish(1,0)
assert(v.frame:IsShown() and not v.bar:IsShown() and #s.history==1)
assert(#s.history[1].deaths[1].casts==3)
v.evidence:click()
assert(v.details:GetText():find("模拟施法") and v.details:GetText():find("技能 #2"))
assert(v.details:GetText():find("技能 #3") and not v.details:GetText():find("777"))
v.keep:click()
assert(#s.saved==1 and s.saved[1].result=="failed" and s.saved[1].deaths[1].at==13)
assert(not s.saved[1].events and not s.saved[1].deaths[1].casts)
v.lead:click()
assert(not v.details:GetText():find("模拟施法") and not v.markers[1]:IsShown())
v.member:click()
assert(not v.expanded and v.markers[1]:IsShown())
c:slash()
c:tick(20)
c:pull(2)
assert(not v.bar:IsShown())
c:finish(2,1)
assert(not v.bar:IsShown() and not v.frame:IsShown())
c:leave()
assert(v.bar:IsShown())
v.bar:click()
assert(v:current().result=="kill" and v:current().id==2)
v.older:click()
assert(v:current().id==1 and v:current().result=="failed")
v.newer:click()
assert(v:current().id==2)
c:tick(25)
c:pull()
c:leave()
c:finish(1,0)
c:tick(26)
c:pull()
c:tick(30)
assert(s.active and s.active.start==26)
c.boss=false
c:leave()
c:tick(34)
assert(v:current().result=="gap")
-- Same boss/difficulty only. Never compare a fragment or another difficulty.
c:tick(36)
c:pull(9)
c:finish(9,0)
c:leave()
assert(not v.compare:IsShown())
c:tick(37)
c:pull(9)
c:send("PLAYER_DEAD")
c:finish(9,1)
c:leave()
assert(v.compare:IsShown())
v.compare:click()
assert(v.details:GetText():find("上把") and v.details:GetText():find("首次倒下"))
v.lead:click()
v.compare:click()
assert(not v.details:GetText():find("首次倒下"))
v.member:click()
c:send("ENCOUNTER_START",9,"模拟首领",5,20)
c:send("ENCOUNTER_END",9,"模拟首领",5,20,1)
assert(not v.compare:IsShown())
local beforeTravel=#s.history
c:tick(39)
c:pull()
c:send("PLAYER_LEAVING_WORLD")
c.combat=false
c:send("PLAYER_ENTERING_WORLD")
c:finish(1,0)
assert(s.history[1].result=="gap")
assert(#s.history==beforeTravel+1,"one interrupted pull must not produce two records")
local reloaded=client(RaidReviewForeverDB,"UNIT_SPELLCAST_SUCCEEDED")
reloaded:slash()
local u=reloaded.ui
assert(u.limited and u:current()==nil)
u.archiveTab:click()
assert(u:current().result=="failed" and u:current().deaths[1].at==13)
u.evidence:click()
assert(u.details:GetText():find("不含施法") and u.fact:GetText():find("摘要不含施法"))
u.clear:click()
reloaded:tick(6)
u.clear:click()
assert(#u.state.saved==1)
u.clear:click()
assert(#u.state.saved==0 and #RaidReviewForeverDB.saved==0)
u.session:click()
assert(not u:current() and not u.evidence:IsShown())
local late=client()
late.boss=true
late:send("PLAYER_ENTERING_WORLD")
late:finish(45,1)
late:finish(45,1)
assert(#late.model.history==1 and late.model.history[1].result=="gap")
assert(late.model.history[1].seconds==nil)
late:tick(43)
late:pull()
late:leave()
IsEncounterInProgress=nil
late:tick(48)
assert(late.model.active)
SlashCmdList.RAIDREVIEWFOREVER("end")
assert(not late.model.active and late.model.history[1].result=="gap")
local guarded=client()
C_InstanceEncounter={IsEncounterInProgress=function() return guarded.boss end}
IsEncounterInProgress=nil
guarded:pull()
guarded:send("PLAYER_DEAD")
guarded:leave()
SlashCmdList.RAIDREVIEWFOREVER("end")
assert(guarded.model.active and not guarded.ui.frame:IsShown(),"premature end while boss active")
UnitIsDeadOrGhost=function() error("restricted") end
guarded:send("PLAYER_ALIVE")
guarded:send("PLAYER_DEAD")
assert(#guarded.model.active.deaths==1)
UnitIsDeadOrGhost=function() return false end
guarded:send("PLAYER_UNGHOST")
guarded:send("PLAYER_DEAD")
assert(#guarded.model.active.deaths==2)
guarded:finish(1,0)
assert(guarded.model.history[1].result=="failed")
guarded.boss=true
guarded:send("PLAYER_ENTERING_WORLD")
guarded:finish(2,1)
assert(guarded.model.history[1].result=="gap" and guarded.model.history[1].id==2)
guarded:pull()
guarded:send("ENCOUNTER_END",1,"模拟首领",5,20,1)
guarded.boss=false
guarded:leave()
assert(guarded.model.history[1].result=="gap" and guarded.model.history[1].id==1)
guarded:pull()
guarded.boss=false
guarded:leave()
guarded:tick(4)
assert(not guarded.model.active and guarded.model.history[1].result=="gap")
local unknown=client()
unknown:send("ENCOUNTER_START",1,"测试",unknown.secret,20)
unknown:finish(1,0)
unknown:slash()
assert(unknown.ui:current().difficulty==nil and not unknown.ui.compare:IsShown())
local full=client()
full:slash()
for i=1,20 do
    full:attempt(i,0)
    full.ui.keep:click()
end
local oldest=full.model.saved[20]
full:attempt(21,1)
full.ui.keep:click()
assert(full.model.saved[20]==oldest and full.ui.keep.caption:GetText():find("确认"))
full:tick(full.now+6)
full.ui.keep:click()
assert(full.model.saved[20]==oldest)
full.ui.keep:click()
assert(full.model.saved[20]~=oldest and #full.model.saved==20)
assert(full.model.saved[1].id==21 and full.model.saved[20].id==2)
local probe=client(nil,"UNIT_SPELLCAST_SUCCEEDED")
SlashCmdList.RAIDREVIEWFOREVER("check")
assert(probe.ui.frame:IsShown() and probe.ui.details:GetText():find("16001"))
assert(probe.ui.details:GetText():find("开战 未观察") and probe.ui.details:GetText():find("施法 未注册"))
probe.ui.check:click()
assert(not probe.ui.details:GetText():find("16001"))
probe:pull()
SlashCmdList.RAIDREVIEWFOREVER("check")
assert(not probe.ui.frame:IsShown())
probe.boss=false
probe:leave()
probe:slash()
assert(probe.model.active,"a slash command must not lose a delayed END")
probe:finish(1,1)
assert(probe.model.history[1].result=="kill")
local hidden=client()
hidden:send("ENCOUNTER_START",hidden.secret,hidden.secret,hidden.secret,20)
hidden:finish(2,1)
assert(hidden.model.history[1].result=="gap")
hidden:pull()
hidden:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,hidden.secret)
hidden:send("PLAYER_DEAD")
hidden:finish(1,0)
hidden:leave()
GetBuildInfo=function() return hidden.secret,hidden.secret,"date",hidden.secret end
SlashCmdList.RAIDREVIEWFOREVER("check")
local info=hidden.ui.details:GetText()
assert(info:find("未知") and info:find("施法 字段缺失") and info:find("倒下 已观察"))
assert(info:find("开战 部分可读") and info:find("结束 已观察"))
assert(not RaidReviewForeverDB.diagnostics and #RaidReviewForeverDB.saved==0)
-- Unknown identity blocks comparison. A known, different boss does not.
local scope=client()
scope:slash()
scope:pull(12)
scope:finish(12,0)
scope:leave()
scope:send("ENCOUNTER_START",scope.secret,scope.secret,scope.secret,20)
scope:send("ENCOUNTER_END",scope.secret,scope.secret,scope.secret,20,0)
local fragment=scope.ui:current()
assert(fragment.result=="gap")
scope:pull(12)
scope:finish(12,1)
scope:leave()
assert(not scope.ui.compare:IsShown())
scope:send("ENCOUNTER_START",12,"模拟首领",scope.secret,20)
scope:send("ENCOUNTER_END",12,"模拟首领",scope.secret,20,0)
scope:pull(12)
scope:finish(12,0)
scope:leave()
assert(not scope.ui.compare:IsShown())
scope:pull(13)
scope:finish(13,1)
scope:leave()
scope:pull(12)
scope:finish(12,0)
scope:leave()
assert(scope.ui.compare:IsShown())
print("Comparison boundaries passed")
print("Offline status, missing fields and delayed encounter end passed")
-- Different team encounters must never be interpreted as one player's death history.
local context=client()
context:slash()
context:pull(51)
context:tick(6)
context:send("PLAYER_DEAD")
context:tick(80)
context:finish(51,0)
context:leave()
assert(context.ui.fact:GetText():find("距本把结束 01:14",1,true))
assert(context.ui.fact:GetText():find("未读到施法"))
context.ui.lead:click()
assert(not context.ui.fact:GetText():find("01:14",1,true))
context:pull(52)
context:tick(90)
context:finish(52,1)
context:leave()
context:send("ENCOUNTER_START",51,"模拟首领",7,20)
context:tick(100)
context:send("ENCOUNTER_END",51,"模拟首领",7,20,0)
context:pull(51)
context:tick(170)
context:finish(51,0)
context:leave()
context:pull(51)
context:tick(220)
context:finish(51,1)
context:leave()
context.ui.compare:click()
assert(context.ui.details:GetText():find("可核对 3 把",1,true))
assert(context.ui.details:GetText():find("合计 03:20",1,true))
context.ui.older:click()
context.ui.member:click()
context.ui.compare:click()
assert(context.ui.details:GetText():find("可核对 2 把",1,true))
assert(context.ui.details:GetText():find("合计 02:30",1,true))
context:pull(51)
context:tick(230)
context:send("PLAYER_DEAD")
context.boss=false
context:leave()
context:tick(234)
assert(not context.ui.fact:GetText():find("距本把结束",1,true))
context:pull(51)
context:tick(240)
context:finish(51,1)
context:leave()
assert(not context.ui.compare:IsShown())
for i=1,22 do
    context:pull(51)
    context:tick(context.now+190)
    context:finish(51,0)
    context:leave()
end
context.ui.compare:click()
assert(context.ui.details:GetText():find("可核对 20 把",1,true))
assert(context.ui.details:GetText():find("合计 1:03:20",1,true))
print("Single-player time to end and bounded comparison history passed")
-- A hidden start is a boundary, not a continuation of a pending result.
do
    local merged=client()
    merged:pull(1)
    merged:tick(14)
    merged.boss=false
    merged:leave()
    merged:tick(15)
    merged.boss=true
    merged:send("ENCOUNTER_START",merged.secret,"受限首领",4,20)
    merged.combat=true
    merged:send("PLAYER_REGEN_DISABLED")
    merged:tick(18)
    merged:send("PLAYER_DEAD")
    merged:finish(1,1)
    merged:leave()
    local late=client()
    late:slash()
    late:pull(21)
    late:finish(21,1)
    late:leave()
    late.combat,late.boss=true,true
    late:send("PLAYER_ENTERING_WORLD")
    late.boss=false
    late:leave()
    late:tick(4)
    late:pull(21)
    late:finish(21,0)
    late:leave()
    local prompt=client()
    prompt:slash()
    prompt:pull(22)
    SlashCmdList.RAIDREVIEWFOREVER("check")
    assert(not prompt.ui.bar:IsShown() and not prompt.ui.frame:IsShown())
    local popup=client()
    popup.boss=true
    popup:send("PLAYER_ENTERING_WORLD")
    popup:leave()
    popup:finish(4,0)
    popup:tick(4)
    assert(#merged.model.history==2 and merged.model.history[1].result=="gap" and #merged.model.history[2].deaths==0)
    assert(#late.model.history==3 and not late.ui.compare:IsShown() and popup.ui.bar:IsShown())
    popup:tick(13)
    assert(not popup.ui.bar:IsShown())
    local incomplete=client()
    incomplete.boss=true
    incomplete:send("PLAYER_ENTERING_WORLD")
    incomplete.boss=false
    SlashCmdList.RAIDREVIEWFOREVER("end")
    assert(#incomplete.model.history==1 and incomplete.ui:current().result=="gap")
    assert(not incomplete.ui:current().id and not incomplete.ui:current().seconds)
    incomplete:finish(22,1)
    assert(#incomplete.model.history==1)
    local missing=client()
    missing:send("ENCOUNTER_START",missing.secret,missing.secret,missing.secret,20)
    missing:leave()
    missing:tick(1)
    missing:pull(23)
    missing:tick(5)
    missing:finish(23,1)
    missing:leave()
    assert(#missing.model.history==2 and missing.model.history[2].result=="gap")
    assert(missing.model.history[1].result=="kill")
end
print("Interrupted attempt isolation and delayed prompt expiry passed")
print("TOC loading, slash command, UI and encounter lifecycle passed")
-- Personal combat can end long before a boss fight. Allow a late END a full grace period.
do
    local c=client()
    c:pull(77)
    c:tick(10)
    c:send("PLAYER_DEAD")
    c:leave()
    c:tick(14)
    c:slash()
    assert(c.model.active and not c.ui.frame:IsShown() and #c.timers==0)
    c:tick(70)
    c.boss=false
    c:slash()
    c:tick(72)
    SlashCmdList.RAIDREVIEWFOREVER("check")
    assert(#c.timers==1 and c.model.active)
    c:tick(73)
    local a=c.model.history[1]
    assert(c.ui.frame:IsShown() and c.ui.checking and not c.model.active)
    assert(a.result=="gap" and not a.seconds and a.deaths[1].at==10)
    c.ui.keep:click()
    assert(not c.model.saved[1].seconds and c.ui.subtitle:GetText():find("时长未知"))
    c:finish(77,1)
    assert(#c.model.history==1 and a.result=="gap")
    local late=client()
    late:pull(77)
    late:tick(10)
    late:send("PLAYER_DEAD")
    late:leave()
    late:tick(11)
    late.boss=false
    late:slash()
    late:tick(13.5)
    assert(late.model.active)
    late:finish(77,1)
    late:tick(15)
    assert(late.ui.frame:IsShown() and late.model.history[1].result=="kill")
    -- A battle resurrection keeps the same object. A retry can reuse the same boss ID.
    for _,retry in ipairs({false,true}) do
        local r=client()
        r:pull(88)
        r:tick(10)
        r:send("PLAYER_DEAD")
        r.boss=false
        r:leave()
        r:slash()
        r:tick(11)
        if retry then
            r:pull(88)
        else
            r.combat,r.boss=true,true
            r:send("PLAYER_ALIVE")
            r:send("PLAYER_REGEN_DISABLED")
        end
        r:tick(12)
        r.boss=false
        r:leave()
        r:tick(13)
        assert(r.model.active and not r.ui.frame:IsShown())
        r:tick(14)
        r:finish(88,0)
        r:tick(16)
        assert(r.model.history[1].result=="failed" and not r.ui.frame:IsShown())
    end
    local mid=client()
    mid.boss=true
    mid:send("PLAYER_ENTERING_WORLD")
    mid:leave()
    mid:tick(5)
    mid.boss=false
    mid:slash()
    mid:tick(8)
    assert(mid.ui.frame:IsShown() and mid.ui:current().result=="gap" and #mid.model.history==1)
end
print("Early death, delayed settlement and recovery after combat re-entry passed")

-- The walkthrough uses an isolated model and cannot change live attempts or roles.
do
    local c=client()
    local v,s=c.ui,c.model
    c:slash()
    assert(v.demoButton and v.demoButton:IsShown() and not v.evidence:IsShown())
    v.check:click()
    assert(v.details:IsShown() and v.details:GetText():find("16001"))
    v.check:click()
    v.demoButton:click()
    assert(v.demo and #s.history==0 and not v.keep:IsShown() and not v.clear:IsShown())
    assert(v.rows[3]:IsShown() and v.markers[1]:IsShown() and not v.expanded)
    v.markers[2]:click()
    assert(v.expanded and v.death==2 and v.details:GetText():find("第 2") and v.priorMarks[1]:IsShown())
    v.compare:click()
    assert(v.details:GetText():find("晚了 00:21"))
    v.markers[1]:click()
    assert(v.death==1 and not v.comparing and v.details:GetText():find("模拟") and v.nextDeath:IsShown())
    v.nextDeath:click()
    assert(v.death==2 and v.details:GetText():find("第 2"))
    v.lead:click()
    assert(v.role=="member" and not v.customRole and not v.markers[1]:IsShown() and not v.priorMarks[1]:IsShown())
    v.compare:click()
    assert(not v.details:GetText():find("首次倒下") and v.details:GetText():find("可核对 3 把"))
    v.rows[3]:click()
    assert(v.index==3 and not v.compare:IsShown() and v.death==1)
    v.demoButton:click()
    assert(not v.demo and not v:current() and #s.history==0 and #s.saved==0)
    v.demoButton:click()
    v.lead:click()
    c:pull(9)
    assert(not v.demo and not v.frame:IsShown() and not v.bar:IsShown())
    c:tick(12)
    c:finish(9,0)
    c:leave()
    assert(#s.history==1 and #s.saved==0 and v.role=="member")
    assert(v:current()==s.history[1] and not v.markers[1]:IsShown())
    v.keep:click()
    for i=1,7 do
        c:attempt(9+i,1)
        v.keep:click()
    end
    v.archiveTab:click()
    for i=1,6 do v.older:click() end
    assert(v.rows[1].position==7 and v.rows[2].position==8 and not v.rows[3]:IsShown())
    v.rows[2]:click()
    assert(v:current().id==9 and v:current().result=="failed")
    v.keep:click()
    assert(v.index==7 and v.rows[1].position==7 and not v.rows[2]:IsShown())
    v.demoButton:click()
    v.demoButton:click()
    assert(v.archive and v.index==7 and v:current()==s.saved[7])
end
print("Read-only walkthrough and paged attempt list passed")
-- Filter the list without changing the comparison source or another pull's events.
do
    local c=client()
    local v=c.ui
    c:slash()
    assert(v.tryDemo:IsShown())
    v.tryDemo:click()
    local p=v.player
    assert(v.demo and v.playback and v.expanded and p.time==82)
    assert(v.stats[3].value:GetText():find("06:22"))
    p:seek(144)
    p.play:click()
    p.frame:OnUpdate(1)
    assert(v.death==2 and v.details:GetText():find("第 2"))
    v.demoButton:click()
    assert(v.playback and p.frame:IsShown() and not p.body:IsShown())
    v.demoButton:click()
    assert(p.body:IsShown() and #p.events>12 and v.frame:GetWidth()==1184)
    p.rate:click()
    p.play:click()
    p.frame:OnUpdate(1.5)
    assert(p.time==3 and p.playing and v.cursor:IsShown())
    p.forward:click()
    assert(not p.playing and p.time==8)
    p.back:click()
    assert(p.time==3)
    v.markers[1]:click()
    assert(p.time==82 and p.events[p.index].kind=="death")
    p.rows[5]:click()
    assert(p.time<82)
    p:seek(155)
    p.play:click()
    p.frame:OnUpdate(2)
    assert(p.time==156 and not p.playing)
    p.play:click()
    assert(p.time==0 and p.playing)
    v.rows[2]:click()
    assert(p.duration==132 and p.time==0 and not p.playing)
    v.toggle:click()
    assert(not p.frame:IsShown() and v.frame:GetWidth()==884 and not v.cursor:IsShown())
    v.demoButton:click()
    c:pull(1)
    c:tick(9)
    c:finish(1,0)
    c:leave()
    c:pull(2)
    c:tick(11)
    c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,1)
    c:tick(15)
    c:send("PLAYER_DEAD")
    c:tick(18)
    c:send("PLAYER_ALIVE")
    c:tick(28)
    c:finish(2,1)
    c:leave()
    v.bossFilter:click()
    assert(v.menu:IsShown() and v.menu.items[3].value==1)
    v.menu.items[3]:click()
    assert(not v.menu:IsShown() and v:current().id==1 and not v.rows[2]:IsShown())
    v.outcomeFilter:click()
    v.menu.items[2]:click()
    assert(not v:current() and not v.rows[1]:IsShown() and not v.lanes[1]:IsShown())
    v.resetFilters:click()
    v.modeFilter:click()
    v.menu.items[2]:click()
    assert(v.mode==4 and v.rows[2]:IsShown() and v:current().id==2)
    v.toggle:click()
    assert(#p.events==5 and p.events[4].kind=="revive")
    GetCursorPosition=function() return 232 end
    p.rail.GetLeft=function() return 100 end
    p.rail.GetEffectiveScale=function() return 1 end
    p.rail:click()
    assert(p.time==9.5)
    v.keep:click()
    v.archiveTab:click()
    assert(#p.events==3 and p.events[2].kind=="death")
    v.session:click()
    p.play:click()
    c:pull(3)
    assert(not p.playing and p.frame.OnUpdate==nil and not v.frame:IsShown() and not v.bar:IsShown())
end
print("Filter intersections, replay controls, archive limits and combat stop passed")
-- The automatic dashboard links the table to the player and the filtered pull list.
do
    local c=client()
    local v=c.ui
    c:slash()
    v.tryDemo:click()
    assert(v.metrics[1].value:GetText()=="28" and v.metrics[1].name:GetText()=="霜箭")
    v.nextPage:click()
    assert(v.metrics[1].name:GetText()=="护盾" and not v.metrics[2]:IsShown())
    v.metrics[1]:click()
    assert(v.player.time==80.8 and v.player.events[v.player.index].sample=="护盾")
    v.prevPage:click()
    v.lead:click()
    assert(v.metrics[2].value:GetText()=="02:12")
    v.metrics[2]:click()
    assert(v.index==2 and v.player.duration==132 and v.player.time==0)
    v.demoButton:click()
    assert(not v.report:IsShown() and not v:current() and #c.model.saved==0)
    assert(not v.note and not v.add and not v.task and not v.wipe)
end
print("Automatic skill totals, jump to last cast and pull navigation passed")
-- Public boss events and the short, click-through combat replay.
do
    local c=client()
    local v=c.ui
    c:pull(40)
    local a=c.model.active
    assert(v.live and v.live.frame:IsShown() and v.live.frame.mouse==false)
    local function boss(token,kind,id)
        for _,f in ipairs(c.objects) do
            if f.unit==token and f.events[kind] then
                f:OnEvent(kind,token,c.secret,id,c.secret)
                return
            end
        end
        error("missing boss registration")
    end
    local function command(s) SlashCmdList.RAIDREVIEWFOREVER(s) end
    c:tick(1)
    boss("boss1","UNIT_SPELLCAST_START",c.secret)
    assert(#a.events==0)
    c:tick(4)
    boss("boss1","UNIT_SPELLCAST_START",123)
    c:tick(6)
    boss("boss1","UNIT_SPELLCAST_INTERRUPTED",123)
    c:tick(9)
    boss("boss2","UNIT_SPELLCAST_SUCCEEDED",222)
    c:tick(11)
    c:send("UNIT_SPELLCAST_SUCCEEDED","player",c.secret,1)
    c:tick(13)
    c:send("PLAYER_DEAD")
    assert(v.live.clip and #a.events==5 and a.events[3].unit=="boss2")
    assert(#a.deaths[1].casts==1 and #a.recentEvents==5)
    c:tick(14)
    v.live.frame:OnUpdate(1)
    assert(v.live.clock:GetText():find("00:05"))
    command("live")
    assert(not v.live.clip and v.live.frame:IsShown())
    command("live")
    assert(not v.live.frame:IsShown() and not v.live.frame.OnUpdate)
    command("live")
    command("replay")
    assert(v.live.clip)
    c:tick(20)
    v.live.frame:OnUpdate(6)
    assert(not v.live.clip)
    c:finish(40,0)
    assert(not v.live.frame:IsShown() and not v.live.frame.OnUpdate)
    c:leave()
    v.bar:click()
    assert(v.playback and v.player.time==3 and v.player.playing)
    assert(v.player.rows[2].name:GetText():find("首领1") and v.metrics[1].value:GetText()=="1")
    assert(v.player.rows[3].name:GetText():find("中断"))
    v.player.frame:OnUpdate(10.1)
    assert(v.expanded and v.details:GetText():find("技能 #222"))
    v.keep:click()
    assert(not c.model.saved[1].events and not c.model.saved[1].recentEvents)
    v.archiveTab:click()
    assert(not v.focus:IsShown())
    local second=client()
    second:pull(5)
    assert(not second.ui.live.clip)
    second:send("PLAYER_LEAVING_WORLD")
    assert(not second.ui.live.frame:IsShown())
end
do
    local c=client()
    c:pull(90)
    for i=1,600 do
        c:tick(i)
        c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,1)
    end
    c:tick(601)
    c:finish(90,0)
    c:leave()
    c.ui.bar:click()
    local p=c.ui.player
    assert(p.events[450].kind=="gap" and p.events[451].at==537)
    assert(p.time==591 and p.events[p.index].at==591)
    assert(p.foot:GetText():find("缺口"))
end
print("Public boss event filtering, live replay and ten-second review passed")
-- Finish the automatic death clip before returning to the rolling event list.
do
    local c=client()
    c:pull(1)
    local live=c.ui.live
    c:tick(10)
    c:send("PLAYER_DEAD")
    for i=1,4 do c.model:boss(10+i/5,"boss1","bossSuccess",40+i) end
    c:tick(15.1)
    live.frame:OnUpdate(5.1)
    assert(live.lines[1]:GetText():find("本人倒下"),"automatic replay skipped its final event")
    c:tick(16.1)
    live.frame:OnUpdate(1)
    assert(not live.clip and live.lines[4]:GetText():find("#44"))
end
do
    local c=client()
    local live=c.ui.live
    c:pull(2)
    for _,n in ipairs({1,12}) do
        c:tick(n)
        c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,n)
    end
    c:tick(13)
    SlashCmdList.RAIDREVIEWFOREVER("replay")
    c:tick(17.8)
    live.frame:OnUpdate(4.8)
    assert(live.lines[1]:GetText():find("#12"))
    c:tick(18.5)
    live.frame:OnUpdate(0.7)
    assert(not live.clip and live.lines[1]:GetText():find("模拟施法") and live.lines[2]:GetText():find("#12"))
end
-- The client timestamps multiple events with the same frame time. A click
-- must select the actual row, and later notifications cannot precede death.
do
    local c=client()
    c:pull(8)
    c:tick(5)
    c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,1)
    c:send("PLAYER_DEAD")
    c.model:boss(5,"boss1","bossSuccess",808)
    c:tick(5.1)
    c:send("PLAYER_ALIVE")
    c:tick(8)
    c:send("PLAYER_DEAD")
    c:finish(8,0)
    c:leave()
    local v=c.ui
    c:slash()
    v.toggle:click()
    local p=v.player
    p.rows[3]:click()
    assert(p.index==3 and p.rows[3].active and v.expanded,"death selected the next event at 5s")
    assert(v.details:GetText():find("模拟施法") and not v.details:GetText():find("808"),
        "boss event received after death leaked into the window")
    v.metrics[1]:click()
    assert(p.index==2 and p.rows[2].active,"last cast did not select the actual player event")
    p.rows[4]:click()
    assert(p.index==4 and p.rows[4].active)
    v.markers[2]:click()
    assert(p.index==6 and v.death==2,"death at the end selected settlement")
    v.markers[1]:click()
    assert(p.index==3 and v.death==1)
    p:seek(4.9)
    p.speed=8
    p:start()
    p.frame:OnUpdate(0.08)
    assert(p.events[p.index].kind=="revive" and v.death==1 and v.expanded)
    p.frame:OnUpdate(0.4)
    assert(p.index==7 and v.death==2 and not p.playing,"8x playback skipped a death")
    v.keep:click()
    assert(not c.model.saved[1].deaths[1].window)
end
do
    local c=client()
    c:pull(6)
    for i=1,600 do
        c:tick(i)
        if i==480 then
            c.model:boss(i,"boss1","bossSuccess",713)
            c:send("PLAYER_DEAD")
        elseif i==481 then
            c:send("PLAYER_ALIVE")
        else
            c:send("UNIT_SPELLCAST_SUCCEEDED","player",nil,1)
        end
    end
    c:tick(601)
    c:finish(6,0)
    c:leave()
    local v=c.ui
    v.bar:click()
    local p=v.player
    assert(p.time==470,"truncation redirected a death review to the end of combat")
    p.frame:OnUpdate(10.1)
    assert(v.expanded and v.details:GetText():find("713"))
    assert(p.events[p.index].kind=="death" and p.events[p.index].at==480)
    assert(p.foot:GetText():find("缺口"))
    v.keep:click()
    assert(not c.model.saved[1].deaths[1].event and not c.model.saved[1].deaths[1].window)
    v.archiveTab:click()
    v.markers[1]:click()
    assert(p.events[p.index].kind=="death" and not v.details:GetText():find("713"))
end
print("Simultaneous events, accelerated replay and evidence across gaps passed")
return client
