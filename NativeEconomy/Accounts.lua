local _,ns=...
local E=ns.economy
local views={"All","Sales","Purchases","Returns"}
local mode=1
local columns={{"Item","name",140},{"Qty","quantity",44},{"Type","kind",80},{"Amount","value",108},{"Date","at",96}}
function E.AccountMode(index)
    mode=index or mode
    return columns,"at"
end
local function Money(value) return E.Money(value,true) end
local function Date(at) return date("%d %b %Y %H:%M",at) end
local function Amount(a)
    if a.kind=="Bought" then return a.amount,"Purchase total" end
    if a.kind=="Sold" then
        if a.delivered or a.amount then return a.delivered or a.amount,"Payout incl. deposit" end
        return a.netSale,"Net proceeds"
    end
    if a.attachment then return a.lost,"Lost deposit" end
end
local function Status(a)
    if a.kind=="Sold" then return a.collected and "Collected" or a.paid and "Payable" or "Pending" end
    if a.kind=="Bought" then return a.collected and "Collected" or "Confirmed" end
    return "Returned"
end
local function Confirmed(a)
    return a.kind=="Bought" or a.kind=="Sold" or
        (a.kind=="Cancelled" or a.kind=="Expired") and a.attachment
end
function E.TransactionTip(tip,a)
    local value,label=Amount(a)
    tip:AddLine(a.kind.." · "..Status(a).." · "..Date(a.at))
    if a.quantity then tip:AddDoubleLine("Quantity",tostring(a.quantity)) end
    if value then tip:AddDoubleLine(label,Money(value)) end
    if a.kind=="Sold" then
        if a.gross then tip:AddDoubleLine("Gross sale",Money(a.gross)) end
        if a.commission then tip:AddDoubleLine("Commission",Money(a.commission)) end
        if a.deposit then tip:AddDoubleLine("Returned deposit",Money(a.deposit)) end
        if a.netSale and label~="Net proceeds" then tip:AddDoubleLine("Net proceeds",Money(a.netSale)) end
    end
    if a.id then tip:AddLine("Item #"..a.id..(a.resolved and " · name match" or "")) end
    if a.auctionID then tip:AddLine("Auction #"..a.auctionID) end
end

-- List transactions, not inferred cost basis or accounting totals.
function E.AccountRows(f,add)
    local count=0
    local cutoff=time()-90*86400
    for _,a in ipairs(E.transactions) do
        if Confirmed(a) and a.at>=cutoff and (mode==1 or mode==2 and a.kind=="Sold"
            or mode==3 and a.kind=="Bought" or mode==4 and (a.kind=="Cancelled" or a.kind=="Expired")) then
            local item=add(a.id,a.uid,a)
            if item then
                item.transaction,item.at=a,a.at
                item.kind=a.kind=="Sold" and not a.paid and "Pending" or a.kind
                item.quantity=a.quantity
                item.value=Amount(a)
                count=count+1
            end
        end
    end
    f.note:SetText(count.." transactions · Last 90 days · Amounts as recorded")
    f.empty:SetText("No matching transactions.")
end

function E.AccountControls(f,change)
    local bar=CreateFrame("Frame",nil,f.list)
    bar:SetAllPoints()
    bar.views={}
    for i,title in ipairs(views) do
        local b=E.Button(bar,title,20+(i-1)*117,-72,115,function() change(i) end)
        b.segment=true
        bar.views[i]=b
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
    local fields={}
    for i=1,5 do
        fields[i]=E.Text(detail,"GameFontHighlight",0,-55-(i-1)*25,474)
    end
    function bar:Activate(active)
        self:SetShown(active)
        if not active then return end
        for i,b in ipairs(self.views) do b:SetEnabled(i~=mode) end
        f.scroll:SetPoint("TOPLEFT",20,-121)
        f.scroll:SetPoint("BOTTOMLEFT",20,46)
    end
    function bar:Select(item)
        local a=item.transaction
        f.detail:Hide()
        detail:Show()
        f:SetTitle("NativeEconomy · History · "..a.kind)
        f:SetPortraitToAsset(item.icon)
        f.search.action:SetEnabled(item.id~=nil)
        f.search.action:SetText("Price history")
        title:SetText(item.name)
        sub:SetText(a.kind.." · "..Date(a.at))
        icon:SetTexture(item.icon)
        for _,field in ipairs(fields) do field:SetText("") end
        fields[1]:SetText("Quantity  "..tostring(a.quantity or "—"))
        local amount,label=Amount(a)
        if amount then fields[2]:SetText(label.."  "..Money(amount)) end
        fields[3]:SetText("Status  "..Status(a))
        if a.kind=="Sold" and a.netSale and label~="Net proceeds" then
            fields[4]:SetText("Net proceeds  "..Money(a.netSale))
        end
        if a.kind=="Sold" and not a.paid then
            fields[5]:SetText("Awaiting payable auction mail.")
        elseif not amount and a.kind=="Bought" then
            fields[5]:SetText("Purchase amount not recorded.")
        end
    end
    return bar
end
