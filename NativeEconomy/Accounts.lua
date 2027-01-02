local _,ns=...
local E=ns.economy
local views={"All","Sales","Purchases","Returns"}
local mode,days=1,90
local tip=E.Tooltip()
local columns={{"Item","name",140},{"Qty","quantity",44},{"Type","kind",80},{"Amount","value",108},{"Date","at",96}}
local itemColumns={{"Item","name",182},{"Sold","quantity",56},{"Avg. Net","average",110},{"Net Sales","net",120}}
function E.AccountMode(index)
    mode=index or mode
    if mode==5 then return itemColumns,"net" end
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
    if a.kind=="Sold" then
        local state=E.PaymentState(a)
        return state=="collected" and "Inferred collected" or state=="payable" and "Payable"
            or state=="waiting" and "Pending" or "Payment unknown"
    end
    if a.kind=="Bought" then return a.collected and "Collected" or "Confirmed" end
    return "Returned"
end
function E.TransactionTip(tip,a,held)
    local value,label=Amount(a)
    tip:AddLine(a.kind.." · "..Status(a).." · "..Date(a.at))
    if held then tip:AddLine("Unresolved notice or possible overlap · excluded from totals") end
    if not value then tip:AddLine((label or "Amount").." unavailable") end
    if a.quantity then tip:AddDoubleLine("Quantity",tostring(a.quantity)) end
    if value then tip:AddDoubleLine("Transaction Value · "..label,Money(value)) end
    if a.kind=="Sold" then
        if not a.quantity then tip:AddLine("Quantity unknown") end
        if a.gross then tip:AddDoubleLine("Gross sale",Money(a.gross)) end
        if a.commission then tip:AddDoubleLine("Commission",Money(a.commission)) end
        if a.deposit then tip:AddDoubleLine("Returned deposit",Money(a.deposit)) end
        if a.netSale and label~="Net proceeds" then tip:AddDoubleLine("Net proceeds",Money(a.netSale)) end
    end
    if a.id then tip:AddLine("Item #"..a.id..(a.resolved and " · name match" or "")) end
    if a.auctionID then tip:AddLine("Auction #"..a.auctionID) end
end

local metrics={
    {"Net Sales","net"},{"Net Auction Flow","flow"},
    {"Purchases","purchases"},{"Pending","pending"},
    {"Lost Deposits","loss"},{"Units Sold","units"},
}
local missingLabels={{"net","Net proceeds"},{"purchases","Purchase cost"},{"loss","Deposit loss"},
    {"pending","Pending payout"},{"units","Sold quantity"},{"gross","Gross sale"},
    {"commission","Commission"},{"refund","Deposit refund"}}

local function Details(frame)
    local t=frame.activity
    if not t then return end
    tip:SetOwner(frame,"ANCHOR_RIGHT")
    tip:SetText("Recorded activity · "..E.PeriodLabel(days))
    tip:AddLine("First recorded on this character and market. Search and filters affect rows only.",.8,.8,.8,true)
    tip:AddLine("Net Sales excludes refunded deposits. Flow subtracts purchases and lost deposits. Neither tracks cash collection.",1,1,1,true)
    tip:AddLine("Pending payouts can include deposits. Sold units include pending sales.",.8,.8,.8,true)
    tip:AddDoubleLine("Payable / inferred collected",t.payable.." / "..t.collected)
    tip:AddDoubleLine("Pending / unknown status",t.waiting.." / "..t.unknown)
    if t.partial then tip:AddLine("Flow includes known amounts only.",.8,.8,.8) end
    tip:AddDoubleLine("Known gross · all states",Money(t.gross))
    tip:AddDoubleLine("Known commission",Money(t.commission))
    tip:AddDoubleLine("Known returned deposits",Money(t.refund))
    if t.excluded>0 then tip:AddDoubleLine("Notices or possible overlaps excluded",tostring(t.excluded)) end
    if t.unassigned>0 then tip:AddDoubleLine("Sales without firm ID · totals only",tostring(t.unassigned)) end
    for _,field in ipairs(missingLabels) do
        local n=t.missing[field[1]]
        if n then tip:AddDoubleLine(field[2].." unavailable",tostring(n)) end
    end
    tip:Show()
end

local function Activity(f)
    local bar=f.accounts
    local panel=bar.summary
    if panel.activity and bar.log==E.transactions and bar.revision==E.historyRevision and bar.days==days then
        return panel.activity
    end
    local now=time()
    local t=E.AuctionActivity(E.transactions,now-days*86400,now)
    panel.activity,bar.log,bar.revision,bar.days=t,E.transactions,E.historyRevision,days
    for i,metric in ipairs(metrics) do
        local key=metric[2]
        local v,cell=t[key],panel.cells[i]
        if key=="flow" then cell:SetText(E.Signed(v,true))
        elseif key=="units" then cell:SetText(v and BreakUpLargeNumbers(v) or "—")
        else cell:SetText(Money(v)) end
        if not v or v==0 then cell:SetTextColor(.8,.8,.8)
        elseif key=="pending" then cell:SetTextColor(unpack(E.colors.gold))
        elseif key=="purchases" or key=="loss" or v<0 then cell:SetTextColor(.88,.58,.58)
        elseif key=="units" then cell:SetTextColor(1,1,1)
        else cell:SetTextColor(.57,.84,.63) end
    end
    local text=t.count==0 and "No recorded activity" or "Recorded activity"
    if t.partial or t.incomplete>0 or t.missing.units then
        text="Known subtotals · "..t.incomplete.." incomplete · "..t.excluded.." excluded"
    end
    panel.caption:SetText(text.." · Details")
    if tip:GetOwner()==panel then Details(panel) end
    return t
end

function E.SalesTip(tip,t)
    tip:AddLine("Recorded sales · "..E.PeriodLabel(days))
    tip:AddLine(t.variant and t.variant~="base" and "Variant "..t.variant or "Base item")
    tip:AddDoubleLine("Units sold · including pending",t.units and tostring(t.units) or "—")
    tip:AddDoubleLine("Known Net Sales",Money(t.net))
    tip:AddDoubleLine("Average · "..t.matched.." matched units",Money(t.average))
    if t.pendingUnits then tip:AddDoubleLine("Units awaiting payment",tostring(t.pendingUnits)) end
    tip:AddDoubleLine("Pending payouts · "..t.waiting.." sales",Money(t.pending))
    tip:AddDoubleLine("Payable / inferred collected",t.payable.." / "..t.collected)
    if t.unknown>0 then tip:AddDoubleLine("Unknown payment state",tostring(t.unknown)) end
    for i=1,5 do
        local field=missingLabels[i]
        if t.missing[field[1]] then tip:AddDoubleLine(field[2].." unavailable",tostring(t.missing[field[1]])) end
    end
end

function E.AccountRows(f,add)
    local t=Activity(f)
    local count=0
    if mode==5 then
        for key,group in pairs(t.items) do
            local item=add(group.id,key,group)
            if item then
                item.group,item.quantity,item.average,item.net=group,group.units,group.average,group.net
                if group.variant and group.variant~="base" then item.variant=group.variant end
                count=count+1
            end
        end
        f.note:SetText(count.." groups · "..t.unassigned.." sales without firm ID · Hover for coverage")
        f.empty:SetText("No matching sales with confirmed item IDs.")
        return
    end
    for _,a in ipairs(t.rows) do
        if mode==1 or mode==2 and a.kind=="Sold" or mode==3 and a.kind=="Bought"
            or mode==4 and (a.kind=="Cancelled" or a.kind=="Expired") then
            local item=add(a.id,a.uid,a)
            if item then
                item.transaction,item.at,item.held=a,a.at,t.held[a]
                if a.variant and a.variant~="base" then item.variant=a.variant end
                item.kind=a.kind=="Sold" and not a.paid and not a.collected
                    and (E.PaymentState(a)=="waiting" and "Pending" or "Unknown") or a.kind
                item.quantity=a.quantity
                item.value=Amount(a)
                count=count+1
            end
        end
    end
    f.note:SetText(count.." transactions · Amount shows payout, net if unavailable, cost or loss")
    f.empty:SetText("No matching transactions.")
end

function E.AccountControls(f,change)
    local bar=CreateFrame("Frame",nil,f.list)
    bar:SetAllPoints()
    bar.views,bar.periods={},{}
    local panel=CreateFrame("Frame",nil,bar)
    bar.summary=panel
    panel:SetPoint("TOPLEFT",20,-70)
    panel:SetSize(468,74)
    panel:EnableMouse(true)
    panel:SetScript("OnEnter",Details)
    panel:SetScript("OnLeave",E.HideTip)
    panel:SetScript("OnHide",function(self) if tip:GetOwner()==self then tip:Hide() end end)
    panel.cells={}
    for i,metric in ipairs(metrics) do
        local x,y=(i-1)%2*240,-3-math.floor((i-1)/2)*17
        local label=E.Text(panel,"GameFontNormalSmall",x,y,104)
        label:SetText(metric[1])
        local value=E.Text(panel,"GameFontHighlightSmall",x+104,y,124)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        panel.cells[i]=value
    end
    panel.caption=E.Text(panel,"GameFontDisableSmall",0,-55,468)
    for i,d in ipairs(E.periods) do
        bar.periods[i]=E.Button(bar,E.PeriodLabel(d),258+(i-1)*58,-44,56,function()
            days=d
            change()
        end,nil,false,true)
    end
    bar.transactions=E.Button(bar,"Transactions",20,-145,109,function() change(1) end,nil,false,true)
    bar.items=E.Button(bar,"By Item",131,-145,74,function() change(5) end,nil,false,true)
    bar.hint=E.Text(bar,"GameFontDisableSmall",219,-150,269)
    bar.hint:SetText("Sold includes units awaiting payment")
    local x=215
    local widths={44,56,91,76}
    for i,title in ipairs(views) do
        bar.views[i]=E.Button(bar,title,x,-145,widths[i],function() change(i) end,nil,false,true)
        x=x+widths[i]+2
    end
    function bar:Reset() panel.activity=nil end
    function bar:Activate(active)
        self:SetShown(active)
        if not active then return end
        self.transactions:SetEnabled(mode==5)
        self.items:SetEnabled(mode~=5)
        self.hint:SetShown(mode==5)
        for i,b in ipairs(self.periods) do b:SetEnabled(E.periods[i]~=days) end
        for i,b in ipairs(self.views) do
            b:SetShown(mode~=5)
            b:SetEnabled(i~=mode)
        end
        f.scroll:SetPoint("TOPLEFT",20,-191)
        f.scroll:SetPoint("BOTTOMLEFT",20,46)
    end
    return bar
end
