# Rasa Nusantara — v26.1 Economy Accounting

## Scope

v26.1 adds persistent accounting for product gross revenue, ingredient expenses, other income, other expenses, completed orders, and processed sale identities. It does **not** change product sale prices, business upgrade prices, employee hiring costs, or production upgrade prices.

## Ingredient-cost assumption

The economy audit scenario CSV already supplied three ingredient-cost assumptions (30%, 40%, and 50%). The runtime default for v26.1 is **40% of sale price**, the middle scenario. This is a configurable estimate, not an audited recipe bill of materials. Each `ProductData` resource can override `ingredient_cost_ratio` when actual recipe costing becomes available. The ratio is constrained to 0–95%.

The order snapshot freezes the computed `ingredient_cost` at order generation, alongside its sale price. This means a catalog edit during cooking cannot change the cost of an order already in progress.

## Accounting semantics

- `gross_revenue`: completed interactive product sales before ingredient costs.
- `ingredient_expenses`: ingredient estimate deducted from completed product sales.
- `other_income`: non-product credits such as legacy income, furniture resale, and existing offline rewards. Offline rewards remain gross legacy estimates in this milestone; recipe-level offline costing is deferred to the offline-economy milestone.
- `other_expenses`: all successful `GameState.spend_money` outflows, including progression, recruitment, unlocks, and purchases. These are cash outflows for management analytics, not a tax/accounting classification of capital expenditure.
- `total_expenses`: ingredient expenses plus other expenses.
- `net_profit`: gross revenue plus other income minus total expenses.
- `economy.total_earnings` remains the legacy lifetime-income field used by existing business unlock requirements. It is not redefined, so existing progression gates remain compatible.

## Save compatibility

Save Schema advances from v11 to v12. Existing v11 saves receive an empty accounting ledger because historic product-level ingredient costs and expense categories cannot be reconstructed reliably. Existing balance, lifetime earnings, business level, expansion ownership, building records, and unlocks are preserved. Accounting begins tracking from the first v12 session.

## Persistence and idempotency

The latest 100 financial order keys are persisted. Sale snapshots use the session ID and order ID. `GameState.record_product_sale` refuses duplicate identities, credits only sale price minus ingredient cost to cash, and increments legacy lifetime earnings by gross revenue.

`SaveSession` queues an important save when the financial ledger changes. Existing transactional purchase commits remain authoritative; a deferred duplicate save is harmless.
