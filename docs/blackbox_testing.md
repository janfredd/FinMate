# Pengujian Black Box — FinMate

| Atribut | Keterangan |
|---|---|
| Aplikasi | FinMate — Personal Finance Tracker (Flutter + FastAPI + Supabase) |
| Repositori | `github.com/janfredd/FinMate` |
| Commit yang diuji | `6655838` — *Fix: disable R8 minify for release APK build* |
| Tanggal pengujian | 6 Desember 2026 |
| Metode | Equivalence partitioning, boundary value analysis, decision table, pengujian API end-to-end |
| Lingkungan | Windows 11, Python 3.12.6, pytest 8.3.4, FastAPI TestClient, SQLite, Flutter test runner |
| Disusun oleh | Fauzan Fayzul Haq |
| NIM | 11241028 |
| Mata kuliah | IPPL B |

## 1. Ringkasan hasil

| Kelompok | Jumlah | Lulus | Gagal |
|---|---:|---:|---:|
| Kasus API otomatis (BB-01 s.d. BB-43) | 43 | 43 | 0 |
| Regression test backend (`pytest tests/test_api.py`) | 3 | 3 | 0 |
| Unit test Flutter (`flutter test`) | 3 | 3 | 0 |
| Skenario antarmuka manual (BB-UI-01 s.d. BB-UI-10) | 10 | — | — |

Seluruh kasus API yang dieksekusi memberikan hasil sesuai kontrak endpoint. Sepuluh skenario antarmuka pada Bagian 6 disusun sebagai skrip uji manual; skenario tersebut tidak termasuk dalam eksekusi otomatis dan karena itu tidak diberi status lulus/gagal.

## 2. Tujuan dan ruang lingkup

Pengujian ini memeriksa perilaku sistem dari sisi luar tanpa melihat implementasi internal:

1. Kontrak request/response seluruh endpoint utama: autentikasi, profil, kategori, transaksi, dashboard, budget, AI, pembayaran, dan penghapusan akun.
2. Validasi masukan pada batas nilai yang ditentukan skema Pydantic dan aturan bisnis.
3. Pembatasan akses berbasis peran (pengguna biasa vs Premium) dan kepemilikan data.
4. Alur antarmuka utama Flutter sebagai skrip uji manual: daftar, masuk, tambah transaksi, OCR, budget, pembayaran Premium, ekspor, dan hapus akun.

Di luar ruang lingkup: pengujian beban, pengujian penetrasi, pengujian perangkat fisik, dan integrasi langsung ke Supabase produksi. Pengujian memakai basis data SQLite terpisah (`verify_bb.db`) agar data produksi tidak tersentuh.

## 3. Metode pengujian

### 3.1 Equivalence partitioning

| Parameter | Kelas valid | Kelas tidak valid |
|---|---|---|
| `email` | Format email valid dan belum terdaftar | Format salah; sudah terdaftar |
| `password` | Panjang 6–128 karakter | Kurang dari 6; lebih dari 128 |
| `amount` transaksi | Angka > 0 | 0; negatif; bukan angka (ditolak di UI) |
| `type` transaksi | `income` atau `expense` | Nilai lain (`transfer`, string kosong) |
| `category_id` | ID kategori milik pengguna atau kategori default | ID milik pengguna lain; ID tidak ada |
| `period` budget | `monthly` atau `weekly` | Nilai lain |
| `question` AI | 1–2000 karakter | Kosong; lebih dari 2000 karakter |
| Status pengguna | Premium / non-premium | — |

### 3.2 Boundary value analysis

| Variabel | Nilai batas | Perilaku yang diharapkan | Dibuktikan oleh |
|---|---|---|---|
| `amount` transaksi | 0 | Ditolak (422) | BB-18 |
| `amount` transaksi | 0,01 | Diterima (201) | Desain skema `gt=0` |
| `amount` transaksi | −5 | Ditolak (422) | BB-19 |
| `password` | 5 karakter | Ditolak (422) | BB-05 |
| `password` | 6 karakter | Diterima (201) | BB-02 |
| Kuota AI harian | 3 pesan | Diterima (200) | BB-36 |
| Kuota AI harian | 4 pesan | Ditolak (403) | BB-37 |
| Persentase budget | 79% | Tidak ada notifikasi | Pengujian white box |
| Persentase budget | 80% | Peringatan | BB-31 |
| Persentase budget | 100% | Peringatan terlampaui | BB-32 |
| `limit` daftar transaksi | 0 | Daftar kosong, status 200 | BB-21 |

### 3.3 Decision table

**Login**

| Email terdaftar | Password benar | Hasil | Dibuktikan oleh |
|---|---|---|---|
| Ya | Ya | 200 + token | BB-07 |
| Ya | Tidak | 401 `Invalid credentials` | BB-06 |
| Tidak | Ya/Tidak | 401 `Invalid credentials` | Inspeksi kode `auth.py` |

**Akses AI untuk pengguna non-premium**

| Pesan ke-1 | Pesan ke-2 | Pesan ke-3 | Pesan ke-4 | Hasil |
|---|---|---|---|---|
| 200 | 200 | 200 | 403 | BB-36, BB-37 |

**Ekspor CSV**

| Status pengguna | Hasil | Dibuktikan oleh |
|---|---|---|
| Non-premium | 403 + pesan upgrade | BB-33 |
| Premium | 200 + `text/csv` | BB-34, BB-35 |

### 3.4 Pengujian API end-to-end

Kasus dijalankan dengan `fastapi.testclient.TestClient` terhadap aplikasi asli, bukan mock. Setiap kasus membuat pengguna baru dengan email acak, lalu memanggil endpoint melalui HTTP. Status, isi JSON, dan header dibandingkan dengan hasil yang diharapkan. Variabel lingkungan AI dan Midtrans dikosongkan agar pengujian tidak memanggil layanan berbayar dan tetap deterministik.

## 4. Lingkungan eksekusi

| Komponen | Nilai |
|---|---|
| Sistem operasi | Windows 11 |
| Runtime backend | Python 3.12.6 (virtual environment `backend/venv`) |
| Framework | FastAPI, SQLAlchemy, Pydantic v2 |
| Basis data uji | SQLite `backend/verify_bb.db` |
| Klien uji | `fastapi.testclient.TestClient` |
| Regression suite | `pytest tests/test_api.py` |
| Klien Flutter | `flutter test` (Dart VM) |
| Konfigurasi | `GROQ_API_KEY=""`, `MIDTRANS_SERVER_KEY=""`, JWT secret uji |

## 5. Hasil pengujian API

### 5.1 Kesehatan sistem, autentikasi, dan profil

| ID | Skenario | Masukan / aksi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| BB-01 | Health check | `GET /health` | 200 `{"status":"ok"}` | 200 | Lulus |
| BB-02 | Registrasi valid | Email baru, password `secret123` | 201 + `access_token` | 201 | Lulus |
| BB-03 | Registrasi email duplikat | Email yang sudah terdaftar | 400 `Email already registered` | 400 | Lulus |
| BB-04 | Registrasi email salah format | `bukan-email` | 422 | 422 | Lulus |
| BB-05 | Registrasi password pendek | `123` (3 karakter) | 422 | 422 | Lulus |
| BB-06 | Login password salah | Email benar, password salah | 401 | 401 | Lulus |
| BB-07 | Login benar | Email dan password benar | 200 + token | 200 | Lulus |
| BB-08 | Profil tanpa token | `GET /user/profile` tanpa header | 401 | 401 | Lulus |
| BB-09 | Profil dengan token rusak | `Bearer abc` | 401 | 401 | Lulus |
| BB-10 | Profil dengan token valid | `GET /user/profile` | 200 + data pengguna | 200 | Lulus |
| BB-11 | Ubah nama | `PUT /user/profile {"name":"Budi"}` | 200, nama menjadi `Budi` | `Budi` | Lulus |
| BB-12 | Ubah email ke milik pengguna lain | Email akun kedua | 400 `Email already in use` | 400 | Lulus |

### 5.2 Kategori dan transaksi

| ID | Skenario | Masukan / aksi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| BB-13 | Daftar kategori awal | `GET /categories` | 8 kategori default | 8 | Lulus |
| BB-14 | Buat kategori khusus | `POST /categories {"name":"Kopi"}` | 201 | 201 | Lulus |
| BB-15 | Ubah kategori default | `PUT /categories/{id}` pada kategori default | 404 | 404 | Lulus |
| BB-16 | Buat transaksi valid | Expense Rp50.000, kategori default | 201 + objek transaksi | 201 | Lulus |
| BB-17 | Tipe transaksi tidak valid | `type="transfer"` | 422 | 422 | Lulus |
| BB-18 | Nominal nol | `amount=0` | 422 | 422 | Lulus |
| BB-19 | Nominal negatif | `amount=-5` | 422 | 422 | Lulus |
| BB-20 | Daftar transaksi | `GET /transactions` | 200 + daftar | 200 | Lulus |
| BB-21 | Batas `limit=0` | `GET /transactions?limit=0` | 200 + daftar kosong | 200, kosong | Lulus |
| BB-22 | Cari transaksi yang ada | `q=Warung` | 1 hasil | 1 | Lulus |
| BB-23 | Cari transaksi tidak ada | `q=tidakada` | 0 hasil | 0 | Lulus |
| BB-24 | Ubah transaksi milik pengguna lain | Token akun kedua, ID transaksi akun pertama | 404 | 404 | Lulus |
| BB-25 | Ubah nominal transaksi | `amount=60000` | 60000 | 60000 | Lulus |
| BB-26 | Ringkasan total pengeluaran | `GET /dashboard/summary` | `total_expense=60000` | 60000 | Lulus |
| BB-27 | Saldo dashboard | `GET /dashboard/summary` | `balance=-60000` | −60000 | Lulus |
| BB-28 | Rincian pengeluaran per kategori | `GET /dashboard/expense-breakdown` | 1 kategori | 1 | Lulus |

Catatan BB-21: `limit=0` tidak ditolak, tetapi menghasilkan daftar kosong. Perilaku ini konsisten dengan SQL `LIMIT 0`, namun tidak didokumentasikan di README.

### 5.3 Budget, insight, dan AI

| ID | Skenario | Masukan / aksi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| BB-29 | Buat budget | Kategori default, nominal Rp100.000, periode Oktober 2026 | 201 | 201 | Lulus |
| BB-30 | Persentase pemakaian 85% | Pengeluaran Rp85.000 dari budget Rp100.000 | `pct=85` | 85 | Lulus |
| BB-31 | Notifikasi ambang 80% | `GET /insights` setelah pemakaian 85% | Insight `Budget warning` | Ada | Lulus |
| BB-32 | Persentase melewati 100% | Tambah pengeluaran Rp20.000 (total 105%) | `pct=105` | 105 | Lulus |
| BB-33 | Ekspor CSV non-premium | `GET /transactions/export` | 403 + pesan Premium | 403 | Lulus |
| BB-34 | Ekspor CSV premium | Status pengguna diubah menjadi Premium | 200 | 200 | Lulus |
| BB-35 | Format CSV | Header hasil ekspor | `date,type,amount,category,merchant,note,source` | Sesuai | Lulus |
| BB-36 | Kuota AI 3 pesan | `POST /ai/chat` tiga kali | 200, 200, 200 | 200, 200, 200 | Lulus |
| BB-37 | Kuota AI pesan ke-4 | `POST /ai/chat` keempat pada akun non-premium baru | 403 + pesan upgrade | 403 | Lulus |
| BB-38 | Parse voice tanpa API key | `POST /ai/parse-voice` | 422 `Layanan AI belum dikonfigurasi` | 422 | Lulus |

Catatan BB-36/BB-37: pengujian kuota dijalankan pada akun non-premium terpisah agar tidak terpengaruh perubahan status Premium pada BB-34. Hasil terisolasi: `[200, 200, 200, 403]`.

### 5.4 Premium, pembayaran, dan penghapusan akun

| ID | Skenario | Masukan / aksi | Hasil diharapkan | Hasil aktual | Status |
|---|---|---|---|---|---|
| BB-39 | Cek status order milik pengguna lain | Order ID milik UUID lain | 403 | 403 | Lulus |
| BB-40 | Checkout tanpa server key Midtrans | `POST /payments/checkout` nominal Rp50.000 | 500 + pesan konfigurasi | 500 | Lulus |
| BB-41 | Webhook dengan signature salah | `signature_key="x"` | 403 `Invalid signature` | 403 | Lulus |
| BB-42 | Hapus akun | `DELETE /user/account` | 200, seluruh data terhapus | 200 | Lulus |
| BB-43 | Profil setelah akun dihapus | `GET /user/profile` dengan token lama | 404 `User not found` | 404 | Lulus |

## 6. Skenario pengujian antarmuka (manual)

Tabel berikut adalah skrip uji manual untuk aplikasi Flutter pada emulator atau perangkat Android. Kolom status diisi `Manual` karena eksekusi otomatis pada dokumen ini hanya mencakup API dan parser; skrip ini dijalankan penguji pada perangkat.

| ID | Layar | Aksi | Hasil yang diharapkan | Status |
|---|---|---|---|---|
| BB-UI-01 | Auth | Daftar dengan email baru dan password 6 karakter | Masuk ke shell utama, token tersimpan | Manual |
| BB-UI-02 | Auth | Daftar dengan email `bukan-email` | Pesan kesalahan dari server, tetap di layar Auth | Manual |
| BB-UI-03 | Auth | Login dengan password salah | Pesan `Invalid credentials`, tombol aktif kembali | Manual |
| BB-UI-04 | Tambah transaksi | Isi nominal `0` lalu simpan | Snackbar `Masukkan nominal yang valid` | Manual |
| BB-UI-05 | Tambah transaksi | Expense Rp50.000, kategori Food, simpan | Transaksi muncul di daftar dan dashboard | Manual |
| BB-UI-06 | Tambah transaksi | Scan struk berisi `Total: Rp 50.000` | Nominal, merchant, tanggal terisi; nilai dapat dikoreksi sebelum simpan | Manual |
| BB-UI-07 | Budget | Pengeluaran mencapai 80% budget | Kartu budget berubah warna dan notifikasi muncul | Manual |
| BB-UI-08 | Profil | Tekan tombol upgrade Premium | Halaman Midtrans terbuka, status diperbarui setelah pembayaran | Manual |
| BB-UI-09 | Profil | Ekspor CSV sebagai non-premium | Dialog `Khusus Premium`, berkas tidak diunduh | Manual |
| BB-UI-10 | Profil | Hapus akun dan konfirmasi | Sesi berakhir, kembali ke layar Auth | Manual |

## 7. Temuan dan catatan

1. **Logout bersifat stateless.** `POST /auth/logout` hanya mengembalikan pesan; token JWT tetap sah sampai kedaluwarsa (7 hari). Jika token dicuri, penyerang tetap dapat memakainya. Rekomendasi: token blacklist atau refresh token berumur pendek.
2. **Reset password belum mengirim email.** Endpoint mengembalikan pesan seragam (baik untuk mencegah enumerasi akun), tetapi blok pengiriman masih `TODO`. Fitur belum berfungsi penuh.
3. **Belum ada rate limiting.** Login dan registrasi dapat dipanggil berulang tanpa jeda. Rekomendasi: throttle per IP/email.
4. **CORS wildcard dengan credentials.** Saat `CORS_ORIGINS="*"`, middleware memakai `allow_origins=["*"]` bersama `allow_credentials=True`. Kombinasi ini tidak aman dan tidak valid menurut spesifikasi CORS. Rekomendasi: daftar origin eksplisit.
5. **Ekspor hanya untuk Premium** sudah ditegakkan di server (403), bukan hanya disembunyikan di UI. Ini praktik yang benar.
6. **Pembayaran dikunci ke Sandbox.** Server key yang tidak diawali `SB-Mid-` ditolak. Untuk produksi, flag `is_production` dan validasi key perlu disesuaikan.
7. **`limit` tanpa batas atas.** Parameter `limit` pada daftar transaksi tidak memiliki nilai maksimum di skema, sehingga angka besar akan diteruskan ke query. Sebaiknya gunakan `Query(le=500)` agar tidak membebani basis data.

## 8. Kesimpulan

Dari 43 kasus API yang dieksekusi, seluruhnya lulus. Validasi masukan, isolasi data antar pengguna, pembatasan fitur Premium, kuota AI, verifikasi signature webhook, dan penghapusan akun berjalan sesuai rancangan. Tiga regression test backend dan tiga unit test Flutter juga lulus.

Risiko utama yang tersisa bukan pada kebenaran fungsi, melainkan pada pengerasan keamanan: logout stateless, ketiadaan rate limiting, dan konfigurasi CORS. Sepuluh skenario antarmuka perlu dieksekusi manual pada perangkat sebelum rilis APK.
