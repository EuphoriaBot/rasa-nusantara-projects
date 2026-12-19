# Food Catalog v1 — Godot Integration

## Included assets
- 36 individual PNG food/drink icons at 64x64 for recipe cards and customer order bubbles.
- 36 individual PNG detail icons at 128x128 for the recipe detail page.
- Metadata CSV maps each art slug to a stable `product_id`, category, type, region, current station proxy, proposed price, preparation duration, and unlock progression.

## Stable product IDs
The original IDs `es_teh`, `es_jeruk`, `kopi_tubruk`, `pisang_goreng`, `nasi_goreng`, and `bakso` are preserved. `es_teh_manis` maps to the existing `es_teh` ID to avoid breaking existing save data and progression.

## Category model
`ProductData.category` remains `food` or `drink` for compatibility with menu/order systems. `dish_type` adds `main_course`, `soup`, `snack`, or `drink`. `region` stores the regional origin/style label.

## Production station limitations
The current project has `drink_counter`, `fryer`, `stove`, and `boiling_pot`. New products are temporarily mapped to those existing facilities. For example, grilled dishes currently use `stove` as a proxy and steamed dishes use `boiling_pot` as a proxy. Do not interpret these as final cooking-facility design. A later production-facility milestone should add dedicated `grill`, `steamer`, and `roaster/oven` stations and remap the relevant ProductData resources.

## Economy and unlock values
The six existing products preserve their existing sale price, duration, station, unlock cost, and business level. The other 30 products use initial balance proposals, not final economic tuning. They should be play-tested and adjusted later.

## Texture handling
Godot should import the new PNGs after opening the project. Keep texture filtering on Nearest for pixel art. The game uses 64x64 icons for small UI and 128x128 icons for the selected-menu detail view.

## Source and provenance
These food icon PNGs were supplied by the project owner in `pixel_food_katalog_v1.zip`. Keep the original master archive and source metadata. This patch does not contain marketplace food assets.
