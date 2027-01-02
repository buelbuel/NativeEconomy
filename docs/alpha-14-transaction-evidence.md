# Alpha.14 transaction audit — what History can measure

This is a review of the stabilization branch. The [Profit branch research](https://github.com/buelbuel/NativeEconomy/blob/7d7462ddcd26a734974f6a0905a9414ee4d687d7/docs/sales-and-split-ledger.md) explores separate cost and sales accounting. Its cost assumptions do not establish acquisition costs for existing holdings.

## One transaction, several observations

Use the character's `NativeEconomyCharacterDB.markets[market].transactions` once. [Ledger](../NativeEconomy/Ledger.lua) assigns local sequence IDs. The runtime sales and purchases lists refer to those rows. Posts, ambiguous matches, owned auctions and mail snapshots help reconcile them. Summing these sources together would double count activity.

[Accounts](../NativeEconomy/Accounts.lua) filters up to 90 days by `at`. Retention uses `settled or at`. Use “first recorded” for `at`, which may come from a notice, scan, purchase event or later mail discovery. A seller's `settled` reflects the first payable observation, with legacy fallback to `at`. Purchases can settle at recording. Neither gives a collection date. Mail age gives an inferred `sent` for matching. Expiry and delivery deadlines do not date a sale.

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

## Evidence reviewed before aggregation

- A local UID prevents repeated use of one row. Pruning can also collapse compatible noncommodity buyouts by auction ID, item, quantity and amount. Multiple partial sales and an active remainder can share one auction ID. Equal fills can be distinct.
- Owned sales use occurrence matching with quantity, payout and time tolerances. Mail matching uses invoice name, count, amount, bid and buyout, previous references, occurrence counts and used candidates. Inspect repeated identical invoices, temporary and payable overlap, held candidates, late delivery and name collisions. A resolved name can become ambiguous again. No global identity guarantees exactly one row per fill.
- For Expired and Cancelled, check increases in attached return quantities by item, return subject and unique linkage to a notice or timed expiry. Identical returns and simultaneous removals can hide changes. Missing mail, off-tracking periods, pruned rows and unresolved partial fills cannot be reconstructed from current inventory.
- After reconciliation checks, report distinct supported records, explicit sold units and known amounts by status. Group only by supported item identity. Exclude unknown quantities (including placeholder one) from unit calculations. Divide summed net proceeds by summed units over the **same** rows with both values known. Show exclusions separately. Keep unknowns out of zero totals. Reuse these definitions for Overview only after Activity is verified.

## Alpha.14 calculation contract

`E.AuctionActivity(log, first, last)` uses inclusive first-recorded seconds within the active character and market. It reads the retained ledger once, indexes possible overlaps and processes eligible row references. Gross, commission and refunds cover supported invoices across payment states. Net Sales uses only payable and inferred-collected net proceeds. Pending is expected payout (potentially including refund), never added to flow. Net Auction Flow subtracts known purchase expenditure and recorded losses from known Net Sales. A partial result includes only supported terms. No supported term means unavailable. Explicit zero survives.

Known sold units include pending sales. Per-item averages use only payable or inferred-collected net and positive quantity from the same rows, rounded half up to whole copper after division. Group explicit IDs by recorded variant token, otherwise base item. Name-only matches remain in Transactions and period totals but outside item groups.

## Reconciliation decisions and limits

- Treat owned rows and invoice keys as multisets. One snapshot consumes a candidate UID at most once. Preserve prior multiplicity when two temporary invoices become one payable and one temporary. Previously the overlap calculation could collapse that pair. A payable header supplies delivered money only for payable copies with positive money. Repeated scans prefer the same collection state.
- With no prior count, identical pending and payable letters might overlap. Keep the uncertain temporary rows marked with `paymentOverlap` until payable evidence resolves them. A missing count still uses the legacy invoice key internally. A mixed unknown/one-unit bucket cannot establish an individual quantity. A known owned quantity can survive enrichment.
- A bare notice or uncertain copy stays in Transactions. For an unlinked invoice and uninvoiced event, compare item ID or name, compatible quantity and payout or cost, allowing missing fields. Check plausible receipt timing (up to 31 days after observation, allowing one hour before an owned sale or ten seconds before a purchase). Withhold possible event duplicates and count invoice evidence. This conservative rule can exclude unrelated equal events. Distinct invoices and distinct owned occurrences are never merged merely by equal amounts.
- An invoice or owned fill or delivery deadline supports pending classification in the absence of payment. Tracking alone does not. A stale pending row cannot establish today's mailbox balance. Unreadable, changed or absent signatures, delayed data, repeated letters replacing each other between scans and historical duplicates can defeat matching. Neither pruning nor this review can reconstruct unseen activity.
- For 48 Scroll of Spirit III, an owned Sold lot of 5 and Active remainder of 43 contribute only 5 sold. A compatible invoice enriches the fill. Cancellation by ID alone establishes no quantity. A physical return of 43 establishes 43 returned. It cannot satisfy the full-post deposit test for 48. Two observed five-unit lots consume two matches and leave 38 if no other activity occurred. A lone event without a confirmed count cannot establish either split.
- History caches the period result until opening, period change or ledger revision. Sorting, search and hover reuse it. The summary describes the snapshot at refresh. No timer advances the cutoff while idle. No summaries are saved.

## Alpha.14 acceptance in Forever

Source paths reviewed below. All live checks remain open for the owner. Compare against original records and native mail, especially where the UI reports incomplete coverage.

| Case | Source path and expected client check |
| --- | --- |
| A | ReadInbox and Activity. Gross 1000c, cut 50c and refund 20c yield payout 970c and Net Sales 950c once payable. |
| B | CheckSales. Watch a temporary invoice become payable on one UID. Pending falls and net enters flow in the original period. |
| C | CheckSales. Read the same invoice repeatedly. Confirm unchanged sale count, units and proceeds. |
| D | AcceptSales and ReadInbox. Compare two equal five-unit fills before and after one becomes payable. Expect ten units where both are established. |
| E | ReconcileOwned and ConfirmReturn. Verify the 48/5/43 case above with no invented loss. |
| F | PurchaseEvent and CheckBuys. Confirm a known buy once across success events and buyer mail. |
| G | PurchaseEvent. Check an unpriced purchase remains visible with missing cost and incomplete coverage. |
| H | ReturnMatch and ConfirmReturn. Check a unique full unsold return with a recorded deposit contributes exactly that loss. |
| I | ConfirmReturn. Check unmatched or partial returns retain quantities without invented costs. |
| J | Activity.Sale (local helper). A payable sale with net but no quantity affects net only, outside both average operands. |
| K | Activity. Two units for 300c and three for 600c produce 180c per unit. Check half-copper rounding upward. |
| L | Ledger.Revisit and Activity. Check unnamed IDs, unknown IDs and colliding name matches. No inferred ID should enter a group. |
| M | Accounts. Check all four windows across first observation and later payment. Compare totals against first recorded times. |
| N | AccountRows and Window sorting. Search and sort both views. The period summary stays fixed and Inspect Item opens the existing chart in Market. |
| O | Wealth initialization. Change characters and markets. Confirm separate records and summaries. |
| P | PruneTransactions and invoice references. Restart and revisit mail. Compare IDs and amounts before and after. |
| Q | Compare existing SavedVariables across upgrade. Expect retained records under existing pruning rules and no saved summary copies. |
| R | Check Native and Modern, docked and floating sizes, rapid switching, controls, currency alignment, scrolling, tooltip and inspector. |
| S | Open Overview. Compare Gold, Net Worth, chart hover and valuation with Alpha.13. No new widgets. |

Alpha.15 reorganizes History under Activity. Verify representative incomplete and excluded records with the owner before Alpha.16.
