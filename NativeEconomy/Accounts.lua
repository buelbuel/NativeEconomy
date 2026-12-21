local _,ns=...
local E=ns.economy
local views={"All","Sales","Purchases","Profit"}
local periods={1,7,30,90}
local mode,period=1,4
local columns={
    {{"Item","name",140},{"Qty","quantity",44},{"Type","kind",80},{"Amount","value",108},{"Date","at",96}},
    {{"Item","name",130},{"Qty","quantity",44},{"Net","net",100},{"Status","status",98},{"Date","at",96}},
    {{"Item","name",130},{"Qty","quantity",44},{"Cost","cost",100},{"Status","status",98},{"Date","at",96}},
    {{"Item","name",124},{"Qty","quantity",44},{"Cost","cost",98},{"Net","net",98},{"Profit","profit",104}},
}
function E.AccountMode(index)
    mode=index or mode
    return columns[mode],mode==4 and "profit" or "at"
end
local function Money(value)
    return value and E.Money(value,true) or "Unknown"
end
local function Date(at)
    return at and date("%d %b %Y %H:%M",at) or "Pending"
end
local function Identity(a)
    if not a.id then return "Unresolved · no unique item match" end
    return (a.resolved and "Resolved base item #" or "Verified item #")..a.id
end
local function Result(r)
    if r.profit==nil then return "Unknown" end
    return (r.estimate and "Est. " or "")..E.Signed(r.profit,true)
end

function E.TransactionTip(tip,a)
    local r=E.Finances()[a]
    if not r then return end
    tip:AddLine(Identity(a))
    tip:AddLine("Transaction #"..a.uid..(a.auctionID and " · Auction #"..a.auctionID or ""))
    local post=E.Post(a.auctionID)
    if post and a.kind~="Bought" then
        local sold,active,returned=post.sold or 0,post.active or 0,post.returned or 0
        if post.quantity then tip:AddDoubleLine("Posted",tostring(post.quantity)) end
        tip:AddDoubleLine("Sold / active / returned",sold.." / "..active.." / "..returned)
        local missing=post.quantity and post.quantity-sold-active-returned
        if post.pending then tip:AddLine("Return pending · awaiting attachment") end
        if missing and missing~=0 then tip:AddLine(missing>0 and (missing.." units unconfirmed") or "Conflicting quantities") end
        if post.lots then
            for _,lot in ipairs(post.lots) do
                if lot.recipe then tip:AddLine("Recipe #"..lot.recipe.." · "..Date(lot.at));break end
            end
        end
    end
    tip:AddLine(a.kind.." · "..r.status.." · "..Date(a.at))
    if a.kind=="Sold" then
        if a.gross then tip:AddDoubleLine("Gross",Money(a.gross)) end
        if a.commission then tip:AddDoubleLine("Commission",Money(a.commission)) end
        if a.deposit then tip:AddDoubleLine("Returned deposit",Money(a.deposit)) end
        if a.amount then tip:AddDoubleLine("Payout incl. deposit",Money(a.amount)) end
        if a.paid then tip:AddDoubleLine("Settled",Date(r.at)) end
        if r.net then tip:AddDoubleLine(a.paid and "Net proceeds" or "Expected net",Money(r.net)) end
        tip:AddDoubleLine("Acquisition cost",Money(r.cost))
        if r.profit then tip:AddDoubleLine("Profit",Result(r)) end
        if r.margin then tip:AddDoubleLine("Estimated margin",E.Signed(r.margin,true)) end
    elseif a.kind=="Bought" then tip:AddDoubleLine("Paid",Money(a.amount))
    else tip:AddDoubleLine("Lost deposit",Money(r.lost)) end
    if r.reason then tip:AddLine(r.reason,.88,.79,.63,true) end
end

-- Periods use local calendar days. Paid sales use first observed settlement,
-- purchases and returns use confirmation. Pending amounts never enter totals.
function E.AccountRows(f,add)
    local report=E.Finances()
    local today=date("*t")
    today.hour,today.min,today.sec,today.isdst=0,0,0,nil
    today.day=today.day-periods[period]+1
    local start=time(today)
    local sales,spent,lost,unmatched,profit,covered,settled=0,0,0,0,0,0,0
    local buys,returns=0,0
    local missingSales,missingBuys,missingLoss,estimated=0,0,0,false
    for _,a in ipairs(E.transactions) do
        local r=report[a]
        if r.at>=start then
            local sale,buy=a.kind=="Sold",a.kind=="Bought"
            local include=mode==1 or mode==3 and buy or (mode==2 or mode==4) and sale
            local item=add(a.id,a.uid,a,not include)
            if item then
                if include then
                    item.transaction,item.status,item.at=a,r.status,r.at
                    item.kind,item.quantity=a.kind,a.quantity
                    item.cost,item.net,item.profit,item.estimate=r.cost,r.net,r.profit,r.estimate
                    if sale then item.value=r.net
                    elseif buy then item.value=a.amount
                    else item.value=r.lost end
                end
                if sale and a.paid then
                    settled=settled+1
                    if r.net then
                        sales=sales+r.net
                        if r.profit then
                            covered,profit=covered+1,profit+r.profit
                            estimated=estimated or r.estimate
                        else unmatched=unmatched+r.net end
                    else missingSales=missingSales+1 end
                elseif buy then
                    buys=buys+1
                    if r.cost then spent=spent+r.cost else missingBuys=missingBuys+1 end
                elseif not sale and a.attachment then
                    returns=returns+1
                    if r.lost then lost=lost+r.lost else missingLoss=missingLoss+1 end
                end
            end
        end
    end
    local function Total(label,v,missing,n)
        if missing>0 and missing==n then return label.."  Unknown" end
        return label.."  "..Money(v)..(missing>0 and " + ?" or "")
    end
    local fields=f.accounts.values
    fields[1]:SetText(Total("Net sales",sales,missingSales,settled))
    fields[2]:SetText(Total("Purchases",spent,missingBuys,buys))
    fields[3]:SetText(Total("Lost deposits",lost,missingLoss,returns))
    local missing=missingSales+missingBuys+missingLoss
    fields[4]:SetText("Cashflow  "..(missing>0 and missing==settled+buys+returns and "Unknown" or E.Signed(sales-spent-lost,true)))
    fields[5]:SetText((estimated and "Est. profit  " or "Profit  ")..(covered>0 and E.Signed(profit,true) or "Unknown"))
    fields[6]:SetText("Unmatched  "..Money(unmatched))
    f.note:SetText(("%d/%d settled sales matched  ·  %s"):format(covered,settled,
        missing>0 and ("Partial cashflow · "..missing.." unknown amounts") or "Cashflow includes unsold purchases"))
    f.empty:SetText("No matching transactions in this period.")
end

function E.AccountControls(f,change)
    local bar=CreateFrame("Frame",nil,f.list)
    bar:SetAllPoints()
    bar.views,bar.periods,bar.values={},{},{}
    for i,title in ipairs(views) do
        local b=E.Button(bar,title,20+(i-1)*117,-72,115,function() change(i) end)
        b.segment=true
        bar.views[i]=b
    end
    for i,n in ipairs(periods) do
        local b=E.Button(bar,n==1 and "Today" or n.." days",20+(i-1)*117,-97,115,function()
            period=i
            change()
        end)
        b.segment=true
        bar.periods[i]=b
    end
    for i=1,6 do
        local text=E.Text(bar,"GameFontHighlightSmall",0,0,154)
        text:ClearAllPoints()
        text:SetPoint("BOTTOMLEFT",20+(i-1)%3*156,i<=3 and 64 or 43)
        text:SetWordWrap(false)
        bar.values[i]=text
    end
    local detail=CreateFrame("Frame",nil,bar)
    detail:SetPoint("TOPLEFT",f,"TOPLEFT",540,-41)
    detail:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-20,12)
    bar.detail=detail
    local icon=detail:CreateTexture(nil,"ARTWORK")
    icon:SetSize(30,30)
    icon:SetPoint("TOPLEFT")
    local title=E.Text(detail,"GameFontHighlight",39,-1,428)
    title:SetWordWrap(false)
    local sub=E.Text(detail,"GameFontDisableSmall",39,-18,435)
    local labels,values={},{}
    for i=1,6 do
        local x,y=(i-1)%2*238,-45-math.floor((i-1)/2)*33
        labels[i]=E.Text(detail,"GameFontDisableSmall",x,y,228)
        values[i]=E.Text(detail,"GameFontHighlightSmall",x,y-14,228)
    end
    local reason=E.Text(detail,"GameFontHighlightSmall",0,-160,474)
    function bar:Activate(active)
        self:SetShown(active)
        if not active then return end
        for i,b in ipairs(self.views) do b:SetEnabled(i~=mode) end
        for i,b in ipairs(self.periods) do b:SetEnabled(i~=period) end
        f.scroll:SetPoint("TOPLEFT",20,-145)
        f.scroll:SetPoint("BOTTOMLEFT",20,90)
    end
    function bar:Select(item)
        local a=item.transaction
        local r=E.Finances()[a]
        if not r then detail:Hide();return end
        f.detail:Hide()
        detail:Show()
        f:SetTitle("NativeEconomy · History · "..a.kind)
        f:SetPortraitToAsset(item.icon)
        f.search.action:SetEnabled(item.id~=nil)
        f.search.action:SetText("Price history")
        title:SetText(item.name)
        sub:SetText(a.kind.." · "..r.status.." · "..Date(r.at))
        icon:SetTexture(item.icon)
        for i=1,#labels do labels[i]:SetText("");values[i]:SetText("") end
        local i=0
        local function Field(label,value)
            i=i+1
            labels[i]:SetText(label)
            values[i]:SetText(value)
        end
        Field("Quantity",a.quantity or "Awaiting confirmation")
        if a.kind=="Sold" then
            if r.cost then Field("Direct cost · FIFO",Money(r.cost)) end
            if r.net then Field(a.paid and "Net proceeds" or "Expected net",Money(r.net)) end
            if r.profit then Field("Realized profit",Result(r))
            elseif r.margin then Field("Estimated margin",E.Signed(r.margin,true)) end
            if r.materials then Field("Material value at craft · est.",Money(r.materials)) end
            if r.craftMargin then Field("Crafting margin · est.",E.Signed(r.craftMargin,true)) end
        elseif a.kind=="Bought" and r.cost then Field("Purchase cost",Money(r.cost))
        elseif r.lost then Field("Lost deposit",Money(r.lost)) end
        reason:SetText(r.reason or "")
    end
    return bar
end
