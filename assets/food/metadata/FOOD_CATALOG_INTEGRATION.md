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


## Metadata source of truth (cleanup v1)

- `data/products/<product_id>.tres` adalah resource runtime Godot dan sumber kebenaran untuk seluruh nilai `ProductData`.
- `product_manifest.json` merupakan manifest terstruktur yang mencerminkan field runtime yang diekspor: ID, nama, kategori, tipe hidangan, region, harga, durasi, stasiun, biaya unlock, level bisnis, dan status awal unlock. Field-field yang dicakup manifest telah dicocokkan dengan seluruh 36 resource `.tres`.
- `catalog.csv` adalah lembar editorial dan produksi aset. Kolom `deskripsi_visual` merupakan prompt/brief gambar, bukan deskripsi yang ditampilkan pemain.
- Kolom `level_usulan` pada CSV adalah rekomendasi editorial untuk kurasi batch, **bukan** persyaratan unlock runtime. Nilai runtime yang berlaku adalah `required_business_level` di `.tres` dan salinannya di `product_manifest.json`. Perbedaan kedua jenis level ini disengaja dan tidak boleh dipakai untuk menimpa progression runtime.
- `description` pada `.tres` adalah deskripsi singkat untuk pemain. Field ini terpisah dari `deskripsi_visual` dan tidak diekspor pada manifest v1.
- ID produk lama harus dipertahankan; khususnya `es_teh_manis` tetap menggunakan ID runtime `es_teh`.

## Kesiapan metadata v1

Pada cleanup 20 Desember 2026, seluruh 36 baris CSV telah memiliki `deskripsi_visual`. Seluruh 36 ID pada CSV, manifest, dan resource produk memiliki pasangan satu-ke-satu tanpa ID duplikat atau resource produk hilang.
