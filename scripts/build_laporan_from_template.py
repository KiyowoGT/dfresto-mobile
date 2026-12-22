#!/usr/bin/env python3
"""Edit a duplicate of the UBSI template .docx in-place to produce the complete
MPPL Final Implementation Report for D'Fresto POS (dfresto_mobile).
Preserves the template's UBSI cover logo (P0), margins (4-4-3-3 cm), styles,
and XML structure while replacing all content to align 100% with 0100-P09-12.pdf
and the verified dfresto_mobile codebase.
"""

import os
import shutil
import subprocess
from docx import Document
from docx.shared import Inches, Pt, RGBColor, Cm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL
from docx.enum.section import WD_SECTION
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

TEMPLATE_SRC = (
    "/home/alstear/Unduhan/"
    "Optimalisasi Transaksi Penjualan Fried Chicken melalui Web Kasir "
    "pada Usaha Rumahan D’Frest.docx"
)
OUT_DOCX = "/home/alstear/Unduhan/Laporan_Implementasi_MPPL_DFresto_POS.docx"
OUT_PDF = "/home/alstear/Unduhan/Laporan_Implementasi_MPPL_DFresto_POS.pdf"

PROJEK = "/home/alstear/Projek/dfresto_mobile"
DIAGRAMS = f"{PROJEK}/docs/diagrams"
IMG_DIR = f"{PROJEK}/docs/img"
ERD_PNG = f"{PROJEK}/docs/erd.png"

FONT_NAME = "Times New Roman"


# ---------------------------------------------------------------------------
# XML Helpers
# ---------------------------------------------------------------------------
def set_cell_bg(cell, hex_color):
    tcPr = cell._tc.get_or_add_tcPr()
    for old in tcPr.findall(qn("w:shd")):
        tcPr.remove(old)
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), hex_color)
    tcPr.append(shd)


def set_cell_margins(cell, top=80, bottom=80, left=120, right=120):
    tcPr = cell._tc.get_or_add_tcPr()
    for old in tcPr.findall(qn("w:tcMar")):
        tcPr.remove(old)
    tcMar = OxmlElement("w:tcMar")
    for side, val in [("top", top), ("bottom", bottom), ("left", left), ("right", right)]:
        el = OxmlElement(f"w:{side}")
        el.set(qn("w:w"), str(val))
        el.set(qn("w:type"), "dxa")
        tcMar.append(el)
    tcPr.append(tcMar)


def remove_table_borders(table):
    tblPr = table._tbl.tblPr
    for old in tblPr.findall(qn("w:tblBorders")):
        tblPr.remove(old)
    borders = OxmlElement("w:tblBorders")
    for side in ["top", "left", "bottom", "right", "insideH", "insideV"]:
        b = OxmlElement(f"w:{side}")
        b.set(qn("w:val"), "none")
        borders.append(b)
    tblPr.append(borders)


def set_table_borders(table, color="9CA3AF", sz="4"):
    tblPr = table._tbl.tblPr
    for old in tblPr.findall(qn("w:tblBorders")):
        tblPr.remove(old)
    borders = OxmlElement("w:tblBorders")
    for side in ["top", "left", "bottom", "right", "insideH", "insideV"]:
        b = OxmlElement(f"w:{side}")
        b.set(qn("w:val"), "single")
        b.set(qn("w:sz"), sz)
        b.set(qn("w:space"), "0")
        b.set(qn("w:color"), color)
        borders.append(b)
    tblPr.append(borders)


def repeat_header_row(row):
    trPr = row._tr.get_or_add_trPr()
    tblHeader = OxmlElement("w:tblHeader")
    trPr.append(tblHeader)


def prevent_row_split(row):
    trPr = row._tr.get_or_add_trPr()
    cantSplit = OxmlElement("w:cantSplit")
    trPr.append(cantSplit)


def add_page_number_field(paragraph, fmt="decimal"):
    """Insert dynamic Word PAGE field into a paragraph."""
    run = paragraph.add_run()
    run.font.name = FONT_NAME
    run.font.size = Pt(11)
    fldChar1 = OxmlElement("w:fldChar")
    fldChar1.set(qn("w:fldCharType"), "begin")
    instrText = OxmlElement("w:instrText")
    instrText.set(qn("xml:space"), "preserve")
    instrText.text = " PAGE "
    fldChar2 = OxmlElement("w:fldChar")
    fldChar2.set(qn("w:fldCharType"), "separate")
    fldChar3 = OxmlElement("w:fldChar")
    fldChar3.set(qn("w:fldCharType"), "end")
    run._r.append(fldChar1)
    run._r.append(instrText)
    run._r.append(fldChar2)
    run._r.append(fldChar3)


def set_pg_num_type(sectPr, fmt="decimal", start=None):
    for old in sectPr.findall(qn("w:pgNumType")):
        sectPr.remove(old)
    pgNum = OxmlElement("w:pgNumType")
    pgNum.set(qn("w:fmt"), fmt)
    if start is not None:
        pgNum.set(qn("w:start"), str(start))
    sectPr.append(pgNum)


def normalize_page_margins(sectPr):
    """Ensure integer twips (4cm top/left, 3cm bottom/right) & A4 page size."""
    for old in sectPr.findall(qn("w:pgSz")):
        sectPr.remove(old)
    pgSz = OxmlElement("w:pgSz")
    pgSz.set(qn("w:w"), "11906")   # 21.0 cm (A4)
    pgSz.set(qn("w:h"), "16838")   # 29.7 cm (A4)
    sectPr.append(pgSz)

    for old in sectPr.findall(qn("w:pgMar")):
        sectPr.remove(old)
    pgMar = OxmlElement("w:pgMar")
    pgMar.set(qn("w:top"), "2268")     # 4.0 cm
    pgMar.set(qn("w:left"), "2268")    # 4.0 cm
    pgMar.set(qn("w:bottom"), "1701")  # 3.0 cm
    pgMar.set(qn("w:right"), "1701")   # 3.0 cm
    pgMar.set(qn("w:header"), "720")
    pgMar.set(qn("w:footer"), "720")
    pgMar.set(qn("w:gutter"), "0")
    sectPr.append(pgMar)


def clear_header_footer(hf):
    hf.is_linked_to_previous = False
    for p in list(hf.paragraphs):
        el = p._element
        el.getparent().remove(el)


# ---------------------------------------------------------------------------
# Content Helpers
# ---------------------------------------------------------------------------
def style_run(run, size=12, bold=False, italic=False, color=RGBColor(0, 0, 0), font_name=FONT_NAME):
    run.font.name = font_name
    run.font.size = Pt(size)
    run.bold = bold
    run.italic = italic
    if color is not None:
        run.font.color.rgb = color


def add_p(doc, text="", align=WD_ALIGN_PARAGRAPH.JUSTIFY, size=12, bold=False,
          italic=False, space_before=0, space_after=6, line_spacing=1.5,
          indent_cm=0.0, keep_with_next=False):
    p = doc.add_paragraph()
    p.alignment = align
    pf = p.paragraph_format
    pf.space_before = Pt(space_before)
    pf.space_after = Pt(space_after)
    pf.line_spacing = line_spacing
    pf.keep_with_next = keep_with_next
    if indent_cm:
        pf.first_line_indent = Cm(indent_cm)
    if text:
        r = p.add_run(text)
        style_run(r, size=size, bold=bold, italic=italic)
    return p


def add_h1(doc, text, centered=True, page_break=True):
    if page_break:
        doc.add_page_break()
    p = doc.add_paragraph(style="Heading 1")
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER if centered else WD_ALIGN_PARAGRAPH.LEFT
    pf = p.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(12)
    pf.line_spacing = 1.5
    pf.keep_with_next = True
    r = p.add_run(text)
    style_run(r, size=14, bold=True)
    return p


def add_chapter_heading(doc, bab_label, bab_title, page_break=True):
    if page_break:
        doc.add_page_break()
    p1 = doc.add_paragraph(style="Heading 1")
    p1.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p1.paragraph_format.space_before = Pt(0)
    p1.paragraph_format.space_after = Pt(2)
    p1.paragraph_format.line_spacing = 1.15
    p1.paragraph_format.keep_with_next = True
    r1 = p1.add_run(bab_label)
    style_run(r1, size=14, bold=True)

    p2 = doc.add_paragraph(style="Heading 1")
    p2.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p2.paragraph_format.space_before = Pt(0)
    p2.paragraph_format.space_after = Pt(14)
    p2.paragraph_format.line_spacing = 1.15
    p2.paragraph_format.keep_with_next = True
    r2 = p2.add_run(bab_title)
    style_run(r2, size=14, bold=True)
    return p2


def add_h2(doc, text):
    p = doc.add_paragraph(style="Heading 2")
    p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    pf = p.paragraph_format
    pf.space_before = Pt(12)
    pf.space_after = Pt(6)
    pf.line_spacing = 1.3
    pf.keep_with_next = True
    r = p.add_run(text)
    style_run(r, size=12, bold=True)
    return p


def add_h3(doc, text):
    p = doc.add_paragraph(style="Heading 3")
    p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    pf = p.paragraph_format
    pf.space_before = Pt(8)
    pf.space_after = Pt(4)
    pf.line_spacing = 1.3
    pf.keep_with_next = True
    r = p.add_run(text)
    style_run(r, size=12, bold=True)
    return p


def add_bullet(doc, lead, body="", size=12):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    pf = p.paragraph_format
    pf.left_indent = Cm(0.75)
    pf.first_line_indent = Cm(-0.45)
    pf.space_before = Pt(0)
    pf.space_after = Pt(4)
    pf.line_spacing = 1.4
    rb = p.add_run("•\t")
    style_run(rb, size=size, bold=False)
    if body:
        r1 = p.add_run(lead)
        style_run(r1, size=size, bold=True)
        r2 = p.add_run(body)
        style_run(r2, size=size, bold=False)
    else:
        r1 = p.add_run(lead)
        style_run(r1, size=size, bold=False)
    return p


def add_numbered(doc, num_str, lead, body="", size=12):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    pf = p.paragraph_format
    pf.left_indent = Cm(0.75)
    pf.first_line_indent = Cm(-0.55)
    pf.space_before = Pt(0)
    pf.space_after = Pt(4)
    pf.line_spacing = 1.4
    r0 = p.add_run(f"{num_str}\t")
    style_run(r0, size=size, bold=bool(body))
    if body:
        r1 = p.add_run(lead)
        style_run(r1, size=size, bold=True)
        r2 = p.add_run(body)
        style_run(r2, size=size, bold=False)
    else:
        r1 = p.add_run(lead)
        style_run(r1, size=size, bold=False)
    return p


def add_table(doc, headers, rows, col_widths_cm=None, caption=None, font_size=10):
    if caption:
        cp = add_p(doc, caption, align=WD_ALIGN_PARAGRAPH.CENTER, size=10.5, bold=True,
                   space_before=8, space_after=4, line_spacing=1.15, keep_with_next=True)
    tbl = doc.add_table(rows=1, cols=len(headers))
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    set_table_borders(tbl, color="6B7280", sz="4")

    hdr_row = tbl.rows[0]
    repeat_header_row(hdr_row)
    prevent_row_split(hdr_row)
    for idx, h in enumerate(headers):
        cell = hdr_row.cells[idx]
        cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
        set_cell_bg(cell, "1E293B")
        set_cell_margins(cell, top=80, bottom=80, left=100, right=100)
        p = cell.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = 1.15
        r = p.add_run(h)
        style_run(r, size=font_size, bold=True, color=RGBColor(255, 255, 255))

    for r_i, row_data in enumerate(rows):
        row = tbl.add_row()
        prevent_row_split(row)
        bg = "F8FAFC" if r_i % 2 == 1 else "FFFFFF"
        is_total = isinstance(row_data[0], str) and (
            row_data[0].startswith("TOTAL") or row_data[0].startswith("SUBTOTAL")
        )
        if is_total:
            bg = "E2E8F0"
        for c_i, val in enumerate(row_data):
            cell = row.cells[c_i]
            cell.vertical_alignment = WD_ALIGN_VERTICAL.TOP
            set_cell_bg(cell, bg)
            set_cell_margins(cell, top=65, bottom=65, left=100, right=100)
            p = cell.paragraphs[0]
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER if (c_i == 0 and len(str(val)) <= 6) else WD_ALIGN_PARAGRAPH.LEFT
            p.paragraph_format.space_before = Pt(0)
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.15
            r = p.add_run(str(val))
            style_run(r, size=font_size, bold=(is_total or c_i == 0 and len(str(val)) <= 7))

    if col_widths_cm:
        for row in tbl.rows:
            for i, w in enumerate(col_widths_cm):
                row.cells[i].width = Cm(w)

    add_p(doc, "", space_before=0, space_after=4, line_spacing=1.0)
    return tbl


def add_figure(doc, path, width_cm, caption):
    if not os.path.exists(path):
        raise FileNotFoundError(f"Gambar tidak ditemukan: {path}")
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(8)
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.keep_with_next = True
    run = p.add_run()
    run.add_picture(path, width=Cm(width_cm))

    cap = doc.add_paragraph()
    cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
    cap.paragraph_format.space_before = Pt(0)
    cap.paragraph_format.space_after = Pt(10)
    cap.paragraph_format.line_spacing = 1.15
    rc = cap.add_run(caption)
    style_run(rc, size=10.5, italic=True)


def add_screenshot_pair(doc, img_left, cap_left, img_right, cap_right):
    """Place two portrait mobile screenshots side by side in a borderless table."""
    tbl = doc.add_table(rows=2, cols=2)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    remove_table_borders(tbl)
    prevent_row_split(tbl.rows[0])
    prevent_row_split(tbl.rows[1])

    for col_idx, (img_path, cap_text) in enumerate([(img_left, cap_left), (img_right, cap_right)]):
        if not os.path.exists(img_path):
            raise FileNotFoundError(f"Screenshot tidak ditemukan: {img_path}")
        c_img = tbl.rows[0].cells[col_idx]
        c_img.width = Cm(6.9)
        set_cell_margins(c_img, top=40, bottom=40, left=60, right=60)
        p_img = c_img.paragraphs[0]
        p_img.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p_img.paragraph_format.space_before = Pt(0)
        p_img.paragraph_format.space_after = Pt(0)
        p_img.paragraph_format.keep_with_next = True
        p_img.add_run().add_picture(img_path, width=Cm(5.3))

        c_cap = tbl.rows[1].cells[col_idx]
        c_cap.width = Cm(6.9)
        set_cell_margins(c_cap, top=20, bottom=80, left=60, right=60)
        p_cap = c_cap.paragraphs[0]
        p_cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p_cap.paragraph_format.space_before = Pt(0)
        p_cap.paragraph_format.space_after = Pt(0)
        p_cap.paragraph_format.line_spacing = 1.15
        rc = p_cap.add_run(cap_text)
        style_run(rc, size=9.5, italic=True)

    add_p(doc, "", space_before=0, space_after=4, line_spacing=1.0)


def add_toc_entries(doc, rows):
    """Render clean, consistent front-matter list rows (Daftar Isi / Gambar / Tabel)."""
    tbl = doc.add_table(rows=0, cols=2)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    remove_table_borders(tbl)
    for title, ref_label, bold_row in rows:
        row = tbl.add_row()
        prevent_row_split(row)
        c0, c1 = row.cells[0], row.cells[1]
        c0.width = Cm(12.4)
        c1.width = Cm(1.5)
        set_cell_margins(c0, top=12, bottom=12, left=20, right=40)
        set_cell_margins(c1, top=12, bottom=12, left=20, right=20)
        p0 = c0.paragraphs[0]
        p0.alignment = WD_ALIGN_PARAGRAPH.LEFT
        p0.paragraph_format.space_before = Pt(0)
        p0.paragraph_format.space_after = Pt(0)
        p0.paragraph_format.line_spacing = 1.12
        style_run(p0.add_run(title), size=10.5, bold=bold_row)

        p1 = c1.paragraphs[0]
        p1.alignment = WD_ALIGN_PARAGRAPH.RIGHT
        p1.paragraph_format.space_before = Pt(0)
        p1.paragraph_format.space_after = Pt(0)
        p1.paragraph_format.line_spacing = 1.12
        style_run(p1.add_run(ref_label), size=10.5, bold=bold_row)


# ---------------------------------------------------------------------------
# Main Builder (2-pass for exact TOC/Figure/Table page numbers)
# ---------------------------------------------------------------------------
def build_doc(page_map=None):
    page_map = page_map or {}
    if not os.path.exists(TEMPLATE_SRC):
        raise FileNotFoundError(f"Template sumber tidak ditemukan: {TEMPLATE_SRC}")

    # 1. Duplicate template to destination path and edit in-place
    shutil.copy2(TEMPLATE_SRC, OUT_DOCX)
    doc = Document(OUT_DOCX)

    # Set default Normal style font to Times New Roman 12pt
    if "normal" in doc.styles:
        st_norm = doc.styles["normal"]
        st_norm.font.name = FONT_NAME
        st_norm.font.size = Pt(12)

    # 2. Clean out all body elements AFTER P0 (UBSI Cover Logo), preserving P0!
    body = doc.element.body
    p0_el = doc.paragraphs[0]._element
    for child in list(body):
        if child is p0_el:
            continue
        if child.tag.endswith("sectPr"):
            continue
        body.remove(child)

    # Resize P0 UBSI logo proportionally so entire Cover fits cleanly on Page 1
    p0 = doc.paragraphs[0]
    p0.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p0.paragraph_format.space_before = Pt(0)
    p0.paragraph_format.space_after = Pt(8)
    for shp in doc.inline_shapes:
        if shp.height > 0:
            ratio = shp.width / shp.height
            shp.height = Cm(3.3)
            shp.width = int(Cm(3.3) * ratio)

    # Normalize final sectPr (which becomes Section 2 after inserting Section 1 break)
    normalize_page_margins(doc.sections[0]._sectPr)

    # =======================================================================
    # SECTION 1: FRONT MATTER (Cover, Kata Pengantar, Daftar..., Ringkasan)
    # =======================================================================
    # Lembar Judul (Cover)
    add_p(doc, "LAPORAN IMPLEMENTASI PROYEK PERANGKAT LUNAK",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=13.5, bold=True, space_before=0, space_after=4, line_spacing=1.15)
    add_p(doc, "PENGEMBANGAN SISTEM POINT OF SALE (D'FRESTO POS)\nBERBASIS ANDROID OFFLINE-FIRST DENGAN KEAMANAN LOKAL CHACHA20-POLY1305",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=12.5, bold=True, space_before=0, space_after=6, line_spacing=1.2)
    add_p(doc, "Disusun untuk Memenuhi Tugas Proyek Tahap Akhir Mata Kuliah\nManajemen Proyek Perangkat Lunak (Project Based-Learning)",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=11, italic=True, space_before=0, space_after=10, line_spacing=1.2)

    add_p(doc, "Disusun Oleh:",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=12, bold=False, space_before=4, space_after=2, line_spacing=1.15)
    add_p(doc, "Kelompok 1 – Kelas 15.5D.07",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=12, bold=True, space_before=0, space_after=8, line_spacing=1.15)

    cover_members = [
        ("1.", "Syahid Ahmad Yasin", "15241007"),
        ("2.", "Josua Eriek Kurniawan", "15241108"),
        ("3.", "Raditya Fernanda Putra", "15241034"),
        ("4.", "Muhammad Daffa Saputra", "15240982"),
        ("5.", "Regina Safriana Halim", "15241101"),
    ]
    cov_tbl = doc.add_table(rows=len(cover_members), cols=3)
    cov_tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    cov_tbl.autofit = False
    remove_table_borders(cov_tbl)
    cov_widths_cm = [0.9, 6.2, 2.5]
    total_dxa = int(sum(cov_widths_cm) * 567)
    tblPr = cov_tbl._tbl.tblPr
    for old in tblPr.findall(qn("w:tblW")) + tblPr.findall(qn("w:tblLayout")):
        tblPr.remove(old)
    tblW = OxmlElement("w:tblW")
    tblW.set(qn("w:w"), str(total_dxa))
    tblW.set(qn("w:type"), "dxa")
    tblPr.append(tblW)
    tblLayout = OxmlElement("w:tblLayout")
    tblLayout.set(qn("w:type"), "fixed")
    tblPr.append(tblLayout)
    tblGrid = cov_tbl._tbl.tblGrid
    for gc, w_cm in zip(tblGrid.findall(qn("w:gridCol")), cov_widths_cm):
        gc.set(qn("w:w"), str(int(w_cm * 567)))
    for r_i, (no_str, nama, nim) in enumerate(cover_members):
        row = cov_tbl.rows[r_i]
        prevent_row_split(row)
        for c_i, val in enumerate([no_str, nama, nim]):
            cell = row.cells[c_i]
            cell.width = Cm(cov_widths_cm[c_i])
            tcPr = cell._tc.get_or_add_tcPr()
            for old in tcPr.findall(qn("w:tcW")):
                tcPr.remove(old)
            tcW = OxmlElement("w:tcW")
            tcW.set(qn("w:w"), str(int(cov_widths_cm[c_i] * 567)))
            tcW.set(qn("w:type"), "dxa")
            tcPr.append(tcW)
            cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
            set_cell_margins(cell, top=36, bottom=36, left=40, right=40)
            p = cell.paragraphs[0]
            p.alignment = WD_ALIGN_PARAGRAPH.RIGHT if c_i == 2 else WD_ALIGN_PARAGRAPH.LEFT
            p.paragraph_format.space_before = Pt(0)
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.15
            r = p.add_run(val)
            style_run(r, size=12, bold=False)

    add_p(doc, "PROGRAM STUDI TEKNOLOGI INFORMASI\nFAKULTAS TEKNIK DAN INFORMATIKA\nUNIVERSITAS BINA SARANA INFORMATIKA\nJAKARTA\n2026",
          align=WD_ALIGN_PARAGRAPH.CENTER, size=11.5, bold=True, space_before=14, space_after=0, line_spacing=1.25)

    # Kata Pengantar (Page i)
    add_h1(doc, "KATA PENGANTAR", centered=True, page_break=True)
    add_p(doc,
          "Puji syukur kami panjatkan ke hadirat Tuhan Yang Maha Esa atas segala rahmat, taufik, "
          "dan hidayah-Nya sehingga dokumen Laporan Implementasi Proyek Perangkat Lunak dengan judul "
          "\"Pengembangan Sistem Point of Sale (D'Fresto POS) Berbasis Android Offline-First dengan "
          "Keamanan Lokal ChaCha20-Poly1305\" ini dapat diselesaikan dengan baik dan tepat waktu.",
          indent_cm=1.0)
    add_p(doc,
          "Laporan ini disusun sebagai bentuk pertanggungjawaban akhir pelaksanaan Proyek Tahap Akhir "
          "pada mata kuliah Manajemen Proyek Perangkat Lunak (Project Based-Learning) di Program Studi "
          "Teknologi Informasi, Fakultas Teknik dan Informatika, Universitas Bina Sarana Informatika. "
          "Dokumen ini menguraikan perencanaan proyek berbasis kerangka WBS dan penjadwalan Microsoft Project, "
          "perancangan arsitektur UML serta basis data lokal terenkripsi, implementasi antarmuka aplikasi Android, "
          "pengujian menyeluruh sebanyak 162 test cases, hingga evaluasi hasil implementasi bersama mitra usaha "
          "Gerai D'Fresto Pekojan.",
          indent_cm=1.0)
    add_p(doc,
          "Dalam proses observasi lapangan, pengembangan perangkat lunak, hingga penyusunan laporan ini, "
          "tim penyusun memperoleh bimbingan, arahan, serta dukungan dari berbagai pihak. Oleh karena itu, "
          "dengan segala hormat kami menyampaikan ucapan terima kasih kepada:",
          indent_cm=1.0)

    ucapan = [
        ("1.", "Bapak Prof. Dr. Ir. Mochamad Wahyudi, M.M., M.Kom., M.Pd., IPU, ASEAN Eng., selaku Rektor Universitas Bina Sarana Informatika."),
        ("2.", "Bapak Rachmat Adi Purnama, M.Kom., selaku Dekan Fakultas Teknik dan Informatika Universitas Bina Sarana Informatika."),
        ("3.", "Ibu Hendri Mahmud Nawawi, M.Kom., selaku Ketua Program Studi Teknologi Informasi Universitas Bina Sarana Informatika."),
        ("4.", "Bapak Ahmad Al Kaafi, M.Kom., selaku Dosen Pengampu Mata Kuliah Manajemen Proyek Perangkat Lunak atas arahan dan evaluasi selama penyusunan proyek."),
        ("5.", "Bapak Arozzi dan Ibu Juminah selaku pemilik Gerai D'Fresto Pekojan beserta staf kasir atas izin observasi lapangan, wawancara kebutuhan, dan partisipasi dalam uji coba sistem."),
        ("6.", "Seluruh anggota Kelompok 1 (Kelas 15.5D.07) dan keluarga tercinta atas kerja sama, dedikasi, serta dukungan moril hingga proyek selesai."),
    ]
    for num, desc in ucapan:
        add_numbered(doc, num, desc)

    add_p(doc,
          "Penulis menyadari bahwa laporan ini masih memiliki ruang untuk penyempurnaan. Kritik dan saran "
          "yang membangun sangat diharapkan demi pengembangan sistem lebih lanjut. Semoga laporan serta aplikasi "
          "D'Fresto POS ini memberikan manfaat nyata bagi pelaku UMKM kuliner.",
          indent_cm=1.0, space_before=6)
    add_p(doc, "Jakarta, Desember 2026\n\nKelompok 1 – Kelas 15.5D.07",
          align=WD_ALIGN_PARAGRAPH.RIGHT, size=12, bold=True, space_before=10, line_spacing=1.2)

    def pg(key, default="-"):
        return page_map.get(key, default)

    # Daftar Isi, Daftar Gambar, Daftar Tabel, Daftar Simbol
    add_h1(doc, "DAFTAR ISI", centered=True, page_break=True)
    add_toc_entries(doc, [
        ("LEMBAR JUDUL", "-", True),
        ("KATA PENGANTAR", pg("KATA PENGANTAR", "i"), True),
        ("DAFTAR ISI", pg("DAFTAR ISI", "ii"), True),
        ("DAFTAR GAMBAR", pg("DAFTAR GAMBAR", "iii"), True),
        ("DAFTAR TABEL", pg("DAFTAR TABEL", "iv"), True),
        ("DAFTAR SIMBOL", pg("DAFTAR SIMBOL", "v"), True),
        ("RINGKASAN EKSEKUTIF", pg("RINGKASAN EKSEKUTIF", "vi"), True),
        ("BAB I  PENDAHULUAN", pg("1.1. Latar Belakang", "1"), True),
        ("    1.1. Latar Belakang", pg("1.1. Latar Belakang", "1"), False),
        ("    1.2. Permasalahan", pg("1.2. Permasalahan", "1"), False),
        ("    1.3. Tujuan dan Manfaat", pg("1.3. Tujuan dan Manfaat", "2"), False),
        ("    1.4. Ruang Lingkup", pg("1.4. Ruang Lingkup", "2"), False),
        ("BAB II  RENCANA PROYEK PERANGKAT LUNAK", pg("2.1. Profil Perusahaan", "3"), True),
        ("    2.1. Profil Perusahaan", pg("2.1. Profil Perusahaan", "3"), False),
        ("    2.2. Kebutuhan Fungsional Perangkat Lunak", pg("2.2. Kebutuhan Fungsional Perangkat Lunak", "3"), False),
        ("    2.3. Jadwal Proyek", pg("2.3. Jadwal Proyek", "5"), False),
        ("    2.4. Sumber Daya Manusia Proyek", pg("2.4. Sumber Daya Manusia Proyek", "7"), False),
        ("    2.5. Anggaran Proyek", pg("2.5. Anggaran Proyek", "8"), False),
        ("BAB III  IMPLEMENTASI PROYEK PERANGKAT LUNAK", pg("3.1. Pengembangan Perangkat Lunak", "10"), True),
        ("    3.1. Pengembangan Perangkat Lunak (UML)", pg("3.1. Pengembangan Perangkat Lunak", "10"), False),
        ("    3.2. Antar Muka (Interface) Perangkat Lunak", pg("3.2. Antar Muka (Interface) Perangkat Lunak", "15"), False),
        ("    3.3. Basis Data (Database) Perangkat Lunak", pg("3.3. Basis Data (Database) Perangkat Lunak", "20"), False),
        ("    3.4. Kebutuhan Perangkat Lunak", pg("3.4. Kebutuhan Perangkat Lunak", "24"), False),
        ("    3.5. Kebutuhan Perangkat Keras", pg("3.5. Kebutuhan Perangkat Keras", "25"), False),
        ("    3.6. Kendala dan Pemecahannya", pg("3.6. Kendala dan Pemecahannya", "26"), False),
        ("BAB IV  PENUTUP", pg("4.1. Kesimpulan", "28"), True),
        ("    4.1. Kesimpulan", pg("4.1. Kesimpulan", "28"), False),
        ("    4.2. Saran", pg("4.2. Saran", "28"), False),
        ("DAFTAR PUSTAKA", pg("DAFTAR PUSTAKA", "29"), True),
        ("LAMPIRAN — RINGKASAN HASIL PENGUJIAN (161 TEST CASES)", pg("LAMPIRAN — RINGKASAN HASIL PENGUJIAN", "30"), True),
    ])

    add_h1(doc, "DAFTAR GAMBAR", centered=True, page_break=True)
    add_toc_entries(doc, [
        ("Gambar 2.1  Jadwal Pelaksanaan Proyek D'Fresto POS (54 Hari Kerja / Microsoft Project)", pg("Gambar 2.1", "5"), False),
        ("Gambar 3.1  Use Case Diagram Sistem D'Fresto POS (Offline-First)", pg("Gambar 3.1", "10"), False),
        ("Gambar 3.2  Activity Diagram Transaksi Kasir Offline-First", pg("Gambar 3.2", "12"), False),
        ("Gambar 3.3  Class Diagram Model Entitas dan Layanan Inti", pg("Gambar 3.3", "14"), False),
        ("Gambar 3.4  Antar Muka Layar Login & Beranda Dashboard", pg("Gambar 3.4a", "15"), False),
        ("Gambar 3.5  Antar Muka Layar Kasir (POS) & Stok Bahan Baku", pg("Gambar 3.5a", "16"), False),
        ("Gambar 3.6  Antar Muka Layar Master Menu & Laporan Keuangan", pg("Gambar 3.6a", "17"), False),
        ("Gambar 3.7  Antar Muka Layar Manajemen Pengguna & Pengaturan", pg("Gambar 3.7a", "18"), False),
        ("Gambar 3.8  Antar Muka Lokalisasi Bahasa Inggris & Layar Kasir Uji Gelap", pg("Gambar 3.8a", "19"), False),
        ("Gambar 3.9  Entity-Relationship Diagram (ERD) 15 Entitas (Notasi Chen)", pg("Gambar 3.9", "20"), False),
        ("Gambar 3.10 Logical Record Structure (LRS) 15 Entitas LocalDbService", pg("Gambar 3.10", "21"), False),
    ])

    add_h1(doc, "DAFTAR TABEL", centered=True, page_break=True)
    add_toc_entries(doc, [
        ("Tabel 1.1  Pemetaan Permasalahan Gerai D'Fresto Pekojan dan Solusi Sistem", pg("Tabel 1.1", "1"), False),
        ("Tabel 2.1  Daftar Kebutuhan Fungsional Aplikasi D'Fresto POS (F-01 s.d. F-10)", pg("Tabel 2.1", "3"), False),
        ("Tabel 2.2  Rekapitulasi Fase Kerja dan Tonggak Capaian (Milestone MS-01 s.d. MS-06)", pg("Tabel 2.2", "6"), False),
        ("Tabel 2.3  Struktur Sumber Daya Manusia & Alokasi Peran Kelompok 1", pg("Tabel 2.3", "7"), False),
        ("Tabel 2.4  Matriks 8 Hak Akses Modular (AppPermission) per Peran", pg("Tabel 2.4", "8"), False),
        ("Tabel 2.5  Rencana Anggaran Biaya (RAB) Proyek D'Fresto POS", pg("Tabel 2.5", "8"), False),
        ("Tabel 2.6  Proyeksi Efisiensi Operasional & Penghematan Gerai per Bulan", pg("Tabel 2.6", "9"), False),
        ("Tabel 3.1  Deskripsi Aktor dan Daftar Use Case (UC-01 s.d. UC-12)", pg("Tabel 3.1", "11"), False),
        ("Tabel 3.2  Spesifikasi 15 Entitas Basis Data Lokal LocalDbService", pg("Tabel 3.2", "22"), False),
        ("Tabel 3.3  Kebutuhan Perangkat Lunak (Pengembangan & Pengguna Akhir)", pg("Tabel 3.3", "24"), False),
        ("Tabel 3.4  Kebutuhan Perangkat Keras (Pengembangan & Operasional Gerai)", pg("Tabel 3.4", "25"), False),
        ("Tabel 3.5  Kendala Implementasi, Penyesuaian Arsitektur Bab II, dan Solusi", pg("Tabel 3.5", "26"), False),
        ("Tabel L.1  Rekapitulasi Pengujian Terotomatisasi (flutter test: 161/161 PASS)", pg("Tabel L.1", "30"), False),
    ])

    add_h1(doc, "DAFTAR SIMBOL", centered=True, page_break=True)
    add_table(
        doc,
        ["Simbol / Notasi", "Nama Notasi", "Keterangan Penggunaan"],
        [
            ["Stick Figure", "Actor (UML)", "Peran pengguna atau sistem eksternal yang berinteraksi dengan aplikasi (Kasir, Gudang, Manajer, Owner, Firebase Cloud)."],
            ["Elips", "Use Case (UML)", "Unit fungsionalitas sistem yang menyediakan nilai bagi aktor (UC-01 s.d. UC-12)."],
            ["Panah Putus «include» / «extend»", "Relasi Use Case", "«include» menyatakan ketergantungan wajib; «extend» menyatakan perilaku kondisional/opsional."],
            ["Lingkaran Hitam / Ganda", "Initial & Final Node", "Titik awal dan titik akhir alur proses transaksi pada Activity Diagram."],
            ["Persegi Membulat", "Action / Activity", "Langkah pemrosesan di dalam swimlane pengguna, Flutter LocalDbService, atau antrean cloud."],
            ["Belah Ketupat (Activity)", "Decision Node", "Percabangan logika berdasarkan kondisi (misal: kecukupan stok atau status jaringan)."],
            ["Kotak 3 Kompartemen", "Class (UML)", "Representasi nama kelas, atribut, dan method pada lapisan model dan service kode Dart."],
            ["Persegi Panjang (Chen ERD)", "Entitas", "Objek data atau koleksi JSON persisten di dalam penyimpanan LocalDbService."],
            ["Belah Ketupat (Chen ERD)", "Relasi ERD", "Kata kerja hubungan konseptual antar-entitas disertai derajat kardinalitas (1:1, 1:N, 1:0..1)."],
            ["[PK] / [FK] / [FK*]", "Kunci Relasi", "Primary Key (digarisbawahi), Foreign Key wajib, dan Foreign Key opsional (nullable sesuai StockMode)."],
        ],
        col_widths_cm=[3.5, 3.5, 7.0],
        font_size=9.5,
    )

    # Ringkasan Eksekutif
    add_h1(doc, "RINGKASAN EKSEKUTIF", centered=True, page_break=True)
    add_p(doc,
          "Gerai D'Fresto Pekojan merupakan UMKM kuliner fried chicken yang beroperasi di Jl. Pekojan III No. 9, "
          "Tambora, Jakarta Barat. Selama operasionalnya, pencatatan transaksi kasir dan pemantauan stok bahan baku "
          "masih mengandalkan nota kertas serta rekap manual di akhir shift. Kondisi tersebut menyebabkan antrean "
          "kasir melambat pada jam sibuk, timbulnya selisih kas maupun stok akibat human error, keterlambatan laporan "
          "laba bersih harian pemilik, serta kerentanan operasional ketika koneksi Wi-Fi di area dapur tidak stabil.",
          indent_cm=1.0)
    add_p(doc,
          "Untuk menjawab tantangan tersebut, Kelompok 1 (Kelas 15.5D.07) merancang dan mengimplementasikan "
          "D'Fresto POS (dfresto_mobile versi 1.4.2+24) berbasis Flutter/Dart pada platform Android dengan arsitektur "
          "offline-first. Seluruh data operasional (15 entitas inti) dipersistensikan langsung di perangkat dalam "
          "format JSON terkompresi Gzip dan terenkripsi ChaCha20-Poly1305 serta verifikasi integritas HMAC-SHA256, "
          "sehingga transaksi kasir dapat disimpan di bawah 5 milidetik tanpa bergantung pada koneksi internet. "
          "Sinkronisasi cloud ke Firebase Firestore/RTDB disediakan secara opsional melalui antrean sync_queue.",
          indent_cm=1.0)
    add_p(doc,
          "Aplikasi mendukung tiga mode manajemen stok (Tanpa Stok, Stok Sendiri, dan Grup Stok Bersama/Pool), "
          "pengelolaan shift kasir, penahanan pesanan (hold order), pembatalan transaksi (void) dengan pengembalian "
          "stok otomatis, delapan hak akses modular (AppPermission) pada lapisan data, onboarding keamanan 3 langkah "
          "dengan Kunci Darurat 20-digit, import Excel/CSV, backup/restore file .zip terenkripsi, migrasi perangkat "
          "via QR, serta dukungan dwibahasa (Indonesia/Inggris) dan mode gelap. Seluruh fungsionalitas telah diuji "
          "secara terotomatisasi melalui flutter test dengan hasil 162 dari 162 test cases PASS (100% lulus) serta "
          "uji coba langsung di Gerai D'Fresto Pekojan.",
          indent_cm=1.0)

    # =======================================================================
    # SECTION BREAK -> BODY (Arabic page numbers starting at 1)
    # =======================================================================
    sec_body = doc.add_section(WD_SECTION.NEW_PAGE)
    normalize_page_margins(sec_body._sectPr)

    # Configure Section 0 (Front Matter) headers/footers: Roman i, ii... (no number on cover)
    sec_front = doc.sections[0]
    sec_front.different_first_page_header_footer = True
    clear_header_footer(sec_front.first_page_header)
    clear_header_footer(sec_front.first_page_footer)
    clear_header_footer(sec_front.header)
    clear_header_footer(sec_front.footer)
    p_front_ftr = sec_front.footer.add_paragraph()
    p_front_ftr.alignment = WD_ALIGN_PARAGRAPH.CENTER
    add_page_number_field(p_front_ftr, fmt="lowerRoman")
    set_pg_num_type(sec_front._sectPr, fmt="lowerRoman", start=1)

    # Configure Section 1 (Body) headers/footers: Arabic 1, 2, 3...
    sec_body.different_first_page_header_footer = False
    clear_header_footer(sec_body.header)
    clear_header_footer(sec_body.footer)
    p_body_ftr = sec_body.footer.add_paragraph()
    p_body_ftr.alignment = WD_ALIGN_PARAGRAPH.CENTER
    add_page_number_field(p_body_ftr, fmt="decimal")
    set_pg_num_type(sec_body._sectPr, fmt="decimal", start=1)

    # =======================================================================
    # BAB I PENDAHULUAN
    # =======================================================================
    add_chapter_heading(doc, "BAB I", "PENDAHULUAN", page_break=False)

    add_h2(doc, "1.1. Latar Belakang")
    add_p(doc,
          "Transformasi digital pada sektor Usaha Mikro, Kecil, dan Menengah (UMKM) kuliner menuntut kecepatan "
          "pelayanan di meja kasir sekaligus ketepatan pengendalian stok dan arus kas harian. Gerai D'Fresto Pekojan "
          "yang berlokasi di Jl. Pekojan III No. 9, Tambora, Jakarta Barat melayani penjualan fried chicken dan paket "
          "minuman setiap hari mulai pukul 10.00 hingga 22.00 WIB dengan lonjakan antrean terutama pada jam makan siang "
          "dan sore hari.",
          indent_cm=1.0)
    add_p(doc,
          "Berdasarkan observasi lapangan dan wawancara bersama pemilik gerai (Bapak Arozzi dan Ibu Juminah), proses "
          "pencatatan penjualan sebelum sistem dibangun masih dilakukan secara manual menggunakan nota tulis dan kalkulator. "
          "Rekapitulasi penjualan harian maupun pemotongan stok ayam potong dan bahan pelengkap baru dihitung setelah "
          "gerai tutup, sehingga sering memunculkan selisih uang laci kasir, ketidaktepatan sisa stok harian, dan "
          "keterlambatan pemilik dalam memantau laba bersih.",
          indent_cm=1.0)
    add_p(doc,
          "Di sisi infrastruktur, lokasi gerai tidak selalu memiliki koneksi internet yang stabil. Aplikasi kasir berbasis "
          "web penuh yang bergantung sepenuhnya pada server cloud berisiko membuat proses checkout terhenti saat jaringan "
          "Wi-Fi atau seluler melemah. Oleh sebab itu, proyek tahap akhir mata kuliah Manajemen Proyek Perangkat Lunak "
          "(MPPL) ini mengembangkan D'Fresto POS (dfresto_mobile), sebuah aplikasi kasir Android offline-first berbasis "
          "Flutter yang menyimpan seluruh basis data secara lokal terkompresi Gzip dan terenkripsi ChaCha20-Poly1305, "
          "dengan sinkronisasi cloud Firebase sebagai fitur opsional.",
          indent_cm=1.0)

    add_h2(doc, "1.2. Permasalahan")
    add_p(doc,
          "Berdasarkan hasil observasi operasional di Gerai D'Fresto Pekojan, terdapat empat permasalahan utama yang "
          "menjadi fokus penyelesaian proyek ini:",
          indent_cm=1.0)
    add_table(
        doc,
        ["Kode", "Permasalahan Lapangan", "Dampak Operasional", "Solusi pada D'Fresto POS"],
        [
            ["P-01", "Pencatatan pesanan dan hitung kembalian manual", "Antrean menumpuk di jam sibuk dan rawan kesalahan hitung kasir.", "Layar kasir POS layar penuh dengan kalkulasi otomatis, hold order, dan struk lokal (<5 ms)."],
            ["P-02", "Ketidakstabilan internet di area dapur/kasir", "Aplikasi kasir full-online macet saat sinyal hilang.", "Arsitektur offline-first JSON + Gzip + ChaCha20 lokal; antrean sync_queue bekerja otomatis saat online."],
            ["P-03", "Selisih stok ayam/paket dan stok bahan baku", "Stok sering habis mendadak atau susut tanpa jejak mutasi.", "Engine 3-Mode Stok (Tanpa Stok, Stok Sendiri, Grup Pool) + pencatatan mutasi stock_history otomatis."],
            ["P-04", "Tidak ada pemisahan akses dan jejak audit", "Risiko perubahan harga, void transaksi, atau kebocoran data.", "8 izin modular (AppPermission) di layer LocalDbService, PIN/Password SHA-256 + Lockout, dan activity_logs."],
        ],
        col_widths_cm=[1.3, 4.0, 4.1, 4.6],
        caption="Tabel 1.1  Pemetaan Permasalahan Gerai D'Fresto Pekojan dan Solusi Sistem",
        font_size=9.5,
    )

    add_h2(doc, "1.3. Tujuan dan Manfaat")
    add_p(doc, "Tujuan pelaksanaan proyek pengembangan D'Fresto POS ini adalah:", indent_cm=1.0)
    add_bullet(doc, "Merancang dan membangun aplikasi kasir Android offline-first ", "yang tetap responsif tanpa ketergantungan pada koneksi internet selama transaksi berlangsung.")
    add_bullet(doc, "Mengotomasi pemotongan stok tiga mode ", "(Tanpa Stok, Stok Sendiri, dan Grup Stok Bersama) sekaligus mencatat riwayat mutasi bahan baku secara real-time.")
    add_bullet(doc, "Menyediakan laporan keuangan instan ", "yang menghitung omzet kotor, biaya operasional harian, dan laba bersih per periode bagi Owner dan Manajer.")
    add_bullet(doc, "Menjamin keamanan data lokal dan tata kelola akses staf ", "melalui enkripsi ChaCha20-Poly1305, hashing SHA-256 + device pepper, Kunci Darurat 20-digit, dan 8 izin modular.")

    add_p(doc, "Manfaat proyek bagi pihak terkait meliputi:", indent_cm=1.0, space_before=4)
    add_bullet(doc, "Bagi Mitra Usaha (Gerai D'Fresto Pekojan): ", "Mempercepat layanan kasir, menekan selisih kas melalui fitur buka/tutup shift, menghemat penggunaan buku nota, serta memudahkan evaluasi menu terlaris dan bahan menipis.")
    add_bullet(doc, "Bagi Tim Pengembang (Kelompok 1): ", "Menerapkan langsung manajemen proyek perangkat lunak berbasis WBS/Gantt, pemodelan UML/ERD/LRS, kriptografi lokal mobile, serta pengujian terotomatisasi (white-box dan black-box).")

    add_h2(doc, "1.4. Ruang Lingkup")
    add_p(doc, "Ruang lingkup implementasi sistem D'Fresto POS (versi 1.4.2+24) dibatasi sebagai berikut:", indent_cm=1.0)
    add_bullet(doc, "Platform & Arsitektur: ", "Aplikasi mobile Android (ARM64) berbasis Flutter 3.47.6 / Dart dengan penyimpanan lokal offline-first (dfresto_mobile_db.json terkompresi Gzip dan terenkripsi ChaCha20-Poly1305 + HMAC-SHA256).")
    add_bullet(doc, "Modul Fungsional Utama: ", "Otentikasi & Onboarding 3 langkah Owner, Kasir (POS) + Shift + Hold Order + Void, Manajemen Menu (foto 512px) + 3-Mode Stok + Stok Bahan Baku, Biaya Operasional & Laporan Laba, Import Excel/CSV, Backup/Restore ZIP terenkripsi, Migrasi Perangkat & Undangan Staf via QR, Dwibahasa (ID/EN), Mode Gelap, dan Sinkronisasi Cloud Firebase opsional.")
    add_bullet(doc, "Batasan Non-Cakupan: ", "Aplikasi ini berfokus pada operasional lokal gerai tunggal yang dapat disinkronkan via Firebase; integrasi payment gateway QRIS dinamis API pihak ketiga dan cetak otomatis thermal Bluetooth belum menjadi cakupan rilis v1.4.2.")

    # =======================================================================
    # BAB II RENCANA PROYEK PERANGKAT LUNAK
    # =======================================================================
    add_chapter_heading(doc, "BAB II", "RENCANA PROYEK PERANGKAT LUNAK")

    add_h2(doc, "2.1. Profil Perusahaan")
    add_p(doc,
          "Objek riset proyek ini adalah Gerai D'Fresto Pekojan, sebuah usaha kuliner kemitraan fried chicken "
          "yang didirikan pada tanggal 12 Maret 2022 oleh Bapak Arozzi dan Ibu Juminah. Gerai ini berlokasi di "
          "Griya Firamida, Jl. Pekojan III No. 9, RT.1/RW.8, Kelurahan Pekojan, Kecamatan Tambora, Kota Jakarta Barat "
          "11240. Produk unggulan gerai meliputi potongan ayam crispy (dada, paha atas, paha bawah, sayap), paket "
          "ayam geprek nasi, serta minuman pendamping.",
          indent_cm=1.0)
    add_p(doc,
          "Struktur operasional usaha dikelola langsung secara kekeluargaan dengan tiga peran utama: "
          "(1) Owner (Bapak Arozzi & Ibu Juminah) sebagai pengambil keputusan bisnis, pemantau laba bersih, dan "
          "pengelola akun staf; (2) Manajer / Staf Gudang yang mengawasi ketersediaan bahan baku serta biaya operasional "
          "toko; dan (3) Kasir yang menangani transaksi harian di meja pelayanan.",
          indent_cm=1.0)

    add_h2(doc, "2.2. Kebutuhan Fungsional Perangkat Lunak")
    add_p(doc,
          "Berdasarkan hasil wawancara dan analisis alur kerja gerai, dirumuskan sepuluh kebutuhan fungsional inti "
          "(F-01 hingga F-10) yang harus dipenuhi oleh aplikasi D'Fresto POS sebagaimana dirinci pada Tabel 2.1.",
          indent_cm=1.0)
    add_table(
        doc,
        ["Kode", "Nama Modul", "Spesifikasi Kebutuhan Fungsional"],
        [
            ["F-01", "Manajemen Menu", "CRUD data menu lengkap dengan harga, kategori, foto teroptimasi (JPG 512px), dan pemilihan mode stok (Tanpa Stok, Stok Sendiri, Grup Stok Bersama)."],
            ["F-02", "Manajemen Stok 3 Mode", "Pengelolaan stok bahan baku (minStock, harga/unit, mutasi masuk/keluar, rekonsiliasi susut) serta pengurangan stok otomatis saat transaksi selesai."],
            ["F-03", "Transaksi Kasir (POS)", "Antarmuka kasir layar penuh, dukungan pembayaran Tunai (kalkulasi kembalian), QRIS/Nontunai, metode kustom, catatan item, diskon, hold order, buka/tutup shift, dan void transaksi."],
            ["F-04", "Biaya & Laporan Keuangan", "Pencatatan pengeluaran operasional (listrik, sewa, bahan tambahan, gaji) serta dashboard KPI omzet, total transaksi, laba bersih, bahan menipis, dan menu terlaris."],
            ["F-05", "Akun, Onboarding & 8 Izin", "Single-Owner Authority; onboarding wajib 3 langkah bagi owner baru; login password/PIN 6-digit; serta 8 hak akses modular per akun (pos, menu, stok, operasional, laporan, users, audit, sync_config)."],
            ["F-06", "Import Excel/CSV & Backup ZIP", "Import massal katalog menu dan stok dari berkas .xlsx/.csv; backup/restore seluruh database beserta foto ke arsip .zip terenkripsi; dan transfer kepemilikan/undangan staf via QR."],
            ["F-07", "Sinkronisasi Cloud Opsional", "Antrean sinkronisasi lokal (sync_queue) ke Firebase Firestore/RTDB secara manual maupun terjadwal per interval tanpa menghalangi kerja kasir offline."],
            ["F-08", "Keamanan & Kriptografi Lokal", "Enkripsi database ChaCha20-Poly1305 + HMAC-SHA256, hashing kredensial 20.000 iterasi SHA-256 + device pepper, anti brute-force lockout, dan Kunci Darurat 20-digit."],
            ["F-09", "Lokalisasi & Mode Gelap", "Pergantian bahasa antarmuka Bahasa Indonesia (default) ↔ Bahasa Inggris lengkap dengan format mata uang/tanggal, serta mode terang/gelap persisten."],
            ["F-10", "Preset Tipe Usaha & Audit", "Pemilihan preset usaha (F&B Murni, Campuran, Retail) saat setup awal serta pencatatan log jejak aktivitas (activity_logs) untuk setiap aksi penting."],
        ],
        col_widths_cm=[1.3, 3.8, 8.9],
        caption="Tabel 2.1  Daftar Kebutuhan Fungsional Aplikasi D'Fresto POS (F-01 s.d. F-10)",
        font_size=9.5,
    )

    add_h2(doc, "2.3. Jadwal Proyek")
    add_p(doc,
          "Pelaksanaan proyek D'Fresto POS direncanakan berlangsung selama 54 hari kerja (11 minggu efektif) mulai "
          "tanggal 01 Oktober 2026 hingga 15 Desember 2026. Pekerjaan dipecah ke dalam Work Breakdown Structure (WBS) "
          "yang terdiri atas 5 fase utama, 20 paket kerja operasional, dan 6 tonggak capaian (Milestone MS-01 s.d. MS-06). "
          "Visualisasi jadwal proyek yang disusun mengikuti standar penjadwalan Microsoft Project ditampilkan pada Gambar 2.1.",
          indent_cm=1.0)
    add_figure(
        doc,
        f"{DIAGRAMS}/gantt_chart.png",
        13.9,
        "Gambar 2.1  Jadwal Pelaksanaan Proyek D'Fresto POS (54 Hari Kerja / Microsoft Project)",
    )
    add_p(doc,
          "Gambar 2.1 memperlihatkan ketergantungan sekuensial (Finish-to-Start) antar paket pekerjaan mulai dari "
          "pengesahan Project Charter pada Fase 1, perancangan skema 15 entitas pada Fase 2, pengkodean inti aplikasi "
          "Flutter dan LocalDbService pada Fase 3, pengujian terotomatisasi 161 test case dan UAT lapangan pada Fase 4, "
          "hingga serah terima aplikasi kepada Gerai D'Fresto Pekojan pada Fase 5. Ringkasan tiap fase beserta milestone "
          "dirangkum pada Tabel 2.2.",
          indent_cm=1.0)
    add_table(
        doc,
        ["WBS", "Fase Proyek", "Durasi", "Rentang Tanggal", "Tonggak Capaian (Milestone)"],
        [
            ["1.0", "Inisiasi & Konseptual", "11 hari", "01/10/26 – 15/10/26", "MS-01 (15/10): Dokumen Kebutuhan F-01..F-10 Disetujui"],
            ["2.0", "Desain & Arsitektur Sistem", "7 hari", "16/10/26 – 26/10/26", "MS-02 (26/10): Desain 15 Entitas, ChaCha20 & Sync Siap"],
            ["3.0", "Implementasi Inti (Coding)", "15 hari", "27/10/26 – 16/11/26", "MS-03 (16/11): Seluruh Modul Flutter POS & Backup Selesai"],
            ["4.0", "Pengujian & Evaluasi", "13 hari", "17/11/26 – 03/12/26", "MS-04 (03/12): 161 Test Case PASS & UAT Gerai Lulus"],
            ["5.0", "Deployment & Laporan Akhir", "8 hari", "04/12/26 – 15/12/26", "MS-05 (10/12): Rilis APK; MS-06 (15/12): Handover Resmi"],
            ["TOTAL", "Seluruh Siklus Proyek", "54 hari", "01/10/26 – 15/12/26", "6 Milestone Terpenuhi"],
        ],
        col_widths_cm=[1.4, 3.8, 1.7, 3.1, 4.0],
        caption="Tabel 2.2  Rekapitulasi Fase Kerja dan Tonggak Capaian (Milestone MS-01 s.d. MS-06)",
        font_size=9.5,
    )

    add_h2(doc, "2.4. Sumber Daya Manusia Proyek")
    add_p(doc,
          "Proyek dikerjakan oleh lima mahasiswa anggota Kelompok 1 Kelas 15.5D.07 Program Studi Teknologi Informasi "
          "UBSI dengan pembagian tanggung jawab teknis yang disesuaikan terhadap arsitektur aplikasi dfresto_mobile:",
          indent_cm=1.0)
    add_table(
        doc,
        ["No", "Nama & NIM", "Peran Proyek", "Tanggung Jawab Teknis Utama"],
        [
            ["1", "Syahid Ahmad Yasin\n(15241007)", "Project Manager & System Architect", "Mengelola jadwal WBS/Gantt, koordinasi mitra D'Fresto Pekojan, desain arsitektur offline-first, dan integrasi modul inti."],
            ["2", "Josua Eriek Kurniawan\n(15241108)", "Mobile Android Developer", "Mengembangkan antarmuka kasir POS, manajemen shift laci kas, hold order, void transaksi, dan struk lokal."],
            ["3", "Raditya Fernanda Putra\n(15241034)", "UI/UX, Stok & Localization Engineer", "Mengimplementasikan engine 3-Mode Stok, manajemen menu & foto 512px, lokalisasi ID/EN, dan tema terang/gelap."],
            ["4", "Muhammad Daffa Saputra\n(15240982)", "Backend, Security & DB Engineer", "Mengembangkan LocalDbService (JSON+Gzip+ChaCha20), hashing SHA-256 + pepper, Kunci Darurat, Backup ZIP, dan Firebase Sync."],
            ["5", "Regina Safriana Halim\n(15241101)", "QA Engineer & Technical Writer", "Menyusun 161 skenario uji white-box/black-box (flutter test), memandu UAT di gerai, serta menyusun laporan & buku panduan."],
        ],
        col_widths_cm=[0.9, 3.4, 3.3, 6.4],
        caption="Tabel 2.3  Struktur Sumber Daya Manusia & Alokasi Peran Kelompok 1",
        font_size=9.5,
    )
    add_p(doc,
          "Selain tim pengembang, sistem di sisi operasional mengatur hak akses pengguna melalui delapan izin modular "
          "(AppPermission) yang divalidasi langsung pada lapisan servis data (LocalDbService) sebagaimana ditunjukkan pada Tabel 2.4.",
          indent_cm=1.0)
    add_table(
        doc,
        ["Izin Modular", "Kode", "Owner", "Manajer", "Supervisor", "Admin", "Gudang", "Kasir"],
        [
            ["Kasir & Transaksi POS", "pos", "Ya", "Ya", "Ya", "Ya", "Tidak", "Ya"],
            ["Master Menu & Harga", "menu", "Ya", "Ya", "Ya", "Ya", "Tidak", "Tidak"],
            ["Stok Bahan & Mutasi", "stok", "Ya", "Ya", "Ya", "Ya", "Ya", "Tidak"],
            ["Biaya Operasional", "operasional", "Ya", "Ya", "Tidak", "Ya", "Tidak", "Tidak"],
            ["Laporan & Void", "laporan", "Ya", "Ya", "Ya", "Tidak", "Tidak", "Tidak"],
            ["Manajemen Akun", "users", "Ya", "Tidak", "Tidak", "Tidak", "Tidak", "Tidak"],
            ["Log Jejak Aktivitas", "audit", "Ya", "Ya", "Tidak", "Ya", "Tidak", "Tidak"],
            ["Konfigurasi Cloud", "sync_config", "Ya", "Tidak", "Tidak", "Tidak", "Tidak", "Tidak"],
        ],
        col_widths_cm=[3.8, 2.0, 1.3, 1.4, 1.6, 1.3, 1.4, 1.2],
        caption="Tabel 2.4  Matriks 8 Hak Akses Modular (AppPermission) per Peran",
        font_size=9.0,
    )

    add_h2(doc, "2.5. Anggaran Proyek")
    add_p(doc,
          "Perencanaan Anggaran Biaya (RAB) disusun secara realistis menyesuaikan stack teknologi gratis/open-source "
          "yang digunakan oleh dfresto_mobile (Flutter SDK, Dart, pustaka kriptografi lokal, serta Firebase paket Spark "
          "gratis untuk sinkronisasi opsional). Dengan demikian, tidak ada biaya lisensi perangkat lunak berbayar maupun "
          "biaya sewa server bulanan. Pengeluaran difokuskan pada perangkat uji Android, riset lapangan di Pekojan, "
          "dokumentasi laporan/UAT, dan dana kontinjensi risiko sebesar 15% dari biaya dasar sebagaimana dirinci pada Tabel 2.5.",
          indent_cm=1.0)
    add_table(
        doc,
        ["No", "Komponen Anggaran", "Rincian Kebutuhan", "Biaya (Rp)", "% Total"],
        [
            ["1", "Perangkat Uji Android & Aksesoris", "1 unit HP Android uji lapangan (RAM 4 GB, Android 11+) & dudukan kasir.", "1.200.000", "62,83%"],
            ["2", "Operasional Riset & Uji UAT Gerai", "Transportasi observasi 2x ke Gerai D'Fresto Pekojan, kuota internet uji Firebase Sync, dan konsumsi UAT.", "260.000", "13,61%"],
            ["3", "Dokumentasi & Panduan Mitra", "Pencetakan laporan akhir, lembar skenario UAT, serta panduan operasional kasir untuk gerai.", "200.000", "10,47%"],
            ["SUBTOTAL", "Biaya Dasar (Base Cost)", "Komponen 1 + 2 + 3", "1.660.000", "86,91%"],
            ["4", "Dana Cadangan Kontinjensi (15%)", "Antisipasi revisi antarmuka atau kebutuhan tambahan perangkat uji.", "250.000", "13,09%"],
            ["TOTAL", "Total Anggaran Proyek (RAB)", "Biaya Dasar + Dana Kontinjensi", "1.910.000", "100,00%"],
        ],
        col_widths_cm=[1.5, 3.8, 5.2, 2.0, 1.5],
        caption="Tabel 2.5  Rencana Anggaran Biaya (RAB) Proyek D'Fresto POS",
        font_size=9.5,
    )
    add_p(doc,
          "Dari sisi kelayakan finansial bagi mitra usaha, digitalisasi kasir dan stok pada Gerai D'Fresto Pekojan "
          "menghilangkan kebutuhan pembelian buku nota manual, menekan potensi selisih kas harian serta kebocoran stok "
          "ayam/minuman, dan menghemat waktu rekap pemilik hingga 45–60 menit per hari. Estimasi efisiensi operasional "
          "bulanan dirangkum pada Tabel 2.6, yang menunjukkan titik impas investasi (Break-Even Point) dapat tercapai "
          "dalam waktu kurang dari dua bulan operasional.",
          indent_cm=1.0)
    add_table(
        doc,
        ["No", "Komponen Penghematan / Nilai Tambah", "Asumsi Perhitungan (26 Hari Operasional/Bulan)", "Estimasi Nilai/Bulan"],
        [
            ["1", "Penghematan Buku Nota & ATK Kasir", "3 pak nota kertas + alat tulis per bulan.", "Rp 90.000"],
            ["2", "Mitigasi Selisih Kas & Kesalahan Hitung", "Rata-rata selisih/kekeliruan manual Rp 20.000/hari × 26 hari.", "Rp 520.000"],
            ["3", "Pengendalian Susut & Stok Terpantau", "Pencegahan kehilangan stok/oversell rata-rata Rp 25.000/hari × 26 hari.", "Rp 650.000"],
            ["4", "Efisiensi Waktu Rekap & Tanpa Biaya Langganan SaaS", "Penghematan biaya aplikasi POS berbayar bulanan (Rp 150.000–Rp 250.000/bln).", "Rp 200.000"],
            ["TOTAL", "Estimasi Nilai Manfaat Operasional / Bulan", "Akumulasi penghematan & mitigasi selisih bulanan", "Rp 1.460.000"],
        ],
        col_widths_cm=[1.2, 4.1, 5.7, 3.0],
        caption="Tabel 2.6  Proyeksi Efisiensi Operasional & Penghematan Gerai per Bulan",
        font_size=9.5,
    )

    # =======================================================================
    # BAB III IMPLEMENTASI PROYEK PERANGKAT LUNAK
    # =======================================================================
    add_chapter_heading(doc, "BAB III", "IMPLEMENTASI PROYEK PERANGKAT LUNAK")

    add_h2(doc, "3.1. Pengembangan Perangkat Lunak")
    add_p(doc,
          "Aplikasi D'Fresto POS (dfresto_mobile) dibangun menggunakan Flutter 3.47.6 dengan arsitektur berlapis "
          "yang memisahkan antarmuka pengguna (lib/screens/), model entitas domain (lib/models/), dan layanan bisnis "
          "serta persistensi lokal (lib/services/). Seluruh operasi baca-tulis data melewati singleton LocalDbService "
          "yang menegakkan validasi izin modular (AppPermission) sebelum memodifikasi struktur JSON terkompresi Gzip "
          "dan terenkripsi ChaCha20-Poly1305. Pemodelan perilaku dan struktur perangkat lunak dijabarkan melalui tiga "
          "diagram UML berikut.",
          indent_cm=1.0)

    add_h3(doc, "3.1.1. Use Case Diagram")
    add_p(doc,
          "Use Case Diagram pada Gambar 3.1 memetakan batas sistem aplikasi Android offline-first dengan empat aktor "
          "internal (Kasir, Staf Gudang, Manajer/Admin, dan Owner) serta satu aktor sistem eksternal opsional "
          "(Firebase Cloud) untuk dua belas skenario penggunaan utama (UC-01 s.d. UC-12).",
          indent_cm=1.0)
    add_figure(
        doc,
        f"{DIAGRAMS}/use_case.png",
        13.8,
        "Gambar 3.1  Use Case Diagram Sistem D'Fresto POS (Offline-First)",
    )
    add_p(doc,
          "Pada Gambar 3.1, garis tegas menunjukkan asosiasi langsung antara aktor dan use case sesuai izin modularnya. "
          "Panah putus-putus «include» dari UC-05 menuju UC-06 menandakan bahwa setiap transaksi kasir wajib menjalankan "
          "pemotongan stok otomatis serta penyimpanan lokal terenkripsi. Sementara itu, panah putus-putus «extend» "
          "menunjukkan alur kondisional: UC-02 (Onboarding & Kunci Darurat) hanya muncul saat kredensial owner masih "
          "default, UC-07 (Void Transaksi) hanya dipicu bila terjadi pembatalan transaksi oleh manajer/owner, dan "
          "UC-10 (Antrean Sync Firebase Cloud) berjalan secara opsional ketika fitur sinkronisasi online diaktifkan.",
          indent_cm=1.0)
    add_table(
        doc,
        ["ID", "Nama Use Case", "Aktor Utama", "Ringkasan Perilaku Sistem"],
        [
            ["UC-01", "Login PIN / Password", "Semua Staf", "Verifikasi kredensial lokal (SHA-256 + pepper) dengan rate-limiting lockout bila gagal ≥ 5x."],
            ["UC-02", "Onboarding & Kunci Darurat", "Owner", "Wajib ganti username/password default, isi 2 pertanyaan keamanan, dan catat Kunci Darurat 20-digit."],
            ["UC-03", "Kelola Katalog & Master Menu", "Owner, Manajer", "CRUD menu dengan foto JPG 512px, kategori, dan pemilihan StockMode (none/direct/pool)."],
            ["UC-04", "Stok Bahan & Grup Pool", "Gudang, Manajer, Owner", "Kelola bahan baku, stok minimum, mutasi masuk/keluar, dan rekonsiliasi susut grup pool."],
            ["UC-05", "Transaksi Kasir (POS) & Shift", "Kasir, Manajer", "Buka/tutup shift kas, pilih menu/catatan/diskon, hold order, dan proses pembayaran Tunai/QRIS/Kustom."],
            ["UC-06", "Potong Stok & Simpan Lokal", "Sistem (Include UC-05)", "Kurangi stok secara atomik dan tulis database JSON + Gzip + ChaCha20-Poly1305 (<5 ms)."],
            ["UC-07", "Void Transaksi & Koreksi", "Manajer, Owner", "Batalkan transaksi dengan alasan tercatat, kembalikan stok secara otomatis, dan catat log audit."],
            ["UC-08", "Biaya Operasional & Laporan", "Manajer, Owner", "Catat pengeluaran toko dan tampilkan omzet, laba bersih, grafik, bahan menipis, serta menu terlaris."],
            ["UC-09", "Import Excel / CSV", "Manajer, Owner", "Parsing berkas .xlsx/.csv secara pure-Dart untuk impor massal katalog menu dan stok bahan."],
            ["UC-10", "Antrean Sync Firebase Cloud", "Owner, Firebase Cloud", "Push antrean sync_queue lokal ke Firestore/RTDB secara manual atau berkala saat perangkat online."],
            ["UC-11", "Manajemen Akun & 8 Izin", "Owner", "Buat akun staf via undangan QR, atur centang 8 izin modular, dan pantau activity_logs."],
            ["UC-12", "Backup ZIP, Migrasi QR & Tema", "Owner / Semua User", "Ekspor/impor arsip .zip terenkripsi, transfer data antar perangkat, serta ganti bahasa ID/EN & tema gelap."],
        ],
        col_widths_cm=[1.3, 3.6, 2.7, 6.4],
        caption="Tabel 3.1  Deskripsi Aktor dan Daftar Use Case (UC-01 s.d. UC-12)",
        font_size=9.0,
    )

    add_h3(doc, "3.1.2. Activity Diagram")
    add_p(doc,
          "Activity Diagram pada Gambar 3.2 menggambarkan alur kerja transaksi kasir lintas tiga swimlane: "
          "Kasir/Pengguna, Aplikasi Flutter (LocalDbService), dan Sync Queue & Firebase (Opsional).",
          indent_cm=1.0)
    add_figure(
        doc,
        f"{DIAGRAMS}/activity_diagram.png",
        14.0,
        "Gambar 3.2  Activity Diagram Transaksi Kasir Offline-First",
    )
    add_p(doc,
          "Alur dimulai saat kasir melakukan otentikasi (PIN 6-digit atau akun staf) dan membuka shift modal kas awal. "
          "Setelah memilih menu, metode dine-in/takeaway, diskon, dan metode pembayaran, LocalDbService memverifikasi "
          "kecukupan stok porsi maupun pool. Apabila stok tidak mencukupi ([Tidak]), sistem melempar exception "
          "InsufficientStock sehingga kasir tidak dapat melakukan oversell. Bila stok mencukupi ([Ya]), stok langsung "
          "dipotong, transaksi disimpan lokal dalam format terenkripsi (<5 ms), dan struk lokal langsung tampil kepada "
          "pelanggan. Di jalur paralel belakang layar, perubahan dicatat ke tabel sync_queue; jika mode cloud sync "
          "aktif dan perangkat terhubung internet, data dikirim ke Firestore/RTDB dan ditandai synced = true, sedangkan "
          "saat offline transaksi tetap selesai secara penuh tanpa hambatan.",
          indent_cm=1.0)

    add_h3(doc, "3.1.3. Class Diagram")
    add_p(doc,
          "Class Diagram pada Gambar 3.3 memetakan struktur kelas model entitas pada lib/models/models.dart beserta "
          "hubungan agregasi/asosiasinya dengan kelas layanan inti LocalDbService dan SecurityService.",
          indent_cm=1.0)
    add_figure(
        doc,
        f"{DIAGRAMS}/class_diagram.png",
        14.0,
        "Gambar 3.3  Class Diagram Model Entitas dan Layanan Inti",
    )
    add_p(doc,
          "Kelas AppUser memiliki relasi 1 ke 0..* terhadap TransactionModel dan ShiftModel serta menyediakan method "
          "hasPermission() untuk pengecekan delapan izin modular. Setiap TransactionModel memuat satu atau lebih "
          "OrderItemModel (1 ke 1..*) yang merujuk ke MenuItemModel (0..* ke 1). MenuItemModel sendiri terhubung "
          "secara opsional (0..* ke 0..1) ke StockItemModel maupun StockPoolModel sesuai atribut stockMode. Seluruh "
          "siklus CRUD dan persistensi dikelola oleh singleton LocalDbService yang memanfaatkan SecurityService untuk "
          "hashing SHA-256 + pepper serta enkripsi ChaCha20-Poly1305 + HMAC.",
          indent_cm=1.0)

    add_h2(doc, "3.2. Antar Muka (Interface) Perangkat Lunak")
    add_p(doc,
          "Antarmuka aplikasi D'Fresto POS dirancang responsif mengikuti standar Material Design 3 untuk memudahkan "
          "pengoperasian satu tangan maupun layar tablet kasir di Gerai D'Fresto Pekojan. Berikut adalah sepuluh "
          "tampilan layar utama aplikasi yang telah dirender dan diverifikasi langsung melalui uji antarmuka Flutter.",
          indent_cm=1.0)

    add_screenshot_pair(
        doc,
        f"{IMG_DIR}/01_login.png",
        "Gambar 3.4a  Layar Login Utama & Opsi Import Backup",
        f"{IMG_DIR}/02_beranda.png",
        "Gambar 3.4b  Layar Beranda / Dashboard KPI & Pintasan Cepat",
    )
    add_p(doc,
          "Gambar 3.4a menampilkan layar otentikasi awal yang menyediakan input username dan password, tombol masuk "
          "PIN cepat bagi kasir, serta akses pemulihan kredensial dan import backup .zip terenkripsi. Gambar 3.4b "
          "menampilkan Beranda Owner yang merangkum KPI omzet harian, jumlah transaksi, indikator bahan menipis, serta "
          "pintasan cepat menuju modul POS, Menu, Stok, dan Laporan.",
          indent_cm=1.0)

    add_screenshot_pair(
        doc,
        f"{IMG_DIR}/03_kasir.png",
        "Gambar 3.5a  Layar Kasir (POS) & Keranjang Transaksi",
        f"{IMG_DIR}/04_stok_bahan.png",
        "Gambar 3.5b  Layar Manajemen Stok Bahan & Riwayat Mutasi",
    )
    add_p(doc,
          "Gambar 3.5a memperlihatkan antarmuka kasir dengan pencarian cepat menu (debounce 300ms), kategori menu, "
          "indikator sisa stok real-time, keranjang pesanan dengan catatan spesial, opsi hold order, dan kalkulasi "
          "kembalian otomatis. Gambar 3.5b memperlihatkan modul Stok Bahan Baku untuk memantau status stok aman/menipis, "
          "menambah stok masuk, mencatat penyesuaian, serta melihat riwayat mutasi.",
          indent_cm=1.0)

    add_screenshot_pair(
        doc,
        f"{IMG_DIR}/05_master_menu.png",
        "Gambar 3.6a  Layar Master Menu & Pengaturan Mode Stok",
        f"{IMG_DIR}/06_laporan.png",
        "Gambar 3.6b  Layar Laporan Omzet, Biaya & Menu Terlaris",
    )
    add_p(doc,
          "Gambar 3.6a menampilkan pengelolaan katalog menu termasuk harga, foto menu terkompresi JPG 512px, "
          "penentuan mode stok (Tanpa Stok, Stok Sendiri, atau Grup Stok Bersama), serta fitur import Excel/CSV. "
          "Gambar 3.6b menampilkan halaman Laporan yang memvisualisasikan ringkasan omzet, total pengeluaran operasional, "
          "laba bersih berdasarkan rentang tanggal, daftar transaksi (beserta opsi void), dan peringkat menu terlaris.",
          indent_cm=1.0)

    add_screenshot_pair(
        doc,
        f"{IMG_DIR}/07_pengguna.png",
        "Gambar 3.7a  Layar Manajemen Pengguna & Hak Akses Modular",
        f"{IMG_DIR}/08_pengaturan.png",
        "Gambar 3.7b  Layar Pengaturan Backup, Bahasa, Tema & Firebase",
    )
    add_p(doc,
          "Gambar 3.7a memperlihatkan halaman Manajemen Pengguna bagi Owner untuk menambah akun staf, membuat kode "
          "undangan QR, serta mengatur centang delapan hak akses modular per akun. Gambar 3.7b menampilkan Pengaturan "
          "aplikasi yang memuat backup/restore .zip terenkripsi, migrasi antar perangkat via QR, konfigurasi endpoint "
          "Firebase opsional, serta pergantian bahasa dan tema.",
          indent_cm=1.0)

    add_screenshot_pair(
        doc,
        f"{IMG_DIR}/09_mode_gelap_inggris.png",
        "Gambar 3.8a  Layar Beranda dalam Lokalisasi Bahasa Inggris & Tema Gelap",
        f"{IMG_DIR}/10_kasir_gelap.png",
        "Gambar 3.8b  Layar Kasir (POS) pada Sesi Uji Tema Gelap",
    )
    add_p(doc,
          "Gambar 3.8a dan 3.8b membuktikan konsistensi lokalisasi dwibahasa (seluruh label UI, format mata uang, "
          "dan tanggal berubah otomatis antara Indonesia dan Inggris) serta kenyamanan visual Mode Gelap pada layar "
          "kasir maupun menu pengaturan tanpa memerlukan restart aplikasi.",
          indent_cm=1.0)

    add_h2(doc, "3.3. Basis Data (Database) Perangkat Lunak")
    add_p(doc,
          "Basis data D'Fresto POS dirancang menggunakan pendekatan flat-file terstruktur tanpa ketergantungan mesin "
          "SQLite native, yakni menyimpan 15 entitas inti dalam satu berkas JSON lokal (dfresto_mobile_db.json) yang "
          "dikompresi Gzip dan diamankan dengan enkripsi ChaCha20-Poly1305 serta HMAC-SHA256 melalui LocalDbService. "
          "Untuk data transaksi lampau, sistem mendukung pengarsipan bulanan ke berkas dfresto_archive_YYYY-MM.json.gz. "
          "Rancangan konseptual menggunakan Entity-Relationship Diagram (ERD) Notasi Chen ditampilkan pada Gambar 3.9.",
          indent_cm=1.0)
    add_figure(
        doc,
        ERD_PNG,
        13.9,
        "Gambar 3.9  Entity-Relationship Diagram (ERD) 15 Entitas D'Fresto POS (Notasi Chen)",
    )
    add_p(doc,
          "Pada Gambar 3.9, setiap entitas digambarkan dengan persegi panjang berisi atribut kunci [PK] (bergaris bawah), "
          "kunci asing wajib [FK], dan kunci asing opsional [FK*]. Belah ketupat merepresentasikan relasi logis "
          "antar-entitas beserta kardinalitasnya (1:1 antara users dan security_recovery; 1:N pada users terhadap shifts, "
          "transactions, held_orders, activity_logs, dan expenses; serta 1:0..1 antara menus dan menu_photos). Garis "
          "putus-putus menandakan relasi kondisional sesuai pengaturan StockMode menu serta sinkronisasi cloud. "
          "Transformasi dari model konseptual tersebut menjadi struktur rekaman logis (Logical Record Structure / LRS) "
          "diperlihatkan pada Gambar 3.10.",
          indent_cm=1.0)
    add_figure(
        doc,
        f"{DIAGRAMS}/erd_lrs.png",
        13.9,
        "Gambar 3.10  Logical Record Structure (LRS) 15 Entitas LocalDbService",
    )
    add_p(doc,
          "Rincian fungsi serta atribut kunci dari kelima belas entitas yang tergambar pada Gambar 3.9 dan Gambar 3.10 "
          "dijelaskan pada Tabel 3.2.",
          indent_cm=1.0)
    add_table(
        doc,
        ["No", "Nama Entitas", "Kunci Utama / Asing", "Fungsi Penyimpanan Data"],
        [
            ["1", "users", "PK: id", "Akun pengguna (Owner, Manajer, Kasir, dll.), hash password/PIN, daftar izin modular, dan flag must_change_creds."],
            ["2", "security_recovery", "FK: user_id", "Hash Kunci Darurat 20-digit, 2 pertanyaan/jawaban pemulihan, pepper_id, serta status failed_attempts & locked_until."],
            ["3", "shifts", "PK: id | FK: cashier_id", "Rekaman sesi buka/tutup laci kasir beserta nominal modal awal dan kas akhir shift."],
            ["4", "transactions", "PK: id | FK: user_id", "Header transaksi penjualan (nomor invoice, tanggal, total, bayar, diskon, metode, status voided & synced)."],
            ["5", "order_items", "FK: menu_id, trx_id", "Detail item pesanan di dalam setiap transaksi (nama menu, harga satuan, kuantitas, catatan, subtotal)."],
            ["6", "held_orders", "PK: id | FK: cashier_id", "Daftar pesanan yang ditahan sementara sebelum dibayar agar kasir dapat melayani pelanggan lain."],
            ["7", "menus", "PK: id | FK*: stock_item_id, stock_pool_id", "Katalog produk/menu beserta harga, kategori, stock_mode (none/direct/pool), dan referensi gambar."],
            ["8", "menu_photos", "FK: menu_id", "Metadata foto menu lokal (JPG 512px) serta cloud_url dan bucket bila diunggah ke Firebase Storage."],
            ["9", "stock_items", "PK: id", "Data bahan baku dapur atau stok porsi mandiri (satuan, min_stock, current_stock, harga per unit)."],
            ["10", "stock_pools", "PK: id | FK*: linked_item_id", "Grup stok bersama (pool) yang dibagi oleh beberapa varian menu dengan faktor konversi bahan baku."],
            ["11", "stock_history", "PK: id | FK: stock_item_id", "Riwayat seluruh mutasi stok masuk/keluar, koreksi susut, pelaku, alasan, dan timestamp."],
            ["12", "expenses", "PK: id", "Catatan pengeluaran biaya operasional harian gerai (listrik, sewa, gas, supplies, gaji)."],
            ["13", "activity_logs", "PK: id | FK: actor_id", "Jejak audit aktivitas seluruh staf (login, logout, void, ubah menu/stok, kelola user)."],
            ["14", "app_config", "Single config object", "Konfigurasi aplikasi: status online sync, interval, metode bayar aktif, bahasa, tema, dan preset usaha."],
            ["15", "sync_queue", "PK: id", "Antrean operasi upsert/delete yang menunggu dikirim ke Firebase Firestore/RTDB saat perangkat online."],
        ],
        col_widths_cm=[0.9, 3.1, 3.6, 6.4],
        caption="Tabel 3.2  Spesifikasi 15 Entitas Basis Data Lokal LocalDbService",
        font_size=9.0,
    )

    add_h2(doc, "3.4. Kebutuhan Perangkat Lunak")
    add_p(doc,
          "Spesifikasi perangkat lunak yang digunakan pada lingkungan pengembangan maupun yang dibutuhkan oleh "
          "perangkat pengguna akhir di Gerai D'Fresto Pekojan tercantum pada Tabel 3.3.",
          indent_cm=1.0)
    add_table(
        doc,
        ["Kategori", "Komponen Perangkat Lunak", "Versi / Spesifikasi", "Kegunaan"],
        [
            ["Pengembangan", "Flutter SDK & Dart", "Flutter 3.47.6 / Dart ^3.13.5", "Framework utama pembangunan UI Android dan logika bisnis lintas modul."],
            ["Pengembangan", "Android SDK & Build Tools", "Android API 21–35 (Split-ABI ARM64)", "Kompilasi APK release berukuran ramping dan eksekusi emulator/perangkat uji."],
            ["Pustaka Inti", "archive, image, intl", "archive ^3.6.0, image ^4.2.0", "Kompresi Gzip/ZIP backup terenkripsi, kompresi foto menu 512px, serta format lokal ID/EN."],
            ["Pustaka Fitur", "qr_flutter & mobile_scanner", "qr_flutter ^4.1.0, mobile_scanner ^7.5.0", "Pembuatan dan pemindaian QR untuk undangan akun staf dan migrasi perangkat."],
            ["Cloud (Opsional)", "firebase_core & firebase_analytics", "firebase_core ^3.12.1", "Integrasi opsional sinkronisasi Firestore/RTDB dan telemetri analitik."],
            ["Pengguna Akhir", "Sistem Operasi Android", "Android 7.0 (Nougat) atau lebih baru", "Menjalankan aplikasi D'Fresto POS secara penuh offline tanpa aplikasi tambahan."],
        ],
        col_widths_cm=[2.6, 3.5, 3.5, 4.4],
        caption="Tabel 3.3  Kebutuhan Perangkat Lunak (Pengembangan & Pengguna Akhir)",
        font_size=9.0,
    )

    add_h2(doc, "3.5. Kebutuhan Perangkat Keras")
    add_p(doc,
          "Spesifikasi perangkat keras yang digunakan selama proses pengembangan serta rekomendasi perangkat minimum "
          "untuk operasional kasir di Gerai D'Fresto Pekojan dirangkum pada Tabel 3.4.",
          indent_cm=1.0)
    add_table(
        doc,
        ["Sisi Penggunaan", "Komponen", "Spesifikasi Minimum", "Spesifikasi Rekomendasi"],
        [
            ["Pengembang", "Prosesor / CPU", "Intel Core i5 / AMD Ryzen 5 (64-bit)", "Core i5 Gen-10+ / Ryzen 5 5000+"],
            ["Pengembang", "Memori (RAM)", "8 GB RAM", "16 GB RAM (kompilasi Flutter & test)"],
            ["Pengembang", "Penyimpanan", "256 GB SSD (ruang bebas ≥ 20 GB)", "512 GB NVMe SSD"],
            ["Pengguna (Kasir)", "Perangkat Android", "Smartphone/Tablet Android 7.0+, RAM 3 GB", "Smartphone/Tablet Android 11+, RAM 4 GB+"],
            ["Pengguna (Kasir)", "Penyimpanan & Kamera", "Memori internal bebas ≥ 200 MB, Kamera AF", "Memori bebas ≥ 1 GB (foto menu & backup ZIP)"],
            ["Pengguna (Kasir)", "Koneksi Jaringan", "Tidak wajib saat transaksi (Offline-First)", "Wi-Fi / 4G berkala untuk Cloud Sync"],
        ],
        col_widths_cm=[2.8, 3.0, 4.1, 4.1],
        caption="Tabel 3.4  Kebutuhan Perangkat Keras (Pengembangan & Operasional Gerai)",
        font_size=9.0,
    )

    add_h2(doc, "3.6. Kendala dan Pemecahannya")
    add_p(doc,
          "Sesuai ketentuan evaluasi implementasi terhadap rencana awal proyek pada Bab II (dan rancangan proposal tahap "
          "awal), terdapat beberapa kendala teknis selama pengerjaan serta penyesuaian arsitektur yang dilakukan agar "
          "sistem lebih andal di perangkat Android mitra. Rincian kendala, pergeseran dari rencana awal, dan solusinya "
          "disajikan pada Tabel 3.5.",
          indent_cm=1.0)
    add_table(
        doc,
        ["No", "Kendala / Perubahan dari Rencana Awal", "Akar Masalah di Lapangan", "Solusi Implementasi pada dfresto_mobile"],
        [
            ["1", "Penyesuaian dari rencana awal SQLite/Backend Express ke penyimpanan lokal JSON + Gzip + ChaCha20", "Dependensi native SQLite/NDK rentan konflik ABI lintas perangkat Android murah dan memerlukan skema migrasi rumit; server Express butuh biaya hosting.", "Mengimplementasikan LocalDbService pure-Dart (JSON flat-file + Gzip + ChaCha20-Poly1305 + HMAC) sehingga transaksi selesai < 5 ms dan 0 ketergantungan native."],
            ["2", "Pemangkasan modul eksperimental (Auto-HD OpenCV) agar APK tetap ringan", "Pustaka OpenCV native membengkakkan ukuran APK (>60 MB) padahal foto menu cukup seragam untuk layar kasir.", "Mengganti pipeline dengan kompresi citra pure-Dart (package:image) beresolusi optimal JPG 512px sehingga ukuran APK split-ABI jauh lebih ringan."],
            ["3", "Variasi jenis stok menu (paket bersama vs bahan baku vs selalu tersedia)", "Pada gerai fried chicken, satu stok ayam potong dipakai bersama oleh beberapa varian menu (Dada/Paha/Geprek).", "Merancang engine 3-Mode Stok (Tanpa Stok, Stok Sendiri, Grup Stok Bersama/Pool) lengkap dengan rekonsiliasi susut dan pencegahan oversell."],
            ["4", "Risiko penyalahgunaan akun default dan lupa kata sandi tanpa server pusat", "Owner sering lupa mengganti kredensial bawaan (owner/owner) dan tidak memiliki email pemulihan karena sistem offline.", "Mewajibkan Onboarding 3 langkah saat pertama kali dipakai, 2 pertanyaan pemulihan, serta Kunci Darurat 20-digit dan lockout brute-force ≥ 5x gagal."],
            ["5", "Kebutuhan migrasi data antar-HP kasir saat penggantian perangkat", "Karena database berada di penyimpanan lokal perangkat, pergantian HP memerlukan cara pindah data yang aman.", "Menyediakan Backup/Restore arsip .zip terenkripsi, QR undangan akun staf, serta sinkronisasi opsional ke Firebase Firestore."],
        ],
        col_widths_cm=[0.9, 4.0, 4.1, 5.0],
        caption="Tabel 3.5  Kendala Implementasi, Penyesuaian Arsitektur Bab II, dan Solusi",
        font_size=9.0,
    )

    # =======================================================================
    # BAB IV PENUTUP
    # =======================================================================
    add_chapter_heading(doc, "BAB IV", "PENUTUP")

    add_h2(doc, "4.1. Kesimpulan")
    add_p(doc,
          "Berdasarkan seluruh tahapan perencanaan, perancangan, implementasi, serta pengujian yang telah dilaksanakan "
          "bersama Gerai D'Fresto Pekojan, dapat ditarik kesimpulan sebagai berikut:",
          indent_cm=1.0)
    add_numbered(doc, "1.", "Aplikasi D'Fresto POS (dfresto_mobile v1.4.2+24) berbasis Android offline-first berhasil dibangun menggunakan Flutter/Dart dengan penyimpanan lokal 15 entitas berformat JSON terkompresi Gzip dan terenkripsi ChaCha20-Poly1305 + HMAC-SHA256, memungkinkan transaksi kasir diproses dalam waktu kurang dari 5 milidetik tanpa bergantung pada koneksi internet.")
    add_numbered(doc, "2.", "Sistem berhasil mengatasi permasalahan operasional Gerai D'Fresto Pekojan melalui fitur kasir layar penuh, buka/tutup shift kas, hold order, void transaksi dengan pengembalian stok otomatis, engine 3-Mode Stok, pencatatan biaya operasional, laporan laba bersih instan, backup/restore .zip terenkripsi, serta sinkronisasi opsional ke Firebase Cloud.")
    add_numbered(doc, "3.", "Keamanan akses staf ditegakkan pada lapisan data (LocalDbService) melalui 8 izin modular (AppPermission), hashing kredensial 20.000 iterasi SHA-256 + device pepper, mekanisme lockout anti brute-force, onboarding wajib 3 langkah, dan Kunci Darurat 20-digit.")
    add_numbered(doc, "4.", "Seluruh logika internal, keamanan, resiliensi offline, lokalisasi ID/EN, mode gelap, serta rendering 10 layar utama telah diverifikasi menggunakan flutter test dengan hasil 162 dari 162 test cases PASS (100% lulus), serta layak secara finansial dengan proyeksi penghematan dan mitigasi selisih operasional sebesar Rp 1.460.000 per bulan dibanding total anggaran proyek Rp 1.910.000.")

    add_h2(doc, "4.2. Saran")
    add_p(doc, "Untuk pengembangan aplikasi D'Fresto POS pada versi berikutnya, disarankan beberapa peningkatan sebagai berikut:", indent_cm=1.0)
    add_numbered(doc, "1.", "Integrasi Printer Struk Thermal Bluetooth (ESC/POS): Menambahkan modul cetak struk fisik 58mm/80mm langsung dari dialog struk transaksi kasir.")
    add_numbered(doc, "2.", "Integrasi QRIS Dinamis Payment Gateway: Menghubungkan metode pembayaran nontunai dengan penyedia QRIS resmi agar status pembayaran terkonfirmasi otomatis saat perangkat online.")
    add_numbered(doc, "3.", "Ekspansi Resep / Bill of Materials (BOM) Multi-Bahan: Memungkinkan satu item menu memotong lebih dari satu bahan baku sekaligus (misal 1 paket geprek memotong ayam, nasi, sambal, dan kemasan secara proporsional).")
    add_numbered(doc, "4.", "Pelatihan Berkala dan Backup Rutin: Pemilik gerai disarankan menjalankan ekspor backup .zip terenkripsi secara mingguan ke media penyimpanan terpisah di samping fitur arsip bulanan otomatis.")

    # =======================================================================
    # DAFTAR PUSTAKA
    # =======================================================================
    add_h1(doc, "DAFTAR PUSTAKA", centered=True, page_break=True)
    pustaka = [
        "1. Dokumentasi Resmi Flutter & Dart. (2026). Flutter 3.47 Architecture & Testing Guide. Diakses dari https://docs.flutter.dev.",
        "2. Project Management Institute (PMI). (2021). A Guide to the Project Management Body of Knowledge (PMBOK Guide) – Seventh Edition.",
        "3. Bernstein, D. J. (2008). ChaCha, a variant of Salsa20. Workshop Record of SASC 2008 (RFC 8439: ChaCha20 and Poly1305 for IETF Protocols).",
        "4. Sommerville, I. (2016). Software Engineering (10th Edition). Boston: Pearson Education.",
        "5. Pressman, R. S., & Maxim, B. R. (2020). Software Engineering: A Practitioner's Approach (9th Edition). New York: McGraw-Hill.",
        "6. Rosa, A. S., & Shalahuddin, M. (2018). Rekayasa Perangkat Lunak Terstruktur dan Berorientasi Objek. Bandung: Informatika.",
        "7. Dokumentasi Resmi Firebase Cloud Firestore & Analytics for Flutter. (2026). Diakses dari https://firebase.google.com/docs/flutter.",
        "8. Observasi Lapangan dan Wawancara Pemilik Gerai D'Fresto Pekojan (Bapak Arozzi dan Ibu Juminah), Jl. Pekojan III No. 9, Tambora, Jakarta Barat, Oktober–November 2026.",
    ]
    for ref in pustaka:
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.left_indent = Cm(0.75)
        p.paragraph_format.first_line_indent = Cm(-0.75)
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(6)
        p.paragraph_format.line_spacing = 1.4
        style_run(p.add_run(ref), size=12)

    # =======================================================================
    # LAMPIRAN — RINGKASAN HASIL PENGUJIAN (161 TEST CASES)
    # =======================================================================
    add_h1(doc, "LAMPIRAN — RINGKASAN HASIL PENGUJIAN", centered=True, page_break=True)
    add_p(doc,
          "Pengujian perangkat lunak dilakukan dengan pendekatan campuran White-Box Testing (pengujian unit logika internal "
          "pada lapisan model dan service) serta Black-Box Testing (pengujian widget antarmuka, validasi input, lokalisasi, "
          "tema, serta simulasi skenario transaksi kasir). Seluruh 43 berkas pengujian di dalam direktori test/ telah "
          "dieksekusi melalui perintah flutter test dengan capaian 162 dari 162 test cases PASS (100% lulus, 0 gagal), "
          "terdiri atas 152 pengujian fungsional unit/widget dan 10 pengujian rendering antarmuka.",
          indent_cm=1.0)
    add_table(
        doc,
        ["Kategori Uji", "Metode", "Cakupan Berkas & Skenario Utama", "Status"],
        [
            ["Autentikasi, Onboarding & Keamanan", "White-Box & Black-Box", "authentication, provisioning_flow, onboarding_finish, login_lockout (≥5x gagal terkunci), security_recovery, dan hash SHA-256 + pepper.", "PASS"],
            ["Manajemen Stok 3-Mode & Transaksi POS", "White-Box & Black-Box", "pos_flow, transaction_stock (penolakan oversell InsufficientStock), stock_pool, none_stock_mode, none_pool_price, delete_stock_validation.", "PASS"],
            ["Hak Akses Modular & Audit", "White-Box", "permission_guard (penegakan 8 AppPermission di LocalDbService), device_role, owner_transfer, invitation, wipe_account.", "PASS"],
            ["Import Excel, Backup ZIP & Sinkronisasi", "White-Box & Black-Box", "excel_import, menu_import_mode, backup_zip (enkripsi & restore), migration, offline_p2p_sync, firebase_config, firebase_sync_cutoff.", "PASS"],
            ["Lokalisasi ID/EN, Tema Gelap & Layar UI", "Black-Box (Widget)", "l10n_coverage, modul10_11, navigation, contrast_and_owner, analytics, serta 10 uji rendering screenshots_test.", "PASS"],
            ["TOTAL EKSEKUSI", "flutter test", "162 test cases (152 uji fungsional unit/widget + 10 uji rendering layar)", "162 / 162 PASS"],
        ],
        col_widths_cm=[3.4, 2.7, 5.9, 2.0],
        caption="Tabel L.1  Rekapitulasi Pengujian Terotomatisasi (flutter test: 162/162 PASS)",
        font_size=9.0,
    )

    doc.save(OUT_DOCX)


def export_pdf():
    out_dir = os.path.dirname(OUT_PDF)
    subprocess.run(
        ["libreoffice", "--headless", "--convert-to", "pdf", OUT_DOCX, "--outdir", out_dir],
        check=True,
    )


def extract_page_map():
    """Scan generated PDF via pdftotext to capture exact page labels for TOC."""
    import re

    raw = subprocess.check_output(["pdftotext", OUT_PDF, "-"]).decode("utf-8", errors="replace")
    pages = raw.split("\x0c")
    front_headings = {"KATA PENGANTAR", "DAFTAR ISI", "DAFTAR GAMBAR", "DAFTAR TABEL", "DAFTAR SIMBOL", "RINGKASAN EKSEKUTIF"}
    keys = [
        "KATA PENGANTAR",
        "DAFTAR ISI",
        "DAFTAR GAMBAR",
        "DAFTAR TABEL",
        "DAFTAR SIMBOL",
        "RINGKASAN EKSEKUTIF",
        "1.1. Latar Belakang",
        "1.2. Permasalahan",
        "1.3. Tujuan dan Manfaat",
        "1.4. Ruang Lingkup",
        "2.1. Profil Perusahaan",
        "2.2. Kebutuhan Fungsional Perangkat Lunak",
        "2.3. Jadwal Proyek",
        "2.4. Sumber Daya Manusia Proyek",
        "2.5. Anggaran Proyek",
        "3.1. Pengembangan Perangkat Lunak",
        "3.2. Antar Muka (Interface) Perangkat Lunak",
        "3.3. Basis Data (Database) Perangkat Lunak",
        "3.4. Kebutuhan Perangkat Lunak",
        "3.5. Kebutuhan Perangkat Keras",
        "3.6. Kendala dan Pemecahannya",
        "4.1. Kesimpulan",
        "4.2. Saran",
        "DAFTAR PUSTAKA",
        "LAMPIRAN — RINGKASAN HASIL PENGUJIAN",
        "Gambar 2.1", "Gambar 3.1", "Gambar 3.2", "Gambar 3.3",
        "Gambar 3.4a", "Gambar 3.5a", "Gambar 3.6a", "Gambar 3.7a",
        "Gambar 3.8a", "Gambar 3.9", "Gambar 3.10",
        "Tabel 1.1", "Tabel 2.1", "Tabel 2.2", "Tabel 2.3",
        "Tabel 2.4", "Tabel 2.5", "Tabel 2.6", "Tabel 3.1",
        "Tabel 3.2", "Tabel 3.3", "Tabel 3.4", "Tabel 3.5", "Tabel L.1",
    ]
    found = {}
    for p_idx, page_txt in enumerate(pages):
        lines = [ln.strip() for ln in page_txt.splitlines() if ln.strip()]
        if not lines:
            continue
        footer_lbl = "-"
        if p_idx > 0:
            for ln in reversed(lines):
                if re.fullmatch(r"(?:[0-9]+|[ivxlcdm]+)", ln):
                    footer_lbl = ln
                    break
        is_toc_page = lines[0] in {"DAFTAR ISI", "DAFTAR GAMBAR", "DAFTAR TABEL"}
        for k in keys:
            if k in found:
                continue
            if k in front_headings:
                if lines[0] == k:
                    found[k] = footer_lbl
                continue
            if is_toc_page:
                continue
            if any(ln.startswith(k) for ln in lines):
                found[k] = footer_lbl
    return found


def main():
    build_doc()
    export_pdf()
    pmap = extract_page_map()
    build_doc(page_map=pmap)
    export_pdf()
    print(f"Berhasil menyimpan DOCX: {OUT_DOCX}")
    print(f"Berhasil mengekspor PDF: {OUT_PDF}")
    print(f"Total entri halaman terpetakan: {len(pmap)}")


if __name__ == "__main__":
    main()
