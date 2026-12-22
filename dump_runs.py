"""Dump runs of target paragraphs (pernyataan & pengalihan)."""
from docx import Document

CASES = [
    ('PERNYATAAN',
     '/home/alstear/Projek/dfresto_mobile/docs/docs penerbitan/20240927_DOWNLOAD_FILE_TEMPLATE_PERNYATAAN_HAK_CIPTA (3).docx',
     ['Berupa', 'Berjudul', 'Tempat, Tanggal', 'Nama Lengkap Ketua', 'Tulis Nama Lengkap Anggota']),
    ('PENGALIHAN',
     '/tmp/hakcipta/pengalihan.docx',
     ['N a m a', 'Alamat', 'Diisi dengan Jenis HKI', 'Diisi Judul HKI', 'Tempat, Tanggal',
      'Nama Lengkap Ketua', 'Tulis Nama Lengkap Anggota', 'dst']),
]

for label, path, keys in CASES:
    doc = Document(path)
    print(f'\n{"="*70}\n{label}\n{"="*70}')
    for i, p in enumerate(doc.paragraphs):
        t = p.text
        if any(k in t for k in keys) or not t.strip():
            continue
        print(f'\n[{i}] style={p.style.name} align={p.alignment}')
        for j, r in enumerate(p.runs):
            print(f'   r{j}: bold={r.bold} size={r.font.size} {r.text!r}')
