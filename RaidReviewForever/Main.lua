-- No combat log subscription, player roster, outgoing messages or external log access.
local addon, ns = ...
local events = CreateFrame("Frame")
local state, view, pending, fighting, joinedLate, closing
local function readable(value)
    if issecretvalue and issecretvalue(value) then return false end
    if canaccessvalue and not canaccessvalue(value) then return false end
    return true
end

local function public(value, kind)
    if readable(value) and type(value) == kind then return value end
end

function ns.spellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and public(name, "string") then return ns.Review.clean(name) end
    end
    return "技能 #" .. id
end

local function query(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return public(value, "boolean") end
end

local function encounter()
    if C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress then
        return query(C_InstanceEncounter.IsEncounterInProgress)
    end
    return query(IsEncounterInProgress)
end

-- These flags describe events since login. No payloads, names or timestamps are kept.
local checks = {
    ENCOUNTER_START={}, ENCOUNTER_END={}, PLAYER_DEAD={}, UNIT_SPELLCAST_SUCCEEDED={}, BOSS={},
}
local function observe(event, complete)
    checks[event][complete and "seen" or "missing"] = true
end

local function status(event)
    local f = checks[event]
    if f.seen then return f.missing and "部分可读" or "已观察" end
    if f.missing then return "字段缺失" end
    return f.failed and "未注册" or "未观察"
end

function ns.diagnostics()
    local ok, version, build, _, toc = pcall(GetBuildInfo)
    local function field(x)
        if ok and (public(x, "number") or public(x, "string")) then
            local value = tostring(x)
            if #value <= 16 and value:match("^[%d.]+$") then return value end
        end
        return "未知"
    end
    return "客户端 "..field(version).."  ·  构建 "..field(build).."  ·  接口 "..field(toc)..
        "\n开战 "..status("ENCOUNTER_START").."       结束 "..status("ENCOUNTER_END")..
        "\n倒下 "..status("PLAYER_DEAD").."       本人施法 "..status("UNIT_SPELLCAST_SUCCEEDED")..
        "\n首领施法 "..status("BOSS").."       未观察不代表不支持。"
end

local function stamp()
    return date("%m/%d %H:%M")
end

local function chooseRole()
    if view.busy or view.customRole or view.frame:IsShown() then return end
    view.role = query(UnitIsGroupLeader, "player") and "lead" or "member"
end

local function locked()
    return fighting or query(InCombatLockdown) ~= false
end

local function resume()
    if not state.active and not joinedLate and not locked() then
        local request = closing and closing.request
        closing = nil
        if request then view.returnOpen = true end
        view:rest(pending)
        pending = nil
        chooseRole()
        if request == "check" then view:showChecks() end
    end
end

-- A loading screen can close an attempt before its END arrives. Reuse only
-- the fragment associated with this re-entry, never an unrelated pending row.
local function closeFragment(id, name, difficulty)
    local prior = joinedLate.prior
    if prior and (not id or not prior.id or prior.id == id)
        and (not difficulty or not prior.difficulty or prior.difficulty == difficulty) then
        pending = prior
    else
        local a = state:fragment(stamp())
        local label = ns.Review.clean(name)
        a.name = label ~= "" and label or joinedLate.name
        a.id, a.difficulty = id, difficulty
        pending = a
    end
    joinedLate = nil
end

local function interrupt()
    local a = state.active
    if a then
        pending = state:finish(a.id, nil, GetTime(), true)
    elseif joinedLate then
        closeFragment()
    end
end

-- Personal combat can end while the raid is still fighting. Start the grace
-- period only after the boss is known to have stopped. No polling while dead.
local function awaitEnd(request)
    if closing then
        closing.request = request or closing.request
        return
    end
    local check = {attempt=state.active or joinedLate, request=request}
    closing = check
    C_Timer.After(3, function()
        if closing ~= check then return end
        if (state.active or joinedLate) == check.attempt and not locked() and encounter() == false then
            interrupt()
            resume()
        else
            closing = nil
        end
    end)
end

local function toggle(command)
    if not view then return end
    if command=="live" then view:toggleLive(); return end
    if command=="replay" and state.active then
        if not view.live.enabled then view:toggleLive() end
        view.live:rewind()
        return
    end
    if locked() then return end
    local running = encounter()
    if running then return end
    if state.active or joinedLate then
        if command == "end" then
            closing = nil
            interrupt()
        else
            if running == false then awaitEnd(command == "check" and "check" or "open") end
            return
        end
    end
    if view.busy then view.returnOpen = false; resume() end
    if command=="replay" then
        if not view.frame:IsShown() then chooseRole(); view:open() end
        view:focusMoment()
    elseif command == "check" then
        if not view.frame:IsShown() then chooseRole(); view:open() end
        view:showChecks()
    elseif view.frame:IsShown() then
        view.frame:Hide()
    else
        chooseRole()
        view:open()
    end
end

-- The event also carries GUIDs. Do not inspect the caster GUID or interrupter.
local bossKinds={UNIT_SPELLCAST_START="bossStart",UNIT_SPELLCAST_SUCCEEDED="bossSuccess",
    UNIT_SPELLCAST_INTERRUPTED="bossStop"}
local function bossEvent(frame,event,unit,_,id)
    if not state.active then return end
    unit,id=public(unit,"string"),public(id,"number")
    observe("BOSS",unit==frame.token and id)
    if unit==frame.token and id then
        state:boss(GetTime(),unit,bossKinds[event],id)
    end
end

local function initialize()
    state = ns.Review.new(RaidReviewForeverDB)
    RaidReviewForeverDB = state.db
    view = ns.newView(state)
    SLASH_RAIDREVIEWFOREVER1 = "/rrf"
    SlashCmdList.RAIDREVIEWFOREVER = toggle
    local supported = true
    for _, event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","GROUP_ROSTER_UPDATE",
        "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","ENCOUNTER_START","ENCOUNTER_END",
        "PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"}) do
        local ok, registered = pcall(events.RegisterEvent, events, event)
        if not ok or registered == false then
            supported = false
            if checks[event] then checks[event].failed = true end
        end
    end
    local ok, registered = pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
    if not ok or registered == false then checks.UNIT_SPELLCAST_SUCCEEDED.failed = true end
    for i=1,5 do
        local watcher=CreateFrame("Frame",nil,UIParent)
        watcher.token="boss"..i
        watcher:SetScript("OnEvent",bossEvent)
        for name in pairs(bossKinds) do
            local ok,registered=pcall(watcher.RegisterUnitEvent,watcher,name,watcher.token)
            if not ok or registered==false then checks.BOSS.failed=true end
        end
    end
    if not supported or checks.UNIT_SPELLCAST_SUCCEEDED.failed then
        view.footer:SetText("部分事件不可用 · /rrf check 查看详情")
        view.limited = true
    end
    chooseRole()
end

events:SetScript("OnEvent",function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == addon and not state then initialize() end
        return
    end
    if not state then return end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not state.active then return end
        local unit, _, id = ...
        if public(unit, "string") ~= "player" then return end
        id = public(id, "number")
        observe(event, id)
        if id then state:cast(GetTime(),id) end
    elseif event == "ENCOUNTER_START" then
        local id, name, difficulty = ...
        id, difficulty = public(id, "number"), public(difficulty, "number")
        observe(event, id and difficulty)
        if joinedLate and joinedLate.exited then interrupt() end
        if not id then
            closing = nil
            if state.active then interrupt() end
            joinedLate = joinedLate or {name="首领未确认"}
            view:combat()
            return
        end
        if state:start(id, public(name, "string"), difficulty, GetTime(), stamp()) then
            pending, joinedLate, closing = nil, nil, nil
            view:combat()
        end
    elseif event == "ENCOUNTER_END" then
        local id, name, difficulty, _, code = ...
        id, difficulty, code = public(id, "number"), public(difficulty, "number"), public(code, "number")
        observe(event, id and difficulty and (code == 0 or code == 1))
        if state.active then
            if id and id ~= state.active.id then return end
            local mismatch = difficulty and state.active.difficulty and difficulty ~= state.active.difficulty
            pending = state:finish(state.active.id, code, GetTime(), not id or mismatch)
        elseif joinedLate then
            closeFragment(id, public(name, "string"), difficulty)
        else
            return
        end
        view.live:bind(nil)
        resume()
    elseif event == "PLAYER_DEAD" then
        if state.active then observe(event, true) end
        if state:death(GetTime()) and view.live.enabled then view.live:rewind(true) end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if query(UnitIsDeadOrGhost, "player") == false then state:revive(GetTime()) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        fighting, closing = true, nil
        view:combat()
    elseif event == "PLAYER_REGEN_ENABLED" then
        fighting = false
        if state.active or joinedLate then
            if joinedLate then joinedLate.exited = true end
            if encounter() == false then awaitEnd() end
        else
            resume()
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        closing = nil
        interrupt()
        view:combat()
    elseif event == "PLAYER_ENTERING_WORLD" then
        closing = nil
        fighting = query(InCombatLockdown) == true
        if not state.active and encounter() == true then
            local prior = pending and pending.result == "gap" and pending or nil
            joinedLate = joinedLate or {name="途中加入", prior=prior}
        elseif joinedLate then
            closeFragment()
        end
        if fighting or joinedLate then view:combat() else resume() end
    elseif event == "GROUP_ROSTER_UPDATE" then
        chooseRole()
    end
end)
events:RegisterEvent("ADDON_LOADED")
