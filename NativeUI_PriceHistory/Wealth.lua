local _,ns=...
local E=ns.economy
local db,market,window,bankOpen,auctionOpen
local bags,dirty,queued={}, {}, false
local selected,period= "net", 7
local periods={1,7,30,90}
local function Now() return time() end
local function ReadBag(id,out)
    if not E.Number(id) and id~=BANK_CONTAINER then return false end
    local slots=C_Container.GetContainerNumSlots(id)
    if not E.Number(slots) then return false end
    for slot=1,slots do
        local info=C_Container.GetContainerItemInfo(id,slot)
        if E.Table(info) and E.Number(info.itemID) and E.Number(info.stackCount)
            and not (issecretvalue and issecretvalue(info.isBound)) and info.isBound==false then
            out[info.itemID]=(out[info.itemID] or 0)+info.stackCount
        end
    end
    return true
end
local function ScanBags()
    if InCombatLockdown() then return end
    local items={}
    local last=NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES or 4
    for id=0,last do if not ReadBag(id,items) then return end end
    bags=items
end
local function ScanBank()
    if not bankOpen then return end
    local items={}
    local tabs=C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum.BankType and C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
    if E.Table(tabs) and #tabs>0 then
        for _,id in ipairs(tabs) do if not ReadBag(id,items) then return end end
    elseif BANK_CONTAINER then
        if not ReadBag(BANK_CONTAINER,items) then return end
        local n=NUM_BANKBAGSLOTS or 7
        local first=(NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES or 4)+1
        for id=first,first+n-1 do if not ReadBag(id,items) then return end end
    else return end
    db.bank={items=items,at=Now()}
end
local function ScanAuctions()
    if not auctionOpen then return end
    local rows=C_AuctionHouse.GetOwnedAuctions()
    if not E.Table(rows) then return end
    local active={}
    for _,a in ipairs(rows) do
        if E.Table(a) and not (issecretvalue and issecretvalue(a.status)) and a.status==Enum.AuctionStatus.Active and E.Table(a.itemKey)
            and E.Number(a.itemKey.itemID) and E.Number(a.quantity) then
            active[#active+1]={id=a.itemKey.itemID,quantity=a.quantity,
                expires=E.Number(a.timeLeftSeconds) and Now()+a.timeLeftSeconds or nil}
        end
    end
    db.auctions={rows=active,at=Now()}
end
local function Value(items)
    local sum,unknown=0,0
    for id,n in pairs(items or {}) do
        local p=E.Price(id)
        if p then sum=sum+p*n else unknown=unknown+n end
    end
    return sum,unknown
end
local function Totals()
    local gold=GetMoney()
    if not E.Number(gold) then return end
    local bag,missing=Value(bags)
    local bank,bankMissing=Value(db.bank and db.bank.items)
    local auctions,expired={},0
    for _,a in ipairs(db.auctions and db.auctions.rows or {}) do
        if a.expires and a.expires<=Now() then expired=expired+1
        else auctions[a.id]=(auctions[a.id] or 0)+a.quantity end
    end
    local ah,ahMissing=Value(auctions)
    local complete=ns.data and db.bank and db.auctions and missing+bankMissing+ahMissing==0 and expired==0
        and Now()-db.bank.at<3600 and Now()-db.auctions.at<3600
    return {gold=gold,bag=bag,bank=bank,ah=ah,net=gold+bag+bank+ah,
        unknown=missing+bankMissing+ahMissing,complete=not not complete,expired=expired}
end
local function Save()
    if not db or not E.Enabled("wealth") then return end
    local totals=Totals()
    if not totals then return end
    local now=Now()
    local history=db.history
    local key=math.floor(now/900)
    local point={at=now,gold=totals.gold,net=ns.data and totals.net or nil,
        partial=not totals.complete,market=market}
    local previous=history[#history]
    if previous and previous.market==market and math.floor(previous.at/900)==key then
        if previous.gold==point.gold and previous.net==point.net and previous.partial==point.partial then return end
        -- Preserve the first observation and the latest changed value
        -- per 15-minute bucket (at most two samples per bucket).
        local first=history[#history-1]
        if first and first.market==market and math.floor(first.at/900)==key then
            history[#history]=point
        else
            history[#history+1]=point
        end
    else history[#history+1]=point end
    local first=1
    while history[first] and history[first].at<now-90*86400 do first=first+1 end
    if first>1 then
        local out={}
        for i=first,#history do out[#out+1]=history[i] end
        db.history=out
    end
end

local function Render()
    if not window or not window:IsShown() or not db then return end
    local t=Totals()
    if not t then return end
    local f=window
    local function seen(v) return v and date("%d.%m %H:%M",v.at) or "not visited" end
    for mode,b in pairs(f.modeButtons) do b:SetEnabled(mode~=selected) end
    for days,b in pairs(f.periodButtons) do b:SetEnabled(days~=period) end
    f.summary:SetText("Liquid gold: "..E.Money(t.gold).."    |    Net worth"..(t.complete and "" or " (partial)")..": "..(ns.data and E.Money(t.net) or "no prices loaded"))
    local loaded=ns.data and ns.data.version==1
    f.bags:SetText("Bags: "..(loaded and E.Money(t.bag) or "—").."    Bank: "..(loaded and db.bank and E.Money(t.bank) or "—").."    AH: "..(loaded and db.auctions and E.Money(t.ah) or "—"))
    f.coverage:SetText("Bank: "..seen(db.bank).."  |  Auctions: "..seen(db.auctions).."\n"..
        (loaded and "" or "Sync companion and reload. ")..t.unknown.." unpriced units; "..t.expired.." cached expired listings excluded. Bound items and mail excluded.")
    f.note:SetText("Faded lines bridge gaps between real samples; no prices are invented. Orange points mark partial valuations.")
    f.plot.samples=nil
    f.plot.marker:Hide()
    f.hover:SetText("")
    for _,r in ipairs(f.lines) do r:Hide() end
    for _,r in ipairs(f.dots) do r:Hide() end
    local now=Now()
    local start=now-period*86400
    local step=period==1 and 900 or period==7 and 3600 or period==30 and 21600 or 86400
    local bucket={}
    for _,p in ipairs(db.history) do
        if p.at>=start and p.at<=now and (selected=="gold" or p.market==market) and E.Number(p[selected]) then
            local k=math.floor(p.at/step)
            local b=bucket[k]
            if not b then b={first=p,last=p};bucket[k]=b
            else b.last=p end
        end
    end
    local keys={}
    for k in pairs(bucket) do keys[#keys+1]=k end
    table.sort(keys)
    local points={}
    for _,k in ipairs(keys) do
        local b=bucket[k]
        points[#points+1]=b.first
        if b.last~=b.first then points[#points+1]=b.last end
    end
    local low,high
    for _,p in ipairs(points) do low=low and math.min(low,p[selected]) or p[selected];high=high and math.max(high,p[selected]) or p[selected] end
    if not low then f.axis:SetText("No recorded history yet.");return end
    local pad=math.max(1,(high-low)*0.1,high*0.015)
    low,high=math.max(0,low-pad),high+pad
    f.axis:SetText((selected=="gold" and "Liquid gold" or "Net worth").."  |  "..E.Money(low).." – "..E.Money(high).."  |  "..#points.." samples")
    local w,h=f.plot:GetWidth(),f.plot:GetHeight()
    if w<=0 or h<=0 then return end
    f.plot.samples,f.plot.start,f.plot.finish,f.plot.low,f.plot.high=points,start,now,low,high
    local prev,used=nil,0
    for i,p in ipairs(points) do
        local x=(p.at-start)/(now-start)*w
        local y=(p[selected]-low)/(high-low)*h
        local partial=selected=="net" and p.partial
        local dot=f.dots[i] or f.plot:CreateTexture(nil,"OVERLAY")
        f.dots[i]=dot
        dot:SetSize(4,4);dot:SetColorTexture(1,partial and 0.45 or 0.8,0.2,1)
        dot:ClearAllPoints();dot:SetPoint("CENTER",f.plot,"BOTTOMLEFT",x,y);dot:Show()
        if prev then
            used=used+1
            local line=f.lines[used] or f.plot:CreateLine(nil,"ARTWORK")
            f.lines[used]=line
            -- Bridge every gap, but keep unobserved intervals visually distinct.
            if p.at-prev[3]>step*2.5 then
                line:SetColorTexture(0.85,0.65,0.35,0.45)
            elseif partial or prev[4] then line:SetColorTexture(0.85,0.45,0.2,0.85)
            else line:SetColorTexture(0.9,0.7,0.25,1) end
            line:SetThickness(1.5)
            line:SetStartPoint("BOTTOMLEFT",prev[1],prev[2]);line:SetEndPoint("BOTTOMLEFT",x,y);line:Show()
        end
        prev={x,y,p.at,partial}
    end
end
local function Flush()
    queued=false
    if not db or not E.Enabled("wealth") or InCombatLockdown() then return end
    local work=dirty;dirty={}
    if work.bags then ScanBags() end
    if work.bank then ScanBank() end
    if work.auctions then ScanAuctions() end
    Save();Render()
end
local function Queue(key)
    if key then dirty[key]=true end
    if not db or not E.Enabled("wealth") or queued or InCombatLockdown() then return end
    queued=true
    C_Timer.After(0.5,Flush)
end
function ns.openWealth()
    if not E.Enabled("wealth") then print("NativeUI | Wealth tracking is disabled in Settings.");return end
    if not db or InCombatLockdown() then return end
    if not window then
        local f=E.Panel("NativeUIWealthFrame","Wealth",600,430)
        window=f
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f.summary=E.Text(f,"GameFontNormal",18,-48,564)
        f.bags=E.Text(f,nil,18,-70,564)
        f.coverage=E.Text(f,nil,18,-92,564)
        f.modeButtons={
            net=E.Button(f,"Net worth",18,-138,104,function() selected="net";Render() end),
            gold=E.Button(f,"Liquid gold",126,-138,104,function() selected="gold";Render() end)
        }
        f.periodButtons={}
        for i,p in ipairs(periods) do
            local v=p
            f.periodButtons[v]=E.Button(f,p==1 and "24h" or p.."d",245+(i-1)*65,-138,61,function() period=v;Render() end)
        end
        E.Button(f,"Refresh",480,-12,80,function()
            if InCombatLockdown() then return end
            ScanBags()
            if bankOpen then ScanBank() end
            -- Do not query or overwrite auction data without a confirmed owned-auctions update.
            Save();Render()
        end)
        f.plot=CreateFrame("Frame",nil,f)
        f.plot:SetPoint("TOPLEFT",18,-172);f.plot:SetPoint("BOTTOMRIGHT",-18,103)
        local bg=f.plot:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetColorTexture(0,0,0,0.4)
        f.lines,f.dots={},{}
        f.plot:EnableMouse(true)
        f.plot.marker=f.plot:CreateTexture(nil,"OVERLAY",nil,2)
        f.plot.marker:SetSize(8,8);f.plot.marker:SetColorTexture(1,1,1,1);f.plot.marker:Hide()
        f.axis=E.Text(f,nil,18,-333,564)
        f.hover=E.Text(f,nil,18,-348,564)
        f.note=E.Text(f,"GameFontDisableSmall",18,-367,564)
        local function HideHover(plot)
            plot:SetScript("OnUpdate",nil)
            plot.marker:Hide();f.hover:SetText("")
        end
        local function Hover(plot,elapsed)
            plot.elapsed=(plot.elapsed or 0)+elapsed
            if plot.elapsed<0.05 then return end
            plot.elapsed=0
            local w,h=plot:GetWidth(),plot:GetHeight()
            if not plot.samples or w<=0 or h<=0 or not plot:GetLeft() then return end
            local mouseX=GetCursorPosition()
            local x=math.max(0,math.min(w,mouseX/plot:GetEffectiveScale()-plot:GetLeft()))
            local stamp=plot.start+x/w*(plot.finish-plot.start)
            local best,distance
            for _,p in ipairs(plot.samples) do
                local d=math.abs(p.at-stamp)
                if not distance or d<distance then best,distance=p,d end
            end
            if not best then return end
            local sx=(best.at-plot.start)/(plot.finish-plot.start)*w
            local sy=(best[selected]-plot.low)/(plot.high-plot.low)*h
            plot.marker:ClearAllPoints();plot.marker:SetPoint("CENTER",plot,"BOTTOMLEFT",sx,sy);plot.marker:Show()
            f.hover:SetText(date("%d.%m.%Y %H:%M",best.at).."  |  "..E.Money(best[selected])..(selected=="net" and best.partial and " (partial)" or ""))
        end
        f.plot:SetScript("OnEnter",function(self) self.elapsed=1;self:SetScript("OnUpdate",Hover);Hover(self,0) end)
        f.plot:SetScript("OnLeave",HideHover)
        f.plot:SetScript("OnHide",HideHover)
    end
    ScanBags();Save()
    window:Show();window:Raise();Render()
end
function NativeUI_ToggleWealth()
    if window and window:IsShown() then window:Hide();return end
    ns.openWealth()
end
BINDING_NAME_NATIVEUI_WEALTH_TOGGLE="NativeUI: Toggle wealth"
function ns.wealthRefresh()
    if not E.Enabled("wealth") then if window then window:Hide() end;return end
    Queue("bags")
end

local event=CreateFrame("Frame")
for _,name in ipairs({"PLAYER_LOGIN","PLAYER_MONEY","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED",
    "OWNED_AUCTIONS_UPDATED","PLAYER_REGEN_ENABLED"}) do pcall(event.RegisterEvent,event,name) end
event:SetScript("OnEvent",function(self,name)
    if name=="PLAYER_LOGIN" then
        if type(NativeUIPriceEconomyDB)~="table" then NativeUIPriceEconomyDB={} end
        local root=NativeUIPriceEconomyDB
        if type(root.markets)~="table" then root.markets={} end
        -- Wealth history remains visible when the companion data file is
        -- temporarily missing after an addon update.
        local realm=(GetRealmName() or ""):lower()
        local region,ruleset=realm:match("^forever%s+(%a+)%s+(%a+)$")
        local faction=UnitFactionGroup("player")
        local fallback
        if (region=="eu" or region=="us") and
            (ruleset=="normal" or ruleset=="pvp" or ruleset=="rp" or ruleset=="rppvp") and
            (faction=="Horde" or faction=="Alliance") then
            fallback=region:upper().." / "..ruleset.." / "..faction:lower()
        end
        market=ns.data and ns.data.market or fallback or "unknown"
        root.markets[market]=root.markets[market] or {history={}}
        db=root.markets[market]
        Queue("bags")
        -- A single low-frequency event timer records idle gold/value samples.
        C_Timer.NewTicker(900,function() if E.Enabled("wealth") then Queue() end end)
        return
    end
    if not db then return end
    if name=="BANKFRAME_OPENED" then bankOpen=true;Queue("bank")
    elseif name=="BANKFRAME_CLOSED" then bankOpen=false
    elseif name=="AUCTION_HOUSE_SHOW" then auctionOpen=true
    elseif name=="AUCTION_HOUSE_CLOSED" then auctionOpen=false
    elseif name=="OWNED_AUCTIONS_UPDATED" then Queue("auctions")
    elseif name=="BAG_UPDATE_DELAYED" then Queue("bags");if bankOpen then Queue("bank") end
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="PLAYERBANKBAGSLOTS_CHANGED" then Queue("bank")
    else Queue() end
end)
