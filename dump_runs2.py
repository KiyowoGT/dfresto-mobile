"""Dump runs for paragraphs containing given keys."""
from docx import Document

CASES = [
    ('PERNYATAAN',
     '/home/alstear/Projek/dfresto_mobile/docs/docs penerbitan/20240927_DOWNLOAD_FILE_TEMPLATE_PERNYATAAN_HAK_CIPTA (3).docx',
     ['Berupa', 'Berjudul', 'Tempat, Tanggal', 'Nama Lengkap Ketua', 'Tulis Nama Lengkap Anggota',
      'Materai', 'Agus', 'ttd asli']),
    ('PENGALIHAN',
     '/tmp/hakcipta/pengalihan.docx',
     ['N a m a', 'Alamat', 'Diisi dengan', 'Tempat, Tanggal', 'Ketua Pencipta', 'Tulis Nama',
      'Agus', 'Pihak II', 'dst', 'ttd asli']),
]

for label, path, keys in CASES:
    doc = Document(path)
    print(f'\n{"="*72}\n{label}\n{"="*72}')
    for i, p in enumerate(doc.paragraphs):
        t = p.text
        if not any(k in t for k in keys):
            continue
        print(f'\n[{i}] style={p.style.name} align={p.alignment} text={t[:95]!r}')
        for j, r in enumerate(p.runs):
            print(f'   r{j}: {r.text!r}')
