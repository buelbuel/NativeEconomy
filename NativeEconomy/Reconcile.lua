local _,ns=...
local E=ns.economy

-- Keep references to unsettled transactions, never a second saved ledger.
local sales,purchases={},{}
E.sales,E.purchases=sales,purchases
local function Track(a)
    local list=a.kind=="Bought" and purchases or sales
    list[#list+1]=a
end
local function Record(a,current)
    E.Identify(a)
    if not a.id and a.name then
        a.id=E.KnownID(a.name)
        a.resolved=a.id and true or nil
    end
    local log=E.transactions
    log[#log+1]=a
    E.LedgerChanged()
    if current then
        a.current=true
        Track(a)
    end
end

function E.PruneTransactions(now)
    local log=E.transactions
    E.PruneLedger(now)
    local kept=0
    local seen,buys={},{}
    wipe(sales)
    wipe(purchases)
    local type,cutoff=type,now-90*86400
    for i=1,#log do
        local a=log[i]
        if type(a)=="table" and type(a.at)=="number" and (a.settled or a.at)>=cutoff
            and ((type(a.id)=="number" and a.id>0) or (a.id==nil and type(a.name)=="string")) then
            E.Identify(a)
            -- A completed non-commodity buyout consumes a unique auction.
            -- Sale IDs can be shared by several partial fills.
            local b=a.kind=="Bought" and a.auctionID and buys[a.auctionID]
            if b and b.id==a.id and b.quantity==a.quantity and (not b.amount or not a.amount or b.amount==a.amount) then
                b.amount,b.invoiced=b.amount or a.amount,b.invoiced or a.invoiced
                b.invoice=b.invoice or a.invoice
            elseif not seen[a.uid] then
                seen[a.uid]=true
                if a.kind=="Bought" and a.auctionID then buys[a.auctionID]=a end
                kept=kept+1
                if i~=kept then log[kept]=a end
                if a.current then Track(a) end
            end
        end
    end
    if kept<#log then E.LedgerChanged() end
    for i=#log,kept+1,-1 do log[i]=nil end
end

-- Owned rows are a multiset. The same auction ID can have a remainder
-- plus several sold lots. Consume each prior occurrence at most once.
function E.AcceptSales(rows,now,mail)
    -- Once a row reaches delivery the owned list may drop it before the
    -- next inbox read. Keep its known balance, never a listing estimate.
    local kept=0
    for _,a in ipairs(sales) do
        if a.expires and a.expires<=now and a.amount and not a.invoiced
            and (not mail or mail.at<a.expires) and now<a.expires+30*86400 then
            kept=kept+1
            sales[kept]=a
        else
            a.current=nil
        end
    end
    for i=#sales,kept+1,-1 do sales[i]=nil end
    if #rows==0 then return end
    local buckets,temp={}
    for _,a in ipairs(rows) do
        local key=a.auctionID or -a.id
        if not buckets[key] then buckets[key]={} end
    end
    for i=#E.transactions,1,-1 do
        local a=E.transactions[i]
        if a.at<now-86400 then break end
        if a.kind=="Sold" then
            local bucket=a.id and buckets[a.auctionID or -a.id]
            if bucket then
                bucket[#bucket+1]=a
            elseif a.invoiced and not a.auctionID and (not a.paid or a.at>=now-3600) then
                temp=temp or {}
                temp[#temp+1]=a
            end
        end
    end
    -- Match known quantities and payouts first. An incomplete lot must
    -- not steal the exact match of a later row sharing its auction ID.
    local function Match(a,exact)
        local bucket=buckets[a.auctionID or -a.id]
        local choice
        for i,b in ipairs(bucket) do
            if b.id==a.id and (not b.quantity or not a.quantity or b.quantity==a.quantity)
                and (not b.amount or not a.amount or b.amount==a.amount) then
                local sameTime=not b.expires or not a.expires or math.abs(b.expires-a.expires)<=5
                local settled=b.paid and a.auctionID and a.expires and a.expires<=now
                if (sameTime or settled) and b.quantity==a.quantity and b.amount==a.amount then choice=i;break end
                if not exact and (sameTime or (a.auctionID and not b.paid and not b.current and not b.expires)) then choice=i end
            end
        end
        if choice then
            local match=bucket[choice]
            bucket[choice]=bucket[#bucket]
            bucket[#bucket]=nil
            return match
        end
    end
    for _,a in ipairs(rows) do
        if a.amount and a.quantity then a.match=Match(a,true) end
    end
    for _,a in ipairs(rows) do
        local match=a.match or Match(a,false)
        a.match=nil
        -- A temporary invoice can arrive before the first owned refresh.
        -- Require the net amount and quantity as well as a loaded name.
        if not match and temp and a.amount then
            local name=C_Item.GetItemNameByID(a.id)
            if not issecretvalue(name) and name then
                for i,b in ipairs(temp) do
                    if b.name==name and b.quantity==a.quantity and b.amount==a.amount and E.KnownID(name)==a.id then
                        match=table.remove(temp,i)
                        break
                    end
                end
            end
        end
        if not match then
            Record(a,true)
        elseif match.paid and not match.auctionID then
            match.id,match.auctionID,match.resolved,match.variant=a.id,a.auctionID,nil,a.variant
            E.LedgerChanged()
        elseif not match.paid and not match.current then
            match.id,match.auctionID,match.quantity=a.id,a.auctionID,a.quantity or match.quantity
            match.amount,match.expires=a.amount or match.amount,a.expires or match.expires
            match.ask,match.limit,match.notice=nil,nil,nil
            match.name,match.variant,match.resolved=a.name or match.name,a.variant or match.variant,nil
            E.LedgerChanged()
            match.current=true
            sales[#sales+1]=match
        end
    end
end

-- Notices carry an ID, never a returned stack size. Keep them out of
-- cashflow and holdings until the system letter physically arrives.
local function ReturnMatch(db,a)
    local match
    for id,r in pairs(db.returning or {}) do
        local p=E.Post(id)
        if p and p.id==a.id and r.id==a.id and r.kind==a.kind
            and math.abs(r.at-a.sent)<=60 and not p.returned
            and (not p.quantity or p.quantity-(p.sold or 0)>=a.quantity) then
            if match then return end
            match=id
        end
    end
    if not match and a.kind=="Expired" then
        -- A timed expiry can occur offline. Require the precise owned
        -- deadline and a unique remaining quantity as independent evidence.
        for id,p in pairs(E.Posts()) do
            if p.id==a.id and not p.returned and p.expires and math.abs(p.expires-a.sent)<=10
                and p.quantity and p.quantity-(p.sold or 0)==a.quantity then
                if match then return end
                match=id
            end
        end
    end
    return match
end

local function ConfirmReturn(db,a,id)
    local p=E.Post(id)
    if not p or p.id~=a.id or p.returned then return end
    a.auctionID,a.variant=id,p.variant
    p.returned,p.active,p.pending=a.quantity,0,nil
    if p.quantity==a.quantity and (p.sold or 0)==0 then a.lost=p.deposit end
    if db.returning then db.returning[id]=nil end
    if db.auctions then
        for i=#db.auctions.rows,1,-1 do
            if db.auctions.rows[i].auctionID==id then table.remove(db.auctions.rows,i) end
        end
    end
    E.LedgerChanged()
end

function E.AuctionNotice(db,kind,id)
    if not E.Number(id) or id==0 then
        db.ahIncomplete="Notice without auction ID"
        return true
    end
    local ah=db.auctions
    local post=E.Post(id)
    if not post then
        local info=C_AuctionHouse.GetAuctionInfoByID(id)
        local item=E.Table(info) and E.Table(info.itemKey) and info.itemKey.itemID
        if E.Number(item) and item>0 then
            E.RememberPost({id=item,auctionID=id,kind="Notice"})
            post=E.Post(id)
        end
    end
    db.ahIncomplete="Waiting for owned auction update"
    if not post or post.returned then return true end
    if kind=="sold" then
        for _,a in ipairs(sales) do if a.auctionID==id then return true end end
        Record({id=post.id,auctionID=id,kind="Sold",at=time(),notice=true,
            limit=post.active or post.quantity,ask=post.ask,variant=post.variant},true)
    else
        local label=kind=="expired" and "Expired" or "Cancelled"
        db.returning=db.returning or {}
        if db.returning[id] and not db.returning[id].superseded then return true end
        db.returning[id]={id=post.id,kind=label,at=time(),uncertain=true}
        post.pending=label
        local match
        for i=#E.transactions,1,-1 do
            local a=E.transactions[i]
            if a.at<time()-60 then break end
            if a.attachment and not a.auctionID and a.id==post.id and ReturnMatch(db,a)==id then
                if match then match=nil;break end
                match=a
            end
        end
        if match then
            ConfirmReturn(db,match,id)
        end
    end
    if not post.returned then post.active=nil end
    -- A cached row can now overlap pending mail. A complete owned
    -- snapshot will restore the actual remainder, including partial fills.
    if ah then
        for i=#ah.rows,1,-1 do
            if ah.rows[i].auctionID==id then table.remove(ah.rows,i) end
        end
    end
    return true
end

function E.ReconcileOwned(db,ah)
    local active,sold={},{}
    for _,a in ipairs(ah.rows) do
        local id=a.auctionID
        if id then active[id]=(active[id] or 0)+a.quantity end
    end
    for _,a in ipairs(E.transactions) do
        local id=a.auctionID
        if id and a.kind=="Sold" and a.quantity and not a.notice then
            sold[id]=(sold[id] or 0)+a.quantity
            a.ownedFill=true
        end
    end
    for id,p in pairs(E.Posts()) do
        local n=active[id] or 0
        p.sold=sold[id] or 0
        p.active=n
        if p.returned and n>0 then
            -- A lagging owned snapshot cannot resurrect returned goods.
            p.active=0
            ah.uncertain="Waiting for returned listing to disappear"
        end
        if p.active>0 and p.pending then
            p.pending=nil
            -- Retain the event time as a matching hint if the owned
            -- response was already in flight when cancellation arrived.
            if db.returning and db.returning[id] then db.returning[id].superseded=true end
        end
        if p.quantity then
            local left=p.quantity-p.sold-(p.returned or 0)
            if p.active>left then
                p.active=math.max(0,left)
                ah.uncertain="Conflicting auction quantities"
            end
            if left==0 then
                p.pending=nil
                if db.returning then db.returning[id]=nil end
            end
        end
    end
    for i=#ah.rows,1,-1 do
        local a=ah.rows[i]
        local p=E.Post(a.auctionID)
        if p and p.active==0 then table.remove(ah.rows,i)
        elseif p and active[a.auctionID]>p.active then
            local excess=active[a.auctionID]-p.active
            local drop=math.min(excess,a.quantity)
            active[a.auctionID]=active[a.auctionID]-drop
            a.quantity=a.quantity-drop
            if a.quantity==0 then table.remove(ah.rows,i) end
        end
    end
    for i=#E.transactions,1,-1 do
        local a=E.transactions[i]
        local p=E.Post(a.auctionID)
        if p and (a.kind=="Cancelled" or a.kind=="Expired") and not a.attachment
            and (p.active>0 or p.returned or p.quantity and p.sold+(a.quantity or 0)>p.quantity) then
            table.remove(E.transactions,i)
            E.LedgerChanged()
        end
    end
end

-- Quotes and bids are evidence of price only. Nothing is written until
-- the client confirms a purchase. The two success events can arrive in
-- either order, so consume each submitted purchase once.
local quote,buyout
function ns.initPurchases()
    local ah=C_AuctionHouse
    hooksecurefunc(ah,"StartCommoditiesPurchase",function(id,n)
        quote=nil
        if E.Enabled("wealth") and E.Number(id) and E.Number(n) then quote={id=id,n=n} end
    end)
    hooksecurefunc(ah,"ConfirmCommoditiesPurchase",function(id,n)
        if not E.Enabled("wealth") or not E.Number(id) or not E.Number(n) then quote=nil;return end
        if not quote or quote.id~=id or quote.n~=n then quote={id=id,n=n} end
        quote.confirmed=true
    end)
    hooksecurefunc(ah,"PlaceBid",function(key,amount)
        buyout=nil
        if not E.Enabled("wealth") or not E.Number(key) or not E.Number(amount) or amount==0 then return end
        local info=ah.GetAuctionInfoByID(key)
        if E.Table(info) and E.Table(info.itemKey) and E.Number(info.itemKey.itemID)
            and E.Number(info.buyoutAmount) and info.buyoutAmount==amount then
            buyout={id=info.itemKey.itemID,key=key,amount=amount,variant=E.Variant(info.itemKey)}
        end
    end)
end

function E.ClearPurchases()
    quote,buyout=nil,nil
end

function E.PurchaseEvent(event,id,n)
    local purchase
    if event=="COMMODITY_PRICE_UPDATED" then
        if quote and not quote.confirmed then quote.amount=E.Number(n) and n>0 and n or nil end
        return
    elseif event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE" then
        quote=nil
        return
    elseif event=="AUCTION_HOUSE_SHOW_ERROR" then
        buyout=nil
        return
    elseif event=="COMMODITY_PURCHASE_SUCCEEDED" then
        if not quote or not quote.confirmed then return end
        purchase,id,n=quote,quote.id,quote.n
    elseif event=="COMMODITY_PURCHASED" then
        if quote and quote.confirmed and E.Number(id) and E.Number(n) and quote.id==id and quote.n==n then
            purchase=quote
        end
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if not E.Number(id) or not buyout or buyout.key~=id then return end
        purchase,id,n=buyout,buyout.id,1
    elseif event=="ITEM_PURCHASED" then
        if buyout and E.Number(id) and buyout.id==id then purchase=buyout end
        n=1
    else return end
    if not E.Number(id) or id==0 or not E.Number(n) or n==0 then return end
    if purchase then
        if purchase.done then return end
        purchase.done=true
    end
    Record({kind="Bought",id=id,quantity=n,at=time(),auctionID=purchase and purchase.key,
        variant=purchase and purchase.variant,amount=purchase and purchase.amount},true)
    return true
end

-- Buyer letters carry the total paid, never pending cash. Count identical
-- receipts separately and enrich confirmed purchases instead of appending
-- a second transaction on delivery. A name alone cannot identify a purchase.
local function CheckBuys(previous,mail,receipts)
    local byID,used={},{}
    for _,a in ipairs(E.transactions) do
        if a.kind=="Bought" then byID[a.uid]=a end
    end
    mail.buyRefs={}
    for key,letters in pairs(receipts) do
        local before=previous and previous.purchases and previous.purchases[key] or 0
        local old=previous and previous.buyRefs and previous.buyRefs[key] or {}
        local refs={}
        mail.buyRefs[key]=refs
        table.sort(letters,function(a,b) return a.sent<b.sent end)
        for j,b in ipairs(letters) do
            local match=byID[old[j]]
            if match and (used[match] or b.id and match.id and b.id~=match.id) then match=nil end
            if not match then
                for i=#E.transactions,1,-1 do
                    local a=E.transactions[i]
                    if a.at<mail.at-31*86400 then break end
                    local existing=j<=before and a.invoiced and (not a.invoice or a.invoice==key)
                    local identity=b.id or E.KnownID(b.name)
                    if a.kind=="Bought" and not used[a] and (existing or not a.invoiced and a.at<=b.sent+10)
                        and (a.id and a.id==identity or not a.id and a.name==b.name and a.amount==b.amount)
                        and (not a.amount or a.amount==b.amount)
                        and (not a.quantity or not b.quantity or a.quantity==b.quantity or a.auctionID and a.amount==b.amount) then
                        match=a
                        break
                    end
                end
            end
            if not match then
                match={kind="Bought",id=b.id,name=b.name,at=mail.at}
                Record(match)
            end
            used[match],refs[j]=true,match.uid
            if match.invoice~=key or not match.amount or b.quantity and b.quantity~=match.quantity or b.id and b.id~=match.id
                or not b.attached and not match.collected then E.LedgerChanged() end
            if b.id then match.id,match.resolved=b.id,nil end
            match.amount,match.invoiced,match.invoice=b.amount,true,key
            match.quantity=b.quantity or match.quantity
            match.settled=match.at
            if not b.attached then match.collected=true end
            E.Identify(match)
        end
    end
end

-- Localized subject formats classify system returns only. Attachment IDs
-- and quantities, never text, establish what was actually returned.
local function Subject(subject,format)
    if type(format)~="string" or type(subject)~="string" then return false end
    local start,finish=format:find("%%[%d$]*s")
    return start and subject:sub(1,start-1)==format:sub(1,start-1)
        and (finish==#format or subject:sub(finish-#format)==format:sub(finish+1))
end

-- Only physical, still-attached stacks contribute to holdings. Collection
-- leaves holes in the attachment array and may leave the invoice intact.
local function Attached(i,count)
    local id,total,seen=nil,0,0
    for slot=1,ATTACHMENTS_MAX_RECEIVE do
        local name,item,_,n,_,_,currency=GetInboxItem(i,slot)
        if hasanysecretvalues(name,item,n,currency) then return end
        if not item and name and GetInboxItemLink then item=E.ItemID(GetInboxItemLink(i,slot)) end
        if item then
            if currency or not E.Number(item) or item==0 or not E.Number(n) or n==0 or (id and id~=item) then return end
            E.IndexName(item,name)
            id,total,seen=item,total+n,seen+1
            if seen==count then return id,total end
        end
    end
end

local function ReadInbox(previous)
    local loaded,total=GetInboxNumItems()
    if not E.Number(loaded) or not E.Number(total) or loaded~=total then return end
    local mail={at=time(),pending=0,returns={}}
    local invoices,attachmentsByItem,receipts={},{},{}
    local buyerLoading
    for i=1,loaded do
        local _,_,sender,subject,money,cod,days,attachments,_,returned,_,reply,_,_,link=GetInboxHeaderInfo(i)
        if hasanysecretvalues(sender,subject,money,cod,days,attachments,returned,reply)
            or not subject or not E.Number(money) or not E.Number(cod) then return end
        local kind,name,_,bid,buyout,deposit,cut,_,_,_,count=GetInboxInvoiceInfo(i)
        if hasanysecretvalues(kind,name,bid,buyout,deposit,cut,count) then return end
        if name=="" then name=nil end
        local temporary=kind=="seller_temp_invoice"
        local tracked=false
        if attachments and not E.Number(attachments) then return end
        if kind=="buyer" then
            local qty=E.Number(count) and count>0 and count or nil
            local id,stack
            if attachments and attachments>0 and cod==0 then
                id,stack=Attached(i,attachments)
                if id and (not qty or stack<=qty) and E.Number(days) then
                    mail.bought=mail.bought or {}
                    mail.bought[id]=(mail.bought[id] or 0)+stack
                    tracked=true
                else
                    mail.partial=true
                end
            end
            if not E.Number(bid) or bid==0 or not name or name=="" or (attachments and attachments>0 and not id) then
                buyerLoading=true
            else
                -- The attachment goes away on collection. Use only invoice
                -- fields for the persistent count of already seen letters.
                local key=table.concat({name,qty or 0,bid},"\031")
                local letters=receipts[key] or {}
                local age=E.Number(days) and math.max(0,30-days)*86400 or 0
                letters[#letters+1]={name=name,id=id,quantity=qty or stack,amount=bid,sent=mail.at-age}
                local receipt=letters[#letters]
                receipt.attached=stack
                if not issecretvalue(link) and type(link)=="string" then
                    local linked=E.ItemID(link)
                    if linked and not id then receipt.id=linked end
                end
                receipts[key]=letters
                mail.purchases=mail.purchases or {}
                mail.purchases[key]=#letters
            end
        elseif temporary or kind=="seller" then
            -- A collected seller letter can remain visible with zero money.
            if temporary or money>0 or (E.Number(bid) and bid>0) then
                if not name or name=="" then mail.partial=true end
                local amount=money
                if E.Number(bid) and bid>0 and E.Number(deposit) and E.Number(cut) and bid>=cut then
                    amount=bid+deposit-cut
                elseif temporary or money==0 then
                    amount=nil
                    mail.partial=true
                end
                local unknown=not E.Number(count) or count<1
                if unknown then count=1;mail.partial=true end
                -- Identical sales have multiplicity. During delivery a pending
                -- and a payable copy may overlap; only count the excess copies.
                local key=table.concat({name or "",count,amount or 0,bid or 0,buyout or 0},"\031")
                local sale=invoices[key]
                if not sale then
                    sale={name=name,count=count,unknown=unknown,bid=bid,buyout=buyout,amount=amount,temp=0,paid=0,collected=0}
                    invoices[key]=sale
                elseif unknown then
                    -- The compatibility key uses one as a sentinel. A mixed
                    -- bucket cannot prove which letter actually had one unit.
                    sale.unknown=true
                end
                -- Forever MailFrame shows the total bid, not buyout,
                -- plus refundable deposit minus consignment. A collected
                -- letter may already have zero money in the header.
                if E.Number(bid) and bid>0 then sale.bid=bid else sale.bid=nil end
                if E.Number(cut) then sale.cut=cut end
                if E.Number(deposit) then sale.deposit=deposit end
                if sale.bid and sale.cut and sale.bid>=sale.cut then
                    sale.netSale=sale.bid-sale.cut
                elseif not temporary and money>0 and sale.deposit and money>=sale.deposit then
                    sale.netSale=money-sale.deposit
                end
                -- AH letters expire after 30 days. Use age only to reject
                -- older evidence, never as the recorded time of sale.
                if E.Number(days) then
                    local sent=mail.at-math.max(0,30-days)*86400
                    if not temporary then sale.sent=math.max(sale.sent or sent,sent) end
                end
                if temporary then sale.temp=sale.temp+1
                else
                    sale.paid=sale.paid+1
                    if money>0 then sale.delivered=money end
                    if money==0 then sale.collected=sale.collected+1 end
                end
                tracked=true
            end
        elseif not kind and not reply and not returned and cod==0 then
            if Subject(subject,AUCTION_WON_MAIL_SUBJECT) then
                buyerLoading=true
                if attachments and attachments>0 then mail.partial=true end
            elseif Subject(subject,AUCTION_EXPIRED_MAIL_SUBJECT) or Subject(subject,AUCTION_REMOVED_MAIL_SUBJECT) then
                if attachments and attachments>0 then
                    if money~=0 or not E.Number(days) then return end
                    local id,n=Attached(i,attachments)
                    if not id then return end
                    local label=Subject(subject,AUCTION_EXPIRED_MAIL_SUBJECT) and "Expired" or "Cancelled"
                    attachmentsByItem[#attachmentsByItem+1]={id=id,quantity=n,kind=label,at=mail.at,
                        sent=mail.at-math.max(0,30-days)*86400}
                    attachmentsByItem[#attachmentsByItem].attachment=true
                    mail.returns[id]=(mail.returns[id] or 0)+n
                    tracked=true
                end
            elseif Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) or Subject(subject,AUCTION_SOLD_MAIL_SUBJECT) then
                -- Do not open mail or mark it read to force invoice loading.
                if money>0 or Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) then return end
            end
        end
        if tracked then
            if not E.Number(days) then return end
            mail.expires=math.min(mail.expires or math.huge,mail.at+math.ceil(days*86400))
        end
    end
    for key,sale in pairs(invoices) do
        if sale.temp>0 and sale.paid>0 then mail.partial=true end
        local before=previous and previous.units and previous.units[key] or 0
        local pending=previous and previous.temp and previous.temp[key] or 0
        local paid=before/sale.count-pending
        local oldOverlap=previous and previous.overlap and previous.overlap[key] or 0
        -- Two pending fills becoming one pending and one payable
        -- preserve both prior occurrences. Only excess copies can overlap.
        local excess=math.max(0,sale.temp+sale.paid-before/sale.count)
        local overlap=math.min(excess,sale.temp,sale.paid,oldOverlap+math.min(pending,math.max(0,sale.paid-paid)))
        if overlap>0 then mail.overlap=mail.overlap or {};mail.overlap[key]=overlap end
        local copies=sale.temp+sale.paid-overlap
        -- On first sight the two kinds of letter can describe the
        -- same payment. Keep the extra rows but flag the uncertain part.
        sale.uncertain=math.max(0,math.min(sale.temp,sale.paid,excess)-overlap)
        sale.units=sale.count*copies
        -- Without invoice IDs, identical payable and temporary letters
        -- may overlap. Preserve each receipt but value only the lower bound.
        local delayed=math.max(0,sale.temp-sale.paid)
        if copies>sale.paid then
            mail.temp=mail.temp or {}
            mail.temp[key]=copies-sale.paid
            mail.delayed=(mail.delayed or 0)+delayed*(sale.amount or 0)
        end
        mail.pending=mail.pending+(sale.amount or 0)*delayed+(sale.delivered or 0)*(sale.paid-sale.collected)
        mail.units=mail.units or {}
        mail.units[key]=sale.units
    end
    -- Keep counts through a transient invoice gap without delaying other
    -- confirmed purchases or making an old letter look new on the next read.
    if buyerLoading and previous and previous.purchases then
        mail.purchases=mail.purchases or {}
        for key,n in pairs(previous.purchases) do
            mail.purchases[key]=math.max(mail.purchases[key] or 0,n)
        end
    end
    return mail,invoices,loaded,attachmentsByItem,receipts
end

-- Only new invoice quantities can overlap a cached listing. Keep the
-- original rows; hold possible overlap by item until a full owned list.
local function Reserve(ah,units)
    for _,a in ipairs(ah.rows) do
        local n=units[a.id]
        if n and n>0 then
            ah.held=ah.held or {}
            ah.held[a.id]=(ah.held[a.id] or 0)+n
            units[a.id]=nil
        end
    end
end

-- Only reserve a possible overlap. A receipt without an auction ID
-- cannot delete or split a current listing.
local function PriceFits(a,sale)
    local price=a.ask or a.buyout or a.bid
    local bid=sale.bid
    if not price or not bid or bid<=0 or not (a.limit or a.quantity) then return false end
    return bid==price or bid==price*sale.count or (sale.buyout and sale.buyout>0 and price==sale.buyout)
        or bid*(a.limit or a.quantity)==price*sale.count
end

-- Mail exposes no transaction or auction ID. Preserve a list of ledger
-- IDs per invoice signature, consuming each ID at most once per snapshot.
local function CheckSales(db,invoices,mail)
    local ah,previous=db.auctions,db.mail
    local byID,byName,used,units={},{},{},{}
    for i=#E.transactions,1,-1 do
        local a=E.transactions[i]
        if a.at<mail.at-61*86400 then break end
        if a.kind=="Sold" then
            byID[a.uid]=a
            local name=a.name
            if not name and a.id then
                local cached=C_Item.GetItemNameByID(a.id)
                if not issecretvalue(cached) then name=cached end
            end
            if name then
                local list=byName[name] or {}
                byName[name]=list
                list[#list+1]=a
            end
        end
    end
    local function Find(sale,key,paid,existing)
        local match,rank,ambiguous
        for _,a in ipairs(byName[sale.name] or {}) do
            local score
            local same=a.amount and (a.amount==sale.amount or a.amount==sale.delivered)
            if not used[a] and (sale.unknown or not a.quantity or a.quantity==sale.count)
                and (not a.limit or a.limit>=sale.count) and (not a.gross or not sale.bid or a.gross==sale.bid) then
                if a.invoiced then
                    if a.invoice==key and not a.paid and paid then score=5
                    elseif a.invoice==key and not paid and not a.paid and a.at>=mail.at-3600 then score=4
                    elseif a.invoice==key and a.sent and sale.sent and math.abs(a.sent-sale.sent)<=2 and (not a.paid or paid) then score=4
                    -- Count can load between temporary and payable scans,
                    -- changing the key. Never steal a still-visible receipt.
                    elseif not a.paid and paid and not invoices[a.invoice] and a.gross and a.gross==sale.bid
                        and (same or not sale.unknown and a.quantity==sale.count) then score=4
                    elseif existing and not a.invoice and same and (not a.paid or paid) then score=3
                    elseif not a.paid and paid and not a.invoice and same and a.quantity==sale.count then score=3 end
                elseif not a.paid and (not sale.sent or sale.sent+10>=a.at or not paid) then
                    local due=a.expires and sale.sent and math.abs(a.expires-sale.sent)<=10
                    if same and (sale.unknown or not a.quantity or a.quantity==sale.count) then score=due and 4 or 3
                    elseif PriceFits(a,sale) or a.auctionID and E.Post(a.auctionID) and PriceFits(E.Post(a.auctionID),sale) then score=2
                    elseif due and a.quantity==sale.count then score=1 end
                end
            end
            if score and (not rank or score>rank) then match,rank,ambiguous=a,score,false
            elseif score and score==rank then
                if a.id~=match.id or a.variant~=match.variant or a.auctionID~=match.auctionID then ambiguous=true end
            end
        end
        if not ambiguous then return match end
    end
    mail.saleRefs={}
    for key,sale in pairs(invoices) do
        local old=previous and previous.saleRefs and previous.saleRefs[key] or {}
        local before=previous and previous.units and previous.units[key] or 0
        local refs={}
        mail.saleRefs[key]=refs
        for i=1,sale.units/sale.count do
            local paid=i<=sale.paid
            local a
            local collected=paid and i<=sale.collected or nil
            if paid then
                for _,uid in ipairs(old) do
                    local prior=byID[uid]
                    if prior and prior.paid and not used[prior] and (prior.collected or nil)==collected then
                        a=prior
                        break
                    end
                end
            end
            -- A collected payable copy can vanish while an identical
            -- pending copy remains. Prefer the same payment state.
            for _,uid in ipairs(old) do
                local prior=byID[uid]
                if not a and prior and not used[prior] and (not not prior.paid)==paid then a=prior;break end
            end
            if not a and paid then
                for _,uid in ipairs(old) do
                    local prior=byID[uid]
                    if prior and not used[prior] and not prior.paid then a=prior;break end
                end
            end
            if not a then a=Find(sale,key,paid,i*sale.count<=before) end
            if not a then
                a={kind="Sold",at=mail.at,name=sale.name or "Unknown item"}
                Record(a)
                if ah and not sale.unknown and (not sale.sent or sale.sent+2>=ah.at) then
                    local possible={}
                    for _,row in ipairs(ah.rows) do
                        if PriceFits(row,sale) and row.name==sale.name then possible[row.id]=true end
                    end
                    for id in pairs(possible) do units[id]=(units[id] or 0)+sale.count end
                end
            end
            if paid and not a.auctionID and sale.amount and ah and (not sale.sent or sale.sent+10>=ah.at) then
                mail.possibleOverlap=(mail.possibleOverlap or 0)+sale.amount
            end
            used[a],refs[i]=true,a.uid
            local uncertain=(i>sale.units/sale.count-sale.uncertain
                or a.paymentOverlap and not paid) or nil
            if a.paymentOverlap~=uncertain then
                a.paymentOverlap=uncertain
                E.LedgerChanged()
            end
            if not a.invoiced or a.invoice~=key or paid and not a.paid or collected and not a.collected
                or not sale.unknown and a.quantity~=sale.count
                or paid and not collected and sale.delivered and a.delivered~=sale.delivered
                or sale.netSale and a.netSale~=sale.netSale or sale.deposit and a.deposit~=sale.deposit
                or sale.cut and a.commission~=sale.cut then E.LedgerChanged() end
            a.invoice,a.invoiced=key,true
            a.name=a.name or sale.name
            if not sale.unknown then a.quantity=sale.count end
            a.gross,a.commission,a.deposit=sale.bid or a.gross,sale.cut or a.commission,sale.deposit or a.deposit
            a.netSale,a.amount=sale.netSale or a.netSale,sale.amount or a.amount
            if paid and not collected then a.delivered=sale.delivered or a.delivered end
            if paid and not a.sent and sale.sent then a.sent=sale.sent;E.LedgerChanged() end
            a.ask,a.limit,a.notice=nil,nil,nil
            if a.auctionID and a.quantity and not a.ownedFill then
                local post=E.Post(a.auctionID)
                if post then
                    post.sold=(post.sold or 0)+a.quantity
                    a.ownedFill=true
                end
            end
            if paid then
                a.settled=a.settled or (a.paid and a.at or mail.at)
                a.paid=true
                a.collected=a.collected or collected
            end
            if not a.id then
                a.id=E.KnownID(a.name)
                if a.id then a.resolved=true;E.LedgerChanged() end
            end
        end
    end
    if ah then Reserve(ah,units) end
end

function E.ReconcileInbox(db,opening)
    local mail,invoices,loaded,attachments,receipts=ReadInbox(db.mail)
    if not mail or (opening and loaded==0) then
        db.mailIncomplete=true
        return
    end
    local ah=db.auctions
    local units={}
    for id,n in pairs(mail.returns) do
        units[id]=n-(db.mail and db.mail.returns[id] or 0)
    end
    for _,a in ipairs(attachments) do
        local n=units[a.id]
        if n>=a.quantity then
            local id=ReturnMatch(db,a)
            if id then ConfirmReturn(db,a,id)
            elseif ah and a.sent+2>=ah.at then Reserve(ah,{[a.id]=a.quantity}) end
            Record(a)
            units[a.id]=n-a.quantity
        end
    end
    -- Retain unresolved notices across early inbox reads and reloads.
    for id,r in pairs(db.returning or {}) do
        if mail.at-r.at>30*86400 then
            db.returning[id]=nil
            local p=E.Post(id)
            if p then p.pending=nil end
        end
    end
    if db.returning and not next(db.returning) then db.returning=nil end
    for _,a in ipairs(purchases) do a.current=nil end
    wipe(purchases)
    if next(receipts) then CheckBuys(db.mail,mail,receipts) end
    if next(invoices) then CheckSales(db,invoices,mail) end
    E.Revisit()
    E.IndexHistory()
    for i=#sales,1,-1 do
        local a=sales[i]
        if a.paid or (a.invoiced and not mail.temp) or (a.expires and a.expires<=mail.at and not a.invoiced) then
            a.current=nil
            table.remove(sales,i)
        end
    end
    db.mail=mail
    db.mailIncomplete=nil
end
