"""Inspect docx files."""
from docx import Document

def outline(path):
    doc = Document(path)
    print(f"\n{'='*60}\n{path}\n{'='*60}")
    for p in doc.paragraphs:
        t = p.text.strip()
        if t:
            style = p.style.name[:22]
            print(f"  [{style:22}] {t[:90]}")
    print(f"\n  TABLES: {len(doc.tables)}")
    for i, tbl in enumerate(doc.tables):
        print(f"  Table {i}: {len(tbl.rows)} rows x {len(tbl.columns)} cols")
        for j, row in enumerate(tbl.rows[:3]):
            print(f"    row{j}: {[c.text[:30] for c in row.cells]}")

for p in [
    "/home/alstear/Unduhan/Optimalisasi Transaksi Penjualan Fried Chicken melalui Web Kasir pada Usaha Rumahan D'Frest.docx",
    "/home/alstear/Projek/dfresto_mobile/docs/Laporan_DFresto_POS.docx",
]:
    try:
        outline(p)
    except Exception as e:
        print(f"ERROR reading {p}: {e}")
