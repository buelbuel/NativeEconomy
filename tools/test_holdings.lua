-- Lua 5.1, from the repository root. No game files or network required.
local now,cash,queue=1800010000,1000,{}
function time() return now end
date=os.date
function GetMoney() return cash end
function wipe(t) for k in pairs(t) do t[k]=nil end end
function issecretvalue() return false end
issecrettable=issecretvalue
hasanysecretvalues=issecretvalue
InCombatLockdown=issecretvalue
local deadline
C_Timer={
    After=function(_,f) queue[#queue+1]=f end,
    NewTimer=function(delay,f)
        deadline={at=now+delay,fire=f,Cancel=function(self) self.off=true end}
        return deadline
    end
}
local function flush()
    while #queue>0 do table.remove(queue,1)() end
end
ATTACHMENTS_MAX_RECEIVE=12
NUM_TOTAL_BAG_FRAMES=4
Enum={BankType={Character=0},AuctionStatus={Active=0,Sold=1},
    AuctionHouseNotification={AuctionWon=2,AuctionSold=4,AuctionExpired=5,AuctionRemoved=1}}
local items={[0]={},[6]={{itemID=90,stackCount=8,isBound=true}},[7]={}}
local slots=2
C_Bank={CanViewBank=function() return true end,ShouldUsePlayerBagsInBank=function() return false end,
    FetchNumPurchasedBankTabs=function() return 2 end,
    FetchPurchasedBankTabData=function() return {{ID=6},{ID=7}} end}
C_Container={GetContainerNumSlots=function(b) return b==6 and slots or 2 end,
    GetContainerItemInfo=function(b,i) return items[b] and items[b][i] end}
C_Item={GetItemNameByID=function(id) return "Item "..id end}
function C_Item.GetItemCount(id,bank)
    assert(not bank)
    local count=0
    for _,v in ipairs(items[0]) do if v.itemID==id then count=count+v.stackCount end end
    return count
end
local rows,full={},true
C_AuctionHouse={GetNumOwnedAuctions=function() return #rows end,GetOwnedAuctionInfo=function(i) return rows[i] end,HasFullOwnedAuctionResults=function() return full end}
local inbox,total={}
function GetInboxNumItems() return #inbox,total or #inbox end
function GetInboxHeaderInfo(i)
    local m=inbox[i]
    return nil,nil,"Auction House",m.subject or "Sale",m.money or 0,0,m.days or 30,m.attachments or m.id and 1,nil,false,false,m.reply or false
end
function GetInboxInvoiceInfo(i)
    local m=inbox[i]
    if m.kind then return m.kind,m.name,nil,m.price,m.price,5,10,0,0,0,m.n end
end
function GetInboxItem(i,slot)
    local m=inbox[i]
    if m.stacks then
        local n=m.stacks[slot]
        if n then return "Item",m.id,nil,n end
    elseif slot==1 then return "Item",m.id,nil,m.stack or m.n end
end
AUCTION_EXPIRED_MAIL_SUBJECT="Auction expired: %s"
AUCTION_REMOVED_MAIL_SUBJECT="Auction cancelled: %s"
local function listing(auctionID,id,quantity,price)
    return {auctionID=auctionID,itemKey={itemID=id},status=0,quantity=quantity,buyoutAmount=price,timeLeftSeconds=3000}
end
local function invoice(n,price,temp)
    return {kind=temp and "seller_temp_invoice" or "seller",name="Item 1",price=price,n=n,money=not temp and price-5 or 0}
end
local function attachment(id,n,cancel) return {subject=(cancel and "Auction cancelled: Item " or "Auction expired: Item ")..id,id=id,n=n} end
local ns,db,event
local function login()
    deadline=nil
    ns={holdingsChanged=function() end}
    for _,file in ipairs({"Core","Reconcile","Wealth"}) do assert(loadfile("NativeEconomy/"..file..".lua"))("",ns) end
    ns.economy.Market=function() return "m" end
    ns.economy.Price=function() return 100 end
    ns.economy.HasPrices=function() return true end
    event=ns.wealthEvent
    event("PLAYER_LOGIN")
    db=NativeEconomyCharacterDB.markets.m.holdings
    flush()
end
local function expect(net,msg,partial)
    flush()
    local history=NativeEconomyCharacterDB.markets.m.history
    local t=history[#history]
    assert(t.net==net,msg.." expected "..net..", got "..tostring(t.net).." ("..t.reason..")")
    if partial~=nil then assert(partial==t.partial,msg.." partial: "..tostring(t.partial).." "..t.reason) end
end
local function ah(...)
    rows={...}
    event("AUCTION_HOUSE_SHOW");event("OWNED_AUCTIONS_UPDATED");event("AUCTION_HOUSE_CLOSED")
    flush()
end
local function mail(...)
    inbox={...}
    event("MAIL_SHOW");event("MAIL_INBOX_UPDATE");event("MAIL_INBOX_UPDATE")
    flush()
    event("MAIL_CLOSED")
end
local function reset()
    cash=1000;inbox={};items[0]={}
    NativeEconomyCharacterDB={}
    login()
    event("BANKFRAME_OPENED");event("BANKFRAME_CLOSED")
    mail()
    flush()
end

reset()
assert(ns.economy.BankQuantity(db.bank,90)==8 and not db.bank.items[90])
assert(ns.economy.OwnedQuantity(90)==8)
slots=0;event("BANKFRAME_OPENED");flush();event("BANKFRAME_CLOSED")
assert(db.bankIncomplete and db.bank.bound[90]==8)
slots=2
reset()
ah(listing(11,1,20,400),listing(12,1,260,5200))
expect(29000,"two stacks",false)
for i=1,2 do event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,11) end
expect(27000,"duplicate sale notices, no guessed cash",true)
mail(invoice(20,400,true));expect(27395,"pending seller invoice",false)
mail(invoice(20,400,true),invoice(20,400));expect(27395,"pending and payable overlap",true)
mail(invoice(20,400));expect(27395,"payable",false)
login();expect(27395,"reload with uncollected proceeds")
cash=1395;event("PLAYER_MONEY");mail();expect(27395,"collected payment")
login();expect(27395,"reload after collection")
reset()
ah(listing(22,1,20,400))
mail(invoice(5,100));expect(2595,"offline partial sale",true)
mail(invoice(5,100));expect(2595,"repeat inbox",true)
assert(db.auctions.rows[1].quantity==20)
login();expect(2595,"partial reload",true)
assert(ns.economy.OwnedQuantity(1)==15)
ah(listing(22,1,15,300));expect(2595,"full refresh",false)
mail(invoice(5,100));expect(2595,"old invoice cannot shrink refreshed stack",false)
full=false;ah();expect(2595,"incomplete AH result",true);full=true
cash=1095;event("PLAYER_MONEY");mail();expect(2595,"partial sale collected")
mail(invoice(5,100));expect(2190,"second partial sale",true)
reset()
ah(listing(1,1,2,200),listing(2,2,3,300))
event("AUCTION_CANCELED",1);event("AUCTION_CANCELED",1)
event("AUCTION_HOUSE_AUCTIONS_EXPIRED",2);event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",5,2)
expect(1500,"duplicate cancel and expiry, returns in transit")
login();expect(1500,"returns in transit reload")
mail(attachment(1,2,true),attachment(2,3));expect(1500,"mail replaces returns")
items[0][1]={itemID=1,stackCount=2,isBound=false}
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED");mail(attachment(2,3))
expect(1500,"returned stack collected")
login();expect(1500,"return reload")
total=10;mail();expect(1200,"partial inbox holds old mail out of value",true);total=nil
assert(db.mail.returns[2]==3)
mail(attachment(2,3));expect(1500,"verified inbox again")
reset()
ah(listing(1,1,5,100))
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,nil)
expect(1500,"no ID",true)
assert(#db.auctions.rows==1)
mail(invoice(5,100));expect(1095,"sale while offline",true)
assert(#db.auctions.rows==1)
assert(ns.economy.OwnedQuantity(1)==0)
reset()
ah(listing(1,1,5,100))
mail(attachment(1,5));expect(1500,"offline return")
local spoof=attachment(1,8);spoof.reply=true
mail(spoof);expect(1000,"ordinary mail excluded")
reset()
ah()
mail(invoice(1,100),invoice(1,100));expect(1190,"two identical separate payments")
reset()
ah(listing(44,1,3,150))
mail(attachment(1,3))
event("AUCTION_HOUSE_AUCTIONS_EXPIRED",44)
expect(1300,"notice arrives after the matching return mail",true)
reset()
ah(listing(55,1,3,150))
assert(deadline.at==now+3000)
now=deadline.at
deadline.fire()
expect(1000,"time elapsed without confirmed return",true)
event("AUCTION_HOUSE_AUCTIONS_EXPIRED",55)
expect(1300,"confirmed expiry after deadline")
mail(attachment(1,3))
inbox={}
items[0][1]={itemID=1,stackCount=3,isBound=false}
event("MAIL_SHOW");event("MAIL_SUCCESS",1)
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
event("MAIL_INBOX_UPDATE");event("PLAYER_LOGOUT")
login()
expect(1300,"reload during collection")
reset()
ah(listing(66,1,4,200),listing(67,1,4,200))
mail(invoice(4,200))
expect(1595,"identical stacks, one verified invoice",true)
assert(#db.auctions.rows==2 and #ns.economy.sales==0)
cash=1195
inbox={}
event("MAIL_SHOW");event("MAIL_SUCCESS");event("PLAYER_MONEY");event("MAIL_INBOX_UPDATE")
expect(1595,"money moved to liquid gold",true)
reset()
ah(listing(77,1,4,500))
mail(invoice(4,200))
assert(not db.auctions.held and #db.auctions.rows==1,"name alone is not a match")
reset()
ah()
mail(invoice(3,150))
event("MAIL_SHOW");event("MAIL_INBOX_UPDATE");event("MAIL_CLOSED")
expect(1000,"closed before inbox could be verified",true)
mail(invoice(3,150));expect(1145,"reopened with verified proceeds")
-- One total for the inspector, independent of how many copies can be sold.
reset()
items[0][1]={itemID=90,stackCount=1,isBound=false}
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
ah(listing(81,90,3,200),listing(82,90,2,100))
event("AUCTION_CANCELED",82)
mail(attachment(90,2,true))
local owned,bag,bank,active,returned=ns.economy.OwnedQuantity(90)
assert(owned==14 and bag==1 and bank==8 and active==3 and returned==2)
items[0][1].stackCount=3
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
mail()
assert(ns.economy.OwnedQuantity(90)==14)
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,81)
expect(1300,"sold and bound items out of net worth",true)
assert(ns.economy.OwnedQuantity(90)==11)
login()
assert(ns.economy.OwnedQuantity(90)==11)

-- An unrelated Wild Hog Shank payment cannot clear an incoming potion.
reset()
local potion,tea=listing(91,2,1,37),listing(92,3,260,197)
potion.status=1
ah(potion,tea)
local snapshot=db.auctions.at
now=now+120
mail(invoice(1,62))
expect(27094,"shank proceeds, incoming potion and active tea",false)
assert(not ns.economy.sales[1].invoiced)
assert(ns.economy.OwnedQuantity(2)==0 and ns.economy.OwnedQuantity(3)==260)
assert(db.mail.at>snapshot and db.auctions.at==snapshot)
assert(ns.economy.AuctionStatus():find("Proceeds 57",1,true))
ah(potion,tea)
cash=1057
event("PLAYER_MONEY");mail()
expect(27094,"shank collected once",false)
assert(db.mail.pending==0 and ns.economy.sales[1].auctionID==91)

-- Newly posted bags need one owned read, unless Blizzard beat us to it.
local queries,ready=0,true
C_AuctionHouse.IsThrottledMessageSystemReady=function() return ready end
C_AuctionHouse.QueryOwnedAuctions=function() queries=queries+1 end
event("AUCTION_HOUSE_SHOW")
for id=93,95 do
    event("AUCTION_HOUSE_AUCTION_CREATED",id)
    rows[#rows+1]=listing(id,4,1,6200)
end
deadline.fire()
assert(queries==1 and db.ahIncomplete)
event("OWNED_AUCTIONS_UPDATED");flush()
assert(not db.ahIncomplete and ns.economy.OwnedQuantity(4)==3)
event("AUCTION_HOUSE_CLOSED")
for id=93,95 do
    event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,id)
    event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,id)
    rows[id-90].status=1
end
expect(27094,"three identical sales with distinct IDs",true)
assert(#ns.economy.sales==4 and ns.economy.OwnedQuantity(4)==0)
event("AUCTION_HOUSE_SHOW")
event("AUCTION_HOUSE_AUCTION_CREATED",95)
local pending=deadline
event("OWNED_AUCTIONS_UPDATED");flush()
assert(pending.off and queries==1 and #ns.economy.sales==4 and #db.auctions.rows==1)
ready=false
event("AUCTION_HOUSE_AUCTION_CREATED",96)
deadline.fire()
assert(db.ahIncomplete and queries==1)
event("AUCTION_HOUSE_AUCTION_CREATED",97)
pending=deadline
event("AUCTION_HOUSE_CLOSED")
assert(pending.off)
reset()
local packs={}
for id=1,3 do
    local pack=listing(id,1,1,6200)
    pack.status=1
    packs[id]=pack
end
ah(unpack(packs))
-- Even an identical payment from an older sale is unrelated before delivery.
mail(invoice(1,6205))
expect(25800,"earlier payment plus three native incoming amounts",false)
for _,a in ipairs(ns.economy.sales) do assert(not a.invoiced) end
cash=7200;mail()
now=now+3001
mail(invoice(1,6205),invoice(1,6205),invoice(1,6205))
expect(25800,"three delivered payments exactly once",false)
assert(#ns.economy.sales==0 and #ns.economy.transactions==4)
login();expect(25800,"three delivered payments after reload",false)
cash=25800;mail()
expect(25800,"all three collected",false)

local function sold(key,id,n,amount,left)
    local a=listing(key,id,n,amount)
    a.status,a.timeLeftSeconds=1,left
    return a
end
local function transactions()
    return #ns.economy.transactions
end

-- Replicate the live 13 Silk Cloth listing. A notice cannot certify that
-- all 13 sold. Blizzard can reuse one ID for sold lots and the remainder.
reset()
ah(listing(101,1,13,25))
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,101)
assert(not ns.economy.sales[1].amount and not ns.economy.sales[1].quantity)
ah(sold(101,1,12,270,120),listing(101,1,1,25))
assert(ns.economy.OwnedQuantity(1)==1 and transactions()==1)
expect(1370,"active remainder and net incoming",false)
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,101)
assert(ns.economy.OwnedQuantity(1)==1)
ah(sold(101,1,12,270,120),sold(101,1,1,20,180))
expect(1290,"split sold stack",false)
assert(#db.auctions.rows==0 and transactions()==2)
login()
ah(sold(101,1,1,20,180),sold(101,1,12,270,120))
assert(transactions()==2 and ns.economy.sales[2].quantity==12)
now=now+120
mail(invoice(12,275))
assert(#ns.economy.sales==1 and transactions()==2)
expect(1290,"first part delivered",false)
cash=1270;mail()
expect(1290,"first part collected",false)
now=now+60;mail(invoice(1,25))
cash=1290;mail()
login()
assert(#ns.economy.sales==0 and transactions()==2)
expect(1290,"both collected",false)

-- A bad row, missing sale ID or old cancellation cannot veto the list.
reset()
ah(listing(5,1,13,300))
event("AUCTION_CANCELED",5)
ah({status=0},listing(5,1,1,50),sold(0,2,2,25,60),sold(0,2,2,25,60))
assert(not db.returning and #db.auctions.rows==1 and #ns.economy.sales==2)
assert(ns.economy.OwnedStatus():find("missing item ID",1,true))
expect(1150,"isolated bad row",true)
ah(listing(5,1,1,50),sold(0,2,2,25,60),sold(0,2,2,25,60))
expect(1150,"subsequent full list",false)
assert(transactions()==3)
full=false;ah()
assert(ns.economy.OwnedStatus():find("still loading",1,true))
assert(#db.auctions.rows==1)
full=true;ah()
assert(not db.ahIncomplete and #db.auctions.rows==0)
ah(sold(0,2,2,25,60),sold(0,2,2,25,60))
assert(#ns.economy.sales==2 and transactions()==3)

reset()
ah(listing(6,1,5,50))
local old=invoice(5,50);old.days=28
mail(old)
assert(not db.auctions.held and #ns.economy.transactions==1)
expect(1545,"older invoice cannot reserve a new stack",false)
event("AUCTION_CANCELED",6);event("AUCTION_CANCELED",6)
mail(old,attachment(1,5,true));mail(old,attachment(1,5,true))
assert(transactions()==2)
mail(old)
assert(not db.returning and ns.economy.OwnedQuantity(1)==0)
login()
assert(transactions()==2)
now=now+91*86400
login()
assert(transactions()==0)

reset()
ah(listing(7,1,3,200))
event("AUCTION_HOUSE_AUCTIONS_EXPIRED",7)
expect(1300,"uncollected expiry in transit")
mail()
expect(1000,"verified empty mailbox clears stale transit")
assert(transactions()==1 and ns.economy.transactions[1].kind=="Expired")
db.mail=nil
db.returning={[33]={id=1,quantity=99,kind="expired",at=now-4000}}
login()
expect(1000,"expired transit",true)
assert(NativeEconomyCharacterDB.markets.m.history[#NativeEconomyCharacterDB.markets.m.history].reason:find("Mailbox not checked",1,true))

reset()
ah(listing(8,1,4,50))
mail(invoice(4,50))
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,8)
assert(transactions()==1 and #ns.economy.sales==0)
expect(1045,"payment arrives before notice")
reset()
ah(listing(9,1,1,100))
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,9)
mail(invoice(1,100,true))
expect(1095,"notification and temporary invoice")
ah(sold(9,1,1,95,60))
expect(1095,"native amount also present in mail")
now=now+60
mail(invoice(1,100));cash=1095;mail()
login()
assert(transactions()==1 and #ns.economy.sales==0)
expect(1095,"temporary payment collected",false)

reset()
ah()
mail(invoice(3,105,true))
assert(transactions()==1 and not ns.economy.transactions[1].id)
ah(sold(10,1,3,100,60))
assert(transactions()==1 and ns.economy.sales[1].id==1)
expect(1100,"mail first, then native row",false)
ah(sold(10,1,3,100,60),sold(11,2,1,30,30))
expect(1130,"distinct payment alongside temporary invoice",false)
now=now+60
local collected=invoice(3,105)
collected.money=0
cash=1100
mail(collected);mail(collected)
expect(1100,"zero attachment after collecting seller invoice")
-- The complete inbox supersedes elapsed delivery rows, including unobserved collection.
assert(#ns.economy.transactions==2 and #ns.economy.sales==0)
ah()
assert(transactions()==2)
reset()
ah()
C_AuctionHouse.GetAuctionInfoByID=function(id)
    assert(id==76)
    return {itemKey={itemID=2},buyoutAmount=100000}
end
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,76)
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,76)
expect(1000,"uncached sale with ID lookup and no guessed proceeds",true)
assert(transactions()==1 and not ns.economy.sales[1].amount)
ah(sold(76,2,1,15,120))
expect(1015,"verified incoming replaces notice",false)
assert(transactions()==1)
queries=0;ready=false
event("AUCTION_HOUSE_SHOW")
event("AUCTION_HOUSE_AUCTION_CREATED",77)
deadline.fire()
assert(queries==0)
ready=true
event("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
event("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(queries==1)
rows={listing(77,2,2,500)}
event("OWNED_AUCTIONS_UPDATED")
event("AUCTION_HOUSE_CLOSED")
expect(1200,"owned results replace missing post",false)
assert(ns.economy.OwnedQuantity(2)==2)
reset()
ah(sold(100,1,1,95,10))
now=now+11
deadline.fire()
expect(1095,"delivery is not collection",true)
mail(invoice(1,100))
expect(1095,"one verified attached payment",false)
cash=1095;mail()
expect(1095,"payment moved into cash",false)
login()
assert(transactions()==1 and #ns.economy.sales==0)
reset()
ah(sold(101,1,nil,100,30),listing(102,2,1,75))
assert(#ns.economy.sales==1 and not ns.economy.sales[1].quantity)
assert(ns.economy.OwnedStatus():find("Incomplete sale details",1,true))
expect(1200,"missing quantity isolated",true)
ah(sold(101,1,2,100,30),listing(102,2,1,75))
assert(transactions()==1 and ns.economy.transactions[1].quantity==2)
expect(1200,"corrected sale updated in place",false)
local data=NativeEconomyCharacterDB.markets.m
assert(data.history and data.transactions and data.holdings.auctions)
assert(not data.holdings.auctions.sold)

-- Confirmed purchases only. Exercise both orders of the native success
-- events, repeated purchases, failed offers and mailbox reconciliation.
reset()
local hooks={}
function hooksecurefunc(_,name,f) hooks[name]=f end
C_AuctionHouse.GetAuctionInfoByID=function(key)
    if key==600 then return {itemKey={itemID=5},buyoutAmount=123} end
end
ns.initPurchases()
local function receipt(id,n,price,attached)
    return {kind="buyer",name="Item "..id,id=attached and id or nil,n=n,price=price}
end
hooks.PlaceBid(600,50)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",600)
assert(transactions()==0)
hooks.PlaceBid(600,123)
event("AUCTION_HOUSE_SHOW_ERROR",1)
assert(transactions()==0)
hooks.PlaceBid(600,123)
event("ITEM_PURCHASED",5)
event("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",2,600)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",600)
assert(transactions()==1 and ns.economy.transactions[1].amount==123)
mail(receipt(5,1,123,true));mail(receipt(5,1,123,false));mail()
assert(transactions()==1 and ns.economy.transactions[1].invoiced)
assert(db.mail.pending==0 and not next(db.mail.returns))
event("ITEM_PURCHASED",6)
assert(not ns.economy.transactions[2].amount)
mail(receipt(6,1,257,true))
assert(transactions()==2 and ns.economy.transactions[2].amount==257)
mail()
local function order()
    hooks.StartCommoditiesPurchase(7,12)
    event("COMMODITY_PRICE_UPDATED",10,nil,117)
    hooks.ConfirmCommoditiesPurchase(7,12)
end
order();event("COMMODITY_PURCHASE_FAILED")
assert(transactions()==2)
order();event("COMMODITY_PURCHASE_SUCCEEDED");event("COMMODITY_PURCHASED",7,nil,12)
assert(transactions()==3 and ns.economy.transactions[3].amount==117)
order();event("COMMODITY_PURCHASED",7,nil,12);event("COMMODITY_PURCHASE_SUCCEEDED")
assert(transactions()==4)
cash=766
event("PLAYER_MONEY")
expect(3166,"two confirmed purchases before first mail read")
login()
expect(3166,"reload with confirmed purchases in transit")
mail(receipt(7,12,117,true),receipt(7,12,117,true))
expect(3166,"invoices replace orders once")
cash=1000
login()
mail(receipt(7,12,117,true),receipt(7,12,117,true))
assert(transactions()==4)
mail(receipt(7,12,117,true))
mail()
mail(receipt(8,3,200,true))
assert(transactions()==5 and ns.economy.transactions[5].kind=="Bought")
assert(ns.economy.transactions[5].amount==200 and ns.economy.transactions[5].quantity==3)
mail()
event("ITEM_PURCHASED",9)
local missingCount=receipt(9,nil,270,true)
missingCount.stack=1
mail(missingCount)
mail(receipt(9,nil,270,false))
assert(transactions()==6 and ns.economy.transactions[6].amount==270)
mail()
hooks.PlaceBid(600,123)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",600)
event("ITEM_PURCHASED",5)
local old=receipt(5,1,123,true)
old.days=29
mail(old)
assert(transactions()==8 and not ns.economy.transactions[7].invoiced)
mail(old,receipt(5,1,123,true))
assert(transactions()==8 and ns.economy.transactions[7].invoiced)
login()
mail(old,receipt(5,1,123,true))
assert(transactions()==8)
mail(old,receipt(5,1,nil,true),receipt(10,3,155,true))
assert(transactions()==9 and ns.economy.transactions[9].id==10)
mail(old,receipt(5,1,123,true),receipt(10,3,155,true))
assert(transactions()==9)
expect(1500,"purchases do not subtract from gold twice or create proceeds")

-- Only remaining verified attachments belong to the buyer. A partial
-- collection leaves holes in the native attachment list.
reset()
ah()
local parcel=receipt(7,13,117,true)
parcel.attachments,parcel.stacks=2,{[1]=12,[4]=1}
mail(parcel)
expect(2300,"two purchased stacks in mail",false)
local n,carried,stored,listed,returned,purchased=ns.economy.OwnedQuantity(7)
assert(n==13 and listed==0 and returned==0 and purchased==13)
login()
expect(2300,"buyer mail reload",false)
items[0][1]={itemID=7,stackCount=12,isBound=false}
parcel.attachments,parcel.stacks[1]=1,nil
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
mail(parcel)
expect(2300,"partial collection",false)
assert(ns.economy.OwnedQuantity(7)==13)
assert(transactions()==1 and ns.economy.transactions[1].quantity==13)
total=2;mail(parcel);total=nil
expect(2200,"incomplete inbox excludes unverified stack",true)
parcel.stacks={}
mail(parcel)
expect(2200,"unreadable remaining attachment",true)
parcel.stacks[4]=1
mail(parcel)
expect(2300,"remaining stack restored",false)
items[0][1].stackCount=13
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
mail(receipt(7,13,117,false))
expect(2300,"invoice alone has no item value",false)
mail();login()
assert(transactions()==1 and ns.economy.OwnedQuantity(7)==13)
expect(2300,"collected after reload",false)

-- A complete owned refresh can precede the delivery of the invoice.
reset()
ah(sold(222,1,3,95,20))
now=now+21
ah()
expect(1095,"sale delivered before mailbox visit",true)
login()
mail(invoice(3,100))
expect(1095,"attached proceeds replace pending sale once",false)
cash=1095;mail()
assert(transactions()==1 and #ns.economy.sales==0)
expect(1095,"collected after native refresh",false)

-- A missing field on a native sale can be supplied by an invoice with
-- matching delivery time and amount or quantity.
reset()
ah(sold(224,1,2,nil,60))
now=now+60
mail(invoice(2,155));mail(invoice(2,155))
assert(transactions()==1 and ns.economy.transactions[1].amount==150)
expect(1150,"completed missing payout",false)
reset()
ah(sold(225,1,nil,150,60))
now=now+60
mail(invoice(2,155))
assert(transactions()==1 and ns.economy.transactions[1].quantity==2)
expect(1150,"completed missing sale quantity",false)
cash=1150;mail()
ah(sold(225,1,2,150,0))
assert(transactions()==1 and #ns.economy.sales==0)
expect(1150,"stale settled result",false)

-- An ambiguous row cannot consume an exact sibling with the same ID.
reset()
ah(sold(226,1,2,150,60),sold(226,1,3,200,60))
ah(sold(226,1,nil,nil,60),sold(226,1,3,200,60))
assert(transactions()==2 and ns.economy.sales[1].quantity==2)
expect(1350,"out-of-order incomplete sibling")
ah(sold(226,1,3,200,60),listing(226,1,4,50))
event("AUCTION_CANCELED",226)
ah(sold(226,1,3,200,60))
assert(ns.economy.OwnedQuantity(1)==4)
mail(attachment(1,4,true))
expect(1600,"cancelled remainder and same-ID pending sale",false)
assert(transactions()==3)
local last=db.auctions.at
full=nil
now=now+1;ah()
assert(db.auctions.at==last and db.ahIncomplete)
full=true

-- A combat-delayed mail check cannot inspect restricted attachment data.
reset()
ah()
inbox={receipt(12,2,50,true)}
InCombatLockdown=function() return true end
event("MAIL_SHOW");event("MAIL_INBOX_UPDATE");flush()
assert(transactions()==0 and db.mailIncomplete)
InCombatLockdown=function() return false end
event("PLAYER_REGEN_ENABLED");flush()
expect(1200,"mail resumed after combat",false)
assert(transactions()==1)
event("MAIL_CLOSED")
local history=NativeEconomyCharacterDB.markets.m.history
local first=history[1]
login()
assert(first==history[1] and transactions()==1)

-- An older return can't reserve a newly verified listing of the same item.
reset()
ah(listing(303,1,6,40))
local priorReturn=attachment(1,6,true)
priorReturn.days=28
mail(priorReturn)
assert(not db.auctions.held and ns.economy.OwnedQuantity(1)==12)
expect(2200,"old return and new listing",false)
reset()
ah()
C_AuctionHouse.GetAuctionInfoByID=function() return {itemKey={itemID=5}} end
event("AUCTION_CANCELED",304)
assert(transactions()==1 and not ns.economy.transactions[1].quantity)
mail(attachment(5,3,true));login();mail(attachment(5,3,true))
assert(transactions()==1 and ns.economy.transactions[1].quantity==3)
expect(1300,"return completes quantity once")
reset()
local secret={}
issecretvalue=function(v) return v==secret end
ah(listing(311,secret,2,100),listing(312,5,1,40))
expect(1100,"secret field isolated",true)
assert(#db.auctions.rows==1)
issecretvalue=function() return false end
-- A partial non-empty result cannot settle the missing rows.
reset()
ah(listing(501,1,2,100),sold(502,2,1,45,300))
local verified=db.auctions.at
full=false
now=now+10
ah(listing(501,1,2,100))
expect(1245,"partial owned list retains the last complete balance",true)
assert(db.auctions.at==verified and transactions()==1)
full=true

-- A stack moving into another bag must not also survive in an unreadable source.
reset()
ah()
items[0][1]={itemID=12,stackCount=4,isBound=false}
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
expect(1400,"carried stack",false)
items[1]=items[0];items[0]={{itemID=12}}
event("BAG_UPDATE",0);event("BAG_UPDATE",1);event("BAG_UPDATE_DELAYED")
expect(1400,"unreadable transfer source",true)
items[0]={}
event("BAG_UPDATE",0);event("BAG_UPDATE_DELAYED")
expect(1400,"inventory verified",false)
items[1]=nil

-- Keep the bank snapshot for inspection, but do not count a withdrawal twice.
reset()
ah()
items[6][2]={itemID=13,stackCount=2,isBound=false}
event("BANKFRAME_OPENED");flush()
expect(1200,"verified bank",false)
items[0][1]=items[6][2];items[6][2]=nil;slots=0
event("BAG_UPDATE",0);event("BAG_UPDATE",6);event("BAG_UPDATE_DELAYED")
expect(1200,"withdrawal with incomplete bank",true)
assert(db.bank.items[13]==2 and ns.economy.OwnedQuantity(13)==2)
slots=2
event("BAG_UPDATE",6);event("BAG_UPDATE_DELAYED")
expect(1200,"verified withdrawal",false)
event("BANKFRAME_CLOSED")

-- A settled sold row can reappear with a zero countdown after a reload.
reset()
ah(sold(504,1,2,150,30))
now=now+31
mail(invoice(2,155));cash=1150;mail()
now=now+90
login();ah(sold(504,1,2,150,0))
assert(transactions()==1 and #ns.economy.sales==0)
expect(1150,"late settled row",false)
-- Damage in a disposable cache cannot erase valid history or other markets.
local marketData=NativeEconomyCharacterDB.markets.m
local saved=marketData.history[1]
local other={history={{at=now,gold=10}}}
NativeEconomyCharacterDB.markets.other=other
marketData.history[#marketData.history+1]={at="bad",net=10}
db.auctions={at=now,rows={{id=1}}}
db.bank="bad"
login()
assert(marketData.history[1]==saved and NativeEconomyCharacterDB.markets.other==other)
assert(not db.auctions and not db.bank and db.ahIncomplete)
print("Holdings, sales, returns, purchases, combat, partial collection and reload checks passed")
