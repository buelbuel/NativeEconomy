# Alpha.14 research — what History can measure

This is a review of the stabilization branch. The [Profit branch research](https://github.com/buelbuel/NativeEconomy/blob/7d7462ddcd26a734974f6a0905a9414ee4d687d7/docs/sales-and-split-ledger.md) explores separate cost and sales accounting. Its cost assumptions do not establish acquisition costs for existing holdings.

## One transaction, several observations

Use the character's `NativeEconomyCharacterDB.markets[market].transactions` once. [Ledger](../NativeEconomy/Ledger.lua) assigns local sequence IDs. The runtime sales and purchases lists refer to those rows. Posts, ambiguous matches, owned auctions and mail snapshots help reconcile them. Summing these sources together would double count activity.

[Accounts](../NativeEconomy/Accounts.lua) displays the last 90 days by `at`. Retention uses `settled or at`. Use “first recorded” for `at`, which may come from a notice, scan, purchase event or later mail discovery. A seller's `settled` reflects the first payable observation, with legacy fallback to `at`. Purchases can settle at recording. Neither gives a collection date. Mail age gives an inferred `sent` for matching. Expiry and delivery deadlines do not date a sale.

## Amounts and evidence

[Wealth](../NativeEconomy/Wealth.lua) reads owned auctions and [Reconcile](../NativeEconomy/Reconcile.lua) matches notices and invoices. History's Amount column mixes payouts, proceeds, costs and losses. Never total that column as revenue.

| Concept | Evidence and limits |
| --- | --- |
| Gross sale | Positive seller invoice bid total (`gross`). A posted ask, notice limit or listed buyout cannot establish the final price. |
| Commission | Seller invoice cut (`commission`). Keep missing cuts unknown. |
| Net sale proceeds | `netSale` is gross less commission, or positive non-temporary header money less a known returned deposit. Do not subtract the cut again. |
| Returned deposit | Seller invoice `deposit` is a refund. Expected payout includes it, so gross plus deposit less cut can exceed net proceeds. Sold owned-auction `buyoutAmount` supplies incoming `amount`. This alone cannot separate the refund. |
| Lost deposit | Use recorded `lost` only. A uniquely linked fully returned post with no units sold can retain the known posting deposit calculation. This is evidence from the post and return, without a separate debit observation. Partial returns cannot establish a proportional loss. |
| Purchase expenditure | Known `Bought.amount` from matched completed buyout, successful confirmed commodity quote or buyer invoice bid total. A success event may confirm a purchase without a price. Attachment collection concerns items. |
| Actual collected money | Positive seller mail money (`delivered`) establishes a payable payout. `paid` means payable. A visible letter subsequently showing zero can support inferred `collected`. Disappearance alone cannot prove collection. There is no reliable cash receipt timestamp or complete collected total. |
| Pending money | Temporary invoices and sold listings can describe the same future payout. Separate unpaid, payable and inferred collected states. Keep unpriced notices unresolved. `current` is a tracking flag. Mail holdings can include money still payable and must stay outside transaction totals. |
| Net auction activity | For one recording period, known net proceeds less known purchase totals and confirmed lost deposits. Separate pending from payable sales and count each sale once as its status changes. Report missing amounts and coverage beside any subtotal. |
| Realized profit | Requires a reliable acquisition basis for the units sold. Period purchases may concern other inventory. Historical purchases, gifts, crafts and opening stock cannot reliably be allocated to sales. |

## Audit before aggregation

- A local UID prevents repeated use of one row. Pruning can also collapse compatible noncommodity buyouts by auction ID, item, quantity and amount. Multiple partial sales and an active remainder can share one auction ID. Equal fills can be distinct.
- Owned sales use occurrence matching with quantity, payout and time tolerances. Mail matching uses invoice name, count, amount, bid and buyout, previous references, occurrence counts and used candidates. Inspect repeated identical invoices, temporary and payable overlap, held candidates, late delivery and name collisions. A resolved name can become ambiguous again. No global identity guarantees exactly one row per fill.
- For Expired and Cancelled, check increases in attached return quantities by item, return subject and unique linkage to a notice or timed expiry. Identical returns and simultaneous removals can hide changes. Missing mail, off-tracking periods, pruned rows and unresolved partial fills cannot be reconstructed from current inventory.
- After reconciliation checks, report distinct supported records, explicit sold units and known amounts by status. Group only by supported item identity. Exclude unknown quantities (including placeholder one) from unit calculations. Divide summed net proceeds by summed units over the **same** rows with both values known. Show exclusions separately. Keep unknowns out of zero totals. Reuse these definitions for Dashboard only after History is verified.

## Alpha.14 calculation contract

`E.AuctionActivity(log, first, last)` uses inclusive first-recorded seconds within the active character and market. It reads the retained ledger once, indexes possible overlaps and processes eligible row references. Gross, commission and refunds cover supported invoices across payment states. Net Sales uses only payable and inferred-collected net proceeds. Pending is expected payout (potentially including refund), never added to flow. Net Auction Flow subtracts known purchase expenditure and recorded losses from known Net Sales. A partial result includes only supported terms. No supported term means unavailable. Explicit zero survives.

Known sold units include pending sales. Per-item averages use only payable or inferred-collected net and positive quantity from the same rows, rounded half up to whole copper after division. Group explicit IDs by recorded variant token, otherwise base item. Name-only matches remain in Transactions and period totals but outside item groups.
