"""Locate the template and print its outline."""
import glob
import os
from docx import Document

cands = glob.glob('/home/alstear/Unduhan/*Frest*.docx') + glob.glob('/home/alstear/Unduhan/*frest*.docx')
print('CANDIDATES:')
for f in sorted(set(cands)):
    print('  ', repr(f), os.path.getsize(f))

target = sorted(set(cands))[0]
print('\nTARGET:', repr(target))
doc = Document(target)
print('\n--- OUTLINE ---')
for p in doc.paragraphs:
    t = p.text.strip()
    if t:
        print(f'  [{p.style.name[:22]:22}] {t[:100]}')
print('\nTABLES:', len(doc.tables))
