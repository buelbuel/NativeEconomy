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
NUM_TOTAL_BAG_FRAMES=4
Enum={BankType={Character=0},AuctionStatus={Active=0,Sold=1},
    AuctionHouseNotification={AuctionSold=4,AuctionExpired=5,AuctionRemoved=1}}
local items={[0]={},[6]={{itemID=90,stackCount=8,isBound=true}},[7]={}}
local slots=2
C_Bank={CanViewBank=function() return true end,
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
C_AuctionHouse={GetOwnedAuctions=function() return rows end,HasFullOwnedAuctionResults=function() return full end}
local inbox,total={}
function GetInboxNumItems() return #inbox,total or #inbox end
function GetInboxHeaderInfo(i)
    local m=inbox[i]
    return nil,nil,"Auction House",m.subject or "Sale",m.money or 0,0,29,m.id and 1,nil,false,false,m.reply or false
end
function GetInboxInvoiceInfo(i)
    local m=inbox[i]
    if m.kind then return m.kind,m.name,nil,m.price,m.price,5,10,0,0,0,m.n end
end
function GetInboxItem(i) return "Item",inbox[i].id,nil,inbox[i].n end
AUCTION_EXPIRED_MAIL_SUBJECT="Auction expired: %s"
AUCTION_REMOVED_MAIL_SUBJECT="Auction cancelled: %s"
local function listing(auctionID,id,quantity,price)
    return {auctionID=auctionID,itemKey={itemID=id},status=0,quantity=quantity,buyoutAmount=price,timeLeftSeconds=3000}
end
local function invoice(n,price,temp)
    return {kind=temp and "seller_temp_invoice" or "seller",name="Item 1",price=price,n=n,money=not temp and price-5 or 0}
end
local function attachment(id,n) return {subject="Auction expired: Item "..id,id=id,n=n} end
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
    db=NativeEconomyCharacterDB.markets.m
    flush()
end
local function expect(net,msg,partial)
    flush()
    local t=db.history[#db.history]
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
mail(attachment(1,2),attachment(2,3));expect(1500,"mail replaces returns")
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
assert(#db.auctions.rows==2 and #db.auctions.sold==0)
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
mail(attachment(90,2))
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
expect(27057,"shank proceeds and active tea",true)
assert(db.awaitingSale and not db.auctions.sold[1].invoiced)
assert(ns.economy.OwnedQuantity(2)==0 and ns.economy.OwnedQuantity(3)==260)
assert(db.mail.at>snapshot and db.auctions.at==snapshot)
assert(ns.economy.AuctionStatus():find("Proceeds 57",1,true))
ah(potion,tea)
assert(db.awaitingSale)
cash=1057
event("PLAYER_MONEY");mail()
expect(27057,"shank collected once",true)
assert(db.mail.pending==0 and db.auctions.sold[1].auctionID==91)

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
expect(27057,"three identical sales with distinct IDs",true)
assert(#db.auctions.sold==4 and ns.economy.OwnedQuantity(4)==0)
event("AUCTION_HOUSE_SHOW")
event("AUCTION_HOUSE_AUCTION_CREATED",95)
local pending=deadline
event("OWNED_AUCTIONS_UPDATED");flush()
assert(pending.off and queries==1 and #db.auctions.sold==4 and #db.auctions.rows==1)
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
expect(7200,"earlier payment",true)
for _,a in ipairs(db.auctions.sold) do assert(not a.invoiced) end
cash=7200;mail()
now=now+3001
mail(invoice(1,6205),invoice(1,6205),invoice(1,6205))
expect(25800,"three delivered payments exactly once",false)
for _,a in ipairs(db.auctions.sold) do assert(a.invoiced) end
login();expect(25800,"three delivered payments after reload",false)
cash=25800;mail()
expect(25800,"all three collected",false)
print("Holdings checks passed")
