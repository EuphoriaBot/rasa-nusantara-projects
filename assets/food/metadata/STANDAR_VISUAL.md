# Standar Visual Makanan Rasa Nusantara (sampai 300 menu)

## Spesifikasi aset
| Aspek | Ketentuan |
|---|---|
| Master | gambar asli Gemini 1024x1024 (disimpan di `master/`, jangan dibuang) |
| Ikon | 64x64 (katalog, daftar resep, pesanan) dan 128x128 (detail resep, menu besar) |
| Format | PNG RGBA, transparan, tanpa piksel setengah-transparan |
| Warna | target ketat aset baru: maks. 30 warna (64) / 56 warna (128), tanpa dithering; aset v1 yang sudah ada mengikuti toleransi legacy yang dijelaskan di bawah |
| Outline | cokelat tua 1 piksel, margin kosong min. 1 piksel dari tepi kanvas |
| Sudut | 3/4 top-down (~45 derajat), kamera dan skala sama untuk semua ikon |
| Latar sumber | magenta polos #FF00FF |
| Teks | tidak ada teks di dalam ikon |

## Aturan wadah (menjaga konsistensi 300 menu)
| Jenis | Wadah |
|---|---|
| Makanan kering / camilan | baki anyaman bambu bulat + daun pisang |
| Nasi dan lauk | piring keramik putih berpola bunga di atas daun pisang |
| Sup / kuah | mangkuk keramik putih dengan pita warna + sendok, tanpa baki |
| Masakan rustik daerah timur | mangkuk tanah liat di atas baki anyaman |
| Minuman | gelas bening di atas tatakan kecil + sedotan/sendok |

## Alur produksi satu batch
1. Tambah baris di `catalog.csv` (slug, nama, region, wadah, deskripsi_visual, status `baru`).
2. `python make_prompts.py` -> `PROMPTS.md`.
3. Generate di Gemini, 1 gambar per menu, simpan sebagai `input_gemini/<slug>.jpeg`.
4. `python process_batch.py input_gemini hasil` -> 64x64, 128x128, master, `qa_report.csv`, `qa_sheet_kecil.png`.
5. Cek `qa_report.csv` (kolom status harus OK) dan `qa_sheet_kecil.png` (keterbacaan di 48px dan 32px).
6. Ubah status di katalog jadi `selesai_128` dan isi kolom `product_id`.

## Godot 4
- Project Settings > Rendering > Textures > Canvas Textures > Default Texture Filter = **Nearest**.
- Import tiap PNG dengan preset **2D Pixel** (filter nearest, mipmaps mati, kompresi Lossless). Jangan pakai VRAM compression untuk pixel art.
- Tampilkan di ukuran kelipatan bulat (64 -> 64/128/192 px). Skala pecahan (mis. 1.37x) membuat tepi piksel bergetar.
- `TextureRect`: `texture_filter = Nearest`, `stretch_mode = Keep Aspect Centered`.
- Memori: 300 ikon 128x128 RGBA tidak terkompresi sekitar 20 MB (64x64 sekitar 5 MB). Muat ikon 128 hanya saat panel detail dibuka. Daftar/katalog cukup 64.
- Nama file `level2_...` hanya label usulan. Aturan unlock tetap dari `ProductData`, dan pemetaan memakai kolom `product_id` di `catalog.csv`.


## Toleransi palet untuk aset Food Catalog v1

Audit ulang pada 20 Desember 2026 terhadap 36 ikon 64x64 dan 36 ikon 128x128 menemukan:
- Ikon 64x64 memiliki 30-31 warna RGB opak.
- Ikon 128x128 memiliki 56-57 warna RGB opak.
- Tidak ditemukan piksel alpha setengah-transparan; tepi kanvas tetap transparan.
- Dimensi semua ikon sesuai spesifikasi.

Karena aset v1 sudah dipakai dan telah diperiksa secara visual, aset yang hanya melampaui batas palet sebanyak satu warna dipertahankan sebagai **legacy-approved**. Jangan kuantisasi ulang aset v1 hanya untuk mengurangi satu warna karena dapat mengubah tampilan pixel art yang sudah disetujui. Nilai `OK` pada laporan QA v1 berlaku dengan toleransi legacy ini.

Untuk **semua aset baru mulai Food Catalog v2**, batas 30 warna RGB opak pada 64x64 dan 56 warna RGB opak pada 128x128 kembali wajib dipenuhi. Jangan menandai aset baru `OK` jika melebihi batas tersebut. Hitung warna RGB opak (alpha > 0), bukan memasukkan warna transparan sebagai warna tambahan.
