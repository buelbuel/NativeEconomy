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
    tip:AddLine(Identity(a))
    tip:AddLine(a.kind.." · "..r.status.." · "..Date(a.at))
    if a.kind=="Sold" then
        tip:AddDoubleLine("Net excluding returned deposit",Money(r.net))
        tip:AddDoubleLine("Acquisition cost",Money(r.cost))
        tip:AddDoubleLine("Trading profit",Result(r))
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
                elseif not sale then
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
    for i=1,10 do
        local x,y=(i-1)%2*238,-45-math.floor((i-1)/2)*33
        labels[i]=E.Text(detail,"GameFontDisableSmall",x,y,228)
        values[i]=E.Text(detail,"GameFontHighlightSmall",x,y-14,228)
    end
    local identity=E.Text(detail,"GameFontHighlightSmall",0,-215,474)
    local reason=E.Text(detail,"GameFontHighlightSmall",0,-234,474)
    local manual=CreateFrame("Frame",nil,detail)
    manual:SetPoint("TOPLEFT",0,-270)
    manual:SetSize(478,28)
    E.Text(manual,"GameFontHighlightSmall",0,-5,166):SetText("Total cost (copper)")
    local box=CreateFrame("EditBox",nil,manual,"InputBoxTemplate")
    box:SetPoint("TOPLEFT",147,0)
    box:SetSize(128,22)
    box:SetNumeric(true)
    box:SetMaxLetters(12)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed",box.ClearFocus)
    E.StyleControl(box,"input")
    E.Button(manual,"Save",285,0,88,function()
        local value=tonumber(box:GetText())
        if value and value>=0 and value%1==0 then E.ManualCost(detail.trade,value);box:ClearFocus() end
    end)
    E.Button(manual,"Clear",378,0,88,function() E.ManualCost(detail.trade,nil);box:ClearFocus() end)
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
        f.detail:Hide()
        detail:Show()
        f:SetTitle("NativeEconomy · History · "..a.kind)
        f:SetPortraitToAsset(item.icon)
        f.search.action:SetEnabled(item.id~=nil)
        f.search.action:SetText("Price history")
        title:SetText(item.name)
        sub:SetText(a.kind.." · "..r.status.." · Transaction #"..a.uid..(a.auctionID and " · Auction #"..a.auctionID or ""))
        icon:SetTexture(item.icon)
        local sale=a.kind=="Sold"
        local buy=a.kind=="Bought"
        local function Field(i,label,value)
            labels[i]:SetText(label)
            values[i]:SetText(value)
        end
        Field(1,"Quantity",a.quantity or "Unknown")
        Field(2,"First confirmed",Date(a.at))
        Field(3,sale and "Gross sale" or "Purchase amount",sale and Money(a.gross) or buy and Money(a.amount) or "N/A")
        Field(4,"Commission",sale and Money(a.commission) or "N/A")
        Field(5,sale and "Returned deposit" or "Lost deposit",sale and Money(a.deposit) or buy and "N/A" or Money(r.lost))
        Field(6,sale and "Net sale" or "Cash expense",sale and Money(r.net) or Money(r.cost or r.lost))
        Field(7,a.manualCost and "Cost · manual" or r.estimate and "Cost · FIFO estimate" or "Acquisition cost",Money(r.cost))
        Field(8,"Trading profit",sale and Result(r) or "N/A")
        Field(9,"Settlement observed",sale and (a.paid and Date(r.at) or "Pending") or Date(r.at))
        Field(10,sale and "Payout incl. deposit" or "Evidence",sale and Money(a.delivered or a.amount) or a.invoiced and "Buyer invoice" or "Auction House")
        identity:SetText(Identity(a)..(a.invoiced and " · Invoice recorded" or " · AH confirmation"))
        local why=r.reason or (r.estimate and (r.inferred and "Estimated FIFO · one matching post. The invoice omits the auction ID." or
            "Estimated FIFO from observed purchases and bag movements.") or sale and "Manual cost includes all units in this sale." or "Confirmed transaction.")
        if sale and (not a.deposit or not a.commission or not a.gross) then why=why.." Invoice breakdown incomplete." end
        reason:SetText(why)
        manual:SetShown(sale)
        detail.trade=a
        box:ClearFocus()
        box:SetText(a.manualCost and tostring(a.manualCost) or "")
    end
    return bar
end
