# Sales and split ledger — deferred feature notes

Status: research / design only. Recorded 2026-12-24.
Target branch: feature/profit. Do not merge into main or publish a release as part of this work.

## Motivation and reference

The owner is evaluating AHT in live WoW Forever. Two ideas are of interest: its Sales overview and Split ledger. The supplied in-game screenshots demonstrate the presentation and categories, not the correctness of AHT's underlying tracking. No AHT implementation or API behavior has been verified. Use the concepts as inspiration, not copied code or artwork.

NativeEconomy's earlier profit implementation was removed because acquisition-cost attribution, partial auction reconciliation and missing invoice details produced unreliable or unhelpful results. Main intentionally retains a simple History tab with actual transactions and direct price charts. Do not restore the old profit UI or Market tab wholesale.

## 1. Sales overview — first candidate

This should be useful without acquisition-cost tracking. Aggregate the confirmed transaction history by item and period.

Suggested periods: Today, 7 days, 30 days, All recorded (within actual retention). Show recording start and coverage.

Summary: confirmed units sold, confirmed net sale proceeds (after commission, excluding refunded deposits), expired units, and sell rate where comparable data is available. Optionally show observed commission and purchase expenditure as separate amounts; do not call their difference profit.

Item table:
- Item
- Units sold
- Net proceeds
- Average realized sale price per unit (net proceeds / units for sales with verified proceeds)
- Current AH asking price (source and freshness clearly distinguished from actual sales)
- Units expired
- Sell rate

Optional compact daily breakdown: date, units sold, net proceeds, expired units. Selecting an item may reuse the standard price-history inspector. Keep secondary detail in tooltips. Avoid filling the table with unrelated inventory items.

Sell rate: sold units / (sold units + confirmed expired units), using consistent period, units, and scope. This is a resolved-outcome indicator, not necessarily a cohort sell-through probability or market-wide demand estimate. Exclude cancellations and pending/active stock from this denominator; distinguish missing data from zero. Consider listing-level statistics only if separately labeled. Use consistent observation dates and explain whether results are sale-date or settlement-date based.

Sales and payout status must be distinct: a confirmed sale may contribute quantity before payable mail arrives, while its financial amount stays pending until reliably known. Do not double-count pending, payable and collected states. Show how many sales have known proceeds; never divide revenue by quantities whose proceeds are missing.

## 2. Split ledger — second candidate

AHT separates bought-and-resold stock from own goods, consumed stock and stock still held. This is the conceptual improvement over a single misleading profit number.

| Category | Meaning |
| --- | --- |
| Flip profit | Confirmed net proceeds attributable to purchased units minus reliably allocated acquisition cost |
| Own goods sold | Net proceeds from confirmed self-acquired goods; not automatically profit |
| Used up | Recorded acquisition cost of bought units consumed, crafted or otherwise used; not an AH trading loss |
| On hand | Remaining purchased stock at known acquisition cost, not current market valuation |
| In mailbox | Observed bought/returned stock awaiting collection, separately identified |
| Unattributed | Sales or stock with insufficient provenance; keep known quantities and proceeds visible |

A sold item awaiting payment is a receivable, not inventory in the mailbox. Active auctions are held stock, with location distinguished from bags/bank/mail so the same units are never counted twice. A transfer between known characters is not consumption or an expense at account level.

Suggested per-item columns: Item, Flipped qty, Sold for (net), Cost, Flip profit, Own goods sold, Used up, On hand (at cost), In mailbox. Unattributed quantities/revenue and coverage must be visible where relevant; use a compact summary or tooltip rather than adding unnecessary columns. Do not combine quantities and currency in one unlabeled field.

Optional mailbox expected margin is deliberately deferred: it is not realized and should not be shown without sufficient evidence.

### Attribution rules

- Track purchased quantities and integer copper cost; allocate partial costs consistently and conserve total cost.
- Preserve evidence through splitting/merging stacks, posting, partial sales, confirmed returns, reposting and mailbox collection.
- Do not infer origin solely from item ID or from the presence of a prior purchase. Mixed or unobserved stock may require an explicit unknown category.
- Confirm own goods only when gathering/loot/production evidence supports it. No arbitrary zero cost for pre-existing items.
- Crafting: consuming purchased Mageroyal and Ice Cold Milk to produce Royal Tea is a transfer of cost into crafted stock when the recipe inputs/outputs are reliably observed. Keep crafted sales distinct from direct AH flips. Do not charge the same material cost as both consumed expense and crafted sale cost. If cost transfer cannot be proven, retain known consumption and revenue without asserting exact crafting profit.
- Vendor sales, use of consumables, destruction and transfers must not be interpreted as AH flips.
- Deduplicate observations of the same sale and do not collapse genuinely distinct identical sales. Reconcile by authoritative auction/item evidence and quantity.
- Use only actual Forever APIs and permitted observations. Unknown provenance is acceptable. No manual cost entry, fabricated estimates or attempts to bypass protected data.

## 3. Concrete validation scenarios before any future implementation

The owner is currently comparing these behaviors in AHT and NativeEconomy. AHT's correctness is not assumed.

| Scenario | Expected result |
| --- | --- |
| Buy 48 Scroll of Spirit III for 90s 85c; post all; sell 5; 43 remain active | Sales: 5 units. Split ledger: 5 purchased units sold if identity/provenance verified; remaining 43 held at remaining cost; no cancellation of 48. With the archived cumulative FIFO rounding, cost of 5 = 946c, remainder = 8139c. Profit awaits verified net proceeds. |
| Cancel or expire those remaining 43 | Record 43 confirmed returned only on reliable evidence; preserve their cost through mailbox and collection. Distinguish cancellation from expiry. |
| Buy Mageroyal and Ice Cold Milk, then use them in Royal Tea | No direct AH flip from consuming ingredients. Transfer proven cost to produced stock or mark attribution incomplete; no double counting. |
| Sell self-gathered material | Confirmed sale proceeds visible even without a purchase cost; own goods category only if provenance known. |
| Buy item, leave it in mailbox, collect, split and repost | One purchase, one cost basis; location changes do not create new expenses or stock. |
| Sale notification, pending invoice, payable invoice, collect money, reload | One transaction; quantity and revenue counted once; returned deposit excluded from net revenue. |
| Sell mixed bought, looted or pre-existing stock of same item | Only reliably attributable amounts enter flip profit or own goods; remainder explicitly unattributed. |
| Expire listing without sale | Confirmed expired units contribute to Sales outcome rate; lost deposit shown separately if verified, not a fictional trading loss. |

## 4. Existing branch implementation to review later

- Accounts.lua: existing All/Sales/Purchases/Profit views, summary fields and transaction details. Do not restore these wholesale.
- Ledger.lua: acquisition lots, FIFO allocation, bag evidence, posting evidence, cached E.Finances() and diagnostics. Review the reasons for missing/misclassified attribution before reusing.
- Reconcile.lua: authoritative sold quantities, owned-auction changes, buyer/seller invoices and returned attachments. This is the foundation for Sales and must be reliable before any split-ledger totals.
- Crafting.lua and Wealth.lua: archived crafting/loot and inventory hooks. Audit whether each observation is necessary and reliable; do not revive the whole inventory-accounting system by default.

Future development should start from the then-current main and selectively reuse relevant archived work. Do not overwrite newer fixes with the old feature branch.

## 5. Scope and decision gates

1. Observe AHT behavior in normal play, especially partial sales, expiry, mailbox collection, crafting, mixed stock and reload.
2. First establish reliable Sales aggregation using confirmed transactions, independent of profit attribution.
3. Only explore Split ledger if evidence supports practical automatic classification. Prefer incomplete honest results over a comprehensive-looking but unreliable accounting system.

UI placement is undecided. Prefer a compact view integrated with existing History rather than multiple new main tabs or a separate large accounting application. Keep the existing History list and direct chart workflow intact. Use NativeSuite's current Native/Modern visual specification when implementing later.

Out of scope: AHT's UI redesign, direct buy/post actions, market-wide sales/day estimates, Market tab, general cash ledger, cross-character accounting project, manual costs, and new dependencies. No implementation, release, workflows or automated tests requested now.

## 6. Deferred Forever Profiteer ideas

Forever Profiteer is visual and conceptual inspiration only. No code or artwork is reused. These are research questions for the existing views. The AHT scenarios and evidence requirements above still apply.

### Items · inventory selling overview

Could a player decide what to do with one sellable stack without opening each tooltip? Start with item, owned quantity and the quantity actually being compared. Separate unbound bag stock from bank, mailed, listed or ineligible units. Show the AH unit quote with its age, expected net AH proceeds after commission for that quantity, and the comparable vendor total. Reuse the live branch’s Selling.lua auction-versus-vendor decision, eligibility checks, E.SaleNet rounding and minimum advantage. Share that calculation with the tooltip before adding a row. Do not fork the rules.

Show the deposit for the proposed duration and quantity using the native deposit calculation when available. It ties up cash and is normally refunded on sale. Show potential forfeiture on expiry separately. Neither subtract it from a successful sale nor treat a possible loss as a confirmed expense.

Keep confirmed values, current quotes, delayed estimates and unavailable data distinct. Missing does not mean zero. Only estimate disenchant value with reliable item eligibility, outcome probabilities, yields and material prices. Label the probability-weighted result as an estimate and flag stale inputs. For best economic use, explain which alternatives have evidence and leave the comparison undecided when necessary. Check a bound item, partial stack, delayed quote and missing deposit. No new tab or automated selling, posting, purchasing or disenchanting.

### History · financial breakdown

- **Sales** could show largest confirmed sale and purchase with quantity, basis and a link to the underlying transaction. Count a partial sale once across notifications and invoices. Keep active auctions as a current snapshot and expired auctions as confirmed outcomes in the period. Disappearance alone cannot establish expiry.
- **Cash movement** could group verified receipts by income source and payments by expenditure category. Compute tracked net cash movement as confirmed inflows less confirmed outflows at settlement. Pending mail is not cash collected. Separate deposit refunds, internal character transfers and unknown movements from income. Mark incomplete coverage and avoid inferring sources from balance deltas.
- **Split Ledger** could explain realized results only where proceeds and attributable costs are known. Market repricing changes inventory value without moving cash. Collecting a sale can move cash without creating another sale. A transfer between characters can change both balances without generating income or profit.

Before considering UI, reconcile a partial sale through collection, a verified expiry, a transfer and a repricing-only day against the scenarios above. Keep this research separate from the archived Profit implementation.
