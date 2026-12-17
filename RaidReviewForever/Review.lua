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
    text = text:gsub("|", ""):gsub("%c", " "):match("^%s*(.-)%s*$")
    local n = 0
    for pos in text:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > 48 then return text:sub(1, pos-1) end
    end
    return text
end

local outcomes = {kill=true, failed=true, unknown=true, gap=true, manual=true}
local function summary(a)
    if type(a) ~= "table" or not outcomes[a.result] then return end
    local copy = {
        id=number(a.id), difficulty=number(a.difficulty), name=R.clean(a.name),
        stamp=R.clean(a.stamp), seconds=number(a.seconds), result=a.result,
        member=R.clean(a.member), lead=R.clean(a.lead),
        memberNote=R.clean(a.memberNote), leadNote=R.clean(a.leadNote),
        wiped=a.result == "failed" and a.wiped == true, deaths={},
    }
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

function R.new(db)
    local saved, plans = {}, {}
    if type(db) == "table" and db.schema == 1 then
        if type(db.saved) == "table" then
            for i=1,math.min(#db.saved, 20) do
                local a = summary(db.saved[i])
                if a then saved[#saved+1] = a end
            end
        end
        if type(db.plans) == "table" then
            for _, role in ipairs({"member", "lead"}) do
                local p = db.plans[role]
                if type(p) == "table" then
                    plans[role] = {text=R.clean(p.text), id=number(p.id),
                        difficulty=number(p.difficulty), name=R.clean(p.name)}
                end
            end
        end
    end
    return setmetatable({history={}, saved=saved, plans=plans,
        db={schema=1, saved=saved, plans=plans}}, R)
end

function R:plan(role, attempt)
    local p = self.plans[role]
    if not p then return "" end
    if p.id and (not p.difficulty or not attempt or p.id ~= attempt.id or p.difficulty ~= attempt.difficulty) then
        return ""
    end
    return p.text
end

function R:removePlan(role)
    if self.active or not self.plans[role] then return false end
    self.plans[role] = nil
    return true
end

function R:canBind(a)
    return not a or (a.result == "manual" and not a.id) or (a.id ~= nil and a.difficulty ~= nil)
end

function R:setPlan(role, text, a)
    if self.active or (role ~= "lead" and role ~= "member") then return false end
    if not self:canBind(a) then return false end
    text = R.clean(text)
    if text == "" and self:plan(role, a) == "" then return false end
    self.plans[role] = text ~= "" and {text=text, id=a and a.id,
        difficulty=a and a.difficulty, name=a and a.name} or nil
    return true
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
        stamp=stamp, deaths={}, memberNote="", leadNote=""}
    if a.name == "" then a.name = "首领 #" .. id end
    a.member, a.lead = self:plan("member", a), self:plan("lead", a)
    self.active, self.recent, self.dead = a, {}, false
    return true
end

function R:cast(now, id)
    if not self.active or self.dead or not number(id) then return end
    local list = self.recent
    local last = list[#list]
    if last and last.time == now and last.id == id then return end
    if #list == 3 then table.remove(list, 1) end
    list[#list+1] = {id=id, time=now}
end

function R:death(now)
    local a = self.active
    if not a or self.dead or now < a.start then return false end
    self.dead = true
    if #a.deaths >= 8 then return false end
    local d = {at=now-a.start, casts={}}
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

function R:revive()
    self.dead = false
end

function R:finish(id, code, now, interrupted)
    local a = self.active
    if not a or id ~= a.id then return end
    a.seconds, a.start = math.max(0, now-a.start), nil
    if interrupted then a.result, a.seconds = "gap", nil
    elseif code == 1 then a.result = "kill"
    elseif code == 0 then a.result = "failed"
    else a.result = "unknown" end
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
        if found and item.result ~= "manual" and (not item.id or item.id == a.id)
            and (not item.difficulty or item.difficulty == a.difficulty) then
            if not comparable(item) then break end
            previous = previous or item
            count, seconds = count + 1, seconds + item.seconds
        end
        if item == a then found = true end
    end
    if previous then return previous, count, seconds end
end

function R:manual(stamp)
    if self.active then return end
    return prepend(self.history, {name="手动补记", result="manual", stamp=stamp,
        member="", lead="", memberNote="", leadNote="", deaths={}})
end

function R:pinned(a)
    if not a then return end
    for i, saved in ipairs(self.saved) do
        if saved == a or saved == a.bookmark then return i end
    end
end

function R:changed(a)
    local i = self:pinned(a)
    if i and self.saved[i] ~= a then
        local copy = summary(a)
        self.saved[i], a.bookmark = copy, copy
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
    a.bookmark = prepend(self.saved, summary(a))
    return true
end

function R:clear()
    if self.active then return end
    self.history, self.saved, self.plans = {}, {}, {}
    self.db.saved, self.db.plans = self.saved, self.plans
end
