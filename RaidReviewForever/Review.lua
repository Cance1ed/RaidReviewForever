-- Only plain values that have passed the client adapter belong in this model.
local _, ns = ...
local R = {}
R.__index = R
ns.Review = R

local function number(n)
    if type(n) == "number" and n >= 0 and n < 1e10 then return n end
end

-- Limit by UTF-8 characters, and never treat user text as WoW markup.
function R.clean(text)
    if type(text) ~= "string" then return "" end
    -- Bound malformed saved strings too, even if no UTF-8 start bytes occur.
    text = text:sub(1, 48*4):gsub("|", ""):gsub("%c", " "):match("^%s*(.-)%s*$")
    local n = 0
    for pos in text:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > 48 then return text:sub(1, pos-1) end
    end
    return text
end

local outcomes = {kill=true, failed=true, unknown=true, gap=true}
local function summary(a, legacy)
    if type(a) ~= "table" or not (outcomes[a.result] or (legacy and a.result == "manual")) then return end
    local copy = {
        id=number(a.id), difficulty=number(a.difficulty), name=R.clean(a.name),
        stamp=R.clean(a.stamp), seconds=number(a.seconds), result=a.result,
        deaths={},
    }
    if legacy then
        for _, key in ipairs({"member", "lead", "memberNote", "leadNote"}) do
            local text = R.clean(a[key])
            if text ~= "" then copy[key] = text end
        end
        if a.result == "failed" and a.wiped == true then copy.wiped = true end
        if a.result ~= "manual" and not copy.wiped and not copy.member and not copy.lead
            and not copy.memberNote and not copy.leadNote then return end
    end
    if type(a.deaths) == "table" then
        for i=1,math.min(#a.deaths, 8) do
            local d = a.deaths[i]
            if type(d) == "table" and number(d.at) then
                copy.deaths[#copy.deaths+1] = {at=d.at}
            end
        end
    end
    return copy
end

local function summaries(rows, legacy)
    local saved = {}
    if type(rows) == "table" then
        for i=1,math.min(#rows, 20) do
            local a = summary(rows[i], legacy)
            if a then saved[#saved+1] = a end
        end
    end
    return saved
end

-- Only schema 1 migrates live fields. Later loads revalidate the isolated copy.
local function privateArchive(source)
    if type(source) ~= "table" then return end
    local saved, plans = summaries(source.saved, true), {}
    if type(source.plans) == "table" then
        for _, role in ipairs({"member", "lead"}) do
            local p = source.plans[role]
            if type(p) == "table" then
                local text = R.clean(p.text)
                if text ~= "" then
                    plans[role] = {text=text, id=number(p.id),
                        difficulty=number(p.difficulty), name=R.clean(p.name)}
                end
            end
        end
    end
    if #saved > 0 or next(plans) then return {saved=saved, plans=plans} end
end

function R.new(db)
    if type(db) ~= "table" or (db.schema ~= 1 and db.schema ~= 2) then db = {} end
    local saved = summaries(db.saved)
    local legacy = privateArchive(db.schema == 1 and db or db.legacy)
    return setmetatable({history={}, saved=saved, db={schema=2, saved=saved, legacy=legacy}}, R)
end

local function prepend(list, a)
    table.insert(list, 1, a)
    if #list > 20 then table.remove(list) end
    return a
end

function R:start(id, name, difficulty, now, stamp)
    if not number(id) then return false end
    if self.active then
        if self.active.id == id and self.active.difficulty == difficulty
            and now - self.active.start <= 1 then return false end
        self:finish(self.active.id, nil, now, true)
    end
    local a = {id=id, name=R.clean(name), difficulty=difficulty, start=now,
        stamp=stamp, deaths={}, events={}, recentEvents={}}
    if a.name == "" then a.name = "首领 #" .. id end
    self.active, self.recent, self.dead = a, {}, false
    return true
end

-- The live tail shares event objects with the replay but keeps moving after its cap.
local function record(a, now, kind, id, unit)
    local events, recent = a.events, a.recentEvents
    local event = {at=now-a.start, kind=kind, id=id, unit=unit}
    local pos = #recent+1
    while pos > 1 and recent[pos-1].at > event.at do pos = pos-1 end
    table.insert(recent, pos, event)
    if #recent > 64 then table.remove(recent, 1) end
    if #events >= 512 then
        a.truncated = true
    else
        events[#events+1] = event
    end
    return event
end

local bossKinds = {bossStart=true, bossSuccess=true, bossStop=true}
function R:boss(now, unit, kind, id)
    local a = self.active
    if not a or not number(now) or now < a.start or not number(id) or id <= 0 or id % 1 ~= 0
        or type(unit) ~= "string" or not unit:match("^boss[1-5]$") or not bossKinds[kind] then return end
    local at = now-a.start
    for i=#a.recentEvents,1,-1 do
        local e = a.recentEvents[i]
        if e.at < at then break end
        if e.at == at and e.unit == unit and e.kind == kind and e.id == id then return end
    end
    record(a, now, kind, id, unit)
end

function R:cast(now, id)
    local a = self.active
    if not a or self.dead or not number(id) or not number(now) or now < a.start then return end
    local list = self.recent
    local last = list[#list]
    if last and last.time == now and last.id == id then return end
    if #list == 3 then table.remove(list, 1) end
    list[#list+1] = {id=id, time=now}
    record(a, now, "cast", id)
end

function R:death(now)
    local a = self.active
    if not a or self.dead or not number(now) or now < a.start then return false end
    self.dead = true
    local event = record(a, now, "death")
    if #a.deaths >= 8 then return false end
    local d = {at=event.at, event=event, casts={}, window={}}
    -- Freeze the evidence now. A later boss notification can share this
    -- timestamp, and the middle of a long replay may be dropped at finish.
    for i=#a.recentEvents,1,-1 do
        local e = a.recentEvents[i]
        if event.at-e.at > 5 or (e~=event and (e.kind=="death" or e.kind=="revive")) then break end
        if e~=event and e.at<=event.at then
            table.insert(d.window,1,e)
            if #d.window==3 then break end
        end
    end
    for _, cast in ipairs(self.recent) do
        local before = now - cast.time
        if before >= 0 and before <= 5 then
            d.casts[#d.casts+1] = {id=cast.id, before=before}
        end
    end
    a.deaths[#a.deaths+1] = d
    self.recent = {}
    return true
end

function R:revive(now)
    local a = self.active
    if not a or not self.dead then return end
    self.dead = false
    if number(now) and now >= a.start then record(a, now, "revive") end
end

function R:finish(id, code, now, interrupted)
    local a = self.active
    if not a or id ~= a.id then return end
    a.seconds, a.start = math.max(0, now-a.start), nil
    if interrupted then a.result, a.seconds = "gap", nil
    elseif code == 1 then a.result = "kill"
    elseif code == 0 then a.result = "failed"
    else a.result = "unknown" end
    if a.truncated then
        -- Reserve the last 64 slots for the finish, even on long attempts.
        for i,event in ipairs(a.recentEvents) do a.events[448+i]=event end
    end
    a.recentEvents = nil
    self.active, self.recent, self.dead = nil, nil, nil
    return prepend(self.history, a)
end

-- Compare only complete attempts from this login. Never infer a result from duration.
function R:previous(a)
    local function comparable(item)
        return item and item.id and item.difficulty and item.seconds
            and (item.result == "kill" or item.result == "failed")
    end
    if not comparable(a) then return end
    local found, previous = false, nil
    local count, seconds = 1, a.seconds
    for _, item in ipairs(self.history) do
        -- A fragment with missing identity could be the previous matching pull.
        if found and (not item.id or item.id == a.id)
            and (not item.difficulty or item.difficulty == a.difficulty) then
            if not comparable(item) then break end
            previous = previous or item
            count, seconds = count + 1, seconds + item.seconds
        end
        if item == a then found = true end
    end
    if previous then return previous, count, seconds end
end

function R:fragment(stamp)
    if self.active then return end
    return prepend(self.history, {name="途中加入", result="gap", stamp=stamp, deaths={}})
end

function R:pinned(a)
    if not a then return end
    for i, saved in ipairs(self.saved) do
        if saved == a or saved == a.bookmark then return i end
    end
end

function R:pin(a)
    if self.active or not a then return false end
    local i = self:pinned(a)
    if i then
        table.remove(self.saved, i)
        a.bookmark = nil
        return false
    end
    local copy = summary(a)
    if not copy then return false end
    a.bookmark = prepend(self.saved, copy)
    return true
end

function R:clear()
    if self.active then return end
    self.history, self.saved = {}, {}
    self.db.saved, self.db.legacy = self.saved, nil
end
