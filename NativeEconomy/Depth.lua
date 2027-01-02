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
local lifetime=3600
local timer,deadline
local function Schedule(at)
    if not at or deadline and deadline<=at+lifetime then return end
    if timer then timer:Cancel() end
    deadline=at+lifetime
    timer=C_Timer.NewTimer(math.max(0,deadline-time()),function()
        timer,deadline=nil,nil
        E.LoadDepth(E.LocalScans(),time())
        ns.queueViews().detail=true
    end)
end
function E.LoadDepth(db,now)
    if timer then timer:Cancel();timer,deadline=nil,nil end
    books,overrides={},{}
    if not db then return end
    if E.Number(db.depthAt) and now>=db.depthAt and now-db.depthAt<lifetime then
        books=db.depth or {}
    else
        db.depth,db.depthAt=nil,nil
    end
    overrides=db.details or {}
    db.details=overrides
    local earliest=db.depthAt
    for id,b in pairs(overrides) do
        if not E.Table(b) or not E.Number(b.at) or b.at>now or now-b.at>=lifetime or db.depthAt and b.at<db.depthAt then
            overrides[id]=nil
        elseif not earliest or b.at<earliest then earliest=b.at end
    end
    Schedule(earliest)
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
    Schedule(at)
    local batch=ns.queueViews()
    batch.items[id]=batch.items[id] or false
end
function E.Depth(id,token)
    local b=overrides[id] or books[id]
    if not b or not b[1] then return end
    if token then
        if token=="base" then token=id..":0:0:0" end
        local key=b.token or (b.suffix and not b.mixed and id..":0:"..b.suffix..":0")
        if key~=token and not (b.commodity and token==id..":0:0:0") then return end
    end
    local at=b.at or E.LocalScans().depthAt
    if at and at<=time() and time()-at<lifetime then return b,at,b.at and "AH search" or "AH scan" end
end

function E.DepthCount()
    local n=0
    for id in pairs(books) do if E.Depth(id) then n=n+1 end end
    for id in pairs(overrides) do if not books[id] and E.Depth(id) then n=n+1 end end
    return n
end
