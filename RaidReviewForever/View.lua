local _, ns = ...
local clean = ns.Review.clean
local W,H = 884,604
local ink,side,panel = {.042,.061,.091},{.064,.092,.131},{.081,.115,.158}
local edge,light,muted = {.164,.213,.273},{.95,.952,.935},{.684,.758,.817}
local gold,teal,coral = {1,.802,.475},{.37,.876,.777},{1,.59,.49}
local large,small = "GameFontNormalLarge","GameFontHighlightSmall"

local function box(frame,x,y,w,h,color,layer)
    local t=frame:CreateTexture(nil,layer or "BACKGROUND")
    t:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    t:SetColorTexture(unpack(color))
    return t
end

local function text(frame,x,y,w,h,color,font,align)
    local t=frame:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    t:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    t:SetJustifyH(align or "LEFT")
    t:SetTextColor(unpack(color))
    return t
end

local function short(s,limit)
    local n=0
    for pos in s:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        n=n+1
        if n>limit then return s:sub(1,pos-1).."…" end
    end
    return s
end

local function button(frame,title,x,y,w,click,style,h)
    h=h or 30
    local b=CreateFrame("Button",nil,frame)
    b:SetSize(w,h)
    b:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-y)
    local bg=box(b,0,0,w,h,panel)
    local line=box(b,0,h-2,w,2,gold,"ARTWORK")
    local c=text(b,2,0,w-4,h,light,style=="quiet" and small or nil,"CENTER")
    c:SetText(title)
    b.caption=c
    local function paint()
        local focus=b.active or b.hover
        local color=style=="primary" and (b.hover and {1,.9,.64} or gold)
            or b.hover and edge or b.active and {.13,.22,.269}
            or style=="quiet" and side or panel
        bg:SetColorTexture(unpack(color))
        line:SetShown(b.active or false)
        c:SetTextColor(unpack(style=="primary" and ink or focus and gold or style=="quiet" and muted or light))
    end
    function b:select(active) self.active=active; paint() end
    b:SetScript("OnEnter",function() b.hover=true; paint() end)
    b:SetScript("OnLeave",function() b.hover=false; paint() end)
    b:SetScript("OnClick",click)
    paint()
    return b
end

local function input(frame,x,y,w,hint)
    local b=CreateFrame("EditBox",nil,frame)
    b:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-y)
    b:SetSize(w,34)
    b:SetFontObject(GameFontHighlight)
    b:SetAutoFocus(false)
    b:SetTextInsets(10,10,0,0)
    b:SetMaxLetters(48)
    box(b,0,0,w,34,{.095,.139,.19})
    local line=box(b,0,33,w,1,edge,"ARTWORK")
    b.placeholder=text(b,10,0,w-20,34,muted,small)
    b.placeholder:SetText(hint)
    b:SetScript("OnEditFocusGained",function() b.placeholder:Hide();line:SetColorTexture(unpack(gold)) end)
    b:SetScript("OnEditFocusLost",function()
        b.placeholder:SetShown(b:GetText()=="")
        line:SetColorTexture(unpack(edge))
    end)
    b:SetScript("OnEscapePressed",function() b:ClearFocus() end)
    b:SetScript("OnEnterPressed",function() b:ClearFocus() end)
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

local function tone(a)
    if a.result=="kill" then return teal end
    if a.result=="failed" then return coral end
    if a.result=="manual" then return gold end
    return muted
end

-- Created only on request. No references to the live history, plans or saved data.
local function example()
    local demo=ns.Review.new()
    for i,duration in ipairs({94,132,156}) do
        demo:start(1,"风暴祭司",1,0,"模拟  20:0"..(i*3))
        local a=demo.active
        a.member="点名后先离开人群，再回到原位"
        a.lead="集合点放在左侧，第二次点名前提醒分散"
        a.memberNote="第二次点名时移动慢了，下把提前向外走。"
        a.leadNote="第二次点名和集合口令重叠，调整喊话顺序。"
        if i>1 then
            if i==2 then
                a.lead="第二次点名之前集合"
                a.member="跟随集合口令靠近队友"
                a.leadNote="点名和集合撞在了一起。"
                a.memberNote="集合时被点名，下一把先分散。"
            end
            demo:death(i==2 and 61 or 82)
            a.deaths[1].casts={{before=4.6,sample="疾行"},{before=1.2,sample="护盾"}}
            if i==3 then demo:revive(); demo:death(145) end
        end
        demo:finish(1,0,duration)
    end
    return demo
end

local prompts={
    {"站位","点名先离开人群，结束后归位","开怪前标集合点，点名时喊分散"},
    {"打断","轮到我时先停手，留好打断","确认打断顺序，安排一名替补"},
    {"减伤","大伤害来临前预留个人减伤","确认前两轮减伤分工"},
    {"转火","目标出现后先切换，再继续输出","提前标记转火目标，统一切换口令"},
}

function ns.newView(state)
    local v={state=state,role="member",index=1,death=1,rows={},presets={},cards={},markers={},priorMarks={},stats={}}
    local drafts=setmetatable({},{__mode="k"})
    local function source() return v.demo or state end
    local function list() return v.archive and state.saved or source().history end
    local function role() return v.demoRole or v.role end
    local function draft()
        local key=v:current() or v
        drafts[key]=drafts[key] or {}
        return drafts[key]
    end
    local function writable() return not v.demo and not v.busy end
    local frame=CreateFrame("Frame","RaidReviewForeverPanel",UIParent)
    v.frame=frame
    frame:Hide()
    frame:SetSize(W,H)
    frame:SetFrameStrata("DIALOG")
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function() frame:StartMoving() end)
    frame:SetScript("OnDragStop",function() frame:StopMovingOrSizing() end)
    if UISpecialFrames then table.insert(UISpecialFrames,"RaidReviewForeverPanel") end
    box(frame,0,0,W,H,ink)
    box(frame,0,0,W,62,side,"BORDER")
    box(frame,0,62,222,H-62,side,"BORDER")
    box(frame,222,62,1,H-62,edge,"ARTWORK")
    box(frame,0,61,W,1,edge,"ARTWORK")
    box(frame,0,0,W,2,gold,"ARTWORK")
    for i,h in ipairs({11,22,16}) do box(frame,16+i*7,43-h,4,h,i==2 and gold or teal,"ARTWORK") end
    text(frame,54,13,162,36,gold,large):SetText("团本复盘")
    local function viewRole(r)
        if v.busy then return end
        if v.demo then v.demoRole=r else v.customRole,v.role=true,r end
        v:reset()
    end
    v.member=button(frame,"我的回顾",242,14,106,function() viewRole("member") end,nil,34)
    v.lead=button(frame,"指挥手记",350,14,106,function() viewRole("lead") end,nil,34)
    local function exitDemo()
        if v.demo then
            v.archive,v.index=v.restoreArchive,v.restoreIndex
            v.demo,v.demoRole=nil,nil
        end
    end
    v.demoButton=button(frame,"看演示",556,15,100,function()
        if v.busy then return end
        if v.demo then exitDemo()
        else
            v.restoreArchive,v.restoreIndex=v.archive,v.index
            v.demo,v.demoRole=example(),v.role
            v.archive,v.index=false,1
        end
        v:reset()
    end)
    v.check=button(frame,"本机检查",665,15,105,function()
        if v.checking then v:render() else v:showChecks() end
    end,"quiet")
    button(frame,"关闭",785,15,78,function() frame:Hide() end,"quiet")

    local function navigate(archive,pos)
        if v.busy then return end
        v.archive,v.index=archive,pos
        v:reset()
    end
    v.session=button(frame,"本次",14,78,94,function() exitDemo();navigate(false,1) end)
    v.archiveTab=button(frame,"已保留",111,78,97,function() exitDemo();navigate(true,1) end)
    v.listTitle=text(frame,19,115,190,22,muted,small)
    for i=1,6 do
        local row=button(frame,"",12,141+(i-1)*51,198,function(b)
            if b.position then navigate(v.archive,b.position) end
        end,"quiet",48)
        row.accent=box(row,0,6,3,36,teal,"ARTWORK")
        row.title=text(row,12,2,174,24,light)
        row.meta=text(row,12,25,178,20,muted,small)
        v.rows[i]=row
    end
    v.emptyList=text(frame,22,166,181,124,muted)
    v.older=button(frame,"上一把",14,455,94,function() navigate(v.archive,v.index+1) end)
    v.newer=button(frame,"下一把",111,455,97,function() navigate(v.archive,v.index-1) end)
    v.add=button(frame,"+  补记一把",14,497,194,function()
        if writable() then state:manual(date("%m/%d %H:%M")); navigate(false,1) end
    end,nil,34)
    v.footer=text(frame,16,535,196,26,muted,small,"CENTER")
    box(frame,14,563,194,1,edge,"ARTWORK")
    v.title=text(frame,244,72,388,31,light,large)
    v.subtitle=text(frame,244,102,616,22,muted,small)
    v.wipe=button(frame,"标记灭团",638,74,106,function()
        local a=v:current()
        if writable() and a and not v.archive and a.result=="failed" then
            a.wiped=not a.wiped
            state:changed(a)
            v:render()
        end
    end)
    v.keep=button(frame,"保留摘要",750,74,110,function()
        local a=v:current()
        if not writable() or not a then return end
        if not state:pinned(a) and #state.saved >= 20 then
            if not v.replaceUntil or GetTime() >= v.replaceUntil then
                v:render()
                v.replaceUntil = GetTime()+5
                local oldest = state.saved[#state.saved]
                v.keep.caption:SetText("确认替换")
                v.status:SetText("已满 20 份。5 秒内再点将替换 "..oldest.stamp.." 的 "..short(oldest.name,12))
                C_Timer.After(5,function()
                    if v.replaceUntil and GetTime() >= v.replaceUntil then v:render() end
                end)
                return
            end
        end
        state:pin(a)
        v:reset()
    end)
    -- The same space is used for the pull overview, a named note or onboarding.
    local strip=CreateFrame("Frame",nil,frame)
    strip:SetSize(616,68)
    strip:SetPoint("TOPLEFT",frame,"TOPLEFT",244,-132)
    v.strip=strip
    box(strip,0,0,616,68,panel)
    for i,x in ipairs({0,202,409}) do
        if i>1 then box(strip,x,11,1,46,edge,"ARTWORK") end
        v.stats[i]={caption=text(strip,x+16,5,180,22,muted,small),
            value=text(strip,x+16,26,180,34,i==1 and gold or light,large)}
    end
    v.renameTitle=text(frame,244,135,614,23,gold)
    v.rename=input(frame,244,163,616,"例如：海加尔峰 · 第二轮集合")
    v.rename:SetScript("OnTextChanged",function(field,typed)
        local a=v:current()
        if not typed or not writable() or v.archive or not a or a.result~="manual" then return end
        local name=clean(field:GetText())
        a.name=name~="" and name or "手动补记"
        field.placeholder:SetShown(field:GetText()=="")
        state:changed(a)
        v:render()
    end)
    v.guide=text(frame,244,131,610,68,light,large)
    v.hint=text(frame,244,205,616,30,muted)
    v.lanes={}
    for i=1,2 do
        local y=204+(i-1)*20
        local lane=CreateFrame("Frame",nil,frame)
        lane:SetPoint("TOPLEFT",frame,"TOPLEFT",244,-y)
        lane:SetSize(616,20)
        lane.key=text(lane,0,0,48,20,muted,small)
        lane.key:SetText(i==1 and "本把" or "上把")
        box(lane,51,7,480,6,edge)
        lane.fill=box(lane,51,7,480,6,i==1 and teal or muted,"BORDER")
        lane.value=text(lane,540,0,76,20,light,small,"RIGHT")
        v.lanes[i]=lane
    end
    local function showDeath(i)
        v.death,v.expanded,v.comparing=i,true,false
        v:render()
    end
    for i=1,8 do
        local mark=CreateFrame("Button",nil,v.lanes[1])
        mark:SetSize(16,20)
        mark.tick=box(mark,6,2,4,16,coral,"ARTWORK")
        mark:SetScript("OnEnter",function() mark.tick:SetSize(6,18) end)
        mark:SetScript("OnLeave",function() mark.tick:SetSize(4,16) end)
        mark:SetScript("OnClick",function() showDeath(i) end)
        v.markers[i]=mark
        v.priorMarks[i]=box(v.lanes[2],51,4,3,12,coral,"ARTWORK")
    end
    v.fact=text(frame,244,243,616,35,gold)
    v.evidence=button(frame,"施法明细",244,281,124,function()
        v.expanded,v.comparing=not v.expanded,false
        v:render()
    end)
    v.compare=button(frame,"对照上把",374,281,112,function()
        v.comparing,v.expanded=not v.comparing,false
        v:render()
    end)
    v.nextDeath=button(frame,"下次倒下",728,281,132,function()
        showDeath(v.death % #v:current().deaths+1)
    end)
    v.details=text(frame,244,314,616,76,muted)
    box(frame,244,392,616,1,edge,"BORDER")
    v.noteTitle=text(frame,244,397,616,24,teal)
    v.note=input(frame,244,423,616,"这把看到了什么？记下自己的观察。")
    v.note:SetScript("OnTextChanged",function(field,typed)
        local a=v:current()
        if not typed or not writable() or not a or v.archive then return end
        field.placeholder:SetShown(field:GetText()=="")
        a[v.role.."Note"]=clean(field:GetText())
        state:changed(a)
    end)
    v.savedNote=text(frame,244,420,616,42,light)
    v.taskTitle=text(frame,244,461,614,26,teal)
    v.task=input(frame,244,488,466,"输入下把提醒，或选择一条建议")
    local function apply()
        if not writable() then return end
        local value=clean(v.task:GetText())
        local a=v:current()
        if not state:canBind(a) then
            v.status:SetText("首领或难度未知。原任务未改，可用「补记一把」设置通用任务。")
            return
        end
        if state:setPlan(v.role,value,a) then
            draft()[v.role]=nil
            v:reset()
            v.status:SetText(value=="" and "已撤下此视角的任务。" or "已保存。匹配时仅在你的屏幕上提醒。")
        else
            v.status:SetText("请先填写任务。其他首领的任务未改动。")
        end
    end
    v.apply=button(frame,"设为下把",720,488,140,apply,"primary",34)
    v.task:SetScript("OnEnterPressed",apply)
    local function editTask(value)
        draft()[v.role]=value
        v.task.placeholder:SetShown(value=="")
        v:render()
    end
    v.task:SetScript("OnTextChanged",function(field,typed)
        if typed and writable() then editTask(field:GetText()) end
    end)
    v.quick=text(frame,244,532,82,27,muted,small)
    v.quick:SetText("快速起草")
    local function suggest(value)
        if not writable() or not state:canBind(v:current()) then return end
        v.task:SetText(value)
        v.task:SetCursorPosition(0)
        editTask(value)
    end
    for i,prompt in ipairs(prompts) do
        local function choose() suggest(prompt[v.role=="lead" and 3 or 2]) end
        v.presets[i]=button(frame,prompt[1],328+(i-1)*84,531,78,choose,"quiet",28)
        local card=button(frame,"",244+((i-1)%2)*312,281+math.floor((i-1)/2)*53,304,choose,nil,46)
        text(card,12,0,47,46,teal):SetText(prompt[1])
        card.description=text(card,62,0,235,46,light,small)
        v.cards[i]=card
    end
    v.reuse=button(frame,"沿用上把",494,281,114,function()
        local prev=source():previous(v:current())
        if prev and prev[v.role]~="" then suggest(prev[v.role]) end
    end)
    v.discard=button(frame,"撤销草稿",244,531,106,function()
        if not writable() then return end
        draft()[v.role]=nil
        v:reset()
    end,"quiet",28)
    v.sampleTask=text(frame,244,488,616,54,light,large)
    v.status=text(frame,244,563,616,34,muted,small)
    v.remove=button(frame,"撤下任务",754,531,106,function()
        if writable() and state:removePlan(v.role) then
            draft()[v.role]=nil
            v:reset()
            v.status:SetText("已撤下此视角的任务。手记和摘要仍然保留。")
        end
    end,"quiet",28)
    v.clear=button(frame,"清空本角色",44,568,134,function()
        if not writable() then return end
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
    end,"quiet",27)
    frame:SetScript("OnHide",function()
        exitDemo()
        v.rename:ClearFocus()
        v.note:ClearFocus()
        v.task:ClearFocus()
        frame:StopMovingOrSizing()
        v.untilTime,v.replaceUntil=nil,nil
    end)

    local bar=CreateFrame("Button",nil,UIParent)
    v.bar=bar
    bar:SetSize(508,44)
    bar:SetPoint("TOP",UIParent,"TOP",0,-98)
    bar:Hide()
    box(bar,0,0,508,44,ink)
    box(bar,0,0,4,44,gold,"ARTWORK")
    v.label=text(bar,16,0,480,44,teal)
    bar:SetScript("OnClick",function() if not v.busy then v:open() end end)

    function v:current() return list()[self.index] end

    function v:reset()
        self.expanded,self.comparing,self.death=false,false,1
        self.note:ClearFocus()
        self.rename:ClearFocus()
        self.task:ClearFocus()
        self.index=math.max(1,math.min(self.index,#list()))
        local a=self:current()
        self.note:SetText(a and a[role().."Note"] or "")
        self.rename:SetText(a and a.result=="manual" and a.name~="手动补记" and a.name or "")
        self.task:SetText(self.demo and "" or draft()[role()] or state:plan(role(),a))
        for _,b in ipairs({self.note,self.rename,self.task}) do
            b.placeholder:SetShown(b:GetText()=="")
            b:SetCursorPosition(0)
        end
        self:render()
    end

    function v:showChecks()
        if self.busy then return end
        self.expanded,self.comparing=false,false
        self:render()
        self.checking=true
        for _,card in ipairs(self.cards) do card:Hide() end
        self.details:Show()
        self.check:select(true)
        self.check.caption:SetText("收起检查")
        self.details:SetText(ns.diagnostics())
        self.status:SetText("检查显示本机真实状态。只在首领战中检查本人倒下和施法。")
    end

    local function renderRows()
        local entries=list()
        local first=math.floor((v.index-1)/6)*6+1
        v.listTitle:SetText((v.demo and "模拟战斗" or v.archive and "保留摘要" or "最近记录")..
            (#entries>0 and ("    %d / %d"):format(v.index,#entries) or ""))
        v.emptyList:SetShown(#entries==0)
        v.emptyList:SetText(v.archive and "没有保留的摘要。\n\n选中一把后点「保留摘要」即可在这里回看。"
            or "还没有战斗记录。\n\n打完首领后，最近的尝试会出现在这里。")
        for i,row in ipairs(v.rows) do
            local n=first+i-1
            local item=entries[n]
            row.position=item and n or nil
            row:SetShown(item~=nil)
            if item then
                row:select(n==v.index)
                row.title:SetText(short(item.name,10))
                row.accent:SetColorTexture(unpack(tone(item)))
                local label=item.wiped and "自记灭团" or result[item.result]
                row.meta:SetText((item.stamp or ""):sub(-5).."   "..label..(item.seconds and "   "..clock(item.seconds) or ""))
            end
        end
        v.older:SetShown(v.index<#entries)
        v.newer:SetShown(v.index>1)
    end

    local function overview(a,prev,count,total,lead)
        local battle=a and a.result~="manual"
        v.strip:SetShown(not not battle)
        local timed=battle and a.seconds and a.seconds>0
        local maxTime=timed and math.max(a.seconds,prev and prev.seconds or 0)
        for i,lane in ipairs(v.lanes) do
            local item=i==1 and a or prev
            local visible=timed and item~=nil
            lane:SetShown(not not visible)
            if visible then
                lane.fill:SetSize(math.max(1,480*item.seconds/maxTime),6)
                lane.value:SetText(clock(item.seconds))
            end
        end
        for i,t in ipairs(v.markers) do
            local d=timed and not lead and a.deaths[i]
            local visible=d and d.at<=a.seconds
            t:SetShown(not not visible)
            if visible then
                t:SetPoint("TOPLEFT",v.lanes[1],"TOPLEFT",45+476*d.at/maxTime,0)
                t.tick:SetColorTexture(unpack(v.death==i and gold or coral))
            end
            local old=timed and not lead and prev and prev.deaths[i]
            local showOld=old and old.at<=prev.seconds
            v.priorMarks[i]:SetShown(not not showOld)
            if showOld then
                v.priorMarks[i]:SetPoint("TOPLEFT",v.lanes[2],"TOPLEFT",51+476*old.at/maxTime,-4)
            end
        end
        if not battle then return end
        local function stat(i,key,value,color)
            local pair=v.stats[i]
            pair.caption:SetText(key)
            pair.value:SetText(value)
            pair.value:SetTextColor(unpack(color))
        end
        stat(1,"本把结果",a.wiped and "自记灭团" or result[a.result],tone(a))
        stat(2,"战斗时长",a.seconds and clock(a.seconds) or "未计时",light)
        if lead then
            if prev then stat(3,"同首领合计 · "..count.." 把",clock(total),gold)
            else stat(3,"本把安排",a.lead~="" and "已有口令" or "未设口令",gold) end
        else
            local d=a.deaths[v.death]
            stat(3,d and ("本人倒下 · "..v.death.." / "..#a.deaths) or "本人倒下",
                d and clock(d.at) or "未记录",d and gold or muted)
        end
    end

    function v:render()
        self.checking=false
        self.check:select(false)
        self.check.caption:SetText("本机检查")
        self.untilTime,self.replaceUntil=nil,nil
        self.clear.caption:SetText("清空本角色")
        local a,r=self:current(),role()
        local lead=r=="lead"
        local manual=a and a.result=="manual"
        local battle=a~=nil and not manual
        local edit=not self.demo and not self.archive
        local previous,count,seconds=source():previous(a)
        local canBind=state:canBind(a)
        local p=not self.demo and state.plans[r]
        self.member:select(not lead)
        self.lead:select(lead)
        self.session:select(not self.demo and not self.archive)
        self.archiveTab:select(self.archive==true)
        self.demoButton:select(self.demo~=nil)
        self.demoButton.caption:SetText(self.demo and "退出演示" or "看演示")
        renderRows()
        overview(a,previous,count,seconds,lead)
        self.add:SetShown(edit)
        self.clear:SetShown(not self.demo)
        self.keep:SetShown(not self.demo and a~=nil)
        self.wipe:SetShown(edit and battle and a.result=="failed")
        self.evidence:SetShown(battle)
        self.evidence:select(self.expanded)
        self.evidence.caption:SetText(self.expanded and "收起依据" or lead and "查看安排" or "查看依据")
        self.compare:SetShown(previous~=nil)
        self.compare:select(self.comparing)
        self.compare.caption:SetText(self.comparing and "关闭对照" or "对照上把")
        self.nextDeath:SetShown(battle and not lead and #a.deaths>1)
        self.rename:SetShown(edit and manual==true)
        self.renameTitle:SetShown(edit and manual==true)
        self.renameTitle:SetText("补记标题")
        self.guide:SetShown(not a or (self.archive and manual==true))
        self.hint:SetShown(not battle)
        self.details:SetText("")
        self.details:SetShown(battle)
        self.reuse:SetShown(not self.demo and previous~=nil and previous[r]~="")
        local hasDraft=not self.demo and draft()[r]~=nil
        self.discard:SetShown(hasDraft and not battle)
        for i,card in ipairs(self.cards) do
            card:SetShown(not battle and canBind)
            local value=prompts[i][lead and 3 or 2]
            card.description:SetText(value)
            card:select(hasDraft and self.task:GetText()==value)
        end
        self.note:SetShown(edit and a~=nil)
        self.savedNote:SetShown(not edit or not a)
        self.noteTitle:SetText(lead and "指挥手记" or "我的观察")
        self.note.placeholder:SetText(lead and "例如：集合和分散口令重叠，下一把提前喊。"
            or "例如：第二次点名时走晚了，下一把先移动。")
        self.task:SetShown(not self.demo)
        self.apply:SetShown(not self.demo)
        self.sampleTask:SetShown(self.demo~=nil)
        self.quick:SetShown(battle and not self.demo and canBind)
        for _,b in ipairs(self.presets) do b:SetShown(battle and not self.demo and canBind) end
        self.remove:SetShown(not not p)
        local scope=not canBind and "首领或难度未知" or a and a.id and "仅当前首领与难度" or "通用任务"
        self.taskTitle:SetText((lead and "下把口令" or "下把提醒").."   ·   "..
            (self.demo and "模拟示例，不会生效" or scope..(draft()[r]~=nil and "   ·   草稿未生效" or "")))
        self.footer:SetText(self.demo and "模拟数据  /  只读" or self.limited and "部分事件不可用" or
            ("仅本机   ·   已保留 %d / 20"):format(#state.saved))
        if self.demo then
            self.status:SetText("演示不会影响你的真实记录和任务。点击上方「退出演示」返回。")
        elseif not canBind then
            self.status:SetText("首领或难度未知。请在「本次」里补记一把，设置通用任务。")
        elseif p and state:plan(r,a)=="" then
            self.status:SetText("已有「"..short(p.name,12).."」的任务。确认新任务会覆盖它。")
        elseif hasDraft then
            self.status:SetText(p and "草稿未生效，开战仍用原任务。确认后才会替换。" or "草稿未生效。回车或点「设为下把」确认。")
        else
            self.status:SetText(p and "提醒已生效   ·   每个视角各保留一条，仅自己可见。" or
                "选择建议可生成草稿。按回车或点击「设为下把」后生效。")
        end
        if not a then
            self.title:SetText(self.archive and "还没有保留的摘要" or "准备下一把")
            self.subtitle:SetText("开战时面板会收起，只留下你确认的提醒。")
            self.guide:SetText("点击「看演示」，试着复盘三次开怪")
            self.hint:SetText(lead and "切换场次，对照用时和指挥安排。演示不会改动你的记录。" or
                "定位自己倒下的时间，查看前 5 秒的施法，再和上一把对照。")
            self.fact:SetText(lead and "选一句开怪口令，按团队安排修改" or "下把想改哪一步？选一条添加到草稿")
            self.noteTitle:SetText("错过了开战记录？")
            self.savedNote:SetText(self.archive and "先切回「本次」，再点「补记一把」写下观察。" or
                "点击左下方「补记一把」，记录当时的情况。")
            return
        end
        local d=a.deaths[self.death]
        self.title:SetText((self.demo and "演示  /  " or "")..short(a.name,17))
        self.subtitle:SetText(a.stamp.."    ·    "..(manual and "手动补记" or a.seconds and
            (a.difficulty and "难度 "..a.difficulty or "难度未知") or "时长未知")..
            (self.demo and "    ·    虚构数据" or self.archive and "    ·    已保留摘要" or "    ·    仅本机"))
        self.wipe.caption:SetText(a.wiped and "撤销标记" or "标记灭团")
        self.keep.caption:SetText(state:pinned(a) and "取消保留" or "保留摘要")
        self.savedNote:SetText(a[r.."Note"]~="" and a[r.."Note"] or "未写手记")
        self.sampleTask:SetText(self.demo and a[r] or "")
        if manual then
            self.guide:SetText("已保留的手动记录")
            self.hint:SetText(state:pinned(a) and "已保留到本角色。手动补记不参与战斗统计。" or
                "只在本次登录可见。点「保留摘要」可在下次登录时查看。")
            self.fact:SetText(lead and "下把怎么喊？选一句起草，再按实际情况修改" or "下把想改哪一步？选一条添加到草稿")
            return
        elseif a.result=="gap" or a.result=="unknown" then
            self.fact:SetText("记录不完整，无法确认结果。请结合本机观察核对。")
        elseif lead then
            local delta=previous and math.floor(a.seconds)-math.floor(previous.seconds)
            local change=delta and (delta==0 and "与上把等长。" or
                ("比上把%s %s。"):format(delta>0 and "多打了" or "少打了",clock(math.abs(delta)))) or ""
            self.fact:SetText(change..(a.result=="kill" and "已击杀，可保留本把安排。" or "未击杀，原因待确认。"))
        elseif d then
            if a.seconds and d.at<=a.seconds then
                local hint=not d.casts and "摘要不含施法。" or
                    (#d.casts==0 and "此前 5 秒未读到施法。" or "此前 5 秒可核对 "..#d.casts.." 次施法。")
                self.fact:SetText(("我在 %s 倒下，距本把结束 %s。%s"):format(clock(d.at),clock(a.seconds-d.at),hint))
            else
                self.fact:SetText("我在 "..clock(d.at).." 倒下。本把结束时间无法核对。")
            end
        else
            self.fact:SetText("本机未记录到本人倒下。可核对下方的本把任务。")
        end
        local task=a[r]~="" and a[r] or "未预设"
        if self.comparing and previous then
            local function facts(item)
                local outcome = item.wiped and "自记灭团" or result[item.result]
                local death = item.deaths[1]
                if not lead then
                    outcome = outcome .. (death and "  ·  首次倒下 "..clock(death.at) or "  ·  未记录到倒下")
                end
                return clock(item.seconds).."  ·  "..outcome
            end
            local changed = a[r] ~= previous[r]
            local summary=changed and "两把的任务有变化。" or "两把的任务相同。"
            if lead and changed then
                summary="上把口令    "..(previous[r]~="" and short(previous[r],25) or "未预设")
            elseif not lead and a.deaths[1] and previous.deaths[1] then
                local shift=math.floor(a.deaths[1].at)-math.floor(previous.deaths[1].at)
                summary=shift==0 and "首次倒下在相同秒数。" or
                    ("本把首次倒下%s了 %s。"):format(shift<0 and "早" or "晚",clock(math.abs(shift)))
            end
            self.details:SetText("上把  /  "..facts(previous).."\n本把  /  "..facts(a)..
                ("\n截至本把可核对 %d 把  ·  战斗合计 %s\n"):format(count,clock(seconds))..
                summary)
            self.status:SetText("仅对照本次登录同首领同难度的完整记录。合计不含休整，时间差无法说明原因。")
        elseif not self.expanded then
            local guide=d and not lead and a.seconds and a.seconds>0 and "点击本把时间条上的竖线，查看那次倒下前的施法。"
                or previous and "两条时间轴按相同比例显示，时长变化不能证明原因。"
                or "同首领同难度有完整记录后可对照上一把。"
            self.details:SetText("本把任务    "..task.."\n"..guide)
        elseif lead then
            self.details:SetText("本机记录  /  "..result[a.result].."，"..clock(a.seconds)..
                "。\n未采集队友的伤害、站位或治疗信息，不能据此归责。\n原有安排  /  "..task)
        elseif not d then
            self.details:SetText("没有本人的可用死亡时间窗。\n请在原生统计中核对伤害、治疗、打断或驱散。未观察到不等于零。")
        else
            local rows = {("第 %d / %d 次倒下 · 倒下前 5 秒内的成功施法"):format(self.death,#a.deaths)}
            if not d.casts then
                rows[2] = "保留的摘要不含施法明细。"
            elseif #d.casts == 0 then
                rows[2] = "没有可读记录，不能判断是否使用了技能。"
            else
                for i=math.max(1,#d.casts-2),#d.casts do
                    local c = d.casts[i]
                    rows[#rows+1] = ("倒下前 %.1f 秒    %s"):format(c.before,(c.sample and '模拟 · '..c.sample or short(ns.spellName(c.id),20)))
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
        frame:SetScale(math.min(1, UIParent:GetWidth()/(W+20), UIParent:GetHeight()/(H+20)))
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
            self.label:SetText(short(a.name,16).."  ·  "..result[a.result].."    点击查看本机记录")
            bar:EnableMouse(true)
            bar:Show()
            C_Timer.After(12,function()
                if not self.busy and state.history[1] == a then bar:Hide() end
            end)
        end
    end
    return v
end
