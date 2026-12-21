local _,ns=...
local E=ns.economy

-- Session-only depth. Store the five lowest distinct unit prices and
-- quantities, plus total supply. Never infer a ladder from a browse minimum.
local books,opportunities,searches={},{},{}
function E.AddLevel(book,price,n)
    book.total=(book.total or 0)+n
    for i=1,9,2 do
        if book[i]==price then book[i+1]=book[i+1]+n;return end
        if not book[i] or price<book[i] then
            for j=9,i+2,-2 do book[j],book[j+1]=book[j-2],book[j-1] end
            book[i],book[i+1]=price,n
            return
        end
    end
end

local function Index(index,id,book)
    index[id]=nil
    if book and book[3] then
        local gain=E.SaleNet(book[3])-book[1]
        if gain>0 then
            book.gain=gain
            index[id]=book
        end
    end
end

function E.StageDepth(job,id)
    local book=job.depth[id]
    book.at,book.source=job.at,"AH scan"
    Index(job.gaps,id,book)
end

function E.ScanDepth(job)
    -- Processing a scan can span many frames. Retain newer searches,
    -- including empty searches that invalidated a previous ladder.
    books,opportunities=job.depth,job.gaps
    for id,search in pairs(searches) do
        if search.at>=job.at then
            books[id]=search.book
            Index(opportunities,id,search.book)
        else searches[id]=nil end
    end
end

function E.SearchDepth(id,book,at)
    local prior=books[id]
    if prior and prior.at>at or searches[id] and searches[id].at>at then return end
    searches[id]={book=book,at=at}
    if book then book.at,book.source=at,"AH search" end
    if not prior and not book then return end
    books[id]=book
    Index(opportunities,id,book)
    local batch=ns.queueViews()
    batch.items[id]=batch.items[id] or false
    if prior and prior.gain or book and book.gain then batch.market=true end
end

function E.Depth(id)
    local book=books[id]
    if not book then return end
    local price,stamp,source=E.PriceInfo(id)
    if book.at==stamp and book.source==source and price==book[1] then return book end
    books[id],opportunities[id]=nil,nil
    if searches[id] then searches[id].book=nil end
end

function E.Opportunities()
    return opportunities
end

-- Replay the existing ledger in first-confirmed order. Allocate whole
-- copper by cumulative quantity, so splitting a purchase loses no copper.
function E.Realized(now)
    local queues,report={},{}
    for _,a in ipairs(E.transactions) do
        if a.at>=now-90*86400 and a.at<=now and a.id and (a.kind=="Bought" or a.kind=="Sold") then
            local q=queues[a.id] or {first=1,last=0}
            queues[a.id]=q
            local n=a.quantity
            if not E.Number(n) or n<1 or n%1~=0 then
                -- An unknown lot size breaks the inventory chain.
                queues[a.id]=nil
            elseif a.kind=="Bought" then
                q.last=q.last+1
                q[q.last]={n=n,used=0,amount=a.amount}
            else
                local left,cost,known=n,0,true
                while left>0 and q.first<=q.last do
                    local lot=q[q.first]
                    local take=math.min(left,lot.n-lot.used)
                    if E.Number(lot.amount) and lot.amount>0 then
                        cost=cost+math.floor(lot.amount*(lot.used+take)/lot.n)-math.floor(lot.amount*lot.used/lot.n)
                    else known=false end
                    left,lot.used=left-take,lot.used+take
                    if lot.used==lot.n then q[q.first]=nil;q.first=q.first+1 end
                end
                -- Pending sales reserve stock but cannot realize a gain.
                if left==0 and known and a.paid and E.Number(a.netSale) then
                    report[a]={cost=cost,net=a.netSale,profit=a.netSale-cost}
                end
            end
        end
    end
    return report
end
