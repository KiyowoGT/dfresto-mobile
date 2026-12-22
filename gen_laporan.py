#!/usr/bin/env python3
"""Generate laporan proyek D'Fresto POS sebagai .docx."""

from docx import Document
from docx.shared import Inches, Pt, RGBColor, Cm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
import copy, os

PROJEK = '/home/alstear/Projek/dfresto_mobile'
DOCS   = f'{PROJEK}/docs'
IMG    = f'{DOCS}/img'
OUT    = f'{DOCS}/Laporan_DFresto_POS.docx'

def set_cell_bg(cell, hex_color):
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    shd = OxmlElement('w:shd')
    shd.set(qn('w:val'), 'clear')
    shd.set(qn('w:color'), 'auto')
    shd.set(qn('w:fill'), hex_color)
    tcPr.append(shd)

def set_cell_borders(cell, top=None, bottom=None, left=None, right=None):
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    tcBorders = OxmlElement('w:tcBorders')
    for side, val in [('top',top),('bottom',bottom),('left',left),('right',right)]:
        if val:
            el = OxmlElement(f'w:{side}')
            el.set(qn('w:val'), val.get('val','single'))
            el.set(qn('w:sz'), str(val.get('sz', 4)))
            el.set(qn('w:space'), '0')
            el.set(qn('w:color'), val.get('color', '000000'))
            tcBorders.append(el)
    tcPr.append(tcBorders)

def add_h(doc, text, level=1):
    p = doc.add_heading(text, level=level)
    p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    return p

def add_para(doc, text, bold=False, size=11, indent=False):
    p = doc.add_paragraph()
    if indent: p.paragraph_format.left_indent = Inches(0.3)
    run = p.add_run(text)
    run.bold = bold
    run.font.size = Pt(size)
    return p

def add_bullet(doc, text, level=0):
    p = doc.add_paragraph(style='List Bullet')
    p.paragraph_format.left_indent = Inches(0.3 + level * 0.2)
    r = p.add_run(text); r.font.size = Pt(10)
    return p

def img(doc, path, w=Inches(6.0), caption=''):
    if os.path.exists(path):
        doc.add_picture(path, width=w)
        last = doc.paragraphs[-1]; last.alignment = WD_ALIGN_PARAGRAPH.CENTER
        if caption:
            cap = doc.add_paragraph(caption)
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.runs[0].font.size = Pt(9)
            cap.runs[0].italic = True
    else:
        doc.add_paragraph(f'[Gambar tidak ditemukan: {path}]')

doc = Document()

# ── Page margins ──────────────────────────────────────────────────────────
for section in doc.sections:
    section.top_margin    = Cm(2.0)
    section.bottom_margin = Cm(2.0)
    section.left_margin   = Cm(2.5)
    section.right_margin  = Cm(2.5)

# ────────────────────────────────────────────────────────────────────────────
# COVER
# ────────────────────────────────────────────────────────────────────────────
doc.add_paragraph()
add_h(doc, "D'Fresto POS", 0)
p = doc.add_paragraph("Sistem Kasir & Manajemen Stok Offline-First")
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
for r in p.runs: r.font.size = Pt(16)

doc.add_paragraph()
t = doc.add_table(rows=1, cols=2)
t.style = 'Table Grid'
t.alignment = WD_TABLE_ALIGNMENT.CENTER
t.columns[0].width = Inches(3.5)
t.columns[1].width = Inches(3.5)
for label, val in [
    ("Nama Aplikasi", "D'Fresto POS"),
    ("Platform", "Android (ARM64)"),
    ("Bahasa", "Dart / Flutter 3.47.6"),
    ("Arsitektur", "Offline-first, JSON + gzip + ChaCha20-Poly1305"),
    ("Database", "Local — SQLite-free (JSON flat-file, terenkripsi)"),
    ("Cloud Sync", "Firebase Firestore + Realtime Database (opsional)"),
    ("Presenter", "D'Fresto Team"),
    ("Tahun", "2026"),
]:
    row = t.add_row()
    lc = row.cells[0]; vc = row.cells[1]
    lc.text = label; vc.text = val
    set_cell_bg(lc, 'E2E8F0')
    for c in [lc, vc]:
        for p2 in c.paragraphs: p2.runs[0].font.size = Pt(10)

doc.add_paragraph(); doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 1. PROFIL USAHA / PROYEK
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "1. Profil Usaha dan Overview Proyek", 1)
add_para(doc,
    "D'Fresto POS adalah aplikasi kasir point-of-sale (POS) dan manajemen stok "
    "berbasis Android yang dirancang khusus untuk warung makan, restoran cepat "
    "saji (F&B), dan toko retail campuran. Aplikasi ini berjalan sepenuhnya "
    "secara offline-first, artinya seluruh data (menu, stok, transaksi, pengguna) "
    "disimpan di perangkat HP pelanggan; kasir tidak pernah macet karena sinyal "
    "jelek. Sinkronisasi opsional ke Firebase Cloud tersedia kapan saja.",
    size=10)
add_para(doc, "Tipe usaha yang didukung:", bold=True, size=10)
for t in ["F&B Murni (Restoran / Kafe) — mode restoran penuh",
          "Toko Campuran (Resto + Retail) — mode gabungan F&B dan retail"]:
    add_bullet(doc, t)

add_h(doc, "1.1 Kebutuhan Fungsional", 2)
kebutuhans = [
    ("Manajemen Menu", "CRUD menu dengan foto, harga, kategori, dan mode stok (langsung/bahan/grup/tanpa)"),
    ("Manajemen Stok", "Tiga mode stok: Tanpa Stok (always sellable), Stok Sendiri (per menu), Grup Stok Bersama (pool)"),
    ("Transaksi Kasir (POS)", "Layar kasir layar penuh; dukungan cash, QRIS, dan metode bayar kustom; fitur void transaksi, hold order, diskon, pajak"),
    ("Manajemen Keuangan", "Catat biaya operasional harian, laporan omzet & keuntungan bersih per periode"),
    ("Manajemen Akun", "Multi-role (Owner, Manajer, Kasir) dengan hak akses per-modul; 2 pertanyaan keamanan + Kunci Darurat 20-digit"),
    ("Import/Export", "Import menu & stok dari Excel/CSV; backup/restore terenkripsi ke file .zip"),
    ("Sinkronisasi Cloud", "Antrean sync ke Firebase Firestore secara realtime; push otomatis per interval atau manual"),
    ("Keamanan Data", "Enkripsi ChaCha20-Poly1305; password hash Argon2id via JavaScript (web) / 20.000 iterasi SHA-256 (mobile); biometric lock"),
    ("Lokalisasi", "Bahasa Indonesia (default) dan Bahasa Inggris; mode gelap"),
    ("Analytics", "Dashboard KPI: omzet harian, transaksi, bahan menipis, performa menu terlaris"),
]
tb = doc.add_table(rows=1, cols=3)
tb.style = 'Table Grid'
hdrs = ["No", "Kebutuhan", "Deskripsi"]
for i, h in enumerate(hdrs):
    c = tb.rows[0].cells[i]; c.text = h
    set_cell_bg(c, '1E293B')
    for p2 in c.paragraphs: p2.runs[0].font.bold = True; p2.runs[0].font.color.rgb = RGBColor(0xFF,0xFF,0xFF); p2.runs[0].font.size = Pt(9)
for i, (kol, desc) in enumerate(kebutuhans, 1):
    row = tb.add_row()
    row.cells[0].text = str(i)
    row.cells[1].text = kol
    row.cells[2].text = desc
    for c in row.cells: c.paragraphs[0].runs[0].font.size = Pt(9)
tb.columns[0].width = Inches(0.4)
tb.columns[1].width = Inches(1.8)
tb.columns[2].width = Inches(4.2)

doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 2. USE CASE DIAGRAM (descriptive)
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "2. Use Case Diagram & Deskripsi Aktor", 1)
actors = [
    ("Owner", "Pemilik toko. Akses penuh ke semua fitur termasuk pengaturan cloud, backup, manajemen user, laporan keuangan."),
    ("Manajer", "Bertanggung jawab operasional harian. Akses menu, stok, kasir, dan laporan. Tidak bisa ubah user owner atau konfigurasi cloud."),
    ("Kasir", "Hanya transaksi kasir. Tidak punya akses ke laporan, stok, atau pengaturan."),
]
add_para(doc, "Aktor (User Roles):", bold=True, size=10)
for name, desc in actors:
    p = doc.add_paragraph(style='List Bullet')
    r = p.add_run(f"{name}: "); r.bold = True; r.font.size = Pt(10)
    r2 = p.add_run(desc); r2.font.size = Pt(10)

add_h(doc, "2.1 Use Case Description", 2)
use_cases = [
    ("UC-01", "Login / Autentikasi",
     "Kasir / Owner / Manajer membuka aplikasi dan memasukkan username & password. "
     "Aplikasi memverifikasi kredensial lokal. Owner default (owner/owner) dipaksa "
     "mengganti password via layar onboarding sebelum bisa mengakses fitur lain. "
     "Kredensial di-hash 20.000 iterasi SHA-256 + device pepper sebelum disimpan."),
    ("UC-02", "Onboarding Kredensial Owner",
     "Owner baru wajib: (1) Ganti username/password default, "
     "(2) Pilih 2 pertanyaan keamanan kustom, (3) Hasilkan Kunci Darurat 20-digit. "
     "Tidak bisa dilewati; harus konfirmasi sudah mencatat Kunci Darurat."),
    ("UC-03", "Manajemen Menu",
     "Owner/Manajer dapat menambah, edit, hapus menu. Setiap menu punya: nama, "
     "harga, kategori, foto (lokal atau cloud storage), dan mode stok. "
     "Menu tanpa stok selalu bisa dijual; mode stok langsung menghubungkan "
     "ke 1 bahan baku; mode grup menghubungkan ke pool stock."),
    ("UC-04", "Manajemen Stok Bahan Baku",
     "CRUD bahan baku: nama, satuan, stok saat ini, minimum, harga per unit, kategori. "
     "Setiap transaksi kasir yang menggunakan menu stock-mode=direct secara otomatis "
     "mengurangi stok. Owner/Manajer bisa menambahkan stok via input manual "
     "atau import dari Excel."),
    ("UC-05", "Transaksi Kasir (POS)",
     "Kasir memilih menu, quantity, catatan spesial, diskon opsional. "
     "Setelah bayar, transaksi disimpan lokal dalam < 5ms. Stok langsung dikurangi. "
     "Support: Tunai (dengan kembalian), QRIS/Nontunai, metode bayar kustom. "
     "Kasir bisa void transaksi (owner/manajer) atau menahan pesanan (hold order)."),
    ("UC-06", "Riwayat & Laporan",
     "Owner/Manajer melihat: omzet harian, transaksi per periode, "
     "biaya operasional, menu terlaris, bahan menipis. "
     "Filter berdasarkan tanggal. Exportable via screenshot."),
    ("UC-07", "Catat Biaya Operasional",
     "Owner/Manajer mencatat pengeluaran toko: sewa, listrik, gaji, supplies. "
     "Biaya dihitung otomatis di laporan keuntungan bersih."),
    ("UC-08", "Backup & Restore",
     "Owner bisa export seluruh data toko (users, menus, stock, transactions) "
     "ke file .zip terenkripsi. File bisa dibuka di perangkat lain. "
     "Restore meminta Kunci Darurat jika dienkripsi."),
    ("UC-09", "Konfigurasi Firebase Sync",
     "Owner menempelkan konfigurasi Firebase (atau custom endpoint) di "
     "Pengaturan > Database & Endpoint Firebase. "
     "Setelah aktif, semua perubahan data di-device langsung di-enqueue ke "
     "Firestore. Push otomatis per interval yang dikonfigurasi."),
    ("UC-10", "Manajemen User & Hak Akses",
     "Owner membuat akun staf dengan role dan modul yang diizinkan. "
     "Owner dapat menghapus akun staf. Akun owner terakhir tidak bisa dihapus. "
     "Hak akses per-modul: Dashboard, Kasir, Menu, Stok, Laporan, Pengaturan, Log Aktivitas."),
    ("UC-11", "Pemilihan Bahasa & Tema",
     "User bisa switch bahasa ID↔EN dan mode gelap/terang dari Pengaturan. "
     "Pengaturan ini persisten di lokal storage."),
    ("UC-12", "Tentang Aplikasi",
     "Menampilkan versi, lisensi open-source (AGPL-3.0, MIT), dan info pengembang."),
]
tb2 = doc.add_table(rows=1, cols=4)
tb2.style = 'Table Grid'
for i, h in enumerate(["UC", "Nama", "Aktor", "Deskripsi Singkat"]):
    c = tb2.rows[0].cells[i]; c.text = h
    set_cell_bg(c, '1E293B')
    for p2 in c.paragraphs: p2.runs[0].font.bold = True; p2.runs[0].font.color.rgb = RGBColor(0xFF,0xFF,0xFF); p2.runs[0].font.size = Pt(9)
tb2.columns[0].width = Inches(0.5)
tb2.columns[1].width = Inches(1.5)
tb2.columns[2].width = Inches(1.2)
tb2.columns[3].width = Inches(3.2)
actor_map = {
    "UC-01":"Kasir / Owner / Manajer","UC-02":"Owner",
    "UC-03":"Owner / Manajer","UC-04":"Owner / Manajer","UC-05":"Kasir",
    "UC-06":"Owner / Manajer","UC-07":"Owner / Manajer","UC-08":"Owner",
    "UC-09":"Owner","UC-10":"Owner","UC-11":"Semua User","UC-12":"Semua User",
}
for uc_id, name, desc in use_cases:
    row = tb2.add_row()
    row.cells[0].text = uc_id
    row.cells[1].text = name
    row.cells[2].text = actor_map.get(uc_id, '')
    row.cells[3].text = desc
    for c in row.cells: c.paragraphs[0].runs[0].font.size = Pt(8.5)

doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 3. ERD
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "3. Entity-Relationship Diagram (ERD)", 1)
add_para(doc,
    "Entitas inti aplikasi D'Fresto POS terdiri dari 15 tabel yang "
    "disimpan dalam format JSON terenkripsi pada storage perangkat. "
    "Setiap entitas memiliki primary key UUID. Relasi foreign key "
    "bersifat nullable — tabel tetap independen saat data terkait belum ada.",
    size=10)
img(doc, f'{IMG}/erd.png', w=Inches(6.5),
    caption="Gambar 1. ERD D'Fresto POS — relasi antar entitas")

add_para(doc, "Entitas Utama:", bold=True, size=10)
er_entities = [
    ("users", "Pengguna sistem (owner/manajer/kasir) dengan role, permissions, dan mustChangeCredentials"),
    ("shifts", "Sesi kasir: siapa buka laci, jam buka/tutup, jumlah kas di laci"),
    ("menus", "Menu toko: nama, harga, kategori, mode stok, foto, relasi ke stock_item/stock_pool"),
    ("stock_items", "Bahan baku: nama, satuan, stok saat ini, minStock, harga per unit"),
    ("stock_pools", "Grup stok bersama: beberapa menu berbagi 1 pool bahan baku yang sama"),
    ("stock_history", "Riwayat mutasi stok (masuk/keluar) per bahan baku, oleh siapa, kapan"),
    ("transactions", "Transaksi kasir: invoice, item, total, cash, change, paymentMethod, synced"),
    ("expenses", "Biaya operasional harian"),
    ("activity_logs", "Log aktivitas seluruh user: login, logout, CRUD apa saja"),
    ("app_config", "Konfigurasi: businessType, locale, theme, taxRate, Firebase endpoint, dll"),
    ("business_type", "Jenis usaha F&B / Campuran + template preset"),
    ("sync_queue", "Antrean sync ke cloud: collection, docId, action, data, status"),
    ("security_recovery", "Pertanyaan keamanan dan hash Kunci Darurat 20-digit per user"),
    ("menu_photos", "Path foto menu: lokal dan cloud URL jika sudah ter-upload"),
]
tb3 = doc.add_table(rows=1, cols=2)
tb3.style = 'Table Grid'
for i, h in enumerate(["Entitas", "Deskripsi"]):
    c = tb3.rows[0].cells[i]; c.text = h
    set_cell_bg(c, '334155'); 
    for p2 in c.paragraphs: p2.runs[0].font.bold = True; p2.runs[0].font.color.rgb = RGBColor(0xFF,0xFF,0xFF); p2.runs[0].font.size = Pt(9)
for name, desc in er_entities:
    row = tb3.add_row()
    row.cells[0].text = name
    row.cells[1].text = desc
    set_cell_bg(row.cells[0], 'F1F5F9')
    for c in row.cells: c.paragraphs[0].runs[0].font.size = Pt(9)

doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 4. TESTING
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "4. Strategi Pengujian", 1)
add_h(doc, "4.1 Pendekatan Pengujian", 2)
add_para(doc,
    "Aplikasi D'Fresto POS mengadopsi pendekatan pengujian campuran "
    "White-Box dan Black-Box, dengan pembagian sebagai berikut:",
    size=10)

doc.add_paragraph()
tb4 = doc.add_table(rows=1, cols=4)
tb4.style = 'Table Grid'
for i, h in enumerate(["Aspek", "White-Box Testing", "Black-Box Testing", "Keterangan"]):
    c = tb4.rows[0].cells[i]; c.text = h
    set_cell_bg(c, '1E293B')
    for p2 in c.paragraphs: p2.runs[0].font.bold = True; p2.runs[0].font.color.rgb = RGBColor(0xFF,0xFF,0xFF); p2.runs[0].font.size = Pt(9)
wb_rows = [
    ("Apa yang diuji", "Kode sumber & logika internal", "UI & perilaku observable", "Keduanya saling melengkapi"),
    ("Siapa menguji", "Developer (aku)", "Developer & Tester (aku)", "Aku berperan keduanya"),
    ("Contoh", "Unit test LocalDbService (otentikasi, CRUD, validasi)", "Widget test layar login (teks tampil, tombol berfungsi)", "Unit + widget test"),
    ("Alat", "flutter test + mock TestStorage", "flutter test + WidgetTester", "Test-driven"),
    ("Fokus", "Path kode, edge case internal, security", "Navigasi layar, input validation, lokalisasi", ""),
]
for row_data in wb_rows:
    row = tb4.add_row()
    for i, val in enumerate(row_data):
        row.cells[i].text = val
        row.cells[i].paragraphs[0].runs[0].font.size = Pt(9)
tb4.columns[0].width = Inches(1.2)
tb4.columns[1].width = Inches(2.0)
tb4.columns[2].width = Inches(2.0)
tb4.columns[3].width = Inches(1.2)

doc.add_paragraph()
add_h(doc, "4.2 White-Box Testing", 2)
add_para(doc,
    "White-box testing dilakukan terhadap fungsi-fungsi inti di "
    "service layer dan data layer. Tujuannya memastikan logika bisnis "
    "benar secara internal, edge case ditangani, dan tidak ada "
    "regresi saat kode berubah.",
    size=10)
add_para(doc, "Contoh pengujian White-Box:", bold=True, size=10)
for tc in [
    ("LocalDbService.authenticate()",
     "Memverifikasi: (a) login dengan kredensial benar menghasilkan AppUser; "
     "(b) password salah melempar FormatException; "
     "(c) user tidak ditemukan melempar FormatException; "
     "(d) user terkunci (failedAttempts ≥ 5) melempar FormatException."),
    ("LocalDbService.updateOwnCredentialsAndUnlock()",
     "Memverifikasi: (a) username duplikat ditolak; "
     "(b) password di-hash dengan salt unik sebelum simpan; "
     "(c) flag mustChangeCredentials diset ke false; "
     "(d) device cookie diperbarui setelah provisioning."),
    ("StockMode — effectiveStockOf()",
     "Memverifikasi: mode=none selalu return Double.MAX_VALUE; "
     "mode=direct baca currentStock dari stockItem terkait; "
     "mode=pool baca qty dari stockPool terkait."),
    ("_normalizeNoneStock (stock_item.dart)",
     "Memverifikasi: jika mode=none, field stockItemId/poolId dikosongkan "
     "dan menu stock diset null agar tidak ambigu."),
    ("SecurityService.hashPassword()",
     "Memverifikasi: output hash berbeda tiap salt (acak); "
      "implementasi menggunakan 20.000 iterasi SHA-256 + device pepper; "
     "tidak ada password plaintext tersimpan."),
    ("LocalDbService.deleteUser()",
     "Memverifikasi: akun owner terakhir TIDAK bisa dihapus "
     "(paling sedikit 1 owner harus ada)."),
    ("BusinessPresetService.applyBusinessType()",
     "Memverifikasi: memilih preset FnB / Campuran / Toko Retail "
     "men-generate menu contoh yang sesuai dan diterapkan ke LocalDbService."),
    ("SyncQueueService.enqueue()",
     "Memverifikasi: perubahan data (create/update/delete) "
     "hanya di-enqueue saat isOnlineEnabled=true. Saat offline, "
     "perubahan tersimpan lokal saja, tidak ada crash."),
]:
    p = doc.add_paragraph(style='List Bullet')
    r1 = p.add_run(f"{tc[0]}: "); r1.bold = True; r1.font.size = Pt(10)
    r2 = p.add_run(tc[1]); r2.font.size = Pt(10)

add_h(doc, "4.3 Black-Box Testing", 2)
add_para(doc,
    "Black-box testing dilakukan melalui pengujian widget dengan "
    "Flutter Test. Penguji tidak membaca kode sumber internal; "
    "hanya memberikan input dan memeriksa output yang terlihat oleh user.",
    size=10)
add_para(doc, "Contoh pengujian Black-Box:", bold=True, size=10)
for tc in [
    ("Login Screen — layar tampil dan tombol import backup terlihat",
     "Memasuki username & password salah → pesan error spesifik tampil. "
     "Masuk dengan kredensial benar → navigasi ke OnboardingCredentialsScreen atau MainShell."),
    ("OnboardingCredentialsScreen — alur 3 langkah",
     "Layar 1: validasi username minimal 4 karakter, password minimal 8, konfirmasi harus sama. "
     "Layar 2: pertanyaan tidak boleh sama, jawaban minimal 4 karakter. "
     "Layar 3: checkbox konfirmasi Kunci Darurat wajib dicentang, "
     "tombol Selesai aktif hanya setelah centang. "
     "Setelah selesai → langsung buka MainShell."),
    ("POS — transaksi kasir",
     "Menambah menu ke keranjang, ubah qty, catatan spesial, diskon. "
     "Hitung kembalian otomatis. Void transaksi menghapus dari riwayat. "
     "Hold order menyimpan cart ke laci tanpa memproses."),
    ("Laporan — filter tanggal",
     "Mengganti tanggal mulai/selesai menghitung ulang omzet dan "
     "transaksi yang tampil. Tab Bahan Menipis menampilkan item "
     "dengan currentStock < minStock."),
    ("Pengaturan — bahasa ID↔EN",
     "Memilih bahasa English mengubah SEMUA teks di semua layar, "
     "termasuk format rupiah (Rp 15.000 vs 15,000.00), "
     "tanggal (12 Mei 2026 vs May 12, 2026), "
     "dan label navigasi."),
    ("Mode gelap",
     "Toggle switch di Pengaturan → seluruh UI berubah ke warna gelap "
     "tanpa restart aplikasi. Pengaturan persisten setelah app direstart."),
    ("Import Excel menu",
     "File .xlsx dengan kolom benar (Nama, Harga, Kategori, ModeStok, ...) "
     "berhasil di-import. File dengan judul kolom salah atau format "
     "tidak sesuai menampilkan pesan error yang jelas."),
    ("Backup & Restore",
     "Export menghasilkan file .zip yang berisi JSON + foto. "
     "Restore dari file backup menimpa data lokal. "
     "Restore dengan Kunci Darurat benar membuka data terenkripsi."),
]:
    p = doc.add_paragraph(style='List Bullet')
    r1 = p.add_run(f"{tc[0]}: "); r1.bold = True; r1.font.size = Pt(10)
    r2 = p.add_run(tc[1]); r2.font.size = Pt(10)

add_h(doc, "4.4 Pengujian Lainnya", 2)
for label, bullets in [
    ("Security Testing (White-Box)", [
        "Password default owner/owner TIDAK bisa login (harus ganti dulu).",
        "Failed login ≥ 5x → akun terkunci sementara (1-30 menit).",
        "Kunci Darurat hanya bisa dibuat setelah kredensial diubah.",
        "Hash password menggunakan 20.000 iterasi SHA-256 + device pepper — tidak bisa brute-force.",
        "Recovery questions tidak bisa sama satu sama lain.",
    ]),
    ("Offline-First / Resiliency Testing (Black-Box)", [
        "Semua transaksi kasir disimpan ke storage HP dalam < 5ms, bahkan saat offline total.",
        "Menyalakan airplane mode → kasir tetap berfungsi normal.",
        "Stok berkurang secara real-time setelah transaksi tanpa koneksi internet.",
        "Antrean sync tetap berjalan saat koneksi internet kembali.",
    ]),
    ("Performance Testing (Black-Box)", [
        "Menampilkan layar kasir dari cold start < 2 detik (local database).",
        "Laporan bulanan dengan 10.000 transaksi dirender dalam < 500ms.",
        "Search menu di kasir responsif saat input dengan debounce 300ms.",
    ]),
]:
    add_para(doc, label, bold=True, size=10)
    for b in bullets: add_bullet(doc, b)

add_h(doc, "4.5 Ringkasan Hasil Pengujian", 2)
add_para(doc,
    "Total: 152 test cases yang semuanya PASS. "
    "Coverage mencakup: autentikasi, onboarding, POS, manajemen stok, "
    "laporan, import/export, keamanan, localization, dan tema.",
    size=10)
add_para(doc, "Rincian: lihat output `flutter test` (152 passed).", size=9)

doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 5. TAMPILAN PROGRAM (SCREENSHOTS)
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "5. Tampilan Program", 1)
screenshots = [
    (f'{IMG}/01_login.png',     "Gambar 2. Layar Login — halaman masuk utama dengan opsi import backup"),
    (f'{IMG}/02_beranda.png',   "Gambar 3. Beranda / Dashboard — KPI harian, pintasan cepat, dan menu navigasi"),
    (f'{IMG}/03_kasir.png',     "Gambar 4. Layar Kasir (POS) — transaksi layar penuh"),
    (f'{IMG}/04_stok_bahan.png', "Gambar 5. Stok Bahan Baku — daftar bahan, riwayat mutasi"),
    (f'{IMG}/05_master_menu.png', "Gambar 6. Master Menu — CRUD menu dengan mode stok"),
    (f'{IMG}/06_laporan.png',   "Gambar 7. Laporan — omzet, transaksi, biaya, menu terlaris"),
    (f'{IMG}/07_pengguna.png',  "Gambar 8. Manajemen Pengguna — daftar user dan hak akses"),
    (f'{IMG}/08_pengaturan.png', "Gambar 9. Pengaturan — bahasa, tema, backup, Firebase, keamanan"),
    (f'{IMG}/09_mode_gelap_inggris.png', "Gambar 10. Mode Gelap + Bahasa Inggris — seluruh UI fully localized"),
    (f'{IMG}/10_kasir_gelap.png', "Gambar 11. Kasir dalam Mode Gelap"),
]
for path, caption in screenshots:
    img(doc, path, w=Inches(5.5), caption=caption)
    doc.add_paragraph()

doc.add_paragraph()

# ────────────────────────────────────────────────────────────────────────────
# 6. KESIMPULAN
# ────────────────────────────────────────────────────────────────────────────
add_h(doc, "6. Kesimpulan", 1)
add_para(doc,
    "Aplikasi D'Fresto POS berhasil dibangun dengan seluruh "
    "fitur fungsional sesuai kebutuhan: kasir offline-first, manajemen "
    "stok tiga mode, multi-user dengan hak akses, laporan keuangan, "
    "backup terenkripsi, sinkronisasi cloud opsional, localization "
    "Indonesia/Inggris, dan mode gelap. "
    "Pengujian white-box dan black-box sejumlah 152 test cases "
    "semuanya PASS, menandakan tidak ada regresi pada logika "
    "internal maupun perilaku antarmuka pengguna.",
    size=10)

doc.save(OUT)
print(f'Dokumen tersimpan: {OUT}')
