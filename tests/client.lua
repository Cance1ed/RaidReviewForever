-- A small, strict subset of the WoW frame API. Load the actual TOC in order.
local function client(db, limited)
    local c = {now=0, combat=false, boss=false, timers={}, objects={}, secret={}}
    local methods = {}
    for name in ("SetFrameStrata SetClampedToScreen SetMovable RegisterForDrag SetJustifyH " ..
        "SetAutoFocus SetFontObject SetTextInsets SetMaxLetters SetCursorPosition ClearFocus " ..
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
        assert(unit=="player")
        return self:RegisterEvent(k)
    end
    function methods:EnableMouse(status) self.mouse=status end
    function methods:SetText(value,typed)
        assert(type(value)=="string")
        self.labelText=value
        if self.OnTextChanged then self:OnTextChanged(typed==true) end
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
v.task:SetText("先离开落点",true)
v.apply:click()
v.lead:click()
assert(v.task:GetText()=="")
v.task:SetText("近战先移动",true)
v.task:OnEnterPressed()
v.member:click()
assert(v.task:GetText()=="先离开落点")
c:send("PLAYER_REGEN_DISABLED")
assert(not v.frame:IsShown() and not v.bar:IsShown())
c:leave()
assert(#s.history==0 and v.frame:IsShown())
c:pull()
assert(v.bar:IsShown() and not v.frame:IsShown() and v.bar.mouse==false)
assert(v.label:GetText():find("先离开落点"))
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
v.note:SetText("第一次观察",true)
v.task:SetText("草稿",true)
v.keep:click()
assert(v.task:GetText()=="草稿" and v.taskTitle:GetText():find("未生效"))
v.evidence:click()
assert(v.taskTitle:GetText():find("未生效"))
v.lead:click()
assert(not v.details:GetText():find("模拟施法") and v.note:GetText()=="")
v.wipe:click()
assert(s.saved[1].wiped)
v.member:click()
assert(v.note:GetText()=="第一次观察" and v.task:GetText()=="草稿")
v.task:SetText("仅此首领",true)
v.apply:click()
c:slash()
c:tick(20)
c:pull(2)
assert(not v.bar:IsShown())
c:finish(2,1)
assert(not v.bar:IsShown() and not v.frame:IsShown())
c:leave()
assert(v.bar:IsShown())
v.bar:click()
assert(v:current().result=="kill" and v.task:GetText()=="")
v.older:click()
assert(v.task:GetText()=="仅此首领")
v.newer:click()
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
assert(u.remove:IsShown() and u.status:GetText():find("模拟首领"))
u.remove:click()
assert(not u.remove:IsShown() and not reloaded.model.plans.member)
assert(reloaded.model.plans.lead)
u.archiveTab:click()
assert(u:current().memberNote=="第一次观察" and not u.note:IsShown())
u.evidence:click()
assert(u.details:GetText():find("不含施法") and u.fact:GetText():find("摘要不含施法"))
u.clear:click()
reloaded:tick(6)
u.clear:click()
assert(#u.state.saved==1)
u.clear:click()
assert(#u.state.saved==0 and next(RaidReviewForeverDB.plans)==nil)
u.session:click()
u.add:click()
assert(u:current().result=="manual")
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
unknown.ui.task:SetText("不要误用",true)
unknown.ui.apply:click()
assert(not unknown.model.plans.member and unknown.ui.status:GetText():find("难度"))
local full=client()
full:slash()
for i=1,20 do
    full.ui.add:click()
    full.ui.keep:click()
end
local oldest=full.model.saved[20]
full.ui.add:click()
full.ui.keep:click()
assert(full.model.saved[20]==oldest and full.ui.keep.caption:GetText():find("确认"))
full:tick(6)
full.ui.keep:click()
assert(full.model.saved[20]==oldest)
full.ui.keep:click()
assert(full.model.saved[20]~=oldest and #full.model.saved==20)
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
-- An unidentified pull cannot safely become a generic task or be ignored in comparison.
local scope=client()
scope:slash()
scope:pull(12)
scope:finish(12,0)
scope:leave()
scope.ui.task:SetText("原有任务",true)
scope.ui.apply:click()
scope:send("ENCOUNTER_START",scope.secret,scope.secret,scope.secret,20)
scope:send("ENCOUNTER_END",scope.secret,scope.secret,scope.secret,20,0)
local fragment=scope.ui:current()
assert(fragment.result=="gap")
scope.ui.task:SetText("只在当前首领显示",true)
scope.ui.apply:click()
assert(scope.ui.status:GetText():find("首领"))
assert(not scope.model:setPlan("lead","不可变成通用任务",fragment))
assert(scope.model:plan("member",{id=99,difficulty=7})=="")
scope:pull(12)
assert(scope.model.active.member=="原有任务")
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
scope.ui.add:click()
scope.ui.task:SetText("手动通用任务",true)
scope.ui.apply:click()
scope:pull(12)
assert(scope.model.active.member=="手动通用任务")
scope:finish(12,0)
scope:leave()
assert(scope.ui.compare:IsShown())
print("Scope and comparison guards passed")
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
    prompt.ui.task:SetText("模拟任务",true)
    prompt.ui.apply:click()
    prompt:pull(22)
    SlashCmdList.RAIDREVIEWFOREVER("check")
    local popup=client()
    popup.boss=true
    popup:send("PLAYER_ENTERING_WORLD")
    popup:leave()
    popup:finish(4,0)
    popup:tick(4)
    assert(#merged.model.history==2 and merged.model.history[1].result=="gap" and #merged.model.history[2].deaths==0)
    assert(#late.model.history==3 and not late.ui.compare:IsShown() and prompt.ui.bar:IsShown() and popup.ui.bar:IsShown())
    popup:tick(13)
    assert(not popup.ui.bar:IsShown())
    local manual=client()
    manual.boss=true
    manual:send("PLAYER_ENTERING_WORLD")
    manual.boss=false
    SlashCmdList.RAIDREVIEWFOREVER("end")
    assert(#manual.model.history==1 and manual.ui:current().result=="gap")
    assert(not manual.ui:current().id and not manual.ui:current().seconds)
    manual:finish(22,1)
    assert(#manual.model.history==1)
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
    assert(a.result=="gap" and not a.seconds and a.deaths[1].at==10 and not a.wiped)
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

-- The walkthrough uses an isolated model and cannot change any live plan or role.
do
    local c=client()
    local v,s=c.ui,c.model
    c:slash()
    assert(v.demoButton and v.demoButton:IsShown() and not v.evidence:IsShown())
    assert(v.cards[1]:IsShown() and not v.presets[1]:IsShown())
    v.check:click()
    assert(v.details:IsShown() and not v.cards[1]:IsShown() and v.details:GetText():find("16001"))
    v.check:click()
    v.cards[1]:click()
    assert(v.cards[1].active and not v.cards[2].active)
    assert(v.task:GetText()~="" and not s.plans.member)
    v.apply:click()
    local original=s.plans.member.text
    v.task:SetText("待确认的改动",true)
    v.demoButton:click()
    assert(v.demo and #s.history==0 and not v.keep:IsShown() and not v.task:IsShown())
    assert(v.rows[3]:IsShown() and v.markers[1]:IsShown())
    assert(not v.cards[1]:IsShown() and not v.reuse:IsShown())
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
    v.task:SetText("不能生效",true)
    v.task:OnEnterPressed()
    v.demoButton:click()
    assert(v.task:GetText()=="待确认的改动" and not v.demo and v.status:GetText():find("原任务"))
    v.discard:click()
    assert(v.task:GetText()==original and not v.discard:IsShown())
    v.demoButton:click()
    v.lead:click()
    c:pull(9)
    assert(not v.demo and v.label:GetText():find(original,1,true))
    c:tick(12)
    c:finish(9,0)
    c:leave()
    assert(#s.history==1 and #s.saved==0 and not s.plans.lead)
    assert(v:current()==s.history[1] and not v.markers[1]:IsShown())
    assert(v.presets[1]:IsShown() and not v.reuse:IsShown())
    v.task:SetText("临时安排",true)
    v.apply:click()
    c:pull(9)
    c:tick(24)
    c:finish(9,0)
    c:leave()
    assert(v.reuse:IsShown())
    v.reuse:click()
    assert(v.task:GetText()==original and s.plans.member.text=="临时安排")
    v.lead:click()
    assert(not v.reuse:IsShown())
    v.member:click()
    v.add:click()
    assert(v.rename:IsShown() and not v.evidence:IsShown() and not v.subtitle:GetText():find("时长未知"))
    v.rename:SetText("集合点复盘",true)
    v.note:SetText("先标集合点",true)
    v.keep:click()
    assert(s.saved[1].name=="集合点复盘")
    v.rename:SetText("集合点第二版",true)
    assert(s.saved[1].name=="集合点第二版" and v.rows[1].title:GetText()=="集合点第二版")
    v.lead:click()
    assert(v.cards[2]:IsShown() and not v.details:IsShown())
    v.cards[2]:click()
    assert(v.task:GetText():find("打断") and not s.plans.lead)
    v.apply:click()
    assert(s.plans.lead.text:find("打断"))
    for i=1,7 do v.add:click(); v.rename:SetText("第"..i.."条记录",true); v.keep:click() end
    v.archiveTab:click()
    for i=1,6 do v.older:click() end
    assert(v.rows[1].position==7 and v.rows[2].position==8 and not v.rows[3]:IsShown())
    v.rows[2]:click()
    assert(v:current().name=="集合点第二版" and not v.rename:IsShown())
    v.keep:click()
    assert(v.index==7 and v.rows[1].position==7 and not v.rows[2]:IsShown())
    v.demoButton:click()
    v.demoButton:click()
    assert(v.archive and v.index==7 and v:current()==s.saved[7])
end
print("Read-only walkthrough, quick plans, named notes and paged attempt list passed")
return client
