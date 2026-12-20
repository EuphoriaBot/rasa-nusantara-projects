# Food Catalog v1 — Metadata Cleanup Report

Tanggal audit: 20 Desember 2026

## Ruang lingkup

Cleanup ini hanya menyentuh metadata editorial dan dokumentasi katalog. Tidak ada perubahan pada script gameplay, ProductData runtime, save data, product ID, harga, durasi, station, unlock cost, atau required business level. Tidak ada gambar PNG yang diubah.

## Hasil audit

- `catalog.csv`: 36 baris produk, tanpa product ID duplikat.
- `product_manifest.json`: 36 entri; ID cocok satu-ke-satu dengan CSV dan resource produk.
- `data/products/*.tres`: 36 resource produk (di luar `product_catalog.tres`); seluruh ID memiliki resource yang cocok.
- Semua field runtime yang dicakup `product_manifest.json` cocok dengan resource `.tres` yang bersangkutan.
- 17 baris CSV yang sebelumnya kosong pada `deskripsi_visual` kini telah dilengkapi. Hasilnya 36/36 produk memiliki brief visual.
- `level_usulan` di CSV adalah nilai editorial. Nilai itu berbeda dari `required_business_level` pada 19 produk dan bukan input runtime. Nilai unlock resmi tetap di `.tres` dan dicerminkan pada manifest.
- 36 ikon berukuran 64x64 dan 36 ikon berukuran 128x128 tersedia.
- Semua ikon memiliki dimensi sesuai, tepi transparan, dan tidak memiliki piksel alpha parsial.
- Jumlah warna RGB opak v1 berada pada 30-31 warna untuk ikon 64x64 dan 56-57 warna untuk ikon 128x128. Satu warna tambahan pada sebagian aset diterima sebagai toleransi legacy v1; tidak dilakukan kuantisasi ulang agar tampilan aset yang sudah dipakai tidak berubah.

## Perubahan file

1. `catalog.csv` — melengkapi 17 `deskripsi_visual` yang kosong.
2. `STANDAR_VISUAL.md` — menjelaskan toleransi legacy untuk aset v1 dan mempertahankan batas ketat 30/56 untuk aset baru v2.
3. `FOOD_CATALOG_INTEGRATION.md` — menjelaskan sumber kebenaran runtime, manifest, deskripsi pemain, brief visual, dan perbedaan `level_usulan` dari unlock runtime.
4. `FOOD_CATALOG_V1_CLEANUP.md` — mencatat hasil audit, keputusan kompatibilitas aset v1, dan aturan untuk batch v2.

## File yang sengaja tidak diubah

- `product_manifest.json`: seluruh field runtime yang dicakupnya sudah sinkron dengan resource `.tres`.
- `data/products/*.tres`: nilai runtime sudah valid dan tidak diubah.
- `scripts/`, `tests/`, serta seluruh save/progression logic: di luar ruang lingkup cleanup metadata.
- Ikon PNG: dipertahankan persis seperti aset v1 yang sudah digunakan di game.

## Aturan untuk Food Catalog v2

1. Setiap produk baru wajib memiliki brief `deskripsi_visual` sebelum pembuatan gambar.
2. Jangan menggunakan `level_usulan` sebagai unlock runtime. Isi `required_business_level` pada resource produk dan manifest secara eksplisit.
3. Pertahankan product ID stabil dan unik.
4. Setiap produk baru harus memiliki ikon 64x64 dan 128x128.
5. Untuk aset baru, batas palet tetap maksimal 30 warna RGB opak (64x64) dan 56 warna RGB opak (128x128), tanpa dithering atau alpha parsial.
6. Periksa keterbacaan aset pada ukuran 48px dan 32px sebelum statusnya dinyatakan selesai.
7. Setelah metadata dan resource baru dibuat, jalankan validasi ProductData, ProductCatalog, ProductUnlock, Cooking, dan Customer Order.
