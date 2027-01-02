local _,ns=...
local E=ns.economy

-- Copper sums stay integral. A missing field only affects its own metric.
local function Summary()
    return {missing={},count=0,incomplete=0,matched=0,matchedNet=0,
        payable=0,collected=0,waiting=0,unknown=0,unassigned=0,excluded=0}
end

local function Add(t,key,value)
    if E.Number(value) then
        t[key]=(t[key] or 0)+value
    else
        t.missing[key]=(t.missing[key] or 0)+1
        return true
    end
end

function E.PaymentState(a)
    if a.collected then return "collected" end
    if a.paid then return "payable" end
    if a.invoiced or a.ownedFill or a.expires then return "waiting" end
    return "unknown"
end

local function Sale(t,a)
    local state=E.PaymentState(a)
    t[state]=t[state]+1
    local qty=E.Number(a.quantity) and a.quantity>0 and a.quantity or nil
    local missingQty=Add(t,"units",qty)
    Add(t,"gross",a.gross)
    Add(t,"commission",a.commission)
    Add(t,"refund",a.deposit)
    local missing
    if state=="waiting" then
        missing=Add(t,"pending",a.amount)
        Add(t,"pendingUnits",qty)
    elseif state=="unknown" then
        missing=true
    else
        missing=Add(t,"net",a.netSale)
        if qty and not missing then
            t.matched=t.matched+qty
            t.matchedNet=t.matchedNet+a.netSale
        end
    end
    if missing or missingQty then t.incomplete=t.incomplete+1 end
end

local function Finish(t)
    if t.matched>0 then t.average=math.floor(t.matchedNet/t.matched+.5) end
    if t.net or t.purchases or t.loss then
        t.flow=(t.net or 0)-(t.purchases or 0)-(t.loss or 0)
    end
    t.partial=t.missing.net or t.missing.purchases or t.missing.loss or t.unknown>0 or t.excluded>0
end

-- A loose invoice may also describe an unmatched event. Index both names
-- and IDs without comparing every pair. Prefer invoice evidence, never
-- collapse equal occurrences within a source or deduplicate by auction ID.
-- Keep a sorted date list per compatible signature. Use invoice age
-- only to reject impossible matches, never for period membership.
local function Index(index,a,write)
    local qty=a.quantity or 0
    local amount=a.amount or -1
    local function Check(identity,n,cost)
        local key=type(identity)..identity.."\031"..n.."\031"..cost
        local dates=index[key]
        if write then
            if not dates then dates={};index[key]=dates end
            dates[#dates+1]=a.sent or a.at
        elseif dates then
            local low,high=1,#dates
            local earliest=a.at-(a.kind=="Sold" and 3600 or 10)
            while low<=high do
                local mid=math.floor((low+high)/2)
                if dates[mid]<earliest then low=mid+1 else high=mid-1 end
            end
            return dates[low] and dates[low]<=a.at+31*86400
        end
    end
    local function Match(id)
        if not id then return end
        -- A missing field is compatible with every value. Distinguish
        -- the wildcard index from the unknown field on a specific row.
        local n=not write and not a.quantity and "*" or qty
        local cost=not write and not a.amount and "*" or amount
        if write then
            Check(id,n,cost)
            Check(id,n,"*")
            Check(id,"*",cost)
            Check(id,"*","*")
        else
            return Check(id,n,cost) or Check(id,n,-1) or Check(id,0,cost) or Check(id,0,-1)
        end
    end
    return Match(a.id) or Match(a.name)
end

function E.AuctionActivity(log,first,last)
    local t=Summary()
    t.items,t.rows,t.held={},{},{}
    local seen,loose={},{Sold={},Bought={}}
    for _,a in ipairs(log) do
        local kind=a.kind
        if a.at<=last and (loose[kind] or (kind=="Cancelled" or kind=="Expired") and a.attachment)
            and not seen[a.uid or a] then
            seen[a.uid or a]=true
            if loose[kind] and a.invoiced and not a.auctionID and a.at>=first-3600 then
                Index(loose[kind],a,true)
            end
            if a.at>=first then t.rows[#t.rows+1]=a end
        end
    end
    for _,index in pairs(loose) do
        for _,dates in pairs(index) do
            if #dates>1 then table.sort(dates) end
        end
    end
    for _,a in ipairs(t.rows) do
        t.count=t.count+1
        local kind=a.kind
        if a.notice or a.paymentOverlap or loose[kind] and not a.invoiced and Index(loose[kind],a) then
            t.held[a]=true
            t.excluded=t.excluded+1
        elseif kind=="Sold" then
            Sale(t,a)
            if E.Number(a.id) and a.id>0 and not a.resolved then
                local key=a.id.."/"..(a.variant or "base")
                local item=t.items[key]
                if not item then
                    item=Summary()
                    item.id,item.variant,item.name=a.id,a.variant,a.name
                    t.items[key]=item
                end
                item.count=item.count+1
                Sale(item,a)
            else
                t.unassigned=t.unassigned+1
            end
        elseif kind=="Bought" then
            if Add(t,"purchases",a.amount) then t.incomplete=t.incomplete+1 end
        elseif Add(t,"loss",a.lost) then
            t.incomplete=t.incomplete+1
        end
    end
    Finish(t)
    for _,item in pairs(t.items) do Finish(item) end
    return t
end
