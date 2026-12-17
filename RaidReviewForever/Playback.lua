local _, ns = ...

-- One optional replay pane. It shares the selected pull and never reads the game clock.
function ns.newPlayback(parent,ui,close,seek)
    local box,text,button,clock=ui.box,ui.text,ui.button,ui.clock
    local light,muted,gold=ui.light,ui.muted,ui.gold
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(300,624)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",884,0)
    f:Hide()
    box(f,0,0,300,624,ui.side)
    box(f,0,0,1,624,ui.edge,"ARTWORK")
    text(f,18,9,184,36,light,ui.large):SetText("战斗回放")
    button(f,"收起",222,11,62,close,"quiet")
    local p={frame=f,speed=1,rows={},time=0,events={}}
    p.hint=text(f,18,63,264,80,muted)
    local body=CreateFrame("Frame",nil,f)
    body:SetSize(300,568)
    body:SetPoint("TOPLEFT",f,"TOPLEFT",0,-54)
    p.body=body
    p.elapsed=text(body,18,4,140,32,gold,ui.large)
    p.length=text(body,164,4,118,32,muted,nil,"RIGHT")
    local rail=CreateFrame("Button",nil,body)
    rail:SetSize(264,24)
    rail:SetPoint("TOPLEFT",body,"TOPLEFT",18,-35)
    p.rail=rail
    box(rail,0,10,264,4,ui.edge)
    local progress=box(rail,0,10,1,4,gold,"BORDER")
    local thumb=box(rail,0,5,4,14,gold,"ARTWORK")
    local verbs={bossStart="起手",bossSuccess="成功",bossStop="中断"}
    local function resolve(event)
        local verb=verbs[event.kind]
        if verb then
            return "首领"..event.unit:sub(-1).." "..verb.." "..(event.sample or ns.spellName(event.id)),gold
        end
        if event.kind=="cast" then
            return "我  "..(event.sample or ns.spellName(event.id)),light
        elseif event.kind=="death" then return "本人倒下",ui.coral
        elseif event.kind=="revive" then return "本人复活",ui.green
        elseif event.kind=="start" then return "开战",muted
        else return event.label,muted end
    end
    p.resolve=resolve
    local function paint(target,advancing)
        local t=p.time
        p.elapsed:SetText(clock(t)..(".%d"):format(math.floor(t*10)%10))
        local ratio=t/p.duration
        progress:SetSize(math.max(1,264*ratio),4)
        thumb:SetPoint("TOPLEFT",rail,"TOPLEFT",260*ratio,-5)
        seek(t)
        local i=p.index or 1
        while i>1 and p.events[i].at>t do i=i-1 end
        while p.events[i+1] and p.events[i+1].at<=t do i=i+1 end
        -- A frame can contain several events. Clicking selects the exact
        -- occurrence, while normal playback follows the last one at that time.
        if target then
            for j=i,1,-1 do
                local event=p.events[j]
                if event.at<t then break end
                if event==target or event.summary==target then i=j; break end
            end
        end
        if i==p.index then return end
        local previous=p.index
        p.index=i
        if p.onDeath then
            local from=advancing and previous and previous+1 or i
            for j=i,from,-1 do
                if p.events[j].kind=="death" then p:onDeath(p.events[j]); break end
            end
        end
        local first=math.max(1,math.min(i-5,#p.events-11))
        for n,row in ipairs(p.rows) do
            local pos=first+n-1
            local event=p.events[pos]
            row:SetShown(event~=nil)
            if event then
                row.event=event
                local title,color=resolve(event)
                row:select(pos==i)
                row.stamp:SetText(clock(event.at)..(".%d"):format(math.floor(event.at*10)%10))
                row.stamp:SetTextColor(unpack(pos==i and gold or muted))
                row.name:SetText(ui.short(title,13))
                row.name:SetTextColor(unpack(color))
            end
        end
    end
    function p:stop()
        self.playing=false
        f:SetScript("OnUpdate",nil)
        self.play.caption:SetText("播放")
    end
    function p:seek(t,target)
        self:stop()
        if not self.duration then return end
        self.time=math.max(0,math.min(t,self.duration))
        paint(target)
    end
    rail:SetScript("OnClick",function()
        local x=GetCursorPosition()/rail:GetEffectiveScale()-rail:GetLeft()
        p:seek(p.duration*x/264)
    end)
    local since=0
    local function advance(_,dt)
        since=since+dt
        if since<0.05 then return end
        p.time=math.min(p.time+since*p.speed,p.duration)
        since=0
        paint(nil,true)
        if p.time>=p.duration then p:stop() end
    end
    p.back=button(body,"-5 秒",18,65,59,function() p:seek(p.time-5) end)
    function p:start()
        if p.playing then p:stop(); return end
        if p.time>=p.duration then p:seek(0) end
        since=0
        p.playing=true
        p.play.caption:SetText("暂停")
        f:SetScript("OnUpdate",advance)
    end
    p.play=button(body,"播放",81,65,67,function() p:start() end,"primary")
    p.forward=button(body,"+5 秒",152,65,61,function() p:seek(p.time+5) end)
    p.rate=button(body,"1x",217,65,65,function(b)
        p.speed=p.speed==8 and 1 or p.speed*2
        b.caption:SetText(p.speed.."x")
    end)
    box(body,18,113,264,1,ui.edge)
    text(body,26,118,74,26,muted,ui.small):SetText("时间")
    text(body,106,118,164,26,muted,ui.small):SetText("本机事件")
    for i=1,12 do
        local row=button(body,"",12,145+(i-1)*31,276,function(b) p:seek(b.event.at,b.event) end,"quiet",31)
        row.stamp=text(row,14,0,77,31,muted,ui.small)
        row.name=text(row,94,0,178,31,light,ui.small)
        p.rows[i]=row
    end
    box(body,18,523,264,1,ui.edge)
    p.foot=text(body,18,526,264,43,muted,ui.small)
    function p:bind(a,demo)
        self:stop()
        self.index,self.time,self.duration=nil,0,nil
        local valid=a and a.seconds and a.seconds>0
        body:SetShown(not not valid)
        self.hint:SetShown(not valid)
        self.events={}
        if not valid then
            self.hint:SetText(not a and "请从战斗记录中选择一把。" or "战斗时长缺失，无法按时间回放。")
            return
        end
        self.duration=a.seconds
        self.length:SetText("/  "..clock(a.seconds))
        local seq={{at=0,kind="start"}}
        if a.events then
            for i,ev in ipairs(a.events) do
                if ev.at<=a.seconds then seq[#seq+1]=ev end
                if a.truncated and i==448 then
                    seq[#seq+1]={at=ev.at,kind="gap",label="此后记录有缺口"}
                    -- Only the captured death windows survive in the middle.
                    -- A window can straddle either boundary of the gap.
                    local retained={}
                    for _,event in ipairs(a.events) do retained[event]=true end
                    local function include(event)
                        if not retained[event] and event.at<=a.seconds then
                            seq[#seq+1]=event
                            retained[event]=true
                        end
                    end
                    for _,death in ipairs(a.deaths) do
                        for _,prior in ipairs(death.window) do include(prior) end
                        include(death.event)
                    end
                end
            end
        else
            for _,d in ipairs(a.deaths) do
                if d.at<=a.seconds then seq[#seq+1]={at=d.at,kind="death",summary=d} end
            end
        end
        seq[#seq+1]={at=a.seconds,kind="end",label=ui.result[a.result]}
        self.events=seq
        self.foot:SetText(demo and "演示数据，仅供试用" or not a.events and "保留摘要仅含起止和倒下时刻" or
            a.truncated and "中段有缺口，仅保留倒下及附近事件" or "本机可见的本人和首领事件")
        paint()
    end
    return p
end

-- Precreated, passive combat display. Never handles clicks or protected actions.
function ns.newLive(ui,resolve)
    local f=CreateFrame("Frame",nil,UIParent)
    f:SetSize(288,136)
    f:SetPoint("RIGHT",UIParent,"RIGHT",-26,-36)
    f:EnableMouse(false)
    f:Hide()
    ui.box(f,0,0,288,136,ui.side)
    ui.box(f,0,0,3,136,ui.gold,"ARTWORK")
    local live={frame=f,enabled=true,lines={}}
    live.clock=ui.text(f,13,3,269,26,ui.gold)
    for i=1,4 do live.lines[i]=ui.text(f,13,29+25*(i-1),267,25,ui.light,ui.small) end
    local accumulated=0
    local function update()
        local a=live.attempt
        if not a or not a.start then live:bind(nil); return end
        local now=GetTime()
        local t=now-a.start
        local clip=live.clip
        if clip then
            local playhead=clip.first+(now-clip.start)*2
            if playhead<clip.last then t=playhead
            elseif clip.auto and (not clip.shown or now-clip.shown<0.6) then
                -- Keep the actual death visible even if the real-time feed
                -- advanced by more than the four available rows.
                clip.shown=clip.shown or now
                t=clip.last
            else live.clip,live.last=nil,false end
        end
        local list=live.clip and live.clip.events or a.recentEvents
        live.clock:SetText((live.clip and "回看 2x   " or "实时   ")..ui.clock(t).."    "..ui.short(a.name,9))
        local last=#list
        while last>0 and list[last].at>t do last=last-1 end
        if live.last==list[last] then return end
        live.last=list[last]
        for i,line in ipairs(live.lines) do
            local e=list[math.max(1,last-3)+i-1]
            if e and e.at<=t then
                local label,color=resolve(e)
                line:SetText(ui.clock(e.at).."   "..ui.short(label,14))
                line:SetTextColor(unpack(color))
            else line:SetText("") end
        end
    end
    local function tick(_,dt)
        accumulated=accumulated+dt
        if accumulated<0.15 then return end
        accumulated=0
        update()
    end
    function live:bind(a)
        if not self.enabled then a=nil end
        if a~=self.attempt then
            self.attempt,self.clip,self.last=a,nil,false
        end
        f:SetShown(a~=nil)
        f:SetScript("OnUpdate",a and tick or nil)
        if a then update() end
    end
    function live:rewind(auto)
        local a=self.attempt
        if not a or not a.start then return end
        local now=GetTime()
        local last=now-a.start
        local clip={first=math.max(0,last-10),last=last,start=now,events={},auto=auto}
        for _,ev in ipairs(a.recentEvents) do
            if ev.at>=clip.first then clip.events[#clip.events+1]=ev end
        end
        self.clip,self.last=clip,false
        update()
    end
    return live
end
