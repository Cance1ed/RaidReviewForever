-- No combat log subscription, player roster, outgoing messages or external log access.
local addon, ns = ...
local events = CreateFrame("Frame")
local state, view, pending, fighting, joinedLate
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
        view:rest(pending)
        pending = nil
        chooseRole()
    end
end

local function interrupt()
    local a = state.active
    if a then pending = state:finish(a.id, nil, GetTime(), true) end
end

local function toggle(command)
    if not view then return end
    if locked() then
        if view.bar:IsShown() then view.bar:Hide() end
        return
    end
    local running = encounter()
    if running then return end
    if state.active or joinedLate then
        if running == false or command == "end" then
            interrupt()
            joinedLate = false
        else
            return
        end
    end
    if view.busy then view.returnOpen = false; resume() end
    if view.frame:IsShown() then view.frame:Hide() else chooseRole(); view:open() end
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
        if not ok or registered == false then supported = false end
    end
    local ok, registered = pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
    if not supported or not ok or registered == false then
        view.footer:SetText("部分事件不可用 · 使用手记 /rrf")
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
        if public(unit, "string") == "player" and public(id, "number") then
            state:cast(GetTime(),id)
        end
    elseif event == "ENCOUNTER_START" then
        local id, name, difficulty = ...
        if not public(id, "number") then return end
        if state:start(id, public(name, "string"), public(difficulty, "number"), GetTime(), stamp()) then
            pending, joinedLate = nil, false
            view:combat(state.active[view.role])
        end
    elseif event == "ENCOUNTER_END" then
        local id, name, difficulty, _, code = ...
        id = public(id, "number")
        if state.active then
            if id and id ~= state.active.id then return end
            local mode = public(difficulty, "number")
            local mismatch = mode and state.active.difficulty and mode ~= state.active.difficulty
            pending = state:finish(state.active.id, public(code, "number"), GetTime(), not id or mismatch)
        elseif joinedLate then
            -- Re-entry can deliver END for the pull already closed at the loading screen.
            if not (pending and pending.result == "gap" and (not id or pending.id == id)) then
                local a = state:manual(stamp())
                a.name, a.result, a.id = public(name, "string") and ns.Review.clean(name) or "途中加入", "gap", id
                a.difficulty = public(difficulty, "number")
                pending = a
            end
        else
            return
        end
        joinedLate = false
        resume()
    elseif event == "PLAYER_DEAD" then
        state:death(GetTime())
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if query(UnitIsDeadOrGhost, "player") == false then state:revive() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        fighting = true
        view:combat(state.active and state.active[view.role] or "")
    elseif event == "PLAYER_REGEN_ENABLED" then
        fighting = false
        if state.active or joinedLate then
            local expected = state.active
            C_Timer.After(3, function()
                if state.active == expected and not locked() and encounter() == false then
                    interrupt()
                    joinedLate = false
                    resume()
                end
            end)
        else
            resume()
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        interrupt()
        view:combat("")
    elseif event == "PLAYER_ENTERING_WORLD" then
        fighting = query(InCombatLockdown) == true
        joinedLate = not state.active and encounter() == true
        if fighting or joinedLate then view:combat("") else resume() end
    elseif event == "GROUP_ROSTER_UPDATE" then
        chooseRole()
    end
end)
events:RegisterEvent("ADDON_LOADED")
