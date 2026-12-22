"""Dump isi template hak cipta: docx, doc (via converted), xlsx."""
import glob
import os
import subprocess

from docx import Document
import openpyxl

BASE = '/home/alstear/Projek/dfresto_mobile/docs/docs penerbitan'
TMP = '/tmp/hakcipta'
os.makedirs(TMP, exist_ok=True)


def dump_docx(path, label):
    print(f'\n{"="*70}\n{label}: {os.path.basename(path)}\n{"="*70}')
    doc = Document(path)
    print('--- PARAGRAPHS ---')
    for p in doc.paragraphs:
        t = p.text.rstrip()
        if t.strip():
            print(f'  [{p.style.name[:18]:18}] {t}')
        else:
            print('  [blank]')
    print(f'--- TABLES: {len(doc.tables)} ---')
    for ti, tbl in enumerate(doc.tables):
        print(f'  TABLE {ti}: {len(tbl.rows)}r x {len(tbl.columns)}c')
        for ri, row in enumerate(tbl.rows):
            cells = [c.text.strip().replace('\n', ' / ')[:40] for c in row.cells]
            print(f'    r{ri}: {cells}')
    # header / footer
    for si, sec in enumerate(doc.sections):
        for name, part in (('header', sec.header), ('footer', sec.footer)):
            txts = [p.text.strip() for p in part.paragraphs if p.text.strip()]
            if txts:
                print(f'  {name}[{si}]: {txts}')


docx_files = [
    ('PERNYATAAN', f'{BASE}/20240927_DOWNLOAD_FILE_TEMPLATE_PERNYATAAN_HAK_CIPTA (3).docx'),
    ('KTP', f'{BASE}/20231110_4_DOWNLOAD_FILE_TEMPLATE_FROM_FILE_KTP_PENCIPTA (1).docx'),
]
for label, p in docx_files:
    dump_docx(p, label)

# Convert .doc -> .docx
doc_file = f'{BASE}/20240927_DOWNLOAD_FILE_TEMPLATE_PENGALIHAN_HAK_CIPTA (3).doc'
out = f'{TMP}/pengalihan.docx'
if not os.path.exists(out):
    subprocess.run(['soffice', '--headless', '--convert-to', 'docx',
                    '--outdir', TMP, doc_file],
                   check=False, capture_output=True, timeout=180)
    # soffice names output after original
    produced = f'{TMP}/20240927_DOWNLOAD_FILE_TEMPLATE_PENGALIHAN_HAK_CIPTA (3).docx'
    if os.path.exists(produced):
        os.rename(produced, out)
print('\nCONVERTED exists:', os.path.exists(out))
if os.path.exists(out):
    dump_docx(out, 'PENGALIHAN')

# XLSX
xlsx = f'{BASE}/20260624_3._DOWNLOAD_FILE_TEMPLATE_BIODATA_PENCIPTA (1).xlsx'
print(f'\n{"="*70}\nBIODATA: {os.path.basename(xlsx)}\n{"="*70}')
wb = openpyxl.load_workbook(xlsx, data_only=False)
for ws in wb.worksheets:
    print(f'  SHEET: {ws.title}  dims={ws.dimensions}  max_row={ws.max_row} max_col={ws.max_column}')
    for row in ws.iter_rows(min_row=1, max_row=min(ws.max_row, 40)):
        vals = [(c.coordinate, str(c.value)[:45]) for c in row if c.value is not None]
        if vals:
            print('   ', vals)
    if ws.merged_cells.ranges:
        print('    merged:', [str(r) for r in list(ws.merged_cells.ranges)[:12]])
