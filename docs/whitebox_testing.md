# Pengujian White Box — FinMate

| Atribut | Keterangan |
|---|---|
| Aplikasi | FinMate — Personal Finance Tracker (Flutter + FastAPI + Supabase) |
| Repositori | `github.com/janfredd/FinMate` |
| Commit yang diuji | `6655838` — *Fix: disable R8 minify for release APK build* |
| Tanggal pengujian | 6 Desember 2026 |
| Metode | Analisis alur kendali, basis path testing, branch coverage |
| Lingkungan | Windows 11, Python 3.12.6, pytest 8.3.4, Flutter test runner, SQLite |
| Disusun oleh | Fauzan Fayzul Haq |
| NIM | 11241028 |
| Mata kuliah | IPPL B |

## 1. Ringkasan hasil

| Kelompok | Jumlah skenario | Lulus | Temuan |
|---|---:|---:|---:|
| Parser backend (`parsers.py`) | 28 | 25 | 3 |
| Keamanan dan pembayaran (`security.py`, `payment.py`) | 16 | 15 | 1 |
| Notifikasi budget (`budget_service.py`) | 5 | 4 | 1 |
| Parser suara (`ai_service.py`) | 10 | 9 | 1 |
| Parser struk Flutter (`receipt_parser.dart`) | 3 | 3 | 0 |
| **Total** | **62** | **56** | **6** |

Selain 62 skenario di atas, dua kelemahan ditemukan melalui inspeksi kode dan tidak dihitung sebagai kasus eksekusi: perbedaan perilaku `detect_type` antara backend dan Dart (F7) serta kunci Fernet acak saat `ENCRYPTION_KEY` kosong (F8).

Regression suite `pytest tests/test_api.py` lulus 3/3 dan `flutter test` lulus 3/3 pada commit yang sama.

## 2. Ruang lingkup kode

| Berkas | Fungsi yang dianalisis | Alasan dipilih |
|---|---|---|
| `backend/app/services/parsers.py` | `_to_number`, `_pick_amount`, `parse_amount`, `_iso_date`, `parse_date`, `detect_type`, `extract_merchant` | Inti ekstraksi nominal, tanggal, dan tipe dari struk/email bank |
| `backend/app/core/security.py` | `hash_password`, `verify_password`, `create_access_token`, `decode_token`, `encrypt_token`, `decrypt_token` | Menjaga autentikasi dan token OAuth Gmail |
| `backend/app/core/deps.py` | `get_current_user_id` | Gerbang seluruh endpoint terproteksi |
| `backend/app/services/budget_service.py` | `spend_for`, `check_and_notify` | Menentukan notifikasi 80% dan 100% |
| `backend/app/api/routers/payment.py` | `_order_id`, `_user_id_from_order`, `_verify_signature` | Menghubungkan order Midtrans ke pengguna dan memvalidasi webhook |
| `backend/app/services/ai_service.py` | `_parse_amount`, `_extract_json_object`, `parse_voice_transaction` | Mengubah ucapan menjadi nominal, merchant, kategori |
| `finmate_flutter/lib/core/receipt_parser.dart` | `parseReceipt`, `_pickAmount`, `parseDate`, `_detectType` | OCR on-device; duplikat logika backend |

## 3. Metode

1. **Statement coverage.** Setiap baris pada fungsi yang diuji dijalankan minimal satu kali.
2. **Branch coverage.** Setiap cabang `if`, `elif`, ternary, dan blok `except` diuji pada kondisi benar dan salah bila dapat dicapai.
3. **Basis path testing.** Graf alur kendali disusun, kompleksitas siklomatis dihitung dengan `V(G) = E − N + 2`, lalu sejumlah `V(G)` jalur independen diuji.
4. **Data flow.** Nilai batas dan format alternatif (Rupiah, dolar, pemisah ribuan, tanggal ISO, dd/mm/yyyy, nama bulan) dipakai sebagai masukan.

Kriteria lulus: keluaran aktual sama dengan keluaran yang ditetapkan spesifikasi. Bila implementasi menyimpang dari spesifikasi, kasus dicatat sebagai **Temuan**, bukan dipaksa lulus.

## 4. Analisis dan kasus uji

### 4.1 `parse_date` — empat pola tanggal

Kode yang diuji (`backend/app/services/parsers.py`, baris 138–159):

```python
def _iso_date(y, m, d):
    if m < 1 or m > 12 or d < 1 or d > 31:
        return None
    return f"{y:04d}-{m:02d}-{d:02d}"

def parse_date(text):
    m = DATE_RES[0].search(text)          # YYYY-MM-DD
    if m: return _iso_date(...)
    m = DATE_RES[1].search(text)          # dd/mm/yyyy
    if m: return _iso_date(...)
    m = DATE_RES[2].search(text)          # dd/mm/yy
    if m: return _iso_date(...)
    m = DATE_RES[3].search(text)          # dd NamaBulan yyyy
    if m:
        month = MONTH_MAP.get(...)
        if month: return _iso_date(...)
    return None
```

**Graf alur kendali**

```text
        (1) mulai
           |
           v
  (2) pola ISO cocok? --ya--> (3) return _iso_date ----+
           | tidak                                    |
           v                                          |
  (4) pola dd/mm/yyyy cocok? --ya--> (5) return -------+
           | tidak                                    |
           v                                          |
  (6) pola dd/mm/yy cocok? --ya--> (7) return ---------+
           | tidak                                    |
           v                                          |
  (8) pola dd Bulan yyyy cocok? --ya--> (9) bulan valid? --ya--> (10) return --+
           | tidak                          | tidak                            |
           +--> (11) return None <-----------+                                 |
                                  |                                            |
                                  +--------------------------------------------+
                                                       v
                                                  (12) selesai
```

Jumlah simpul `N = 12`, sisi `E = 16`, sehingga `V(G) = 16 − 12 + 2 = 6`. Enam jalur basis:

| Jalur | Rute | Kondisi |
|---|---|---|
| P1 | 1-2-3-12 | Tanggal ISO ditemukan |
| P2 | 1-2-4-5-12 | Tanggal `dd/mm/yyyy` ditemukan |
| P3 | 1-2-4-6-7-12 | Tanggal `dd/mm/yy` ditemukan |
| P4 | 1-2-4-6-8-9-10-12 | Tanggal dengan nama bulan valid |
| P5 | 1-2-4-6-8-9-11-12 | Nama bulan tidak dikenal |
| P6 | 1-2-4-6-8-11-12 | Tidak ada pola tanggal |

**Kasus uji**

| ID | Masukan | Hasil diharapkan | Hasil aktual | Jalur | Status |
|---|---|---|---|---|---|
| WB-01 | `2026-10-01` | `2026-10-01` | `2026-10-01` | P1 | Lulus |
| WB-02 | `03/11/2026` | `2026-11-03` | `2026-11-03` | P2 | Lulus |
| WB-03 | `3-11-26` | `2026-11-03` | `2026-11-03` | P3 | Lulus |
| WB-04 | `1 Oktober 2026` | `2026-10-01` | `2026-10-01` | P4 | Lulus |
| WB-05 | `1 Foo 2026` | `None` | `None` | P5 | Lulus |
| WB-06 | `tanpa tanggal` | `None` | `None` | P6 | Lulus |
| WB-07 | `2026-13-01` | `None` | `None` | P1 (bulan tidak sah) | Lulus |
| WB-08 | `2026-02-30` | `None` | `2026-02-30` | P1 | **F1** |

Cakupan cabang: 6/6 (100%). Cakupan jalur basis: 6/6.

**F1 — validasi tanggal tidak memeriksa jumlah hari per bulan.** `_iso_date` hanya memeriksa `1 ≤ bulan ≤ 12` dan `1 ≤ hari ≤ 31`. Tanggal seperti 30 Februari atau 31 April lolos. Dampak: hasil OCR dapat mengisi tanggal yang tidak ada; `DateTime.tryParse` di Dart menormalkan tanggal tersebut sehingga bisa bergeser ke bulan berikutnya. Rekomendasi: gunakan `datetime.date(y, m, d)` di dalam blok `try/except ValueError`.

### 4.2 `_to_number` dan `_pick_amount` — ekstraksi nominal

`_to_number` menormalkan pemisah ribuan dan desimal. `_pick_amount` memberi skor setiap baris berdasarkan konteks (`saldo` = 5, `admin` = 10, `nominal` = 100, `total` = 85, `transfer` = 75, simbol mata uang = 40) lalu memilih nilai dengan skor tertinggi; bila skor sama, nilai terbesar dipilih.

Kompleksitas siklomatis: `_to_number` memiliki 7 titik keputusan (`V = 8`), `_pick_amount` memiliki 8 titik keputusan (`V = 9`). Cabang `best is None`, `skor lebih besar`, `skor sama dan nilai lebih besar`, serta `skor lebih kecil` diuji terpisah.

**Kasus uji `_to_number`**

| ID | Masukan | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|
| WB-09 | `50.000` | `50000.0` | `50000.0` | Lulus |
| WB-10 | `50,000.00` | `50000.0` | `50000.0` | Lulus |
| WB-11 | `1.234,56` | `1234.56` | `1234.56` | Lulus |
| WB-12 | `12,50` | `12.5` | `12.5` | Lulus |
| WB-13 | `12,5` | `12.5` | `125.0` | **F2** |
| WB-14 | `1.234.567` | `1234567.0` | `1234567.0` | Lulus |
| WB-15 | `50000` | `50000.0` | `50000.0` | Lulus |
| WB-16 | string kosong | `None` | `None` | Lulus |
| WB-17 | `abc` | `None` | `None` | Lulus |

**Kasus uji `parse_amount`**

| ID | Masukan | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|
| WB-18 | `Total Rp 50.000` | `50000.0` | `50000.0` | Lulus |
| WB-19 | `$12.34` | `12.34` | `12.34` | Lulus |
| WB-20 | `Biaya Admin Rp2.500` + `Total Rp102.500` + `Saldo Rp900.000` | `102500.0` (total, bukan saldo) | `102500.0` | Lulus |
| WB-21 | `Nominal` + `Rp100.000` | `100000.0` | `100000.0` | Lulus |
| WB-22 | `1.234.567` tanpa label/mata uang | `None` | `None` | Lulus |
| WB-23 | `-Rp 5.000` | ditolak atau `None` | `5000.0` | **F3** |

Cakupan cabang: `_to_number` 8/8, `_pick_amount` 9/9. Uji tie-break `Rp 20.000 Rp 10.000` dan `Rp 10.000 Rp 20.000` keduanya menghasilkan `20000.0`, sesuai aturan “skor sama, ambil nilai terbesar”.

**F2 — desimal satu digit salah ditafsirkan.** `_to_number` hanya menganggap koma sebagai desimal bila kelompok terakhir tepat dua digit. `12,5` diubah menjadi `125`, bukan `12,5`. Format ini jarang pada struk Indonesia, tetapi bisa muncul dari input manual atau teks berbahasa Inggris. Rekomendasi: bedakan berdasarkan jumlah digit di belakang koma dan konteks mata uang, atau gunakan pustaka parsing lokal.

**F3 — tanda negatif diabaikan.** Regex nominal tidak menangkap tanda minus, sehingga `-Rp 5.000` menjadi `+5000`. Untuk transaksi refund atau koreksi, nilai bisa tersimpan dengan arah yang salah. Rekomendasi: tangkap `-?` sebelum simbol mata uang dan teruskan informasinya ke tipe transaksi.

### 4.3 `detect_type` — klasifikasi pemasukan/pengeluaran

Kode backend:

```python
is_income = any(k in t for k in income)
is_expense = any(k in t for k in expense)
if is_income and not is_expense:
    return "income"
return "expense"
```

`V(G) = 2` (satu keputusan + jalur default), dengan dua jalur basis: kata kunci pemasukan saja, dan semua kondisi lainnya.

| ID | Masukan | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|
| WB-24 | `Transfer masuk gaji` | `income` | `income` | Lulus |
| WB-25 | `Pembayaran QRIS` | `expense` | `expense` | Lulus |
| WB-26 | `dana masuk dari refund` | `income` | `income` | Lulus |
| WB-27 | `transfer masuk lalu pembayaran` | `expense` (ada kata kunci pengeluaran) | `expense` | Lulus |
| WB-28 | `hello world` tanpa kata kunci | `expense` menurut implementasi backend | `expense` | Lulus |

**F7 — backend dan Dart tidak konsisten.** `_detectType` pada `receipt_parser.dart` mengembalikan `null` bila tidak ada kata kunci, sedangkan backend mengembalikan `"expense"`. Akibatnya teks netral dari OCR tidak mengubah tipe (tetap default aplikasi), tetapi teks netral dari email bank selalu dicatat sebagai pengeluaran. Rekomendasi: satukan aturan pada satu spesifikasi dan tambahkan uji paritas.

### 4.4 Keamanan token dan pembayaran

`decode_token` memiliki `V(G) = 2` (jalur sukses dan `except JWTError`). `_verify_signature` tidak memiliki percabangan (`V = 1`); keamanannya bergantung pada perbandingan `hmac.compare_digest`. `_user_id_from_order` memiliki `V(G) = 5` (prefix `FM-`, panjang UUID, prefix lama `FINMATE-`, serta dua jalur gagal).

| ID | Fungsi | Masukan / aksi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| WB-29 | `hash_password` | Hash `secret123` | Berbeda dari teks asli | Berbeda (bcrypt) | Lulus |
| WB-30 | `verify_password` | Password benar | `True` | `True` | Lulus |
| WB-31 | `verify_password` | Password salah | `False` | `False` | Lulus |
| WB-32 | `decode_token` | Token valid | `user-1` | `user-1` | Lulus |
| WB-33 | `decode_token` | Token diubah satu karakter | `None` | `None` | Lulus |
| WB-34 | `decode_token` | Token kedaluwarsa | `None` | `None` | Lulus |
| WB-35 | `decode_token` | Token valid tanpa klaim `sub` | `None` | `"None"` (string) | **F4** |
| WB-36 | `encrypt_token` / `decrypt_token` | Round-trip | Teks sama | Sama | Lulus |
| WB-37 | `decrypt_token` | Cipher tidak valid | `""` | `""` | Lulus |
| WB-38 | `_verify_signature` | Signature SHA-512 benar | `True` | `True` | Lulus |
| WB-39 | `_verify_signature` | Signature salah | `False` | `False` | Lulus |
| WB-40 | `_order_id` / `_user_id_from_order` | UUID pengguna | ID kembali sama, ≤ 50 karakter | Sama, 49 karakter | Lulus |
| WB-41 | `_user_id_from_order` | Order lama `FINMATE-user-1-999` | `user-1` | `user-1` | Lulus |
| WB-42 | `_user_id_from_order` | `FM-abc-1` (panjang salah) | `None` | `None` | Lulus |
| WB-43 | `_user_id_from_order` | `FINMATE--123` (UID kosong) | `None` | `None` | Lulus |
| WB-44 | `_user_id_from_order` | Prefix asing `X-1` | `None` | `None` | Lulus |

Catatan WB-40: panjang `order_id` aktual adalah 49 karakter untuk UUID 36 karakter (`FM-` + 32 karakter tanpa tanda hubung + `-` + 13 digit milidetik = 49). Hasil pengujian menunjukkan `len(order_id) ≤ 50` bernilai benar, sehingga batas Midtrans terpenuhi.

**F4 — token tanpa `sub` menghasilkan string `"None"`.** `decode_token` melakukan `str(payload.get("sub"))`. Bila klaim tidak ada, hasilnya adalah string `"None"` yang bernilai truthy, sehingga `get_current_user_id` menganggap token sah dan meneruskan `uid="None"`. Data pengguna lain tidak bocor karena query memakai `id="None"`, tetapi token cacat seharusnya ditolak dengan 401. Rekomendasi:

```python
sub = payload.get("sub")
return str(sub) if sub else None
```

### 4.5 `check_and_notify` — ambang budget dan deduplikasi

Fungsi menghitung `pct = spent / amount × 100`, memilih pesan untuk `pct ≥ 100` atau `pct ≥ 80`, lalu menyimpan insight bila pesan yang sama belum ada dalam keadaan belum dibaca. `V(G) = 7`.

| ID | Kondisi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|
| WB-45 | Pemakaian 79% | Tidak ada insight | 0 insight | Lulus |
| WB-46 | Pemakaian 80% | Insight `Budget warning` | 1 insight, teks sesuai | Lulus |
| WB-47 | Pemakaian 100% | Insight `Budget exceeded` | 1 insight baru | Lulus |
| WB-48 | Panggil ulang saat insight belum dibaca | Tidak ada duplikat | Jumlah tetap 2 | Lulus |
| WB-49 | Tandai insight dibaca, lalu panggil ulang | Tidak ada duplikat baru | Jumlah menjadi 3 | **F6** |

Cakupan jalur basis: 6/7 (86%). Jalur `amount = 0` tidak diuji karena skema API menolak nominal nol; jalur kategori tidak ditemukan juga tidak tercapai melalui API valid.

**F6 — deduplikasi hanya berlaku untuk insight yang belum dibaca.** Setelah pengguna membaca notifikasi, transaksi berikutnya dengan pesan identik membuat insight yang sama lagi. Dampak: notifikasi berulang meski tidak ada perubahan pemakaian. Rekomendasi: simpan penanda `last_notified_pct` per budget atau cek riwayat berdasarkan periode, bukan hanya status `is_read`.

### 4.6 `_parse_amount` dan `_extract_json_object` — parser suara

`_parse_amount` menormalkan nilai dari model AI. `V(G) = 7`. `_extract_json_object` mengambil objek JSON pertama dari balasan model; `V(G) = 3`, tetapi jalur “JSON valid bukan objek” praktis tidak tercapai karena fungsi selalu memotong teks dari `{` sampai `}`.

| ID | Fungsi | Masukan | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| WB-50 | `_parse_amount` | `50000` (integer) | `50000.0` | `50000.0` | Lulus |
| WB-51 | `_parse_amount` | `50.000` | `50000.0` | `50000.0` | Lulus |
| WB-52 | `_parse_amount` | `Rp 50.000` | `50000.0` | `50000.0` | Lulus |
| WB-53 | `_parse_amount` | `1,234.56` | `1234.56` | `1.23456` | **F5** |
| WB-54 | `_parse_amount` | `50,000` | `50000.0` | `50000.0` | Lulus |
| WB-55 | `_parse_amount` | `1.234.567` | `1234567.0` | `1234567.0` | Lulus |
| WB-56 | `_parse_amount` | `abc` | `0.0` | `0.0` | Lulus |
| WB-57 | `_parse_amount` | `None` | `0.0` | `0.0` | Lulus |
| WB-58 | `_extract_json_object` | JSON berpagar (fenced code) | Dict hasil ekstraksi | Dict benar | Lulus |
| WB-59 | `_extract_json_object` | Teks tanpa JSON | `ValueError` | `ValueError` | Lulus |

**F5 — format ribuan Amerika salah dibaca.** Untuk `1,234.56`, kode menghapus titik lalu mengganti koma dengan titik, menghasilkan `1.23456`. Fungsi mengasumsikan format Indonesia. Dampak: perintah suara “one thousand two hundred thirty four point five six” bisa menjadi Rp1,23. Rekomendasi: tentukan format berdasarkan posisi pemisah terakhir, seperti yang sudah dilakukan `_to_number` di `parsers.py`.

### 4.7 `receipt_parser.dart` — paritas OCR on-device

Parser Dart adalah cermin `parsers.py`. Tiga unit test pada `finmate_flutter/test/widget_test.dart` dijalankan dengan `flutter test`:

| ID | Skenario | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|
| WB-60 | Struk `TOKO MAJU`, `Total: Rp 50.000`, `2026-10-01` | Total 50000, merchant mengandung `TOKO`, tanggal ISO | Sesuai | Lulus |
| WB-61 | `Total $12.34` | `12.34` | `12.34` | Lulus |
| WB-62 | Screenshot transfer BCA dengan nominal, admin, total, saldo | Total 100000, merchant `BUDI SANTOSO`, tanggal `2026-11-03`, tipe `expense` | Sesuai | Lulus |

Cakupan baris Dart tidak diinstrumentasi pada pengujian ini. Karena logika dipisah ke banyak helper privat, pengukuran cakupan memerlukan `flutter test --coverage` dan perlakuan khusus untuk fungsi privat.

## 5. Ringkasan cakupan

| Fungsi | V(G) | Jalur basis diuji | Cakupan |
|---|---:|---:|---:|
| `parse_date` | 6 | 6 | 100% |
| `_to_number` | 8 | 8 | 100% |
| `_pick_amount` / `parse_amount` | 9 | 9 | 100% |
| `detect_type` (backend) | 2 | 2 | 100% |
| `decode_token` | 2 | 2 | 100% |
| `_verify_signature` | 1 | 1 | 100% |
| `_user_id_from_order` | 5 | 5 | 100% |
| `check_and_notify` | 7 | 6 | 86% |
| `_parse_amount` | 7 | 7 | 100% |
| `_extract_json_object` | 3 | 2 | 67% |

Seluruh pernyataan pada fungsi yang diuji dijalankan minimal satu kali. Tiga jalur tidak tercapai: `amount = 0`, kategori tidak ditemukan pada `check_and_notify`, dan objek non-dict pada `_extract_json_object`.

## 6. Daftar temuan

| ID | Lokasi | Temuan | Tingkat | Rekomendasi |
|---|---|---|---|---|
| F1 | `parsers.py::_iso_date` | Tanggal tidak valid secara kalender (30 Februari) diterima | Sedang | Validasi dengan `datetime.date` dan tangani `ValueError` |
| F2 | `parsers.py::_to_number` | `12,5` menjadi `125` | Rendah | Deteksi desimal satu digit atau gunakan aturan lokal eksplisit |
| F3 | `parsers.py::_pick_amount` | Tanda minus diabaikan (`-Rp 5.000` → `5000`) | Sedang | Tangkap tanda negatif dan petakan ke tipe transaksi |
| F4 | `security.py::decode_token` | Token tanpa `sub` menghasilkan string `"None"` | Sedang | Kembalikan `None` bila `sub` kosong |
| F5 | `ai_service.py::_parse_amount` | `1,234.56` menjadi `1.23456` | Sedang | Samakan logika dengan `_to_number` |
| F6 | `budget_service.py::check_and_notify` | Notifikasi sama muncul lagi setelah insight dibaca | Rendah | Simpan status notifikasi per periode/budget |
| F7 | `parsers.py` vs `receipt_parser.dart` | Teks netral: backend `expense`, Dart `null` | Rendah | Satukan spesifikasi dan tambah uji paritas |
| F8 | `security.py::_fernet` | `ENCRYPTION_KEY` kosong menghasilkan kunci acak per proses, meski komentar menyebut deterministik | Tinggi | Gagal saat start bila kunci kosong di produksi; jangan pernah membuat kunci acak |

**F8 — kunci enkripsi acak saat konfigurasi kosong.** `_fernet()` memanggil `Fernet.generate_key()` bila `ENCRYPTION_KEY` tidak diisi. Kunci hanya hidup di memori proses, sehingga token Gmail tidak dapat didekripsi setelah restart dan setiap worker memakai kunci berbeda. Rekomendasi: hentikan aplikasi saat start jika `ENCRYPTION_KEY` kosong di produksi.

## 7. Kesimpulan

Dari 62 skenario white box, 56 lulus dan 6 mengungkap kelemahan. Parser, autentikasi, verifikasi webhook, dan notifikasi budget berjalan sesuai rancangan; cakupan jalur basis mencapai 100% pada delapan dari sepuluh fungsi.

Temuan paling berdampak adalah F8 (kunci enkripsi acak) dan F1 (tanggal tidak valid) karena dapat merusak data tanpa pesan kesalahan. F2, F3, dan F5 sebaiknya diperbaiki bersama agar backend, parser suara, dan parser Dart memakai aturan angka yang sama. F4 dan F6 dapat diperbaiki tanpa mengubah kontrak API.
