import docx
from docx.shared import Pt
from docx.enum.text import WD_ALIGN_PARAGRAPH

# Load existing
doc = docx.Document('/home/alstear/Unduhan/proposal-proyek-dfresto-kasir.docx')

# Create new doc to be safe
new_doc = docx.Document()

def add_heading(text, level=1):
    h = new_doc.add_heading(text, level=level)
    return h

def add_para(text, style='Normal'):
    p = new_doc.add_paragraph(text, style=style)
    return p

# Rebuild structure
add_heading("PROPOSAL PROYEK PERANGKAT LUNAK: PENGEMBANGAN SISTEM POINT OF SALE (DFRESTO-KASIR)", 0)
add_heading("I. PENDAHULUAN", 1)
add_para("1.1 Latar Belakang\nOperasional kasir DF Resto manual. Perlu digitalisasi.")
add_para("1.2 Rumusan Masalah\nBagaimana membangun POS Android offline-first dengan optimasi citra.")
add_para("1.3 Tujuan Proyek\nDigitalisasi transaksi, Auto-HD foto menu, efisiensi operasional.")
add_para("1.4 Ruang Lingkup\nAndroid client, SQLite, REST API, OpenCV Python.")

add_heading("II. LANDASAN TEORI", 1)
add_para("Teori POS, Manajemen Proyek, Pengolahan Citra.")

add_heading("III. RENCANA PROYEK (MANAJEMEN PROYEK)", 1)
add_para("3.1 Work Breakdown Structure (WBS)")
# Re-add Table 1
t1 = new_doc.add_table(rows=6, cols=4)
t1.style = 'Table Grid'
# ... fill table 1 ...

add_para("3.2 Analisis Biaya")
# Re-add Table 3
t3 = new_doc.add_table(rows=6, cols=3)
t3.style = 'Table Grid'
# ... fill table 3 ...

# Save
new_doc.save('/home/alstear/Unduhan/proposal-proyek-dfresto-kasir-structured.docx')
