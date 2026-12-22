# Panduan Alur Sistem, Use Case, dan User Flow DFresto Mobile

Dokumen ini menjelaskan seluruh arsitektur alur kerja, model hak akses, tata kelola keamanan, dan alur interaksi pengguna (*user flow*) pada aplikasi kasir restoran offline-first **DFresto Mobile**.

---

## 1. Ikhtisar Aplikasi

DFresto Mobile adalah aplikasi *Point of Sale* (POS) restoran dan manajemen inventaris berbasis Flutter yang mengusung prinsip **offline-first**. Seluruh data transaksi, menu, stok, dan akun staf tersimpan lokal di perangkat menggunakan penyimpanan terkompresi Gzip dan terlindungi verifikasi integritas HMAC. Sinkronisasi cloud (Firebase Firestore dan Cloud Storage) bersifat opsional untuk sinkronisasi antar perangkat.

### Karakteristik Kunci
- **Single-Owner Authority**: Hanya diizinkan tepat 1 akun Owner per perangkat.
- **Data-Layer Permission Enforcement**: Pengecekan izin dilakukan pada lapisan servis data (`LocalDbService`), bukan sekadar menyembunyikan tombol di antarmuka (UI).
- **Anti Brute-Force Rate Limiting**: Percobaan tebak PIN atau password dibatasi secara bertingkat dan status kuncian tersimpan permanen di memori data lokal.
- **Dual-Model Stock**: Memisahkan stok porsi siap saji (mandiri & grup bersama) dengan inventaris bahan baku mentah dapur.

---

## 2. Matriks Peran & Hak Akses (Role & Permissions)

Sistem menggunakan 8 izin modular (`AppPermission`). Nama peran (*role*) hanya memberikan preset awal; Owner dapat mengubah centang izin tiap akun secara bebas.

| Izin Modular | Kode Izin | Owner | Manajer | Supervisor | Admin | Gudang | Kasir | Kasir + Stok (Ortu) |
|---|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| Kasir & Transaksi (POS) | `pos` | Ya | Ya | Ya | Ya | Tidak | Ya | Ya |
| Master Menu & Harga | `menu` | Ya | Ya | Ya | Ya | Tidak | Tidak | Tidak |
| Stok Bahan & Mutasi | `stok` | Ya | Ya | Ya | Ya | Ya | Tidak | Ya |
| Biaya Operasional Toko | `operasional` | Ya | Ya | Tidak | Ya | Tidak | Tidak | Tidak |
| Laporan & Void Transaksi | `laporan` | Ya | Ya | Ya | Tidak | Tidak | Tidak | Tidak |
| Manajemen Akun & Hak Akses | `users` | Ya | Tidak | Tidak | Tidak | Tidak | Tidak | Tidak |
| Log Jejak Aktivitas Tim | `audit` | Ya | Ya | Tidak | Ya | Tidak | Tidak | Tidak |
| Pengaturan Cloud & Database | `sync_config`| Ya | Tidak | Tidak | Tidak | Tidak | Tidak | Tidak |

---

## 3. Alur Inisialisasi & Onboarding Pertama Kali (First-Run Flow)

Saat aplikasi pertama kali dipasang dan dibuka di perangkat baru:

```
[Buka Aplikasi Baru]
        │
        ▼
[Inisialisasi DB Lokal & Device Provisioning]
        │
        ▼
[Seeding Akun Owner Bawaan: owner / owner]
        │
        ▼
[Layar Onboarding Kredensial Owner Wajib 3 Langkah]
        │
        ├─ Langkah 1: Ganti Username & Password Baru (min 8 karakter)
        │
        ├─ Langkah 2: Pilih & Jawab 2 Pertanyaan Pemulihan Rahasia
        │
        └─ Langkah 3: Penerbitan & Penyimpanan Kunci Darurat (Master Key)
        │
        ▼
[Buka Kunci Sistem & Masuk Beranda Owner]
```

### Detail Keamanan Langkah 3
Kunci Darurat adalah string acak kriptografis 64-karakter yang menjadi **satu-satunya kunci pemulihan tertinggi** apabila Owner lupa username, password, atau ingin memindahkan kepemilikan ke HP baru tanpa file cadangan.

---

## 4. Alur Otentikasi & Login (Authentication Flow)

Aplikasi memiliki dua pintu masuk login:

```
                      [Mulai Aplikasi]
                             │
            ┌────────────────┴────────────────┐
            ▼                                 ▼
   [Mode Kasir / Staf]               [Mode Owner / Admin]
     (Layar Masuk PIN)               (Username & Password)
            │                                 │
   Input PIN 6-Digit                 Input User & Password
            │                                 │
     Validasi Hash                     Validasi Hash
            │                                 │
      ┌─────┴─────┐                     ┌─────┴─────┐
    Cocok       Salah                 Cocok       Salah
      │           │                     │           │
      │    Catat Gagal +1               │    Catat Gagal +1
      │           │                     │           │
      │    Cek Batas Percobaan          │    Cek Batas Percobaan
      │           │                     │           │
      │    >=5: Kunci 1 Menit           │    >=5: Kunci 1 Menit
      │    >=10: Kunci 10 Menit         │    >=10: Kunci 10 Menit
      │    >=15: Kunci 30 Menit         │    >=15: Kunci 30 Menit
      ▼                                 ▼
[Buka Sesi Kerja]                 [Buka Menu Lengkap]
```

### Jalur Khusus Darurat (Owner Override)
Pada layar PIN kasir, terdapat tombol **"Masuk sebagai Owner"**. Owner dapat login sewaktu-waktu di perangkat kasir menggunakan:
1. Username & password Owner saat ini, atau
2. Kunci Darurat (Master Key 64-karakter) jika kredensial terlupakan.

---

## 5. Use Case & Alur Kerja Pengguna (User Flow)

### Use Case 1: Operasional Kasir (Shift & Transaksi POS)
**Aktor**: Kasir, Supervisor, Manajer, Owner.

```
1. Buka Sesi Kas (Shift):
   Kasir memasukkan modal awal laci kasir (misal: Rp 100.000) -> Sesi kas tercatat aktif.

2. Pilih Menu & Kelola Keranjang:
   - Pilih menu dari katalog -> Tambah jumlah pesanan.
   - Tambah catatan per-item (misal: "tidak pedas", "es dipisah").
   - Tandai opsi Dine-in atau Takeaway (bungkus bawa pulang).
   - Berikan diskon nominal bila diizinkan.

3. Fitur Tahan Pesanan (Hold Order):
   - Jika pelanggan menambah pesanan lain atau antrean terhenti, tekan "Tahan Pesanan".
   - Pesanan tersimpan lokal tanpa memotong kas/stok permanen.
   - Buka daftar "Pesanan Ditahan" untuk melanjutkan kembali saat pelanggan siap membayar.

4. Checkout & Pembayaran:
   - Pilih metode bayar aktif (Tunai, QRIS, Transfer, Debit).
   - Masukkan nominal uang tunai diterima -> Sistem hitung kembalian otomatis.
   - Tekan "Bayar & Simpan".

5. Validasi Stok Otomatis:
   - Sistem memeriksa ketersediaan stok porsi (mandiri atau pool bersama).
   - Jika stok kurang -> Transaksi ditolak dengan pesan peringatan jelas.
   - Jika cukup -> Stok langsung terpotong, invoice terbit, modal struk muncul.

6. Tutup Sesi Kas (End of Shift):
   - Kasir menghitung uang fisik di laci kas.
   - Sistem membandingkan: Modal Awal + Total Penjualan Tunai vs Uang Fisik Diinput.
   - Selisih kas (plus/minus) dicatat resmi ke log sistem.
```

---

### Use Case 2: Manajemen Inventaris & Stok Bahan
**Aktor**: Bagian Gudang, Kasir + Izin Stok (Ortu), Manajer, Owner.

Sistem membedakan stok menjadi 2 kategori utama:

#### A. Stok Porsi Menu Siap Saji
1. **Stok Mandiri**: Menu independen dengan stok terpisah (misal: "Es Jeruk" sisa 20 porsi).
2. **Grup Stok Bersama (Stock Pool)**:
   - Contoh: Menu "Ayam Geprek", "Ayam Bakar", dan "Ayam Penyet" berasal dari 1 grup stok bernama `"Ayam"`.
   - Diisi dalam satuan beli (misal: beli 5 ekor, per ekor = 8 potong -> bertambah +40 porsi ayam).
   - Setiap transaksi salah satu dari ketiga menu tersebut akan langsung memotong kuota porsi grup `"Ayam"`.
   - **Fitur Rekonsiliasi Susut**: Sore/malam hari staf menghitung fisik sisa ayam (misal sistem catat 12, fisik sisa 10 -> sistem mencatat 2 potong susut/terbuang).

#### B. Stok Bahan Baku Mentah Dapur
- Mencatat barang mentah seperti beras (kg), minyak goreng (liter), gas elpiji (tabung).
- Fitur **Mutasi Stok Masuk (+)**: Menambah jumlah bahan baku dan secara otomatis mencatatkan pengeluaran kas toko (`ExpenseModel`).
- Fitur **Mutasi Stok Keluar (-)**: Mengurangi stok akibat pemakaian racikan dapur atau barang rusak/kadaluarsa.

---

### Use Case 3: Pembatalan Transaksi (Void)
**Aktor**: Owner, Manajer, atau Staf pemegang izin `laporan`.

```
1. Pelanggan komplain / pesanan salah cetak / transaksi dibatalkan.
2. Buka struk transaksi terkait dari Riwayat atau Modal Struk.
3. Tekan tombol "Batalkan Transaksi (Void)".
4. Kasir biasa tanpa izin laporan akan ditolak sistem.
5. Pemegang izin wajib mengisi alasan pembatalan (misal: "Salah input menu").
6. Sistem memproses:
   - Status invoice diubah menjadi voided = true.
   - Nominal omzet dikeluarkan dari total penjualan harian.
   - Seluruh porsi menu atau pool stok yang terpotong dikembalikan utuh ke stok aktif.
   - Log audit mencatat nama staf pembatal dan waktu pembatalan.
```

---

### Use Case 4: Pengelolaan Tim & Kasir Keluarga
**Aktor**: Owner.

```
1. Owner membuka menu "Akun & Role" -> "Buat Akun".
2. Menentukan username dan nama staf.
3. Pemilihan Role & Izin:
   - Kasir Biasa: Cukup isi PIN 6-digit, password login dikosongkan.
   - Kasir Keluarga / Ortu:
     Pilih role "Kasir", centang tambahan izin "Stok Bahan & Mutasi" (`stok`).
     Ortu bisa jualan di kasir sekaligus isi stok belanjaan pagi tanpa bisa mengubah harga menu atau void transaksi.
4. Sistem membatasi hanya boleh ada 1 akun Owner di satu perangkat.
```

---

### Use Case 5: Cadangan Data & Pemindahan HP (Migration)
**Aktor**: Owner.

Tersedia dua metode pemindahan data antar perangkat:

#### Cara 1: Pemindahan Langsung via QR Dinamis (Pindah Owner)
1. HP Lama (Owner): Buka Pengaturan -> "Pindahkan Owner ke HP Baru" -> Masukkan Kunci Darurat -> QR Server Lokal tampil.
2. HP Baru: Buka aplikasi baru -> Scan QR HP Lama -> Seluruh database, foto menu, dan kunci berpindah langsung secara P2P.

#### Cara 2: File Cadangan Terenkripsi (.zip)
1. Owner melakukan ekspor cadangan -> Terbit file `.zip` berisi database terenkripsi AES, metadata provisi, dan folder foto menu.
2. File dipindahkan via WhatsApp/Google Drive/Flashdisk ke HP baru.
3. HP baru melakukan restore dengan memasukkan Kunci Darurat untuk dekripsi.

---

## 6. Diagram Alur Transaksi Kasir (Sequence Ringkas)

```
Pelanggan       Kasir               POS UI            LocalDbService       Database
   │              │                   │                     │                 │
   │── Pesan ────>│                   │                     │                 │
   │              │── Tambah Item ───>│                     │                 │
   │              │── Pilih Bayar ───>│                     │                 │
   │              │                   │── saveTransaction ─>│                 │
   │              │                   │                     │── Cek Izin POS ─│
   │              │                   │                     │── Cek Stok ────>│
   │              │                   │                     │── Potong Stok ─>│
   │              │                   │                     │── Rekam Invoice>│
   │              │                   │<── Berhasil/Gagal ──│                 │
   │              │<── Struk Muncul ──│                     │                 │
   │<── Terima ───│                   │                     │                 │
```
