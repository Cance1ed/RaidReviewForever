local _, ns = ...
local clean = ns.Review.clean
local mint, pale, muted, amber = {0.49,0.94,0.81}, {0.94,0.97,1}, {0.68,0.77,0.81}, {1,0.79,0.45}

local function fill(frame, r,g,b,a)
    local t = frame:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(r,g,b,a or 1)
    return t
end

local function text(frame, x,y,w,h, color, font)
    local t = frame:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", x,-y)
    t:SetSize(w,h)
    t:SetJustifyH("LEFT")
    t:SetTextColor(unpack(color))
    return t
end

local function button(frame, title, x,y,w, click)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(w, 29)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x,-y)
    local bg = fill(b, .12,.23,.27)
    local caption = text(b, 3,0,w-6,29,pale)
    caption:SetJustifyH("CENTER")
    caption:SetText(title)
    b.caption = caption
    function b:select(active)
        if active then
            bg:SetColorTexture(.20,.48,.43,1)
        else
            bg:SetColorTexture(.12,.23,.27,1)
        end
    end
    b:SetScript("OnEnter", function() caption:SetTextColor(unpack(amber)) end)
    b:SetScript("OnLeave", function() caption:SetTextColor(unpack(pale)) end)
    b:SetScript("OnClick", click)
    return b
end

local function input(frame, x,y,w,hint)
    local b = CreateFrame("EditBox", nil, frame)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x,-y)
    b:SetSize(w, 30)
    b:SetFontObject(GameFontHighlight)
    b:SetAutoFocus(false)
    b:SetTextInsets(8,8,0,0)
    b:SetMaxLetters(48)
    fill(b, .102,.19,.23)
    b.placeholder = text(b,8,0,w-16,30,muted,"GameFontHighlightSmall")
    b.placeholder:SetText(hint)
    b:SetScript("OnEditFocusGained",function() b.placeholder:Hide() end)
    b:SetScript("OnEditFocusLost",function() b.placeholder:SetShown(b:GetText()=="") end)
    b:SetScript("OnEscapePressed", function() b:ClearFocus() end)
    b:SetScript("OnEnterPressed", function() b:ClearFocus() end)
    return b
end

local function clock(t)
    if not t then return "时长未知" end
    if t >= 3600 then
        return ("%d:%02d:%02d"):format(math.floor(t/3600), math.floor(t/60)%60, math.floor(t%60))
    end
    return ("%02d:%02d"):format(math.floor(t/60), math.floor(t%60))
end

local result = {kill="已击杀", failed="未击杀", gap="记录中断", unknown="结果未确认", manual="本人手记"}

function ns.newView(state)
    local v = {state=state, role="member", index=1, death=1}
    -- Keep unfinished text in memory only. Archive tables are never given draft fields.
    local drafts = setmetatable({}, {__mode="k"})
    local function draft()
        local key = v:current() or v
        drafts[key] = drafts[key] or {}
        return drafts[key]
    end
    local frame = CreateFrame("Frame", "RaidReviewForeverPanel", UIParent)
    v.frame = frame
    frame:Hide()
    frame:SetSize(566, 514)
    frame:SetFrameStrata("DIALOG")
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() frame:StartMoving() end)
    frame:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    if UISpecialFrames then table.insert(UISpecialFrames,"RaidReviewForeverPanel") end
    fill(frame,.038,.095,.12,.98)
    local stripe = frame:CreateTexture(nil,"ARTWORK")
    stripe:SetPoint("TOPLEFT")
    stripe:SetSize(566,3)
    stripe:SetColorTexture(unpack(mint))
    text(frame,18,14,138,30,mint,"GameFontNormalLarge"):SetText("团本复盘")
    local function viewRole(role)
        if v.busy then return end
        v.customRole, v.role = true, role
        v:reset()
    end
    v.check = button(frame,"本机检查",160,14,100,function()
        if v.checking then v:render() else v:showChecks() end
    end)
    v.member = button(frame,"我的回顾",277,14,98,function() viewRole("member") end)
    v.lead = button(frame,"指挥手记",380,14,98,function() viewRole("lead") end)
    button(frame,"关闭",483,14,65,function() frame:Hide() end)

    local function navigate(archive, pos)
        v.archive, v.index = archive, pos
        v:reset()
    end
    v.session = button(frame,"本次登录",18,56,97,function() navigate(false,1) end)
    v.archiveTab = button(frame,"已保留",120,56,97,function() navigate(true,1) end)
    v.add = button(frame,"补记一把",222,56,96,function()
        if not v.busy then state:manual(date("%m/%d %H:%M")); navigate(false,1) end
    end)
    v.older = button(frame,"上一把",371,56,86,function() navigate(v.archive, v.index+1) end)
    v.newer = button(frame,"下一把",462,56,86,function() navigate(v.archive, v.index-1) end)
    v.title = text(frame,18,96,530,27,pale,"GameFontNormalLarge")
    v.subtitle = text(frame,18,124,530,23,muted)
    v.fact = text(frame,18,151,530,40,amber)
    v.evidence = button(frame,"展开依据",18,196,106,function()
        v.expanded, v.comparing = not v.expanded, false
        v:render()
    end)
    v.compare = button(frame,"对照上把",129,196,102,function()
        v.comparing, v.expanded = not v.comparing, false
        v:render()
    end)
    v.nextDeath = button(frame,"下次倒下",236,196,97,function()
        v.death = v.death % #v:current().deaths + 1
        v:render()
    end)
    v.wipe = button(frame,"标记灭团",338,196,102,function()
        local a = v:current()
        if a and not v.archive and a.result == "failed" then
            a.wiped = not a.wiped
            state:changed(a)
            v:render()
        end
    end)
    v.keep = button(frame,"保留摘要",445,196,103,function()
        local a = v:current()
        if not a then return end
        if not state:pinned(a) and #state.saved >= 20 then
            if not v.replaceUntil or GetTime() >= v.replaceUntil then
                v:render()
                v.replaceUntil = GetTime()+5
                local oldest = state.saved[#state.saved]
                v.keep.caption:SetText("确认替换")
                v.status:SetText("已满 20 份。5 秒内再点将替换 "..oldest.stamp.." 的 "..oldest.name)
                C_Timer.After(5,function()
                    if v.replaceUntil and GetTime() >= v.replaceUntil then v:render() end
                end)
                return
            end
        end
        state:pin(a)
        v:reset()
    end)
    v.details = text(frame,18,232,530,76,muted)
    v.noteTitle = text(frame,18,310,530,22,mint)
    v.note = input(frame,18,336,530,"只记你亲眼看到的情况。请勿写入他人信息。")
    v.note:SetScript("OnTextChanged",function(box,user)
        local a = v:current()
        if not user or not a or v.archive or v.busy then return end
        box.placeholder:SetShown(box:GetText()=="")
        a[v.role.."Note"] = clean(box:GetText())
        state:changed(a)
    end)
    v.savedNote = text(frame,18,335,530,36,pale)
    v.taskTitle = text(frame,18,374,530,22,mint)
    v.task = input(frame,18,400,407,"例如：落点亮起先移动，随后归位")
    local function apply()
        if v.busy then return end
        local value = clean(v.task:GetText())
        local a = v:current()
        if not state:canBind(a) then
            v.status:SetText("首领或难度未知，原任务不变。请用“补记一把”设置通用任务。")
            return
        end
        if state:setPlan(v.role, value, a) then
            draft()[v.role] = nil
            v:reset()
            v.status:SetText(value == "" and "已撤下此视角的任务。" or "已设为本机任务。下一次匹配时显示，不会发给队友。")
        else
            v.status:SetText("请先填入一条任务。其他首领的任务没有改变。")
        end
    end
    v.apply = button(frame,"设为下把",431,400,117,apply)
    v.apply:select(true)
    v.task:SetScript("OnEnterPressed",apply)
    v.task:SetScript("OnTextChanged",function(box, typed)
        if typed then
            box.placeholder:SetShown(box:GetText()=="")
            draft()[v.role] = box:GetText()
            v:render()
            v.status:SetText("任务尚未生效。回车或点击“设为下把”确认。")
        end
    end)
    v.status = text(frame,18,439,530,30,muted,"GameFontHighlightSmall")
    v.footer = text(frame,18,472,300,30,muted,"GameFontHighlightSmall")
    v.remove = button(frame,"撤下任务",320,472,106,function()
        if not v.busy and state:removePlan(v.role) then
            v:reset()
            v.status:SetText("已撤下此视角的任务。手记和摘要仍然保留。")
        end
    end)
    v.clear = button(frame,"清空本角色",431,472,117,function()
        if v.busy then return end
        if v.untilTime and GetTime() < v.untilTime then
            state:clear()
            drafts = setmetatable({}, {__mode="k"})
            navigate(false,1)
        else
            v:render()
            v.untilTime = GetTime()+5
            v.clear.caption:SetText("确认清空")
            v.status:SetText("将删除此角色全部任务、手记和保留摘要。5 秒内再次点击确认。")
            C_Timer.After(5,function()
                if v.untilTime and GetTime() >= v.untilTime then v:render() end
            end)
        end
    end)
    frame:SetScript("OnHide",function()
        v.note:ClearFocus()
        v.task:ClearFocus()
        frame:StopMovingOrSizing()
        v.untilTime, v.replaceUntil = nil, nil
    end)

    local bar = CreateFrame("Button", nil, UIParent)
    v.bar = bar
    bar:SetSize(508, 40)
    bar:SetPoint("TOP",UIParent,"TOP",0,-98)
    bar:Hide()
    fill(bar,.035,.12,.15,.94)
    v.label = text(bar,12,0,484,40,mint)
    bar:SetScript("OnClick",function()
        if not v.busy then v:open() end
    end)

    function v:current()
        local list = self.archive and state.saved or state.history
        return list[self.index]
    end

    function v:reset()
        self.expanded, self.comparing, self.death = false, false, 1
        self.note:ClearFocus()
        self.task:ClearFocus()
        local list = self.archive and state.saved or state.history
        self.index = math.max(1, math.min(self.index, #list))
        local a = self:current()
        self.note:SetText(a and a[self.role.."Note"] or "")
        self.task:SetText(draft()[self.role] or state:plan(self.role, a))
        self.note.placeholder:SetShown(self.note:GetText()=="")
        self.task.placeholder:SetShown(self.task:GetText()=="")
        self.task:SetCursorPosition(0)
        self.note:SetCursorPosition(0)
        self:render()
    end

    function v:showChecks()
        if self.busy then return end
        self.expanded, self.comparing = false, false
        self:render()
        self.checking = true
        self.check:select(true)
        self.check.caption:SetText("收起检查")
        self.details:SetText(ns.diagnostics())
        self.status:SetText("检查结果不会保存或发送。倒下与施法仅检查首领战中的本人事件。")
    end

    function v:render()
        self.checking = false
        self.check:select(false)
        self.check.caption:SetText("本机检查")
        self.untilTime, self.replaceUntil = nil, nil
        self.clear.caption:SetText("清空本角色")
        local list = self.archive and state.saved or state.history
        local a = self:current()
        local lead = self.role == "lead"
        self.member:select(not lead)
        self.lead:select(lead)
        self.session:select(not self.archive)
        self.archiveTab:select(self.archive)
        self.older:SetShown(self.index < #list)
        self.newer:SetShown(self.index > 1)
        self.add:SetShown(not self.archive)
        self.keep:SetShown(a ~= nil)
        self.wipe:SetShown(a ~= nil and not self.archive and a.result == "failed")
        local previous, count, seconds = state:previous(a)
        self.evidence:SetShown(a ~= nil)
        self.compare:SetShown(previous ~= nil)
        self.compare.caption:SetText(self.comparing and "关闭对照" or "对照上把")
        self.nextDeath:SetShown(a ~= nil and self.expanded and not lead and #a.deaths > 1)
        self.note:SetShown(a ~= nil and not self.archive)
        self.savedNote:SetShown(not a or self.archive)
        self.noteTitle:SetText(lead and "我的指挥手记 · 仅本机" or "我的观察 · 仅本机")
        self.taskTitle:SetText((lead and "下一把口令" or "我的下一步") ..
            (not state:canBind(a) and "  /  首领或难度未知" or
             a and a.id and "  /  当前首领与难度 " .. a.difficulty or "  /  通用任务") ..
            (draft()[self.role] and "  ·  草稿未生效" or ""))
        self.footer:SetText(self.limited and "部分事件不可用  ·  仅供参考  ·  /rrf" or "仅此角色  ·  摘要 "..#state.saved.." / 20  ·  /rrf")
        local p = state.plans[self.role]
        self.remove:SetShown(p ~= nil)
        if p and state:plan(self.role, a) == "" then
            self.status:SetText("已绑定 "..(p.name or "").."（难度 "..(p.difficulty or "未知").."）  ·  "..p.text.."。新任务会覆盖它。")
        else
            self.status:SetText("每个视角仅一条生效任务。回车确认，清空文字后确认可撤下。")
        end
        if not a then
            self.title:SetText(self.archive and "还没有保留的摘要" or "先写下这一把要做的事")
            self.subtitle:SetText("没有可核对的记录 · 不推断原因")
            self.fact:SetText(lead and "开怪前确认一句口令。这里不会向队友发送消息。"
                or "可以先填下方任务，开战后只保留这一行提示。")
            self.details:SetText(self.archive and "在本次登录页选择一把，点击“保留摘要”。逐次施法只在本次登录可见。"
                or "首领战结束后可查看本机记录。重新登录不会还原未保留的战斗。\n如错过首领事件，点击“补记一把”记录自己的观察。")
            self.savedNote:SetText("暂无手记")
            return
        end
        local d = a.deaths[self.death]
        self.title:SetText(a.name)
        self.subtitle:SetText(("%s   ·   %s   ·   %s   ·   倒序 %d / %d"):format(
            a.stamp,clock(a.seconds),a.wiped and "灭团（本人标记）" or result[a.result],self.index,#list))
        self.wipe.caption:SetText(a.wiped and "撤销标记" or "标记灭团")
        self.keep.caption:SetText(state:pinned(a) and "取消保留" or "保留摘要")
        self.evidence.caption:SetText(self.expanded and "收起依据" or "展开依据")
        self.savedNote:SetText(a[self.role.."Note"] ~= "" and a[self.role.."Note"] or "未写手记")
        if a.result == "gap" or a.result == "unknown" then
            self.fact:SetText("本机记录不完整，无法判断结果。下一把先核对任务。")
        elseif a.result == "manual" then
            self.fact:SetText("本人补记 · 没有自动匹配战斗或人员。")
        elseif lead then
            self.fact:SetText(a.result == "kill" and "已击杀。复核这次口令是否清楚，保留有效的安排。"
                or "未击杀的原因尚未确定。先核对分工，再改一句口令。")
        elseif d then
            if a.seconds and d.at <= a.seconds then
                local hint = not d.casts and "摘要不含施法。" or
                    (#d.casts == 0 and "此前 5 秒未读到施法。" or "可核对此前 5 秒的施法。")
                self.fact:SetText(("我在 %s 倒下，距本把结束 %s。%s"):format(
                    clock(d.at), clock(a.seconds-d.at), hint))
            else
                self.fact:SetText(("我在 %s 倒下。本把结束时间无法核对。"):format(clock(d.at)))
            end
        else
            self.fact:SetText("本机未记录到我倒下。先检查自己的任务是否完成。")
        end
        local task = a[self.role] ~= "" and a[self.role] or "没有预先确认的任务"
        if self.comparing and previous then
            local function facts(item)
                local outcome = item.wiped and "自记灭团" or result[item.result]
                local death = item.deaths[1]
                if not lead then
                    outcome = outcome .. (death and "  ·  首次倒下 "..clock(death.at) or "  ·  未记录到倒下")
                end
                return clock(item.seconds).."  ·  "..outcome
            end
            local changed = a[self.role] ~= previous[self.role]
            self.details:SetText("上把  /  "..facts(previous).."\n本把  /  "..facts(a)..
                ("\n截至本把可核对 %d 把  ·  战斗合计 %s\n"):format(count,clock(seconds))..
                (changed and "两把的任务有变化。" or "两把的任务相同。").."时长差异不能说明原因。")
            self.status:SetText("限本次登录最近 20 条内同首领、同难度的完整记录，合计不含休整。")
        elseif not self.expanded then
            self.details:SetText("本把任务  /  "..task.."\n只保留你主动选择的摘要。手记不代表系统判定。")
        elseif lead then
            self.details:SetText("本机记录  /  "..result[a.result].."，"..clock(a.seconds)..
                "。\n未采集队友的伤害、站位或治疗信息，不能据此归责。\n原有安排  /  "..task)
        elseif not d then
            self.details:SetText("没有本人的可用死亡时间窗。\n请在原生统计中核对伤害、治疗、打断或驱散。未观察到不等于零。")
        else
            local rows = {("第 %d / %d 次倒下 · 最多回看 5 秒 · 仅列本人最后 3 次可读成功施法"):format(self.death,#a.deaths)}
            if not d.casts then
                rows[2] = "保留的摘要不含施法明细。"
            elseif #d.casts == 0 then
                rows[2] = "没有可读记录，不能判断是否使用了技能。"
            else
                for i=math.max(1,#d.casts-2),#d.casts do
                    local c = d.casts[i]
                    rows[#rows+1] = ("倒下前 %.1f 秒    %s"):format(c.before,ns.spellName(c.id))
                end
            end
            self.details:SetText(table.concat(rows,"\n"))
            self.status:SetText("施法成功不代表命中或有效覆盖。死因请核对系统回顾。")
        end
    end

    function v:open()
        if self.busy then return end
        bar:Hide()
        self.archive, self.index = false, 1
        self:reset()
        frame:SetScale(math.min(1, UIParent:GetWidth()/586, UIParent:GetHeight()/534))
        frame:Show()
    end

    function v:combat(task)
        self.busy = true
        self.returnOpen = self.returnOpen or frame:IsShown()
        frame:Hide()
        self.label:SetText((self.role == "lead" and "口令  ·  " or "任务  ·  ")..task)
        bar:EnableMouse(false)
        bar:SetShown(task ~= "")
    end

    function v:rest(a)
        self.busy = false
        bar:Hide()
        if self.returnOpen then
            self.returnOpen = false
            self:open()
        elseif a then
            self.label:SetText(a.name.."  ·  "..result[a.result].."    点击查看本机记录")
            bar:EnableMouse(true)
            bar:Show()
            C_Timer.After(12,function()
                if not self.busy and state.history[1] == a then bar:Hide() end
            end)
        end
    end
    return v
end
