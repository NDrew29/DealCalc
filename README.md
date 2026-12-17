# Auto Use · Deal Desk

Version 2.1 of the vehicle lease/loan calculator. The reusable finance engine and browser behavior are written in Lua. HTML/CSS provide the layout; a locally bundled Fengari runtime executes Lua. There is no CDN or application server. Inputs remain in the open page; exports are local downloads. No persistence or lender integration is implied.

## Development

`npm ci`, `npm run build`, `npm test`. Serve `dist/` over HTTP. The build copies the pinned Fengari browser runtime/licenses and combines `src/finance.lua` and `src/app.lua` into `dist/calculator.lua`, then copies the complete static site to `docs/` for GitHub Pages.

## GitHub Pages

This repository contains the calculator's latest comparison grid and organized deal inputs, imported from the December 4, 2026 published version. The finance engine and calculation methods are unchanged.

To host it from this repository, open **Settings → Pages**, choose **Deploy from a branch**, then select **main** and **/docs** and save. The `docs/.nojekyll` file keeps the static assets intact. All browser asset URLs are relative, so the calculator works under the repository's `/DealCalc/` path.

Edit Lua in `src/`, page markup/styles/startup code in `dist/`, then run `npm run build` and `npm test`. Commit the source and updated `dist/` and `docs/` together. The page runs entirely in the browser; GitHub Pages does not need a Lua server, database, secrets or connected apps. The original hosted calculator remains available separately.

## Calculation contract

- Prices are USD with cents precision. Rate inputs are percentage points; money factor is decimal. Approved rates and residuals are entered manually. Mileage is descriptive. No tier or residual matrix is invented.
- Gross trade allowance and payoff remain separate. Positive equity = max(allowance − payoff, 0); negative equity = max(payoff − allowance, 0). An explicitly entered additional prior obligation must exclude the trade payoff. Negative equity and that additional amount enter financing once. Positive equity enters reductions once.
- Each fee/protection has its own price, upfront/financed/split treatment and tax flag. A split records its upfront portion; financed portion = price − upfront. Acquisition is lease-only. Service contract, extended warranty, maintenance and other charges are distinct entries and are included in principal when financed.
- Lease gross cap = price + financed items + combined prior-balance addition + any capitalized cash-reduction tax. Reduction = applied cash + positive trade equity + rebates. Adjusted cap = gross cap − reduction. Structures below residual are rejected rather than silently clamped.
- Residual = entered dollars or original MSRP × approved residual percent. Term depreciation = adjusted cap − residual. Term rent = round((adjusted cap + residual) × monthly money factor × months). Base term payments are their sum. Approximate annual rate ÷ 2,400 is an optional money-factor conversion, not a legal APR.
- Monthly leases distribute these fixed term charges over `months` payments. Weekly leases use `months × 52 / 12` payments; bi-weekly leases use `months × 26 / 12` payments: a disclosed conversion convention, not an independently approved weekly lease program. Each period's sales tax is rounded separately. A monthly tax-exempt portion is converted by 12/frequency. Periodic base and excise are rounded to cents; the last payment reconciles the exact term totals. If rounding to nearest would exhaust a component before the last payment, its regular amount rounds down to cents. The final amount is shown explicitly and exported.
- Loans use nominal APR/frequency with 12, 26 or 52 equal regular periods/year. PMT is solved on amount financed; an at-signing first payment uses annuity-due pricing. Each period's interest is rounded to cents and the last payment clears the balance. Terms remain 12–96 months in multiples of 3. Bi-weekly scenarios require multiples of 6 to produce a whole payment count; an unsupported bi-weekly scenario is unavailable without disabling valid monthly/weekly scenarios.
- Calendar dates are anchored to contract day for monthly schedules, clamped to month-end where necessary. Weekly schedules use seven-day steps; bi-weekly schedules use fourteen-day steps (26 periods/year, not twice monthly). This models equal regular periods, not actual/365 interest. Irregular first-period deferrals are not offered. The displayed nominal APR is not a separately solved disclosure APR.
- Lease signing requirements = total reduction + upfront items/tax + security + first payment if at signing. Funding = customer cash + positive trade equity + rebates. Customer cash excludes trade and rebates. The first payment is already in the schedule; remaining scheduled payments exclude it when collected at signing. Loan signing cash similarly includes paid-upfront items/tax, cash reduction and an immediate first payment when selected.
- Deposit, disposition, mileage and purchase-option fee stay outside recurring payments. Buyout = residual + purchase fee and excludes buyout tax/title. The return-path total is signing requirements minus deposit plus remaining scheduled payments plus disposition. It includes trade/rebate funding, assumes a contractual return path and excludes unknown wear/mileage. No deposit refund is assumed in customer cash totals.

## Explicit tax assumptions

No jurisdiction is detected or automatically approved. The page shows editable assumptions. Eligible gross trade and eligible point-of-sale rebate credits can reduce the loan vehicle tax basis, with an optional FMV floor before credits. Vehicle tax may be financed or upfront. Each loan item taxes its allocated portions separately; upfront-item tax is paid upfront and financed-item tax is financed. Tax totals may differ by pennies from applying a rate once to an aggregate.

Lease periodic tax applies to the base payment less a separately stated monthly exemption (converted for weekly/bi-weekly periods). Fee tax flags affect upfront lease items, not the capitalized periodic tax base. Cash reduction can be taxable with tax upfront or capitalized. Trade equity and rebates are modeled as non-taxable lease reductions. These assumptions must match the applicable transaction.

Optional MA excise estimates use original MSRP (never silently substituted with selling price), model year and contract-month calendar allocation. Valuation schedule: year before model year 50%, model year 90%, next years 60%/40%/25%, then 10%; annual rate $25 per $1,000. Each calendar-year segment is prorated by included months, with a $5 minimum. The allowance is distributed across the lease schedule and reconciled in the last payment. A monthly override, including zero, replaces the estimate. Actual registration, billing, abatements and later law changes are outside this estimator.

Sources reviewed November 4, 2026:

- https://www.mass.gov/guides/motor-vehicle-and-trailer-sales-and-use-tax
- https://www.mass.gov/directive/directive-04-3-motor-vehicle-leases
- https://www.mass.gov/regulations/830-CMR-64h251-motor-vehicles
- https://www.mass.gov/guides/motor-vehicle-excise
- https://www.consumerfinance.gov/rules-policy/regulations/1013/4/

## Contract-data foundation

The comparison grid places monthly, bi-weekly and weekly payments in rows, with lease and loan columns. Selecting any available payment synchronizes the scenario selector, detailed breakdown, totals and exports. The selected scenario shows its full scheduled total and final adjusted payment beneath the grid.

Behind the payment includes both lease and loan schedule previews together. They follow the selected frequency, while keeping each deal's own term and first-payment timing. Each shows its first three and last two payments, with sales tax for the lease and remaining balance for the loan. An unavailable scenario shows its own error without hiding the valid counterpart. Exports still use the selected scenario. The Pages build preserves the custom-domain CNAME while refreshing website files.

Selling price, MSRP, cash reduction, rebates, trade allowance/payoff, terms and rates stay visible at the top of the input column. Vehicle identifiers/prior obligations, fee allocations, tax/excise settings and lease-end amounts are expandable groups with live summaries. Fee summaries follow the selected lease or loan scenario. Invalid numeric fields in a collapsed group open that group and clear stale results.

The selected scenario is exported as `auto-use.deal.v2`, with engine version, timestamp, original inputs, item allocations, trade components, semantic lease/loan fields, signing uses/sources and the complete dated schedule. CSV contains the selected schedule. Lua owns both calculation and JSON serialization; JavaScript only delivers the download.

The loan itemization presents all purchased items and all sales tax as charges, with equal upfront-funding credits for items/tax paid separately. Charge total less cash/trade/rebate credits reconciles to the principal used for amortization. Service/warranty are grouped for presentation but remain distinct in fee data. Exact placement on printed contract lines remains for review.

Every export carries `contract_mapping_status: review_required`. Arithmetic reconciliation does not certify an approved program, tax eligibility, legal APR, finance-charge classification or final disclosure totals. Prepaid finance charges, irregular timing, creditor-specific weekly/bi-weekly lease treatment and PDF field mapping are not silently inferred. The page does not fill or sign contracts.

## Verification

`npm test` executes the real Lua engine and the exact browser Fengari artifact without Node globals. It covers independent known-payment fixtures, 120 seeded mixed-deal accounting/schedule cases, positive/negative trade equity, independent prior debt, individual product inclusion, split fees and tax, first-at-signing/next-period handling, month-end dates, zero APR, excise zero overrides and schedule reconciliation, invalid structures, stale-value clearing, reset and safe text rendering. It also parses JSON/CSV downloads through the real Lua UI.

Manual Chrome QA verified the desktop page, live trade/payoff and split-service inputs, weekly scenario selection, funding reconciliation and a real JSON download containing 260 weekly payments with a zero loan ending balance. Mobile and print CSS are provided; dedicated mobile viewport and physical-print QA were not performed.

The compact comparison/input organization update also passes packaged-runtime checks for all six selectable grid cells, selected-payment summaries, matching export scenarios, fee-summary switching, unavailable scenarios, invalid grouped inputs and reset. Desktop Chrome checks verified the compact table, loan bi-weekly selection, expandable fee inputs and stale-result clearing/recovery. The reusable finance engine and calculation methods are unchanged by this layout update.

Fengari and dependencies are MIT licensed. Included license files are under `dist/vendor/`.

## Bi-weekly extension — November 23, 2026

Adds `lease_biweekly` and `loan_biweekly` scenarios, frequency 26, 14-day due dates, cards, selected-scenario breakdowns and JSON/CSV export. The additive fields retain the v2 schema with engine version 2.1.0. A 72-month term has 156 bi-weekly payments under this convention. Bi-weekly loans solve their own PMT at nominal APR/26; they are not two weekly payments or half a monthly payment. Lease base and excise term amounts use 26 periods/year with final-payment reconciliation. All existing methods and contract-review requirements remain.

Verification for this extension: known bi-weekly PMT fixtures (including annuity-due and zero-interest), 72-month/156-payment counts, year and leap-day transitions, 14-day spacing, unsupported partial counts, and bi-weekly JSON/CSV exports pass. The 120 mixed-deal cases now exercise all six scenarios. Chrome checks verified both bi-weekly scenarios, 156-payment counts, signing reconciliation, scenario-specific validation and reset behavior.

