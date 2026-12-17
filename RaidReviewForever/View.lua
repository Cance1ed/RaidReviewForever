local _, ns = ...
local clean = ns.Review.clean
local W,H = 884,624
local ink,side,panel = {.074,.076,.08},{.103,.105,.111},{.158,.161,.169}
local edge,light,muted = {.219,.222,.231},{.962,.953,.923},{.722,.718,.699}
local gold,green,coral = {.965,.76,.384},{.531,.804,.572},{.988,.514,.416}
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
            or b.hover and edge or b.active and {.22,.194,.141}
            or style=="quiet" and side or style=="flat" and ink or panel
        bg:SetColorTexture(unpack(color))
        line:SetShown(b.active and style~="quiet" or false)
        c:SetTextColor(unpack(style=="primary" and ink or focus and gold or style=="quiet" and muted or light))
    end
    function b:select(active) self.active=active; paint() end
    b:SetScript("OnEnter",function() b.hover=true; paint() end)
    b:SetScript("OnLeave",function() b.hover=false; paint() end)
    b:SetScript("OnClick",click)
    paint()
    return b
end

local function clock(t)
    if not t then return "时长未知" end
    if t >= 3600 then
        return ("%d:%02d:%02d"):format(math.floor(t/3600), math.floor(t/60)%60, math.floor(t%60))
    end
    return ("%02d:%02d"):format(math.floor(t/60), math.floor(t%60))
end

local result = {kill="已击杀", failed="未击杀", gap="记录中断", unknown="结果未确认"}

local function tone(a)
    if a.result=="kill" then return green end
    if a.result=="failed" then return coral end
    return muted
end

-- Created only on request. No references to the live history or saved data.
local function example()
    local demo=ns.Review.new()
    local spells={"霜箭","碎冰","疾行","护盾","寒潮"}
    for i,duration in ipairs({94,132,156}) do
        demo:start(1,"风暴祭司",1,0,"20:0"..(i*3))
        local a=demo.active
        local function cast(t,id)
            demo:cast(t,id)
            a.events[#a.events].sample=spells[id]
        end
        local rhythm=0
        local function sequence(first,last)
            local t=first
            while t<last do
                cast(t,({1,1,2,1,5})[1+rhythm%5])
                rhythm=rhythm+1
                t=t+({2.3,1.5,2.8,1.7,1.4,3,5,2.3,1.6,4})[1+(rhythm+i)%10]
            end
        end
        if i==1 then sequence(1,90)
        else
            local at=i==2 and 61 or 82
            sequence(1,at-6)
            cast(at-4.6,3)
            demo:boss(at-3.1,"boss1","bossStart",71)
            a.events[#a.events].sample="唤雷"
            cast(at-1.2,4)
            demo:boss(at-0.6,"boss1","bossSuccess",71)
            a.events[#a.events].sample="唤雷"
            demo:death(at)
            a.deaths[1].casts[1].sample="疾行"
            a.deaths[1].casts[2].sample="护盾"
            if i==3 then
                demo:revive(99)
                rhythm=rhythm+4
                sequence(100,139)
                cast(143,3)
                demo:death(145)
                a.deaths[2].casts[1].sample="疾行"
            end
        end
        demo:finish(1,0,duration)
    end
    return demo
end

function ns.newView(state)
    local v={state=state,role="member",index=1,death=1,rows={},markers={},priorMarks={},stats={}}
    local function source() return v.demo or state end
    local function records() return v.archive and state.saved or source().history end
    local function list()
        if not v.boss and not v.mode and not v.outcome then return records() end
        local hits={}
        for _,a in ipairs(records()) do
            if (not v.boss or a.id==v.boss) and (not v.mode or a.difficulty==v.mode)
                and (not v.outcome or a.result==v.outcome) then
                hits[#hits+1]=a
            end
        end
        return hits
    end
    local function unfilter()
        v.boss,v.mode,v.outcome=nil,nil,nil
        v.bossName=nil
    end
    local function role() return v.demoRole or v.role end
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
    box(frame,0,0,W,52,side,"BORDER")
    box(frame,0,52,222,H-52,side,"BORDER")
    box(frame,222,52,1,H-52,edge,"ARTWORK")
    box(frame,0,51,W,1,edge,"ARTWORK")
    text(frame,17,8,112,36,gold,large):SetText("团本复盘")
    local function viewRole(r)
        if v.busy then return end
        if v.demo then v.demoRole=r else v.customRole,v.role=true,r end
        v:reset()
    end
    v.member=button(frame,"个人",564,61,68,function() viewRole("member") end,"flat",32)
    v.lead=button(frame,"指挥",632,61,68,function() viewRole("lead") end,"flat",32)
    local function exitDemo()
        if v.demo then
            v.archive,v.index=v.restoreArchive,v.restoreIndex
            v.boss,v.bossName,v.mode,v.outcome=unpack(v.restoreFilters,1,4)
            v.demo,v.demoRole=nil,nil
        end
    end
    local function demoMode()
        if v.busy then return end
        if v.demo then exitDemo()
        else
            v.restoreArchive,v.restoreIndex=v.archive,v.index
            v.restoreFilters={v.boss,v.bossName,v.mode,v.outcome}
            unfilter()
            v.demo,v.demoRole=example(),v.role
            v.archive,v.index=false,1
        end
        v:reset()
    end
    v.demoButton=button(frame,"看演示",8,496,97,demoMode,"quiet")
    v.check=button(frame,"本机检查",109,496,105,function()
        if v.checking then v:render() else v:showChecks() end
    end,"quiet")
    button(frame,"关闭",808,11,65,function() frame:Hide() end,"quiet")

    local function navigate(archive,pos)
        if v.busy then return end
        v.archive,v.index=archive,pos
        v:reset()
    end
    v.session=button(frame,"本次",126,11,58,function() exitDemo();unfilter();navigate(false,1) end,"quiet")
    v.archiveTab=button(frame,"已保留",184,11,76,function() exitDemo();unfilter();navigate(true,1) end,"quiet")
    local menu=CreateFrame("Frame",nil,frame)
    v.menu=menu
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:Hide()
    menu.items={}
    local function options(field,x)
        if menu:IsShown() and menu.field==field then menu:Hide();return end
        menu.field=field
        local rows={{label="全部"}}
        local seen={}
        for _,item in ipairs(records()) do
            local key=field=="boss" and item.id or field=="mode" and item.difficulty or field=="outcome" and item.result
            if key and not seen[key] then
                seen[key]=true
                local label=field=="boss" and item.name or field=="mode" and "难度 "..key or result[key]
                rows[#rows+1]={label=label,value=key}
            end
        end
        menu:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-43)
        menu:SetSize(186,#rows*26)
        for i=1,math.max(#menu.items,#rows) do
            if not menu.items[i] then
                menu.items[i]=button(menu,"",0,(i-1)*26,186,function(b)
                    v[menu.field]=b.value
                    if menu.field=="boss" then v.bossName=b.value and b.label end
                    navigate(v.archive,1)
                end,nil,26)
            end
            local b,opt=menu.items[i],rows[i]
            b:SetShown(opt~=nil)
            if opt then
                b.value,b.label=opt.value,opt.label
                b.caption:SetText(short(opt.label,10))
                b:select(opt.value==v[field])
            end
        end
        menu:Show()
    end
    for _,spec in ipairs({{"boss",269,164},{"mode",440,119},{"outcome",566,129}}) do
        local field,x,width=unpack(spec)
        local control=button(frame,"",x,11,width,function() options(field,x) end,"quiet")
        v[field.."Filter"]=control
        box(control,0,29,width,1,edge,"ARTWORK")
        for i=0,3 do box(control,width-16+i,13+i,7-2*i,1,muted,"ARTWORK") end
    end
    v.resetFilters=button(frame,"重置筛选",701,11,94,function() unfilter();navigate(v.archive,1) end,"quiet")
    v.listTitle=text(frame,16,60,132,32,light)
    for i=1,6 do
        local row=button(frame,"",0,99+(i-1)*56,222,function(b)
            if b.position then navigate(v.archive,b.position) end
        end,"quiet",55)
        row.accent=box(row,0,0,3,55,gold,"ARTWORK")
        row.title=text(row,16,4,149,24,light)
        row.duration=text(row,154,4,54,24,light,small,"RIGHT")
        row.meta=text(row,16,27,74,22,muted,small)
        row.outcome=text(row,89,27,119,22,muted,small,"RIGHT")
        v.rows[i]=row
    end
    v.emptyList=text(frame,22,166,181,124,muted)
    v.older=button(frame,"上一把",10,442,94,function() navigate(v.archive,v.index+1) end,"quiet")
    v.newer=button(frame,"下一把",111,442,97,function() navigate(v.archive,v.index-1) end,"quiet")
    v.footer=text(frame,16,535,196,26,muted,small,"CENTER")
    box(frame,14,484,194,1,edge,"ARTWORK")
    v.title=text(frame,244,57,315,39,light,large)
    v.subtitle=text(frame,244,93,500,22,muted,small)
    v.keep=button(frame,"保留摘要",750,94,110,function()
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
    end,"flat",24)
    local strip=CreateFrame("Frame",nil,frame)
    strip:SetSize(616,89)
    strip:SetPoint("TOPLEFT",frame,"TOPLEFT",244,-121)
    v.strip=strip
    box(strip,0,0,616,1,edge)
    v.stats[1]={value=text(strip,0,3,105,27,light)}
    v.stats[2]={value=text(strip,107,3,89,27,light)}
    v.stats[3]={value=text(strip,190,3,425,27,muted,small,"RIGHT")}
    v.bins={}
    for i=0,4 do box(strip,51+120*i,35,1,51,edge) end
    for i=1,48 do v.bins[i]=box(strip,52+10*(i-1),84,8,2,gold,"BORDER") end
    v.axis=text(strip,0,42,48,31,muted,small)
    v.key=text(strip,534,42,82,31,muted,small,"RIGHT")
    v.cursor=box(strip,51,32,2,57,light,"ARTWORK")
    v.cursor:Hide()
    v.guide=text(frame,244,138,425,48,light,large)
    v.hint=text(frame,244,200,616,30,muted)
    v.lanes={}
    for i=1,2 do
        local y=210+(i-1)*19
        local lane=CreateFrame("Frame",nil,frame)
        lane:SetPoint("TOPLEFT",frame,"TOPLEFT",244,-y)
        lane:SetSize(616,20)
        lane.key=text(lane,0,0,48,20,muted,small)
        lane.key:SetText(i==1 and "本把" or "上把")
        box(lane,51,7,480,6,edge)
        lane.fill=box(lane,51,7,480,6,i==1 and gold or muted,"BORDER")
        lane.value=text(lane,540,0,76,20,light,small,"RIGHT")
        v.lanes[i]=lane
    end
    local function showDeath(i)
        v.death,v.expanded,v.comparing=i,true,false
        if v.playback then v.player:seek(v:current().deaths[i].at) end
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
    v.fact=text(frame,244,247,616,32,gold)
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
    v.details=text(frame,244,312,616,78,muted)
    v.emptyCheck=text(frame,244,279,614,30,light)
    v.emptyData=text(frame,244,312,616,78,muted)
    box(frame,244,392,616,1,edge,"BORDER")
    v.status=text(frame,244,584,616,33,muted,small)
    v.clear=button(frame,"清空本角色",44,568,134,function()
        if not writable() then return end
        if v.untilTime and GetTime() < v.untilTime then
            state:clear()
            unfilter()
            navigate(false,1)
        else
            v:render()
            v.untilTime = GetTime()+5
            v.clear.caption:SetText("确认清空")
            v.status:SetText("将删除本角色所有记录，包括旧版数据。5 秒内再次点击确认。")
            C_Timer.After(5,function()
                if v.untilTime and GetTime() >= v.untilTime then v:render() end
            end)
        end
    end,"quiet",27)
    local function resize()
        local width=W+(v.playback and 300 or 0)
        frame:SetSize(width,H)
        frame:SetScale(math.min(1,UIParent:GetWidth()/(width+20),UIParent:GetHeight()/(H+20)))
    end
    local function cursor(t)
        if v.playback and v.range then
            v.cursor:SetPoint("TOPLEFT",strip,"TOPLEFT",51+480*t/v.range,-32)
            v.cursor:Show()
        else v.cursor:Hide() end
    end
    local function togglePlayback()
        v.playback=not v.playback
        menu:Hide()
        v.player.frame:SetShown(v.playback)
        if v.playback then v.player:bind(v:current(),v.demo) else v.player:stop() end
        v.toggle:select(v.playback)
        v.toggle.caption:SetText(v.playback and "隐藏回放" or "战斗回放")
        cursor(v.player.time)
        resize()
    end
    v.toggle=button(frame,"战斗回放",721,61,139,togglePlayback)
    v.tryDemo=button(frame,"打开演示回放",696,146,164,function()
        if v.busy or v.demo then return end
        demoMode()
        if not v.playback then togglePlayback() end
        viewRole("member")
        showDeath(1)
    end,nil,34)
    local ui={box=box,text=text,button=button,clock=clock,short=short,result=result,
        light=light,muted=muted,gold=gold,side=side,edge=edge,large=large,coral=coral,green=green}
    v.player=ns.newPlayback(frame,ui,togglePlayback,cursor)
    v.live=ns.newLive(ui,v.player.resolve)
    function v:toggleLive()
        if self.live.clip then self.live.clip=nil;self.live.last=false
        else self.live.enabled=not self.live.enabled end
        self.live:bind(state.active)
        self.liveButton.caption:SetText(self.live.enabled and "战中窗 开" or "战中窗 关")
    end
    v.liveButton=button(frame,"战中窗 开",126,60,88,function() v:toggleLive() end,"quiet")
    function v:focusMoment()
        local a=self:current()
        if not a or not a.events or not a.seconds or a.seconds<=0 then return end
        if not self.playback then togglePlayback() end
        local death=a.deaths[self.death]
        local at=death and death.at or a.seconds
        if a.truncated and at>a.events[448].at and at<a.events[449].at then at=a.seconds end
        self.player:seek(math.max(0,at-10))
        self.player:start()
    end
    v.focus=button(frame,"回看关键段",492,281,128,function() v:focusMoment() end)
    function v.player:onDeath(at)
        if role()~="member" then return end
        for i,d in ipairs(v:current().deaths) do
            if d.at==at then
                v.death,v.expanded,v.comparing=i,true,false
                v:render()
                return
            end
        end
    end
    frame:SetScript("OnHide",function()
        v.player:stop()
        menu:Hide()
        exitDemo()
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
    v.label=text(bar,16,0,480,44,light)
    bar:SetScript("OnClick",function()
        if not v.busy then v:open();v:focusMoment() end
    end)

    function v:current() return list()[self.index] end

    function v:reset()
        menu:Hide()
        self.expanded,self.comparing,self.death=false,false,1
        self.index=math.max(1,math.min(self.index,#list()))
        local a=self:current()
        self.page=1
        self:render()
        if self.playback then self.player:bind(a,self.demo) end
    end

    function v:showChecks()
        if self.busy then return end
        self.expanded,self.comparing=false,false
        self:render()
        self.checking=true
        self.emptyData:Hide()
        self.details:Show()
        self.check:select(true)
        self.check.caption:SetText("收起检查")
        self.details:SetText(ns.diagnostics())
        self.status:SetText("检查显示本机真实状态。只在首领战中检查本人倒下和施法。")
    end

    local function renderRows()
        local entries=list()
        local first=math.floor((v.index-1)/6)*6+1
        v.listTitle:SetText((v.demo and "演示记录" or "战斗记录").."  "..#entries)
        v.bossFilter.caption:SetText((v.bossName and short(v.bossName,7) or "全部首领"))
        v.modeFilter.caption:SetText((v.mode and "难度 "..v.mode or "全部难度"))
        v.outcomeFilter.caption:SetText((v.outcome and result[v.outcome] or "全部结果"))
        v.bossFilter:select(v.boss~=nil)
        v.modeFilter:select(v.mode~=nil)
        v.outcomeFilter:select(v.outcome~=nil)
        v.emptyList:SetShown(#entries==0)
        v.emptyList:SetText(#records()>0 and "没有匹配的记录。" or v.archive and "暂无保留摘要" or "本次登录暂无战斗")
        for i,row in ipairs(v.rows) do
            local n=first+i-1
            local item=entries[n]
            row.position=item and n or nil
            row:SetShown(item~=nil)
            if item then
                row:select(n==v.index)
                row.title:SetText(short(item.name,8))
                row.accent:SetShown(n==v.index)
                local label=result[item.result]
                row.meta:SetText((item.stamp or ""):sub(-5))
                row.outcome:SetText(label)
                row.outcome:SetTextColor(unpack(tone(item)))
                row.duration:SetText(item.seconds and clock(item.seconds) or "")
            end
        end
        v.older:SetShown(v.index<#entries)
        v.newer:SetShown(v.index>1)
    end

    local function overview(a,prev,count,total,lead)
        local battle=a~=nil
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
        v.range=maxTime
        cursor(v.player.time)
        if not battle then return end
        v.stats[1].value:SetText(result[a.result])
        v.stats[1].value:SetTextColor(unpack(tone(a)))
        v.stats[2].value:SetText(a.seconds and clock(a.seconds) or "未计时")
        local bins,peak,n={},0,0
        if timed and a.events then
            for _,event in ipairs(a.events) do
                if event.kind=="cast" and event.at<=a.seconds then
                    local bin=math.min(48,1+math.floor(event.at/maxTime*48))
                    bins[bin]=(bins[bin] or 0)+1
                    n=n+1
                    peak=math.max(peak,bins[bin])
                end
            end
        end
        local note=not a.events and "摘要未保留施法" or not timed and "时长不可用" or
            (n>0 and ("本人施法  "..n..(a.truncated and "+ 次" or " 次")) or "未读到本人施法")
        local aggregate=prev and ("同首领  %d 把   %s    "):format(count,clock(total)) or ""
        v.stats[3].value:SetText(aggregate..note)
        for i,bar in ipairs(v.bins) do
            bar:SetShown(bins[i]~=nil)
            if bins[i] then
                local height=math.ceil(47*bins[i]/peak)
                bar:SetSize(8,height)
                bar:SetPoint("TOPLEFT",strip,"TOPLEFT",52+(i-1)*10,height-84)
            end
        end
        v.axis:SetText(peak>0 and "施法" or "")
        v.key:SetText(peak>0 and ("%.1f 秒/格"):format(maxTime/48) or "")
    end

    local report=CreateFrame("Frame",nil,frame)
    report:SetPoint("TOPLEFT",frame,"TOPLEFT",244,-397)
    report:SetSize(616,186)
    v.report=report
    local first=text(report,0,0,240,29,muted,small)
    local second=text(report,251,0,135,29,muted,small)
    local third=text(report,405,0,86,29,muted,small,"RIGHT")
    local last=text(report,493,0,111,29,muted,small,"RIGHT")
    local missing=text(report,0,40,616,65,muted)
    local function turn(delta)
        v.page=v.page+delta
        v:renderReport(v:current(),role()=="lead")
    end
    v.prevPage=button(report,"上一页",2,158,81,function() turn(-1) end,"flat",27)
    v.nextPage=button(report,"下一页",180,158,81,function() turn(1) end,"flat",27)
    local page=text(report,84,158,95,27,muted,small,"CENTER")
    local action=text(report,267,158,337,27,muted,small,"RIGHT")
    v.metrics={}
    for i=1,4 do
        local row=button(report,"",0,29+(i-1)*32,616,function(b)
            if b.position then navigate(v.archive,b.position)
            elseif b.at then
                if not v.playback then togglePlayback() end
                v.player:seek(b.at)
            end
        end,"flat",31)
        row.name=text(row,0,0,225,31,light)
        row.fill=box(row,251,12,148,6,muted,"ARTWORK")
        row.value=text(row,405,0,86,31,light,nil,"RIGHT")
        row.detail=text(row,493,0,111,31,muted,small,"RIGHT")
        v.metrics[i]=row
    end
    function v:renderReport(a,lead)
        local rows,maximum={},0
        first:SetText(lead and "同首领记录" or "本人成功施法")
        second:SetText(lead and "用时" or "次数占比")
        third:SetText(lead and "时长" or "次数")
        last:SetText(lead and "结果" or "最后一次")
        if lead then
            for pos,attempt in ipairs(list()) do
                if a.id and a.difficulty and a.id==attempt.id and a.difficulty==attempt.difficulty then
                    rows[#rows+1]={name=attempt.stamp,amount=attempt.seconds or 0,position=pos,
                        value=clock(attempt.seconds),detail=result[attempt.result],color=tone(attempt)}
                    maximum=math.max(maximum,attempt.seconds or 0)
                end
            end
        else
            local byId={}
            for _,event in ipairs(a.events or {}) do
                if event.kind=="cast" then
                    local id=event.id
                    if not byId[id] then
                        byId[id]={id=id,name=event.sample or ns.spellName(id),amount=0}
                        rows[#rows+1]=byId[id]
                    end
                    local row=byId[id]
                    row.amount=row.amount+1
                    row.at=event.at
                    maximum=maximum+1
                end
            end
            table.sort(rows,function(x,y)
                if x.amount==y.amount then return x.id<y.id end
                return x.amount>y.amount
            end)
        end
        local pages=math.max(1,math.ceil(#rows/4))
        self.page=math.max(1,math.min(self.page or 1,pages))
        page:SetText(pages>1 and self.page.." / "..pages or "")
        self.prevPage:SetShown(self.page>1)
        self.nextPage:SetShown(self.page<pages)
        missing:SetText(#rows>0 and "" or lead and "首领或难度缺失，不能合并历次记录。" or
            not a.events and "摘要不含施法明细。" or "没有可读取的本人施法记录。")
        action:SetText(#rows==0 and "" or lead and "点一行切换战斗" or not a.seconds and "" or "点技能跳到最后一次施法")
        for i,b in ipairs(self.metrics) do
            local row=rows[(self.page-1)*4+i]
            b:SetShown(row~=nil)
            if row then
                b.position,b.at=row.position,a.seconds and row.at
                b.name:SetText(short(row.name,13))
                b.value:SetText(row.value or tostring(row.amount))
                b.detail:SetText(row.detail or clock(row.at))
                b.detail:SetTextColor(unpack(row.color or muted))
                b.fill:SetShown(row.amount>0)
                if row.amount>0 then
                    b.fill:SetSize(math.max(1,148*row.amount/maximum),6)
                    b.fill:SetColorTexture(unpack(row.color or gold))
                end
                b:select(lead and row.position==self.index)
            end
        end
    end

    function v:render()
        menu:Hide()
        self.checking=false
        self.check:select(false)
        self.check.caption:SetText("本机检查")
        self.untilTime,self.replaceUntil=nil,nil
        self.clear.caption:SetText("清空本角色")
        local a=self:current()
        local lead=role()=="lead"
        local battle=a~=nil
        local previous,count,seconds=source():previous(a)
        self.member:select(not lead)
        self.lead:select(lead)
        self.session:select(not self.demo and not self.archive)
        self.archiveTab:select(self.archive==true)
        self.liveButton:SetShown(not self.demo)
        self.demoButton:select(self.demo~=nil)
        self.demoButton.caption:SetText(self.demo and "退出演示" or "看演示")
        renderRows()
        overview(a,previous,count,seconds,lead)
        self.clear:SetShown(not self.demo)
        self.keep:SetShown(not self.demo and a~=nil)
        self.evidence:SetShown(battle)
        self.focus:SetShown(battle and a.events~=nil and a.seconds~=nil and a.seconds>0)
        self.evidence:select(self.expanded)
        self.evidence.caption:SetText(self.expanded and "收起依据" or lead and "首领事件" or "查看依据")
        self.compare:SetShown(previous~=nil)
        self.compare:select(self.comparing)
        self.compare.caption:SetText(self.comparing and "关闭对照" or "对照上把")
        self.nextDeath:SetShown(battle and not lead and #a.deaths>1)
        self.tryDemo:SetShown(not a and not self.demo and #records()==0)
        self.guide:SetShown(not a)
        self.hint:SetShown(not a)
        self.details:SetText("")
        self.details:SetShown(battle)
        self.report:SetShown(battle)
        self.emptyCheck:SetShown(not a)
        self.emptyData:SetShown(not a)
        self.footer:SetText(self.demo and "模拟数据  /  只读" or self.limited and "部分事件不可用" or
            ("仅本机   ·   已保留 %d / 20"):format(#state.saved))
        self.status:SetText(self.demo and "虚构战斗，仅供演示。" or self.archive and "保留摘要不含技能明细。" or
            "仅本机可见事件，缺口不代表没有施法。")
        if not a then
            self.title:SetText(#records()>0 and "未找到战斗" or self.archive and "暂无保留摘要" or "暂无战斗记录")
            self.subtitle:SetText(#records()>0 and "更改筛选条件，或点顶部的重置筛选。" or "首领战结束后，记录会出现在左侧。")
            self.guide:SetText(#records()>0 and "当前筛选无结果" or "风暴祭司    3 把演示战斗")
            self.hint:SetText(#records()>0 and "重置筛选不会删除记录。" or "虚构数据，可试用施法回放、倒下定位和两把对照。")
            self.fact:SetText("")
            self.emptyCheck:SetText("本机检查")
            self.emptyData:SetText(ns.diagnostics())
            return
        end
        local d=a.deaths[self.death]
        self.title:SetText(short(a.name,13))
        self.subtitle:SetText(a.stamp.."    ·    "..(a.seconds and
            (a.difficulty and "难度 "..a.difficulty or "难度未知") or "时长未知")..
            (self.demo and "    ·    虚构数据" or self.archive and "    ·    已保留摘要" or "    ·    仅本机"))
        self.keep.caption:SetText(state:pinned(a) and "取消保留" or "保留摘要")
        self:renderReport(a,lead)
        if a.result=="gap" or a.result=="unknown" then
            self.fact:SetText("记录不完整，无法确认结果。请结合本机观察核对。")
        elseif lead then
            local delta=previous and math.floor(a.seconds)-math.floor(previous.seconds)
            local change=delta and (delta==0 and "与上把等长。" or
                ("比上把%s %s。"):format(delta>0 and "多打了" or "少打了",clock(math.abs(delta)))) or ""
            self.fact:SetText(change..(a.result=="kill" and "本把已击杀。" or "未击杀，原因待确认。"))
        elseif d then
            if a.seconds and d.at<=a.seconds then
                local hint=not d.casts and "摘要不含施法。" or
                    (#d.casts==0 and "本人前 5 秒未读到施法。" or "本人前 5 秒可核对 "..#d.casts.." 次施法。")
                self.fact:SetText(("我在 %s 倒下，距本把结束 %s。%s"):format(clock(d.at),clock(a.seconds-d.at),hint))
            else
                self.fact:SetText("我在 "..clock(d.at).." 倒下。本把结束时间无法核对。")
            end
        else
            self.fact:SetText("本机未记录到本人倒下。")
        end
        if self.comparing and previous then
            local function facts(item)
                local outcome = result[item.result]
                local death = item.deaths[1]
                if not lead then
                    outcome = outcome .. (death and "  ·  首次倒下 "..clock(death.at) or "  ·  未记录到倒下")
                end
                return clock(item.seconds).."  ·  "..outcome
            end
            local summary=""
            if not lead and a.deaths[1] and previous.deaths[1] then
                local shift=math.floor(a.deaths[1].at)-math.floor(previous.deaths[1].at)
                summary=shift==0 and "首次倒下在相同秒数。" or
                    ("本把首次倒下%s了 %s。"):format(shift<0 and "早" or "晚",clock(math.abs(shift)))
            end
            self.details:SetText("上把  /  "..facts(previous).."\n本把  /  "..facts(a)..
                ("\n截至本把可核对 %d 把  ·  战斗合计 %s\n"):format(count,clock(seconds))..
                summary)
            self.status:SetText("仅对照本次登录同首领同难度的完整记录。合计不含休整，时间差无法说明原因。")
        elseif not self.expanded then
            local first=a.deaths[1]
            if lead then
                self.details:SetText(previous and ("同首领、同难度共 %d 把，战斗用时 %s。"):format(count,clock(seconds))
                    or "尚无同首领、同难度的完整对照。")
            elseif first then
                self.details:SetText(("本人倒下记录  %d 次     首次  %s"):format(#a.deaths,clock(first.at)))
            else
                self.details:SetText("暂无可核对的本人倒下记录。")
            end
        elseif lead then
            local boss={}
            for _,ev in ipairs(a.events or {}) do
                if ev.unit then boss[#boss+1]=clock(ev.at).."    "..self.player.resolve(ev) end
            end
            self.details:SetText(#boss>0 and table.concat(boss,"\n",math.max(1,#boss-2)) or "没有可用的首领施法记录。")
            self.status:SetText("最近 3 条首领事件。核对人员倒下时间，请在游戏原生统计中选本场「死亡」。")
        elseif not d then
            self.details:SetText("没有本人的可用死亡时间窗。\n请在原生统计中核对伤害、治疗、打断或驱散。未观察到不等于零。")
        else
            local rows = {("第 %d / %d 次倒下  ·  前 5 秒可见事件"):format(self.death,#a.deaths)}
            local near={}
            for _,ev in ipairs(a.events or {}) do
                if ev.unit and ev.at<=d.at and ev.at>=d.at-5 then
                    near[#near+1]={before=d.at-ev.at,label=v.player.resolve(ev)}
                end
            end
            for _,c in ipairs(d.casts or {}) do
                near[#near+1]={before=c.before,label=c.sample and "模拟 · "..c.sample or "本人  "..ns.spellName(c.id)}
            end
            table.sort(near,function(x,y) return x.before>y.before end)
            if not d.casts then
                rows[2]="保留的摘要不含施法明细。"
            elseif #near==0 then
                rows[2]="没有可读记录，不能判断是否使用了技能。"
            else
                for i=math.max(1,#near-2),#near do
                    rows[#rows+1]=("倒下前 %.1f 秒    %s"):format(near[i].before,short(near[i].label,21))
                end
            end
            self.details:SetText(table.concat(rows,"\n"))
            self.status:SetText("仅列最近 3 条。时间相邻无法确定死因，可到原生统计选择本场「死亡」核对。")
        end
    end

    function v:open()
        if self.busy then return end
        bar:Hide()
        unfilter()
        self.archive, self.index = false, 1
        self:reset()
        resize()
        frame:Show()
    end

    function v:combat()
        self.live:bind(state.active)
        self.busy = true
        self.returnOpen = self.returnOpen or frame:IsShown()
        frame:Hide()
        bar:Hide()
    end

    function v:rest(a)
        self.live:bind(nil)
        self.busy = false
        bar:Hide()
        if self.returnOpen then
            self.returnOpen = false
            self:open()
        elseif a then
            self.label:SetText(short(a.name,16).."  ·  "..result[a.result]..(a.seconds and "    点击回放关键段" or "    点击查看中断记录"))
            bar:EnableMouse(true)
            bar:Show()
            C_Timer.After(12,function()
                if not self.busy and state.history[1] == a then bar:Hide() end
            end)
        end
    end
    return v
end
