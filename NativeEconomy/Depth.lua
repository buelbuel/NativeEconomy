local _,ns=...
local E=ns.economy
-- Five distinct asks. Only price and observed quantity are displayed.
function E.AddLevel(b,price,n)
    b.total=(b.total or 0)+n
    b.rows=(b.rows or 0)+1
    for i=1,17,4 do
        if not b[i] or price<b[i] then
            for j=17,i+4,-4 do b[j],b[j+1]=b[j-4],b[j-3] end
            b[i],b[i+1]=price,n
            return
        elseif b[i]==price then
            b[i+1]=b[i+1]+n
            return
        end
    end
end

local books,overrides={},{}
function E.LoadDepth(db,now)
    books,overrides={},{}
    if not db then return end
    if db.depthAt and now>=db.depthAt and now-db.depthAt<E.localLifetime then
        books=db.depth or {}
    else
        db.depth,db.depthAt=nil,nil
    end
    overrides=db.details or {}
    db.details=overrides
    for id,b in pairs(overrides) do
        if b.at>now or now-b.at>=E.localLifetime or db.depthAt and b.at<db.depthAt then
            overrides[id]=nil
        end
    end
end
function E.ScanDepth(j,db)
    db.depth,db.depthAt=j.depth,j.at
    -- A complete item search may have finished while replication ran.
    for id,b in pairs(db.details or {}) do
        if b.at>=j.at and j.depth[id] then
            j.depth[id]=nil
        end
    end
end
function E.SearchDepth(id,b,at)
    local db=E.LocalScans()
    if not db or db.depthAt and db.depthAt>at then return end
    db.details=overrides
    books[id]=nil
    b.at=at
    overrides[id]=b
    E.ScheduleDepth(at)
    local batch=ns.queueViews()
    batch.items[id]=batch.items[id] or false
end
function E.ExpireDepth(now)
    local nextAt
    for id,b in pairs(overrides) do
        if now-b.at>=E.localLifetime then
            overrides[id]=nil
            local items=ns.queueViews().items
            items[id]=items[id] or false
        elseif not nextAt or b.at<nextAt then nextAt=b.at end
    end
    return nextAt
end
function E.Depth(id)
    local b=overrides[id] or books[id]
    if not b or not b[1] then return end
    local at=b.at or E.LocalScans().depthAt
    if at and at<=time() and time()-at<E.localLifetime then return b,at,b.at and "AH search" or "AH scan" end
end
