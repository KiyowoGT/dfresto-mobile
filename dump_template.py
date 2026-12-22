"""Dump headings of template and extract PDF text of the friend's report."""
import glob
from docx import Document

cands = sorted(set(glob.glob('/home/alstear/Unduhan/*Frest*.docx')))
doc = Document(cands[0])
print('=== TEMPLATE HEADINGS / OUTLINE ===')
for p in doc.paragraphs:
    t = p.text.strip()
    st = p.style.name
    if not t:
        continue
    if st.startswith('Heading') or st == 'Title':
        print(f'[{st}] {t}')
print('\nTOTAL paragraphs:', len(doc.paragraphs))
print('TABLES:', len(doc.tables))
for i, tbl in enumerate(doc.tables):
    print(f'  T{i}: {len(tbl.rows)}x{len(tbl.columns)} | head: {[c.text[:22] for c in tbl.rows[0].cells]}')
print('\nINLINE SHAPES (images):', len(doc.inline_shapes))
