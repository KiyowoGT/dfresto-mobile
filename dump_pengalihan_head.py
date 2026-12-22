"""Print paragraphs 1-22 of pengalihan with runs."""
from docx import Document

doc = Document('/tmp/hakcipta/pengalihan.docx')
for i, p in enumerate(doc.paragraphs[:23]):
    print(f'\n[{i}] align={p.alignment} text={p.text[:100]!r}')
    for j, r in enumerate(p.runs):
        if r.text.strip():
            print(f'   r{j}: {r.text!r}')
