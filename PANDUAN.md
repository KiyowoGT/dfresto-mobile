# Panduan Lengkap D'Fresto POS Mobile (Flutter + Firebase)

Aplikasi kasir offline-first: transaksi selalu disimpan ke HP dulu, lalu otomatis
di-push ke Firebase Firestore saat sinyal ada. Database default = lokal.

> PENTING: Simpan proyek ini di path TANPA SPASI/KOMA (mis. `C:\Projek\dfresto_mobile`
> atau `/home/alstear/Projek/dfresto_mobile`). Path seperti
> `PIK, ML dan KB` akan memecah flag build Flutter
> (`ERROR: Improperly formatted define flag`) karena ada spasi & koma.
> Di komputer ini proyek sudah dipindahkan ke `/home/alstear/Projek/dfresto_mobile`
> (folder lama hanya shortcut/symlink).

## 1. Menjalankan di Android Studio
1. Buka Android Studio -> **Open**.
2. Pilih folder `/home/alstear/Projek/dfresto_mobile` (JANGAN lewat symlink).
3. Tunggu Gradle & Dart sync selesai.
4. Pilih device (emulator / HP via USB) -> klik **Run** (Shift+F10).

## 2. Menjalankan via Terminal
```bash
cd /home/alstear/Projek/dfresto_mobile
flutter pub get
flutter run                  # debug, hot reload aktif
flutter build apk --release  # file APK siap install
# hasil APK: build/app/outputs/flutter-apk/app-release.apk
```
HP asli: aktifkan **USB Debugging** (Developer Options), cek dengan `adb devices`.

## 3. Login Pertama Kali
- Username: `owner`
- Password: `owner`
- Tombol **"Isi Otomatis: owner / owner"** tersedia di layar login.

## 4. Ganti Kredensial Default (WAJIB)
- Setelah login muncul spanduk kuning + tab **Akun & Role** otomatis terkunci.
- Buka tab **Akun & Role** -> isi Username & Password BARU (min. 4 karakter).
- Klik **Simpan & Buka Fitur Buat Role/Akun**.
- Fitur buat akun baru baru terbuka setelah langkah ini. Tidak bisa dilewati.

## 5. Membuat Akun Staf & Hak Akses
1. Tab **Akun & Role** -> tombol **Buat Akun**.
2. Isi Nama, Username, Password.
3. Pilih preset role: `KASIR`, `ADMIN`, `SUPERVISOR`, `GUDANG`, atau ketik role sendiri.
4. Centang Hak Akses per modul (Kasir, Menu, Stok, Operasional, Laporan, Akun, Sync).
5. **Simpan Akun & Hak Akses**.
- Role `OWNER` otomatis mendapat SEMUA hak akses.

## 6. Menghubungkan ke Firebase (Online)
Default aplikasi = **DB Lokal (Offline)**. Untuk online:
1. Ketuk pill status di kanan atas app bar (`DB Lokal`).
2. Layar **Database & Endpoint Firebase**:
   - Paste langsung blok `const firebaseConfig = { apiKey: "...", projectId: "...", ... }`
     dari Firebase Console -> Project Settings -> Web App (`</>`).
     Project ID & API Key terdeteksi otomatis.
   - Atau isi manual: **Project ID** saja cukup (mis. `studio-8544978572-a05a9`).
   - Atau tempel URL custom endpoint Firestore/RTDB.
3. Aktifkan switch **Sinkronisasi Online (Firebase)** (bisa atur Auto-Push per detik).
4. Klik **Tes & Sync** untuk uji koneksi + sinkronisasi pertama.
5. Klik **Simpan**.

### Buka Firestore Rules agar push berhasil
Firebase Console -> Firestore Database -> Rules:
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read, write: if true;
    }
  }
}
```
Klik **Publish**. Tanpa ini push akan gagal (`permission-denied`).

## 7. Cara Kerja Sinkronisasi (Offline-First)
1. Semua aksi kasir/menu/stok/biaya langsung ditulis ke penyimpanan lokal HP (<5ms).
2. Setiap perubahan masuk antrean (`sync_queue`).
3. Timer latar belakang (default tiap 20 detik) + pemicu setelah transaksi mengirim
   antrean ke Firestore via REST API (`firestore.googleapis.com`).
4. Data baru dari cloud (menu/stok/transaksi dari perangkat lain) ditarik saat sync.
5. Badge di app bar menampilkan status: `Lokal (n)` / `Antre (n)` / `Cloud Sync`.
6. Sinyal jelek tidak mengganggu kasir sama sekali — push diulang otomatis.

## 8. Menu Utama (sesuai hak akses)
- **Kasir (POS)**: cari menu, filter kategori, keranjang, Dine-in/Bungkus,
  metode bayar (Tunai/QRIS/Transfer/Debit), nominal cepat, kembalian otomatis,
  struk digital.
- **Stok & Menu**: master menu, bahan baku, mutasi stok masuk/keluar
  (stok masuk otomatis membuat catatan biaya), biaya operasional.
- **Laporan**: omzet, pengeluaran, laba bersih, riwayat transaksi (tap = struk).
- **Akun & Role**: manajemen pengguna + granular hak akses.

## 9. Reset Data Lokal
Hapus file database lokal untuk kembali ke kondisi awal (owner/owner):
- Android: `/data/data/com.dfresto.app/files/dfresto_mobile_db.json`
  (hapus aplikasi / clear storage juga menghapusnya).
