# Rasa Nusantara — Economy Simulation & Balance Audit v26.4

**Baseline:** `rasa-nusantara-2 (11).zip` (uploaded 31 December 2026)  
**Scope:** read-only simulation and economic balance audit.  
**Runtime economy values changed:** none.

## Executive summary

The current economy is playable, but four structural imbalances deserve attention before changing prices:

1. **Business upgrade cash cost dominates the progression gate.** Buying all Business Levels 2–50 costs **Rp743,705,000**. At the current default ingredient ratio of 40%, the player must generate about **Rp1,239,508,333 gross sales** to retain enough contribution to pay those upgrades, assuming no other purchases. The Level 50 lifetime-earnings requirement is only **Rp112,500,000**, around **9.1%** of that gross-sales amount.
2. **Production equipment costs compound much faster than speed.** The configured cost multiplier is 1.15 per purchase, while production speed increases linearly by 0.10 per level. Cumulative equipment spend is **Rp156,885,136 at Level 50** and **Rp170,190,188,505 at Level 100**. Level 100 spend is **228.8×** the entire Business Level 1–50 upgrade cost.
3. **Demand is capped by a fixed three-second customer arrival interval.** This is at most 20 arrivals/minute before production, queue, and service bottlenecks. Customer capacity rises from 5 to 105, but capacity alone does not increase long-run arrival demand.
4. **“Net profit” currently means contribution after ingredients and recorded purchases, not full operating profit.** Employee resources define one-time hiring cost but no recurring wages; rent and utilities are also absent.

The audit therefore recommends **do not change product prices or business upgrade costs blindly yet**. First use the simulator and collect representative order-rate data, then tune the cost curve, demand curve, and operating-cost model together.

## 1. Data inspected

The uploaded project contains these economy inputs:

- `data/business_progression_economy.csv`: 50 business levels.
- `data/product_economy.csv`: 60 saleable products.
- `data/station_product_economy.csv`: product mix and averages for five stations.
- `data/station_unlocks.csv`: station opening costs and level requirements.
- `data/production_upgrade_curve.csv`: equipment upgrade cost and speed curve.
- `data/active_economy_scenarios.csv`: existing 5/10/15/20 orders-per-minute scenarios.
- `data/offline_earnings_scenarios.csv`: earlier offline reward scenarios.
- `scripts/data/product_data.gd`: default ingredient cost ratio is 0.40.
- `scripts/systems/customer_system.gd`: customer arrival interval is 3.0 seconds.
- `scripts/systems/offline_earnings_calculator.gd`: offline efficiency is 0.05 and maximum offline duration is 8 hours.
- `scripts/core/production_upgrade_data.gd`: base cost Rp25,000, cost growth 1.15, speed bonus +0.10 per level, maximum level 100.
- `autoload/game_state.gd`: sales add gross revenue to lifetime earnings and net-of-ingredients cash to the player's balance.

All 60 product `.tres` resources omit an individual ingredient ratio, so they currently use the `ProductData.DEFAULT_INGREDIENT_COST_RATIO` of 40%. The ratio is configurable per product, but there is no recipe-specific ratio currently serialized.

## 2. Business progression cost curve

| Milestone | Cumulative business upgrade spend | Lifetime earnings requirement |
|---:|---:|---:|
| Level 10 | Rp10,705,000 | Rp12,500,000 |
| Level 20 | Rp96,455,000 | Rp37,500,000 |
| Level 30 | Rp247,205,000 | Rp62,500,000 |
| Level 40 | Rp462,955,000 | Rp87,500,000 |
| Level 50 | **Rp743,705,000** | **Rp112,500,000** |

- Level 2–10 spend: Rp10,705,000.
- Level 11–50 spend: Rp733,000,000.
- Level 11 upgrade price rises from Rp5,650,000 to Rp31,000,000.
- For the current 40% ingredient-cost assumption, the contribution margin is 60%. Gross sales needed to fund the full business upgrade total is about Rp1,239,508,333, excluding product unlocks, station unlocks, hiring, equipment, and other purchases.

The lifetime-earnings gate can matter at the very first upgrade, but the money/cash gate dominates the total Level 1–50 path in the modeled scenarios.

## 3. Product profitability

Catalog summary:

- Product count: **60**.
- Mean sale price: **Rp21,633**.
- Median sale price: **Rp22,000**.
- Price range: Rp5,000–Rp45,000.
- Mean base cooking duration: **8.08 seconds**.
- Mean contribution after ingredient cost: **Rp12,980 per order**.
- Mean contribution per base production second: **Rp1,591**.

With the current default 40% ingredient ratio, all products have an approximately 60% contribution margin. That makes product ranking depend mostly on price and cooking duration.

- Highest contribution per base cooking second: **Bakso**, Rp2,000/second.
- Lowest contribution per base cooking second: **Es Teh Manis**, Rp1,000/second.

This is a recipe-cost estimate, not a verified real-world HPP. Actual recipe costs should eventually be set per product rather than using a uniform 40% assumption.

See `product_profitability_v26_4.csv` for all 60 products and `station_economy_summary_v26_4.csv` for station averages.

## 4. Revenue-rate scenarios

These scenarios use the current catalog arithmetic mean or the starting Es Teh price, an ingredient ratio of 30%, 40%, or 50%, and 5, 10, or 20 completed orders/minute. They are **rate assumptions**, not a claim that every live save achieves these rates.

At the default 40% ingredient ratio:

| Menu assumption | Orders/min | Gross/hour | Contribution/hour | Hours to fund Rp743,705,000 business upgrades |
|---|---:|---:|---:|---:|
| Es Teh only (Rp5,000) | 5 | Rp1,500,000 | Rp900,000 | 826.34 |
| Es Teh only (Rp5,000) | 10 | Rp3,000,000 | Rp1,800,000 | 413.17 |
| Es Teh only (Rp5,000) | 20 | Rp6,000,000 | Rp3,600,000 | 206.58 |
| Catalog mean (Rp21,633) | 5 | Rp6,490,000 | Rp3,894,000 | 190.99 |
| Catalog mean (Rp21,633) | 10 | Rp12,980,000 | Rp7,788,000 | 95.49 |
| Catalog mean (Rp21,633) | 20 | Rp25,960,000 | Rp15,576,000 | 47.75 |

These times assume the stated rate is sustained continuously and only business upgrade costs are paid. They do not include product unlocks, station unlocks, employee hiring, production equipment, or optional purchases.

For the catalog-mean / 10-orders-per-minute scenario, modeled time to milestones is:

| Milestone | Cash-gate hours | Lifetime-earnings-gate hours | Modeled hours |
|---:|---:|---:|---:|
| Level 10 | 1.37 | 0.96 | 1.37 |
| Level 20 | 12.39 | 2.89 | 12.39 |
| Level 30 | 31.74 | 4.82 | 31.74 |
| Level 40 | 59.44 | 6.74 | 59.44 |
| Level 50 | 95.49 | 8.67 | 95.49 |

See `economy_rate_scenarios_v26_4.csv` and `progression_milestone_simulation_v26_4.csv` for the full scenario matrix.

## 5. Production capacity versus demand

The live customer system uses a fixed arrival interval of 3.0 seconds, which means a theoretical maximum of **20 arrivals/minute** before checking production and queue constraints.

The simulator mirrors the production workload and staffing approach used by the offline calculator:

- Each active product contributes its adjusted cooking duration to its production station.
- Each station's workload is divided by active menu size.
- The slowest station is adjusted by the staffed-station ratio.
- The final order interval is the slower of production time and customer arrival interval.

An illustrative diversified Level 10 menu with five staffed stations has a modeled production interval around 1.67 seconds even at equipment Level 1, below the 3-second arrival interval. In that case, the restaurant is already demand-limited, so further speed upgrades do not raise completed orders/minute in the model. They may still reduce preparation waiting time, but their direct throughput value is limited.

This makes the relationship between equipment upgrades, active menu mix, assigned staff, and arrival interval the most important area to test with live gameplay telemetry.

## 6. Production equipment cost curve

| Equipment level | Speed multiplier | Cumulative spend | Next upgrade cost |
|---:|---:|---:|---:|
| 10 | 1.9× | Rp419,646 | Rp87,947 |
| 20 | 2.9× | Rp2,205,297 | Rp355,794 |
| 30 | 3.9× | Rp9,429,243 | Rp1,439,386 |
| 40 | 4.9× | Rp38,654,137 | Rp5,823,121 |
| 50 | 5.9× | Rp156,885,136 | Rp23,557,770 |
| 75 | 8.4× | Rp5,169,814,198 | Rp775,497,130 |
| 100 | 10.9× | Rp170,190,188,505 | Rp0 (maximum) |

The cost growth of 1.15 compounds, while the speed multiplier rises by a fixed 0.10. The resulting top-end cost is a clear outlier relative to Business Progression. It should be reviewed before players are expected to upgrade equipment beyond Level 50.

## 7. Production upgrade cost-growth sensitivity

A sensitivity-only comparison shows how much the cumulative equipment spend changes if the cost growth factor is reduced while keeping the same Rp25,000 base cost and +0.10 speed bonus per level:

| Cost growth factor | Spend to Level 50 | Spend to Level 100 |
|---:|---:|---:|
| 1.15 (current) | Rp156,885,136 | Rp170,190,188,505 |
| 1.12 | Rp53,549,514 | Rp15,535,927,407 |
| 1.10 | Rp26,429,741 | Rp3,131,707,346 |
| 1.08 | Rp13,258,569 | Rp636,192,491 |
| 1.06 | Rp6,823,960 | Rp132,956,795 |
| 1.05 | Rp4,960,665 | Rp62,119,647 |

These are **sensitivity scenarios only**. None of these alternative values are applied to the game's `production_equipment.tres`.

## 8. Optional investment costs

| Investment | Total cost | Notes |
|---|---:|---|
| All Business Level upgrades 2–50 | Rp743,705,000 | Core progression |
| All 59 optional product unlocks | Rp25,605,000 | Optional; assumes every product is purchased |
| All non-starting production stations | Rp825,000 | Optional access |
| Hire all 8 employees | Rp405,000 | One-time hiring; no wages configured |
| Production equipment cumulative to Level 50 | Rp156,885,136 | Optional |

Total including all these optional investments: **Rp927,425,136**.

This total excludes production equipment Level 51–100 and does not imply that every player must purchase every product or upgrade.

## 9. Offline earnings

Current offline configuration:

- Maximum offline duration: 8 hours.
- Offline efficiency: 5%.
- Customer arrival interval: 3 seconds.
- With no production bottleneck, the 8-hour cap produces 480 simulated orders.

At the 40% ingredient ratio:

| Assumed average menu price | Gross sales / 8h | Ingredient cost | Contribution after ingredients |
|---:|---:|---:|---:|
| Es Teh (Rp5,000) | Rp2,400,000 | Rp960,000 | Rp1,440,000 |
| Catalog mean (Rp21,633) | Rp10,384,000 | Rp4,153,600 | Rp6,230,400 |

Actual reward can be lower if active products, staff assignments, or production capacity introduce bottlenecks.

## 10. Balance recommendations — not applied in this patch

1. **Keep the current catalog and prices unchanged while collecting telemetry.** The model's 5/10/20 orders-per-minute scenarios are useful bounds, but live completed orders/minute should be measured at Levels 1, 10, 20, 30, 40, and 50.
2. **Review the production equipment curve first.** A 1.15 exponential cost curve and linear +0.10 speed growth produce a Level 100 spend of Rp170,190,188,505. Potential alternatives should be simulated (for example, a lower growth factor or a lower cap), not adopted blindly.
3. **Review demand progression.** Customer capacity grows to 105 but the arrival interval stays at 3 seconds. Consider whether later business levels should attract more customers per minute, or whether capacity is intentionally only queue-buffer capacity.
4. **Make ingredient ratios product-specific.** The current 40% default gives every menu item the same margin. Recipe-based costs would make menu strategy more meaningful.
5. **Clarify accounting labels.** Until wages, rent, utilities, and recurring maintenance exist, label the post-ingredient value as contribution/profit before other operating costs rather than implying fully-loaded net profit.
6. **Do not add employee wages until the rest of the cash-flow model is balanced.** There are currently no recurring payroll costs. Adding them later should include clear UI previews and offline/online handling.

No prices, costs, upgrade curves, Save Schema, or runtime gameplay logic were modified for v26.4. This deliverable adds a deterministic simulator and tests so balancing decisions can be made with repeatable evidence.
