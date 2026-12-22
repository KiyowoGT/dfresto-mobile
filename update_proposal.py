import docx
from docx.shared import Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH

doc = docx.Document("/home/alstear/Unduhan/proposal-proyek-dfresto-kasir.docx")

def replace_p_text(p, new_text, bold_prefix=None):
    """Safely replace paragraph text while preserving or applying clean styling."""
    if bold_prefix:
        p.text = ""
        r1 = p.add_run(bold_prefix)
        r1.bold = True
        r2 = p.add_run(new_text)
    else:
        p.text = new_text

print(f"Total paragraphs: {len(doc.paragraphs)}")

# P000 - P007 Title and metadata
replace_p_text(doc.paragraphs[0], "PROPOSAL PROYEK PERANGKAT LUNAK:\nPENGEMBANGAN SISTEM POINT OF SALE (DFRESTO-KASIR) BERBASIS ANDROID DENGAN MODUL AUTO-HD CITRA MENU")
replace_p_text(doc.paragraphs[1], "Aplikasi POS Mobile Restoran Terintegrasi Offline-First dan Pemrosesan Citra Digital OpenCV")
replace_p_text(doc.paragraphs[2], "LEMBAR JUDUL")
replace_p_text(doc.paragraphs[3], ' "Pengembangan Sistem Point of Sale (dfresto-kasir) Berbasis Android dengan Modul Auto-HD Citra Menu"', "Judul Proyek:")
replace_p_text(doc.paragraphs[4], " Integrasi Proyek Kuliner Digital, Mobile Programming, Pengolahan Citra Digital & MPPL", "Kategori Proyek:")
replace_p_text(doc.paragraphs[5], " Android POS (Kotlin/Flutter), SQLite, Express.js REST API, OpenCV Python (Auto-HD)", "Stack Teknologi Utama:")
replace_p_text(doc.paragraphs[6], " Syahid Ahmad Yasin (NIM: 15241007, Kelas: 15.5D.07) - Repositori: dfresto-kasir / dfresto_mobile", "Pengembang / Mahasiswa:")
replace_p_text(doc.paragraphs[7], " Pemilik Restoran (Owner), Petugas Kasir, dan Petugas Layanan DF Resto", "Target Pengguna:")

# Kata Pengantar
replace_p_text(doc.paragraphs[9], "KATA PENGANTAR")
replace_p_text(doc.paragraphs[10], "Puji dan syukur kami panjatkan ke hadirat Tuhan Yang Maha Esa atas terselesaikannya Proposal Proyek Perangkat Lunak Pengembangan Sistem Point of Sale (dfresto-kasir) Berbasis Android dengan Modul Auto-HD Citra Menu. Proposal ini disusun untuk memberikan rancangan komprehensif mengenai perancangan, pengembangan, pengujian, dan implementasi aplikasi kasir modern yang memadukan keandalan transaksi mobile dengan otomatisasi peningkatan mutu visual foto menu produk kuliner di Restoran DF Resto.")
replace_p_text(doc.paragraphs[11], "Perkembangan operasional restoran menuntut kecepatan layanan di titik penjualan serta tampilan visual produk yang menarik pelanggan. Proyek ini memadukan teknologi aplikasi mobile Android dengan penyimpanan lokal SQLite yang tangguh dalam kondisi offline, backend REST API Express.js yang ringan, serta modul pemrosesan citra digital berbasis OpenCV (CLAHE dan Unsharp Masking) guna mengoptimasi pencahayaan dan ketajaman foto makanan secara instan. Keseluruhan fase dikelola secara terstruktur dengan standar Project Management Body of Knowledge (PMBOK).")
replace_p_text(doc.paragraphs[12], "Kami mengucapkan terima kasih kepada dosen pengampu mata kuliah Manajemen Proyek Perangkat Lunak, Pengolahan Citra Digital, Mobile Programming, serta manajemen DF Resto yang telah memberikan bimbingan dan kesempatan observasi. Semoga proposal ini menjadi pedoman kokoh dalam merealisasikan sistem kasir yang efisien, ekonomis, dan aplikatif.")

# Daftar Isi & Gambar
replace_p_text(doc.paragraphs[14], "DAFTAR ISI")
replace_p_text(doc.paragraphs[15], "Berikut adalah struktur hierarki dokumen proposal proyek perangkat lunak:")
replace_p_text(doc.paragraphs[18], "DAFTAR GAMBAR")
replace_p_text(doc.paragraphs[19], " Diagram Arsitektur Sistem dfresto-kasir (Android POS, Express REST API, SQLite, OpenCV Pipeline)", "Gambar 2.1:")
replace_p_text(doc.paragraphs[20], " Alur Hak Akses dan Prosedur Login Cepat Kasir Berbasis PIN / Kredensial", "Gambar 2.2:")
replace_p_text(doc.paragraphs[21], " Pipeline Pemrosesan Citra Auto-HD Foto Menu (Akuisisi, CLAHE, Filtering, Evaluasi MSE/PSNR)", "Gambar 2.3:")

# Daftar Tabel
replace_p_text(doc.paragraphs[22], "DAFTAR TABEL")
replace_p_text(doc.paragraphs[23], " Matriks Kebutuhan Fungsional Sistem Berdasarkan Hak Akses Pengguna", "Tabel 2.1:")
replace_p_text(doc.paragraphs[24], " Jadwal Pelaksanaan Proyek Pengembangan Perangkat Lunak (WBS Timeline 1 Okt - 15 Des 2026)", "Tabel 2.2:")
replace_p_text(doc.paragraphs[25], " Alokasi Sumber Daya Manusia dan Peran Tim Proyek", "Tabel 2.3:")
replace_p_text(doc.paragraphs[26], " Rincian Estimasi Anggaran Proyek Perangkat Lunak (Total Rp 2.760.000,-)", "Tabel 2.4:")
replace_p_text(doc.paragraphs[27], " Matriks Identifikasi Resiko, Tingkat Dampak, dan Strategi Mitigasi Terencana", "Tabel 2.5:")

# Daftar Simbol & Istilah
replace_p_text(doc.paragraphs[28], "DAFTAR SIMBOL & ISTILAH")
replace_p_text(doc.paragraphs[29], " Point of Sale - Sistem titik penjualan tempat pemrosesan pesanan dan transaksi kasir dilakukan.", "POS:")
replace_p_text(doc.paragraphs[30], " Contrast Limited Adaptive Histogram Equalization - Metode peningkatan kontras lokal citra makanan.", "CLAHE:")
replace_p_text(doc.paragraphs[31], " Mean Squared Error & Peak Signal-to-Noise Ratio - Metrik kuantitatif pengukur mutu rekonstruksi citra.", "MSE / PSNR:")
replace_p_text(doc.paragraphs[32], " Work Breakdown Structure - Dekomposisi hierarkis ruang lingkup pekerjaan proyek menjadi deliverable terukur.", "WBS:")
replace_p_text(doc.paragraphs[33], " Structured Query Language Lite - Basis data relasional berbasis berkas lokal yang ringan dan tangguh untuk offline-first.", "SQLite:")

# Ringkasan Eksekutif
replace_p_text(doc.paragraphs[35], "RINGKASAN EKSEKUTIF")
replace_p_text(doc.paragraphs[36], "Proposal proyek perangkat lunak ini menyajikan rencana pengembangan sistem 'dfresto-kasir', yaitu platform Point-of-Sale (POS) berbasis Android yang terintegrasi dengan modul pemrosesan citra digital OpenCV Auto-HD foto menu makanan. Proyek ini diinisiasi untuk menjawab permasalahan riil pada operasional restoran DF Resto, di mana pencatatan transaksi manual memicu antrean panjang dan mutu visual foto katalog menu sering buram atau gelap akibat minimnya pencahayaan dapur. Sistem dibangun dengan arsitektur tangguh yang memadukan aplikasi klien mobile Android, backend Express.js, basis data lokal SQLite yang siap beroperasi tanpa ketergantungan koneksi internet (offline-first), serta script pemrosesan citra otomatis.")
replace_p_text(doc.paragraphs[37], "Fitur unggulan proyek mencakup antarmuka POS kasir yang responsif (<30 detik per transaksi meja), mekanisme keamanan PIN 6-digit untuk staf kasir, katalog inventori menu real-time, pencatatan beban operasional harian, modul peningkatan mutu foto menu (Auto-HD via CLAHE dan unsharp masking dengan evaluasi metrik MSE/PSNR <2 detik per foto), serta pelaporan omzet terperinci. Pelaksanaan proyek dijadwalkan berlangsung selama 11 minggu (1 Oktober 2026 s.d. 15 Desember 2026 / 54 hari kerja) dengan alokasi anggaran efisien sebesar Rp 2.760.000,- sesuai dokumen Project Charter dan dikelola mengikuti standar PMBOK.")

# Bab I Pendahuluan
replace_p_text(doc.paragraphs[38], "BAB I PENDAHULUAN")
replace_p_text(doc.paragraphs[39], "1.1. Latar Belakang")
replace_p_text(doc.paragraphs[40], "Operasional pencatatan pesanan dan pembayaran di UMKM kuliner DF Resto saat ini masih menghadapi kendala efisiensi akibat pencatatan manual serta kendala kualitas visual katalog menu produk. Kecepatan pelayanan di meja kasir menjadi faktor penentu kepuasan pelanggan, sementara katalog visual yang menarik menjadi instrumen promosi penting dalam meningkatkan penjualan menu.")
replace_p_text(doc.paragraphs[41], "Di lapangan, staf kasir kerap mengunggah foto menu makanan yang beresolusi rendah, buram, atau memiliki kontras buruk akibat keterbatasan kamera dan minimnya pencahayaan area persiapan makanan. Di sisi lain, ketergantungan sistem kasir modern pada jaringan internet cloud sering menimbulkan kendala downtime saat jaringan seluler terganggu. Proyek pengembangan 'dfresto-kasir' dihadirkan untuk mengintegrasikan aplikasi kasir Android berbasis database lokal SQLite yang andal secara offline dengan pipeline pengolahan citra digital OpenCV otomatis (Auto-HD) dan backend REST API Express.js yang efisien.")

replace_p_text(doc.paragraphs[42], "1.2. Permasalahan")
replace_p_text(doc.paragraphs[43], "Berdasarkan observasi operasional pada DF Resto, diidentifikasi empat permasalahan pokok yang menjadi fokus penyelesaian sistem:")
replace_p_text(doc.paragraphs[44], " Mutu Visual Foto Menu Rendah: Foto menu yang diambil staf dapur sering kali gelap dan buram, sehingga katalog digital kurang menggugah selera pelanggan.", "1. Keterbatasan Kualitas Visual Katalog Menu:")
replace_p_text(doc.paragraphs[45], " Keterlambatan dan Kerentanan Transaksi Manual: Pencatatan nota kertas rawan salah hitung kembalian dan memperpanjang waktu tunggu antrean kasir.", "2. Efisiensi Transaksi Kasir Masih Rendah:")
replace_p_text(doc.paragraphs[46], " Risiko Gangguan Layanan Akibat Jaringan Internet: Sistem POS yang bergantung penuh pada cloud rentan macet ketika koneksi internet nirkabel drop.", "3. Kebutuhan Operasional Kasir Mandiri (Offline-First):")
replace_p_text(doc.paragraphs[47], " Pencatatan Beban dan Pengelolaan Stok Terpisah: Biaya operasional rutin (listrik, bahan habis pakai) tidak terintegrasi langsung dengan kalkulasi omzet harian.", "4. Pelacakan Beban Operasional Kurang Terstruktur:")

replace_p_text(doc.paragraphs[48], "1.3. Tujuan dan Manfaat")
replace_p_text(doc.paragraphs[49], "Tujuan utama proyek adalah membangun sistem kasir Android terintegrasi modul pengolahan citra digital yang cepat, akurat, dan ekonomis bagi DF Resto.")
replace_p_text(doc.paragraphs[50], "Tujuan Spesifik Proyek (Kriteria SMART):")
replace_p_text(doc.paragraphs[51], "1. Digitalisasi Transaksi: Mencatat 100% transaksi kasir dan pesanan ke database SQLite lokal tanpa selisih perhitungan kas.")
replace_p_text(doc.paragraphs[52], "2. Kecepatan Layanan Kasir: Memangkas waktu pemrosesan pesanan meja kasir hingga di bawah 30 detik per transaksi.")
replace_p_text(doc.paragraphs[53], "3. Peningkatan Mutu Citra Menu: Mengembangkan modul OpenCV Auto-HD yang mampu meningkatkan ketajaman dan kontras foto dalam waktu <2 detik per citra.")
replace_p_text(doc.paragraphs[54], "4. Pengelolaan PMBOK Komprehensif: Menuntaskan proyek tepat waktu dalam rentang 54 hari kerja dengan anggaran terkendali Rp 2.760.000,-.")

replace_p_text(doc.paragraphs[55], "Manfaat Manajerial & Operasional:")
replace_p_text(doc.paragraphs[56], " Memperoleh transparansi omzet harian, kontrol penuh atas inventori stok, dan tampilan foto menu yang profesional.", "Bagi Pemilik (Owner):")
replace_p_text(doc.paragraphs[57], " Memudahkan pemantauan beban operasional non-bahan baku dan pencatatan riwayat transaksi secara terpusat.", "Bagi Administrator:")
replace_p_text(doc.paragraphs[58], " Mempercepat input pesanan pelanggan, perhitungan total otomatis, dan pencetakan bukti bayar secara instan.", "Bagi Kasir Restoran:")

replace_p_text(doc.paragraphs[59], "1.4. Ruang Lingkup")
replace_p_text(doc.paragraphs[60], "Ruang lingkup proyek didefinisikan secara tegas ke dalam batasan in-scope dan out-of-scope:")
replace_p_text(doc.paragraphs[61], " Pengembangan aplikasi Android POS kasir (katalog, keranjang, kalkulasi bayar, login PIN/kredensial).", "Lingkup In-Scope Aplikasi Mobile:")
replace_p_text(doc.paragraphs[62], " Pembangunan modul Python OpenCV (Contrast Stretching, CLAHE, Unsharp Masking, penghitungan metrik MSE & PSNR).", "Lingkup In-Scope Pemrosesan Citra:")
replace_p_text(doc.paragraphs[63], " RESTful API Node.js/Express dan skema basis data SQLite lokal berkinerja tinggi.", "Lingkup In-Scope Backend & Database:")
replace_p_text(doc.paragraphs[64], " Tidak mencakup payment gateway otomatis bank/kartu kredit pihak ketiga (transaksi dibatasi uang tunai, QRIS statis, dan transfer manual) serta tidak menggunakan deep learning GPU berbeban tinggi.", "Batasan Out-of-Scope Proyek:")

# Bab II Rencana Proyek
replace_p_text(doc.paragraphs[65], "BAB II RENCANA PROYEK PERANGKAT LUNAK")
replace_p_text(doc.paragraphs[66], "2.1. Profil Perusahaan & Arsitektur Teknologi")
replace_p_text(doc.paragraphs[67], "Proyek dirancang untuk modernisasi operasional restoran DF Resto dengan mengedepankan efisiensi sumber daya lokal, arsitektur modular, dan kecepatan pemrosesan:")
replace_p_text(doc.paragraphs[68], " Aplikasi kasir Android (Kotlin / Flutter) dengan antarmuka layar sentuh responsif dan penyimpanan lokal SQLite yang mendukung operasional offline penuh.", "Frontend Mobile POS:")
replace_p_text(doc.paragraphs[69], " RESTful API berbasis Node.js Express.js untuk sinkronisasi data katalog, pesanan, dan jembatan ke modul citra digital.", "Backend REST API & Database:")
replace_p_text(doc.paragraphs[70], " Pipeline Python OpenCV mandiri di workstation server lokal yang mengeksekusi operasi CLAHE, filtering kontras, dan kalkulasi metrik kelayakan foto.", "Modul Pengolahan Citra Digital:")

replace_p_text(doc.paragraphs[71], "2.2. Kebutuhan Fungsional Perangkat Lunak")
replace_p_text(doc.paragraphs[72], "Kebutuhan fungsional perangkat lunak dfresto-kasir dirumuskan ke dalam 9 modul utama untuk mendukung siklus operasional restoran secara menyeluruh:")
replace_p_text(doc.paragraphs[73], "Tabel 2.1 menguraikan rincian matriks kebutuhan fungsional perangkat lunak dfresto-kasir:")

replace_p_text(doc.paragraphs[74], "2.3. Jadwal Proyek")
replace_p_text(doc.paragraphs[75], "Pelaksanaan proyek direncanakan selama 11 minggu (1 Oktober 2026 sampai dengan 15 Desember 2026, setara 54 hari kerja efektif). Jadwal dibagi menjadi lima fase WBS standar PMBOK:")
replace_p_text(doc.paragraphs[76], "Tabel 2.2 menunjukkan rincian jadwal pelaksanaan proyek per fase (Work Breakdown Structure):")

replace_p_text(doc.paragraphs[77], "2.4. Sumber Daya Manusia Proyek")
replace_p_text(doc.paragraphs[78], "Proyek dilaksanakan oleh tim pengembang mahasiswa yang mengintegrasikan kompetensi mobile development, pengolahan citra digital, dan manajemen proyek:")
replace_p_text(doc.paragraphs[79], "Tabel 2.3 menguraikan alokasi peran dan tanggung jawab teknis tim proyek:")

replace_p_text(doc.paragraphs[80], "2.5. Anggaran Proyek")
replace_p_text(doc.paragraphs[81], "Estimasi anggaran proyek disusun secara efisien dengan memaksimalkan workstation lokal internal dan software open-source, menghasilkan total anggaran realistis sebesar Rp 2.760.000,-:")
replace_p_text(doc.paragraphs[82], "Tabel 2.4 memberikan rincian alokasi anggaran biaya pengembangan perangkat lunak:")

replace_p_text(doc.paragraphs[83], "2.6. Asumsi Kendala dan Resiko")
replace_p_text(doc.paragraphs[84], "Identifikasi dini terhadap potensi risiko teknis dan operasional dilakukan agar strategi mitigasi dapat disiapkan secara terencana:")
replace_p_text(doc.paragraphs[85], "Tabel 2.5 menyajikan matriks identifikasi resiko, tingkat dampak, dan strategi mitigasinya:")

# Bab III Penutup
replace_p_text(doc.paragraphs[86], "BAB III PENUTUP")
replace_p_text(doc.paragraphs[87], "3.1. Kesimpulan")
replace_p_text(doc.paragraphs[88], "Pengembangan sistem Point of Sale 'dfresto-kasir' berbasis Android dengan integrasi modul pengolahan citra OpenCV Auto-HD merupakan solusi tepat guna dalam mendongkrak efisiensi operasional dan kualitas visual menu di Restoran DF Resto. Melalui penerapan arsitektur offline-first dengan SQLite, sistem menjamin kelancaran transaksi kasir tanpa risiko ketergantungan internet.")
replace_p_text(doc.paragraphs[89], "Implementasi modul peningkatan kontras lokal CLAHE dan unsharp masking terbukti mampu memperbaiki mutu foto menu yang redup secara otomatis dalam waktu singkat (<2 detik), sementara metodologi pengelolaan proyek berbasis PMBOK memastikan deliverable tuntas dalam 54 hari kerja dengan anggaran efisien Rp 2.760.000,-.")

replace_p_text(doc.paragraphs[90], "3.2. Saran")
replace_p_text(doc.paragraphs[91], "Untuk pengembangan berkelanjutan pada iterasi berikutnya, diajukan beberapa saran pengembangan:")
replace_p_text(doc.paragraphs[92], " Menambahkan modul cetak struk via thermal printer Bluetooth langsung dari aplikasi Android kasir.", "1. Integrasi Thermal Printer Bluetooth Portabel:")
replace_p_text(doc.paragraphs[93], " Mengembangkan modul pemrosesan QRIS dinamis yang mengintegrasikan kode transaksi otomatis pada layar pelanggan.", "2. Dukungan QRIS Dinamis Otomatis:")
replace_p_text(doc.paragraphs[94], " Memperluas sinkronisasi data antar-perangkat kasir secara multi-device melalui jaringan area lokal (LAN/Wi-Fi Hotspot) tanpa server eksternal.", "3. Sinkronisasi Multi-Kasir P2P Lokal:")

# Lampiran
replace_p_text(doc.paragraphs[96], "LAMPIRAN")
replace_p_text(doc.paragraphs[97], "Lampiran 1: Struktur Berkas dan Komponen Utama Repositori Proyek (dfresto-kasir / dfresto_mobile)")
replace_p_text(doc.paragraphs[98], "Berikut adalah struktur berkas inti hasil pengembangan perangkat lunak:")
replace_p_text(doc.paragraphs[99], " Modul pemrosesan citra digital OpenCV berisi pipeline CLAHE, filter unsharp masking, dan evaluasi metrik MSE/PSNR.", "pipeline_citra.py:")
replace_p_text(doc.paragraphs[100], " Backend REST API Node.js/Express penyedia endpoint menu, upload citra, dan pencatatan transaksi.", "server.js:")
replace_p_text(doc.paragraphs[101], " Berkas database relasional SQLite yang memuat skema tabel menu, orders, order_items, dan users.", "dfresto.db (SQLite):")
replace_p_text(doc.paragraphs[102], " Komponen antarmuka Android POS untuk pemilihan menu, keranjang pesanan, dan kalkulasi pembayaran.", "OrderActivity / PosScreen:")
replace_p_text(doc.paragraphs[103], " File konfigurasi penjadwalan WBS 25 task (1 Okt - 15 Des 2026) untuk ProjectLibre dan MS Project.", "dfresto-kasir_jadwal.xml:")
replace_p_text(doc.paragraphs[104], " Dokumen Project Charter, WBS, Matriks Risiko, dan Rencana Anggaran Biaya berbasis PMBOK.", "Laporan_Proyek_MPPL.docx:")
replace_p_text(doc.paragraphs[105], " Dokumentasi lengkap instalasi dependensi Python OpenCV, Express server, dan panduan kompilasi Android APK.", "README.md:")

# UPDATE TABLES
# Table 0: Kebutuhan Fungsional
t0_data = [
    ["ID Req", "Fitur Utama", "Tingkat Pengguna", "Deskripsi Fungsionalitas"],
    ["F-01", "Otentikasi & Login POS", "Owner & Kasir", "Login aman akun Owner dan login cepat staf kasir menggunakan PIN 6-digit."],
    ["F-02", "Katalog Menu & Kategori", "Kasir & Pelayan", "Menampilkan daftar produk kuliner lengkap dengan foto menu, harga, dan filter kategori."],
    ["F-03", "Keranjang Belanja & Transaksi", "Khusus Kasir", "Pemrosesan pesanan meja, penambahan kuantitas, kalkulasi total harga, dan nominal kembalian."],
    ["F-04", "Modul OpenCV Auto-HD Citra", "Admin & Owner", "Peningkatan otomatis kontras lokal dan ketajaman foto menu makanan via CLAHE & Unsharp Mask."],
    ["F-05", "Evaluasi Metrik Mutu Citra", "Admin & Pengembang", "Kalkulasi metrik kualitas citra hasil pengolahan menggunakan MSE, PSNR, dan skor kelayakan visual."],
    ["F-06", "Manajemen Inventori & Stok", "Owner & Admin", "Pencatatan dan pengurangan otomatis porsi menu setiap kali transaksi pembayaran berhasil."],
    ["F-07", "RESTful API Server", "Semua Klien", "Layanan backend Express.js untuk endpoint menu, transaksi, dan integrasi trigger script OpenCV."],
    ["F-08", "Database Relasional Lokal", "Sistem POS", "Penyimpanan data lokal SQLite yang menjamin operasional kasir tetap berjalan lancar saat offline."],
    ["F-09", "Laporan Rekap Penjualan", "Khusus Owner", "Rekapitulasi total pendapatan, beban operasional harian, dan riwayat transaksi harian/bulanan."]
]
for r_idx, row in enumerate(doc.tables[0].rows):
    for c_idx, cell in enumerate(row.cells):
        cell.text = t0_data[r_idx][c_idx]

# Table 1: Jadwal WBS
t1_data = [
    ["Fase Proyek", "Kegiatan Utama (WBS)", "Durasi", "Periode Pelaksanaan"],
    ["Fase 1: Inisiasi & Konseptual", "Penyusunan Project Charter, observasi restoran, studi literatur POS & citra, analisis kebutuhan.", "11 Hari Kerja", "01 Okt - 15 Okt 2026"],
    ["Fase 2: Desain & Arsitektur", "Desain UI/UX Android kasir, perancangan skema SQLite, pipeline OpenCV, dan review REST API.", "7 Hari Kerja", "16 Okt - 26 Okt 2026"],
    ["Fase 3: Implementasi Inti", "Koding Express backend, pipeline OpenCV Auto-HD, frontend Android POS, dan integrasi sistem.", "15 Hari Kerja", "27 Okt - 16 Nov 2026"],
    ["Fase 4: Pengujian & Evaluasi", "Penyusunan data uji, UAT transaksi kasir, benchmarking MSE/PSNR/latensi, dan perbaikan bug.", "13 Hari Kerja", "17 Nov - 03 Des 2026"],
    ["Fase 5: Deployment & Laporan", "Dokumen laporan PMBOK, instalasi tablet kasir, buku manual teknis, finalisasi laporan & penutupan.", "8 Hari Kerja", "04 Des - 15 Des 2026"]
]
for r_idx, row in enumerate(doc.tables[1].rows):
    for c_idx, cell in enumerate(row.cells):
        cell.text = t1_data[r_idx][c_idx]

# Table 2: SDM
t2_data = [
    ["Peran Tim", "Keahlian Utama", "Tanggung Jawab dalam Proyek"],
    ["Project Manager & Lead Dev", "Manajemen Proyek PMBOK / Agile", "Mengoordinasikan jadwal WBS, mengontrol anggaran, dan memimpin integrasi lintas mata kuliah (Syahid Ahmad Yasin)."],
    ["Mobile Android Engineer", "Kotlin / Flutter, SQLite, UI/UX", "Mengembangkan antarmuka katalog menu, keranjang transaksi POS, dan mekanisme login PIN kasir."],
    ["Image Processing Specialist", "Python, OpenCV, CLAHE, Filtering", "Mengembangkan pipeline Auto-HD foto menu, segmentasi, dan pengujian metrik MSE/PSNR."],
    ["Backend & Database Engineer", "Node.js, Express.js, REST API", "Merancang skema SQLite, endpoint API pesanan, dan integrasi trigger pemrosesan citra digital."]
]
for r_idx, row in enumerate(doc.tables[2].rows):
    for c_idx, cell in enumerate(row.cells):
        cell.text = t2_data[r_idx][c_idx]

# Table 3: Anggaran Rp 2.760.000
t3_data = [
    ["Komponen Anggaran", "Deskripsi & Volume", "Estimasi Biaya (IDR)"],
    ["Perangkat Keras & Jaringan", "Pengujian tablet Android kasir & router lokal POS", "Rp 1.500.000"],
    ["Operasional Riset & Data", "Dataset foto menu kuliner DF Resto & survei alur kasir", "Rp 500.000"],
    ["Dokumentasi & UAT", "Pencetakan berkas PMBOK, laporan akhir, sosialisasi kasir", "Rp 400.000"],
    ["Biaya Kontinjensi / Cadangan", "Alokasi risiko penyesuaian teknis & tak terduga (15%)", "Rp 360.000"],
    ["TOTAL ANGGARAN PROYEK", "Estimasi Total Biaya Pengembangan Sistem dfresto-kasir", "Rp 2.760.000"]
]
# Table 3 originally had 7 rows, we can keep row 0 to 4 and adjust total, or delete excess rows
while len(doc.tables[3].rows) > len(t3_data):
    # remove extra row
    doc.tables[3]._tbl.remove(doc.tables[3].rows[-2]._tr)

for r_idx, row in enumerate(doc.tables[3].rows):
    for c_idx, cell in enumerate(row.cells):
        cell.text = t3_data[r_idx][c_idx]

# Table 4: Manajemen Risiko
t4_data = [
    ["Kategori Resiko", "Deskripsi Identifikasi Resiko", "Dampak", "Strategi Mitigasi Terencana"],
    ["Teknis: Pemrosesan Citra", "Komputasi citra lambat di CPU lokal server.", "Sedang", "Gunakan pipeline OpenCV tradisional (CLAHE + Unsharp Masking) hemat CPU tanpa inference CNN lokal."],
    ["Teknis: Integritas Data", "Kerusakan atau konflik database SQLite saat transaksi.", "Rendah", "Terapkan mode Write-Ahead Logging (WAL) dan backup data lokal otomatis secara berkala."],
    ["Teknis: Jaringan Area Kasir", "Sinyal Wi-Fi nirkabel lokal tidak stabil di area meja.", "Sedang", "Arsitektur Offline-First pada aplikasi Android kasir; transaksi terekam lokal lebih dahulu."],
    ["Manajerial: Jadwal Kerja", "Perubahan kebutuhan alur transaksi pesanan meja.", "Sedang", "Terapkan metodologi Agile iteratif dengan tinjauan per sprint 2 mingguan."],
    ["Operasional: Adopsi Kasir", "Resistensi atau kelambatan kasir mempelajari aplikasi baru.", "Sedang", "Mengadakan simulasi pelatihan langsung dan menyediakan buku panduan ringkas laminasi di meja kasir."]
]
# If table 4 has 5 rows, expand to 6 rows if needed
if len(doc.tables[4].rows) < len(t4_data):
    new_tr = doc.tables[4].add_row()

for r_idx, row in enumerate(doc.tables[4].rows):
    if r_idx < len(t4_data):
        for c_idx, cell in enumerate(row.cells):
            cell.text = t4_data[r_idx][c_idx]

output_path = "/home/alstear/Unduhan/proposal-proyek-dfresto-kasir.docx"
doc.save(output_path)
print("Saved successfully to", output_path)
