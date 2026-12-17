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
    local function resolve(event)
        if event.kind=="cast" then
            return event.sample or ns.spellName(event.id),light
        elseif event.kind=="death" then return "本人倒下",ui.coral
        elseif event.kind=="revive" then return "本人复活",ui.green
        elseif event.kind=="start" then return "开战",muted
        else return event.label,muted end
    end
    local function paint()
        local t=p.time
        p.elapsed:SetText(clock(t)..(".%d"):format(math.floor(t*10)%10))
        local ratio=t/p.duration
        progress:SetSize(math.max(1,264*ratio),4)
        thumb:SetPoint("TOPLEFT",rail,"TOPLEFT",260*ratio,-5)
        seek(t)
        local i=p.index or 1
        while i>1 and p.events[i].at>t do i=i-1 end
        while p.events[i+1] and p.events[i+1].at<=t do i=i+1 end
        if i==p.index then return end
        p.index=i
        if p.events[i].kind=="death" and p.onDeath then p:onDeath(p.events[i].at) end
        local first=math.max(1,math.min(i-5,#p.events-11))
        for n,row in ipairs(p.rows) do
            local pos=first+n-1
            local event=p.events[pos]
            row:SetShown(event~=nil)
            if event then
                row.at=event.at
                local title,color=resolve(event)
                row:select(pos==i)
                row.stamp:SetText(clock(event.at)..(".%d"):format(math.floor(event.at*10)%10))
                row.stamp:SetTextColor(unpack(pos==i and gold or muted))
                row.name:SetText(ui.short(title,11))
                row.name:SetTextColor(unpack(color))
            end
        end
    end
    function p:stop()
        self.playing=false
        f:SetScript("OnUpdate",nil)
        self.play.caption:SetText("播放")
    end
    function p:seek(t)
        self:stop()
        if not self.duration then return end
        self.time=math.max(0,math.min(t,self.duration))
        paint()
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
        paint()
        if p.time>=p.duration then p:stop() end
    end
    p.back=button(body,"-5 秒",18,65,59,function() p:seek(p.time-5) end)
    p.play=button(body,"播放",81,65,67,function()
        if p.playing then p:stop(); return end
        if p.time>=p.duration then p:seek(0) end
        since=0
        p.playing=true
        p.play.caption:SetText("暂停")
        f:SetScript("OnUpdate",advance)
    end,"primary")
    p.forward=button(body,"+5 秒",152,65,61,function() p:seek(p.time+5) end)
    p.rate=button(body,"1x",217,65,65,function(b)
        p.speed=p.speed==8 and 1 or p.speed*2
        b.caption:SetText(p.speed.."x")
    end)
    box(body,18,113,264,1,ui.edge)
    text(body,26,118,74,26,muted,ui.small):SetText("时间")
    text(body,106,118,164,26,muted,ui.small):SetText("本机事件")
    for i=1,12 do
        local row=button(body,"",12,145+(i-1)*31,276,function(b) p:seek(b.at) end,"quiet",31)
        row.stamp=text(row,14,0,77,31,muted,ui.small)
        row.name=text(row,94,0,178,31,light)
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
            for _,ev in ipairs(a.events) do
                if ev.at<=a.seconds then seq[#seq+1]=ev end
            end
        else
            for _,d in ipairs(a.deaths) do
                if d.at<=a.seconds then seq[#seq+1]={at=d.at,kind="death"} end
            end
        end
        seq[#seq+1]={at=a.seconds,kind="end",label=ui.result[a.result]}
        self.events=seq
        self.foot:SetText(demo and "演示数据，仅供试用" or not a.events and "保留摘要仅含起止和倒下时刻" or
            a.truncated and "仅回放前 512 条本机事件与结算" or "仅本人可见事件，缺失处留空")
        paint()
    end
    return p
end
