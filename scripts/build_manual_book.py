#!/usr/bin/env python3
"""Membangun Buku Panduan Penggunaan (Manual Book) D'Fresto POS (v1.4.2+24)
berformat standar UBSI/MPPL (DOCX + daftar otomatis LibreOffice UNO + PDF).

Output:
  - /home/alstear/Unduhan/Manual_Book_DFresto_POS.docx
  - /home/alstear/Unduhan/Manual_Book_DFresto_POS.pdf
  - /home/alstear/Projek/dfresto_mobile/docs/Manual_Book_DFresto_POS.docx
  - /home/alstear/Projek/dfresto_mobile/docs/Manual_Book_DFresto_POS.pdf
"""

import os
import re
import shutil
import subprocess
import time
import zipfile
from lxml import etree
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

BASE_TEMPLATE = (
    "/home/alstear/.config/orca/agy-sessions/26d4bd1cc429d2a0c2312c1563d21781/"
    "brain/4939727d-f224-4db2-9428-e0ba8da6dc6a/scratch/backup_manual.docx"
)
OUT_DOCX = "/home/alstear/Unduhan/Manual_Book_DFresto_POS.docx"
OUT_PDF = "/home/alstear/Unduhan/Manual_Book_DFresto_POS.pdf"
DOCS_DIR = "/home/alstear/Projek/dfresto_mobile/docs"
IMG_DIR = "/home/alstear/Projek/dfresto_mobile/docs/img"
MANUAL_IMG_DIR = f"{IMG_DIR}/manual"

FONT_NAME = "Times New Roman"

ITALIC_PHRASES = [
    "Project Based-Learning",
    "User Acceptance Testing",
    "Master Recovery Key",
    "Offline-First",
    "offline-first",
    "Point of Sale",
    "point of sale",
    "fried chicken",
    "Dark Slate",
    "dark mode",
    "Dark Mode",
    "hold order",
    "Hold Order",
    "quick shortcuts",
    "Quick Shortcuts",
    "Install unknown apps",
    "permission-denied",
    "in-app update",
    "device cookie",
    "brute-force",
    "auto-push",
    "onboarding",
    "Onboarding",
    "backup/restore",
    "Backup/Restore",
    "backup",
    "restore",
    "dropdown",
    "checkbox",
    "download",
    "checkout",
    "username",
    "password",
    "interface",
    "hardware",
    "software",
    "database",
    "lockout",
    "default",
    "restart",
    "invoice",
    "release",
    "upgrade",
    "offline",
    "online",
    "opname",
    "switch",
    "preset",
    "widget",
    "layout",
    "import",
    "export",
    "cloud",
    "shift",
    "void",
    "Void",
    "push",
    "sync",
    "pool",
    "pill",
]
ITALIC_PHRASES.sort(key=len, reverse=True)

PROTECTED_REGEX = re.compile(
    r"(?:https?://\S+)"
    r"|(?:[A-Za-z0-9_]+/[A-Za-z0-9_./-]+)"
    r"|(?:[a-z]+_[a-z0-9_]+)"
    r"|(?:[A-Z][a-zA-Z0-9]*(?:Service|Model|Permission|Mode|Provider|Screen|Modal|Shell))"
    r"|(?:\.[a-z0-9]+)"
    r"|(?:DFR-[A-Z0-9-]+)"
    r"|(?:D'Fresto POS)"
    r"|(?:dfresto_mobile)"
    r"|(?:flutter test)"
    r"|(?:Firebase(?: Cloud| Firestore| Console| Storage| Analytics)?)"
    r"|(?:ChaCha20-Poly1305)"
    r"|(?:HMAC-SHA256)"
    r"|(?:SHA-256)"
    r"|(?:dfresto\.apk)"
    r"|(?:dfresto-32bit\.apk)"
)


def set_run_font(run, size_pt=12, bold=False, italic=False, color=RGBColor(0, 0, 0)):
    run.font.name = FONT_NAME
    run.font.size = Pt(size_pt)
    run.bold = bold
    run.italic = italic
    run.font.color.rgb = color
    rPr = run._r.get_or_add_rPr()
    rFonts = rPr.find(qn("w:rFonts"))
    if rFonts is None:
        rFonts = OxmlElement("w:rFonts")
        rPr.insert(0, rFonts)
    rFonts.set(qn("w:ascii"), FONT_NAME)
    rFonts.set(qn("w:hAnsi"), FONT_NAME)
    rFonts.set(qn("w:cs"), FONT_NAME)


def write_rich_runs(
    paragraph,
    text,
    size_pt=12,
    base_bold=False,
    base_italic=False,
    color=RGBColor(0, 0, 0),
    bold_spans=None,
    italic_spans=None,
):
    for r in list(paragraph.runs):
        r._r.getparent().remove(r._r)
    for child in list(paragraph._p):
        if child.tag.endswith("}r"):
            paragraph._p.remove(child)

    bold_spans = bold_spans or []
    italic_spans = italic_spans or []
    n = len(text)
    is_bold = [base_bold] * n
    is_italic = [base_italic] * n

    for bs in bold_spans:
        start = 0
        while True:
            idx = text.find(bs, start)
            if idx == -1:
                break
            for k in range(idx, idx + len(bs)):
                is_bold[k] = True
            start = idx + len(bs)

    for its in italic_spans:
        start = 0
        while True:
            idx = text.find(its, start)
            if idx == -1:
                break
            for k in range(idx, idx + len(its)):
                is_italic[k] = True
            start = idx + len(its)

    protected = [False] * n
    for m in PROTECTED_REGEX.finditer(text):
        for k in range(m.start(), m.end()):
            protected[k] = True

    if not base_italic and not italic_spans:
        phrase_pat = re.compile(
            r"(?<![A-Za-z0-9_])("
            + "|".join(re.escape(p) for p in ITALIC_PHRASES)
            + r")(?![A-Za-z0-9_])"
        )
        for m in phrase_pat.finditer(text):
            if any(protected[k] for k in range(m.start(), m.end())):
                continue
            if m.start() > 0 and text[m.start() - 1] in "/_.":
                continue
            if m.end() < n and text[m.end()] in "/_":
                continue
            for k in range(m.start(), m.end()):
                is_italic[k] = True

    i = 0
    while i < n:
        b = is_bold[i]
        it = is_italic[i]
        j = i + 1
        while j < n and is_bold[j] == b and is_italic[j] == it:
            j += 1
        run = paragraph.add_run(text[i:j])
        set_run_font(run, size_pt=size_pt, bold=b, italic=it, color=color)
        i = j


def set_style_ppr(style_el, jc_val="left", outline_lvl=None):
    pPr = style_el.find(qn("w:pPr"))
    if pPr is None:
        pPr = OxmlElement("w:pPr")
        style_el.insert(1, pPr)
    for tag in ("w:ind", "w:jc", "w:outlineLvl"):
        for old in pPr.findall(qn(tag)):
            pPr.remove(old)
    ind = OxmlElement("w:ind")
    ind.set(qn("w:left"), "0")
    ind.set(qn("w:firstLine"), "0")
    pPr.append(ind)
    jc = OxmlElement("w:jc")
    jc.set(qn("w:val"), jc_val)
    pPr.append(jc)
    if outline_lvl is not None:
        ol = OxmlElement("w:outlineLvl")
        ol.set(qn("w:val"), str(outline_lvl))
        pPr.append(ol)


def configure_styles(doc):
    styles_el = doc.styles.element

    def get_style_el(style_id):
        for s in styles_el.findall(qn("w:style")):
            if s.get(qn("w:styleId")) == style_id:
                return s
        return None

    def set_rpr_font(style_el, size_pt, bold=False, italic=False):
        rPr = style_el.find(qn("w:rPr"))
        if rPr is None:
            rPr = OxmlElement("w:rPr")
            style_el.append(rPr)
        for tag in ["w:rFonts", "w:b", "w:bCs", "w:i", "w:iCs", "w:sz", "w:szCs", "w:color"]:
            for old in rPr.findall(qn(tag)):
                rPr.remove(old)
        rf = OxmlElement("w:rFonts")
        rf.set(qn("w:ascii"), FONT_NAME)
        rf.set(qn("w:hAnsi"), FONT_NAME)
        rf.set(qn("w:cs"), FONT_NAME)
        rPr.append(rf)
        if bold:
            rPr.append(OxmlElement("w:b"))
            rPr.append(OxmlElement("w:bCs"))
        if italic:
            rPr.append(OxmlElement("w:i"))
            rPr.append(OxmlElement("w:iCs"))
        sz = OxmlElement("w:sz")
        sz.set(qn("w:val"), str(int(size_pt * 2)))
        szCs = OxmlElement("w:szCs")
        szCs.set(qn("w:val"), str(int(size_pt * 2)))
        rPr.append(sz)
        rPr.append(szCs)

    for sid in ("Normal", "normal1"):
        st = get_style_el(sid)
        if st is not None:
            set_rpr_font(st, 12, bold=False, italic=False)
            set_style_ppr(st, "left", outline_lvl=None)

    h1 = get_style_el("Heading1")
    if h1 is not None:
        set_rpr_font(h1, 14, bold=True)
        set_style_ppr(h1, "center", outline_lvl=0)

    h2 = get_style_el("Heading2")
    if h2 is not None:
        set_rpr_font(h2, 12, bold=True)
        set_style_ppr(h2, "left", outline_lvl=1)

    h3 = get_style_el("Heading3")
    if h3 is not None:
        set_rpr_font(h3, 12, bold=True)
        set_style_ppr(h3, "left", outline_lvl=2)

    for sid, indent_dxa in [
        ("TOC1", 0),
        ("TOC2", 340),
        ("TOC3", 680),
        ("TableofFigures", 0),
        ("TOCHeading", 0),
        ("Index", 0),
    ]:
        st = get_style_el(sid)
        if st is None:
            st = OxmlElement("w:style")
            st.set(qn("w:type"), "paragraph")
            st.set(qn("w:styleId"), sid)
            nm = OxmlElement("w:name")
            nm.set(
                qn("w:val"),
                "toc " + sid[-1]
                if sid.startswith("TOC") and sid[-1].isdigit()
                else "table of figures"
                if sid == "TableofFigures"
                else sid,
            )
            st.append(nm)
            bo = OxmlElement("w:basedOn")
            bo.set(qn("w:val"), "normal1")
            st.append(bo)
            styles_el.append(st)
        set_rpr_font(st, 12, bold=False, italic=False)
        pPr = st.find(qn("w:pPr"))
        if pPr is None:
            pPr = OxmlElement("w:pPr")
            st.append(pPr)
        for old in (
            pPr.findall(qn("w:ind"))
            + pPr.findall(qn("w:tabs"))
            + pPr.findall(qn("w:spacing"))
            + pPr.findall(qn("w:jc"))
        ):
            pPr.remove(old)
        sp = OxmlElement("w:spacing")
        sp.set(qn("w:before"), "40")
        sp.set(qn("w:after"), "40")
        sp.set(qn("w:line"), "276")
        sp.set(qn("w:lineRule"), "auto")
        pPr.append(sp)
        ind = OxmlElement("w:ind")
        ind.set(qn("w:left"), str(indent_dxa))
        ind.set(qn("w:firstLine"), "0")
        pPr.append(ind)
        jc = OxmlElement("w:jc")
        jc.set(qn("w:val"), "left")
        pPr.append(jc)
        tabs = OxmlElement("w:tabs")
        tab = OxmlElement("w:tab")
        tab.set(qn("w:val"), "right")
        tab.set(qn("w:leader"), "dot")
        tab.set(qn("w:pos"), "7938")
        tabs.append(tab)
        pPr.append(tabs)

    for sid, name_val, italic_flag, bold_flag in [
        ("KeteranganGambar", "Keterangan Gambar", True, False),
        ("KeteranganTabel", "Keterangan Tabel", False, True),
    ]:
        st = get_style_el(sid)
        if st is None:
            st = OxmlElement("w:style")
            st.set(qn("w:type"), "paragraph")
            st.set(qn("w:styleId"), sid)
            nm = OxmlElement("w:name")
            nm.set(qn("w:val"), name_val)
            st.append(nm)
            bo = OxmlElement("w:basedOn")
            bo.set(qn("w:val"), "normal1")
            st.append(bo)
            styles_el.append(st)
        set_rpr_font(st, 10.5, bold=bold_flag, italic=italic_flag)
        set_style_ppr(st, "center", outline_lvl=None)


def insert_p_before(doc, anchor_el, text="", style_name="normal1", align=WD_ALIGN_PARAGRAPH.LEFT,
                    space_before=0, space_after=6, line_spacing=1.5, indent_cm=0.0,
                    page_break_before=False, keep_with_next=False,
                    size_pt=12, bold=False, italic=False, bold_spans=None, italic_spans=None):
    p = doc.add_paragraph()
    anchor_el.addprevious(p._p)
    p.style = style_name
    p.alignment = align
    pf = p.paragraph_format
    pf.space_before = Pt(space_before)
    pf.space_after = Pt(space_after)
    pf.line_spacing = line_spacing
    pf.left_indent = Cm(0)
    pf.first_line_indent = Cm(indent_cm)
    pf.page_break_before = page_break_before
    pf.keep_with_next = keep_with_next
    if text:
        write_rich_runs(
            p,
            text,
            size_pt=size_pt,
            base_bold=bold,
            base_italic=italic,
            bold_spans=bold_spans,
            italic_spans=italic_spans,
        )
    return p


def set_cell_borders(cell, border_color="000000", sz="4", val="single"):
    tcPr = cell._tc.get_or_add_tcPr()
    for old in tcPr.findall(qn("w:tcBorders")):
        tcPr.remove(old)
    tcBorders = OxmlElement("w:tcBorders")
    for side in ("top", "bottom", "left", "right"):
        b = OxmlElement(f"w:{side}")
        b.set(qn("w:val"), val)
        if val != "none":
            b.set(qn("w:sz"), sz)
            b.set(qn("w:space"), "0")
            b.set(qn("w:color"), border_color)
        tcBorders.append(b)
    tcPr.append(tcBorders)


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


def add_table_before(doc, anchor_el, headers, rows, col_widths_cm, caption=None, font_size=10.0):
    if caption:
        insert_p_before(
            doc,
            anchor_el,
            caption,
            style_name="Keterangan Tabel",
            align=WD_ALIGN_PARAGRAPH.CENTER,
            space_before=8,
            space_after=4,
            line_spacing=1.15,
            keep_with_next=True,
            size_pt=10.5,
            bold=True,
        )
    tbl = doc.add_table(rows=len(rows) + 1, cols=len(headers))
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    tbl_el = tbl._tbl
    anchor_el.addprevious(tbl_el)

    tblPr = tbl_el.tblPr
    for old in tblPr.findall(qn("w:tblBorders")) + tblPr.findall(qn("w:tblLayout")):
        tblPr.remove(old)
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    tblPr.append(layout)
    tblBorders = OxmlElement("w:tblBorders")
    for side in ("top", "bottom", "left", "right", "insideH", "insideV"):
        b = OxmlElement(f"w:{side}")
        b.set(qn("w:val"), "single")
        b.set(qn("w:sz"), "4")
        b.set(qn("w:space"), "0")
        b.set(qn("w:color"), "000000")
        tblBorders.append(b)
    tblPr.append(tblBorders)

    for ci, htxt in enumerate(headers):
        cell = tbl.rows[0].cells[ci]
        cell.width = Cm(col_widths_cm[ci])
        cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
        set_cell_margins(cell, 90, 90, 110, 110)
        set_cell_borders(cell)
        p = cell.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = 1.15
        p.paragraph_format.first_line_indent = Cm(0)
        write_rich_runs(p, htxt, size_pt=font_size, base_bold=True, base_italic=False)

    trPr0 = tbl.rows[0]._tr.get_or_add_trPr()
    trPr0.append(OxmlElement("w:tblHeader"))
    trPr0.append(OxmlElement("w:cantSplit"))

    for ri, row_data in enumerate(rows):
        row = tbl.rows[ri + 1]
        trPr = row._tr.get_or_add_trPr()
        trPr.append(OxmlElement("w:cantSplit"))
        is_total = str(row_data[0]).strip().upper().startswith(("TOTAL", "CATATAN"))
        for ci, val in enumerate(row_data):
            cell = row.cells[ci]
            cell.width = Cm(col_widths_cm[ci])
            cell.vertical_alignment = WD_ALIGN_VERTICAL.TOP
            set_cell_margins(cell, 75, 75, 110, 110)
            set_cell_borders(cell)
            p = cell.paragraphs[0]
            p.alignment = WD_ALIGN_PARAGRAPH.LEFT
            p.paragraph_format.space_before = Pt(0)
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.15
            p.paragraph_format.first_line_indent = Cm(0)
            write_rich_runs(p, str(val), size_pt=font_size, base_bold=is_total, base_italic=False)

    insert_p_before(doc, anchor_el, "", space_before=0, space_after=4, line_spacing=1.0)


def add_single_figure_before(doc, anchor_el, img_path, caption, width_cm=4.5):
    p = insert_p_before(doc, anchor_el,
        "",
        align=WD_ALIGN_PARAGRAPH.CENTER,
        space_before=6,
        space_after=3,
        line_spacing=1.0,
        keep_with_next=True,
    )
    run = p.add_run()
    run.add_picture(img_path, width=Cm(width_cm))
    insert_p_before(doc, anchor_el,
        caption,
        style_name="Keterangan Gambar",
        align=WD_ALIGN_PARAGRAPH.CENTER,
        space_before=0,
        space_after=8,
        line_spacing=1.15,
        size_pt=10.5,
        italic=True,
    )


def add_pair_figures_before(doc, anchor_el, left_img, left_cap, right_img, right_cap, each_width_cm=4.4):
    tbl = doc.add_table(rows=2, cols=2)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    tbl_el = tbl._tbl
    anchor_el.addprevious(tbl_el)

    tblPr = tbl_el.tblPr
    for old in tblPr.findall(qn("w:tblBorders")) + tblPr.findall(qn("w:tblLayout")):
        tblPr.remove(old)
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    tblPr.append(layout)
    tblBorders = OxmlElement("w:tblBorders")
    for side in ("top", "bottom", "left", "right", "insideH", "insideV"):
        b = OxmlElement(f"w:{side}")
        b.set(qn("w:val"), "none")
        tblBorders.append(b)
    tblPr.append(tblBorders)

    for row in tbl.rows:
        row._tr.get_or_add_trPr().append(OxmlElement("w:cantSplit"))

    for ci, img_p in enumerate((left_img, right_img)):
        c = tbl.rows[0].cells[ci]
        c.width = Cm(6.8)
        set_cell_borders(c, val="none")
        set_cell_margins(c, 40, 40, 60, 60)
        p = c.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = 1.0
        p.paragraph_format.first_line_indent = Cm(0)
        p.add_run().add_picture(img_p, width=Cm(each_width_cm))

    for ci, cap in enumerate((left_cap, right_cap)):
        c = tbl.rows[1].cells[ci]
        c.width = Cm(6.8)
        set_cell_borders(c, val="none")
        set_cell_margins(c, 20, 60, 60, 60)
        p = c.paragraphs[0]
        p.style = "Keterangan Gambar"
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = 1.15
        p.paragraph_format.first_line_indent = Cm(0)
        write_rich_runs(p, cap, size_pt=10.0, base_bold=False, base_italic=True)

    insert_p_before(doc, anchor_el, "", space_before=0, space_after=4, line_spacing=1.0)


def build_manual_docx():
    shutil.copyfile(BASE_TEMPLATE, OUT_DOCX)
    doc = Document(OUT_DOCX)
    configure_styles(doc)

    body = doc.element.body

    # 1. Update cover (body[0..9]) while preserving UBSI logo and Kelompok 1 table
    # Resize UBSI logo at body[0] to 5.0 cm x 5.0 cm centered
    p0 = doc.paragraphs[0]
    p0.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p0.paragraph_format.space_before = Pt(0)
    p0.paragraph_format.space_after = Pt(12)
    for inline in p0._p.findall(".//" + qn("wp:inline")):
        ext = inline.find(qn("wp:extent"))
        if ext is not None:
            ext.set("cx", str(int(5.0 * 360000)))
            ext.set("cy", str(int(5.0 * 360000)))
        for aext in inline.findall(".//" + qn("a:ext")):
            aext.set("cx", str(int(5.0 * 360000)))
            aext.set("cy", str(int(5.0 * 360000)))

    cover_updates = [
        (1, "BUKU PANDUAN PENGGUNAAN APLIKASI", 14, True, False, 4),
        (2, "D'FRESTO POS (v1.4.2)", 14, True, False, 4),
        (3, "SISTEM KASIR ANDROID OFFLINE-FIRST DENGAN KEAMANAN LOKAL", 13, True, False, 10),
        (
            4,
            "Disusun untuk Mitra Gerai D'Fresto Pekojan dan Tugas Proyek Tahap Akhir\n"
            "Mata Kuliah Manajemen Proyek Perangkat Lunak",
            11.5,
            False,
            True,
            14,
        ),
        (5, "Disusun Oleh:", 12, False, False, 4),
        (6, "Kelompok 1 - Kelas 15.5D.07", 12, True, False, 8),
        (
            8,
            "\n\n\n\n"
            "PROGRAM STUDI TEKNOLOGI INFORMASI\n"
            "FAKULTAS TEKNIK DAN INFORMATIKA\n"
            "UNIVERSITAS BINA SARANA INFORMATIKA\n"
            "2026",
            12,
            True,
            False,
            0,
        ),
    ]
    for idx, txt, sz, b, it, sa in cover_updates:
        p = doc.paragraphs[idx]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(sa)
        p.paragraph_format.line_spacing = 1.25
        p.paragraph_format.first_line_indent = Cm(0)
        write_rich_runs(p, txt, size_pt=sz, base_bold=b, base_italic=it)

    # Ensure T0 (Kelompok 1) remains borderless 11pt centered cleanly
    t0 = doc.tables[0]
    t0.alignment = WD_TABLE_ALIGNMENT.CENTER
    for row in t0.rows:
        for ci, cell in enumerate(row.cells):
            set_cell_borders(cell, val="none")
            set_cell_margins(cell, 30, 30, 60, 60)
            for cp in cell.paragraphs:
                cp.alignment = WD_ALIGN_PARAGRAPH.LEFT if ci == 0 else WD_ALIGN_PARAGRAPH.RIGHT
                cp.paragraph_format.space_before = Pt(0)
                cp.paragraph_format.space_after = Pt(0)
                cp.paragraph_format.line_spacing = 1.15
                write_rich_runs(cp, cp.text, size_pt=11.5, base_bold=False, base_italic=False)

    # 2. Identify the two section boundaries:
    #    - front_anchor: body[39] (holds S0 sectPr -> keep the element, clear its text/runs)
    #    - main_anchor: final <w:sectPr> at the end of body
    children = list(body)
    front_anchor = None
    for ch in children:
        if ch.tag.endswith("}p"):
            pPr = ch.find(qn("w:pPr"))
            if pPr is not None and pPr.find(qn("w:sectPr")) is not None:
                front_anchor = ch
                break
    assert front_anchor is not None, "Section 0 break not found"
    final_sect = body.find(qn("w:sectPr"))
    assert final_sect is not None, "Final sectPr not found"

    # Remove old body[10..38] (between cover end body[9] and front_anchor)
    # and old body[40..-2] (between front_anchor and final_sect)
    cover_last = children[9]
    to_remove = []
    in_front_clear = False
    in_main_clear = False
    for ch in children:
        if ch is cover_last:
            in_front_clear = True
            continue
        if ch is front_anchor:
            in_front_clear = False
            in_main_clear = True
            continue
        if ch is final_sect:
            in_main_clear = False
            continue
        if in_front_clear or in_main_clear:
            to_remove.append(ch)

    for ch in to_remove:
        body.remove(ch)

    # Clear text inside front_anchor while preserving its <w:pPr>/<w:sectPr>
    for child in list(front_anchor):
        if not child.tag.endswith("}pPr"):
            front_anchor.remove(child)
    fa_pPr = front_anchor.find(qn("w:pPr"))
    for tag in ("w:spacing", "w:ind", "w:jc"):
        for old in fa_pPr.findall(qn(tag)):
            fa_pPr.remove(old)

    # =========================================================================
    # FRONT MATTER (before front_anchor, Roman pages ii, iii, iv, v, vi)
    # =========================================================================
    def fh1(title, page_break=True):
        insert_p_before(
            doc,
            front_anchor,
            title,
            style_name="Heading 1",
            align=WD_ALIGN_PARAGRAPH.CENTER,
            space_before=0,
            space_after=12,
            line_spacing=1.15,
            page_break_before=page_break,
            keep_with_next=True,
            size_pt=14,
            bold=True,
        )

    def fp(text, indent=1.0, bold_spans=None):
        return insert_p_before(
            doc,
            front_anchor,
            text,
            style_name="normal1",
            align=WD_ALIGN_PARAGRAPH.JUSTIFY,
            space_before=0,
            space_after=6,
            line_spacing=1.5,
            indent_cm=indent,
            size_pt=12,
            bold_spans=bold_spans,
        )

    fh1("KATA PENGANTAR", page_break=True)
    fp(
        "Puji syukur kami panjatkan ke hadirat Tuhan Yang Maha Esa karena atas rahmat dan "
        "karunia-Nya, Buku Panduan Penggunaan Aplikasi D'Fresto POS (v1.4.2) ini dapat disusun "
        "hingga tuntas tepat pada waktunya."
    )
    fp(
        "Buku panduan ini disusun untuk mendampingi operasional harian kasir, bagian gudang/dapur, "
        "serta pemilik gerai mitra D'Fresto Pekojan dalam menjalankan aplikasi Android D'Fresto POS "
        "secara mandiri. Penjelasan dimulai dari tahap paling awal saat memasang berkas APK "
        "pada perangkat baru dan masuk memakai akun bawaan (default) owner/owner, dilanjutkan ke "
        "pengamanan akun tiga langkah, pencatatan transaksi kasir, manajemen stok tiga mode, "
        "hingga pencadangan data terenkripsi serta sinkronisasi cloud opsional.",
        bold_spans=["Buku Panduan Penggunaan Aplikasi D'Fresto POS (v1.4.2)"],
    )
    fp(
        "Penyusunan aplikasi dan buku panduan ini tidak lepas dari dukungan berbagai pihak. Oleh "
        "karena itu, kami menyampaikan terima kasih kepada:"
    )
    for ack in [
        "1.\tBapak Prof. Dr. Ir. Mochamad Wahyudi, M.M., M.Kom., M.Pd., IPU, ASEAN Eng., selaku Rektor Universitas Bina Sarana Informatika.",
        "2.\tBapak Rachmat Adi Purnama, M.Kom., selaku Dekan Fakultas Teknik dan Informatika Universitas Bina Sarana Informatika.",
        "3.\tIbu Hilda Amalia, M.Kom., selaku Ketua Program Studi Teknologi Informasi Universitas Bina Sarana Informatika.",
        "4.\tBapak Syarif Hidayatulloh, M.Kom., selaku Dosen Pengampu Mata Kuliah Manajemen Proyek Perangkat Lunak.",
        "5.\tBapak Arozzi dan Ibu Juminah selaku Pemilik Gerai D'Fresto Pekojan beserta seluruh kasir dan staf atas kerja sama selama observasi dan uji coba lapangan.",
    ]:
        insert_p_before(
            doc,
            front_anchor,
            ack,
            style_name="normal1",
            align=WD_ALIGN_PARAGRAPH.JUSTIFY,
            space_before=0,
            space_after=4,
            line_spacing=1.35,
            indent_cm=0.5,
            size_pt=12,
        )
    fp(
        "Kami berharap panduan ini memudahkan seluruh tim Gerai D'Fresto Pekojan dalam "
        "mengoperasikan aplikasi kasir secara cepat, aman, dan akurat."
    )
    insert_p_before(doc, front_anchor,
        "Jakarta, Desember 2026\n\nTim Penyusun (Kelompok 1)",
        style_name="normal1",
        align=WD_ALIGN_PARAGRAPH.RIGHT,
        space_before=10,
        space_after=0,
        line_spacing=1.3,
        size_pt=12,
    )

    fh1("DAFTAR ISI", page_break=True)
    insert_p_before(doc, front_anchor, "__AUTO_TOC_ISI__", space_before=0, space_after=0, line_spacing=1.15)

    fh1("DAFTAR GAMBAR", page_break=True)
    insert_p_before(doc, front_anchor, "__AUTO_TOC_GAMBAR__", space_before=0, space_after=0, line_spacing=1.15)

    fh1("DAFTAR TABEL", page_break=True)
    insert_p_before(doc, front_anchor, "__AUTO_TOC_TABEL__", space_before=0, space_after=0, line_spacing=1.15)

    fh1("RINGKASAN PANDUAN", page_break=True)
    fp(
        "D'Fresto POS (dfresto_mobile v1.4.2+24) merupakan aplikasi kasir Android offline-first yang "
        "menyimpan setiap transaksi langsung ke penyimpanan internal perangkat terlebih dahulu, "
        "kemudian mengirim antrean perubahan ke Firebase Cloud secara opsional saat internet tersedia. "
        "Tabel berikut merangkum alur akses berdasarkan peran pengguna di gerai."
    )
    add_table_before(
        doc,
        front_anchor,
        ["Peran Pengguna", "Akses Menu Utama", "Tugas Harian yang Dicakup"],
        [
            [
                "Owner / Pemilik",
                "Beranda, Kasir, Menu, Stok, Laporan, Pengguna, Pengaturan",
                "Setup awal akun default, onboarding 3 langkah, buat akun staf, atur stok & harga, pantau laba bersih, backup .zip, serta konfigurasi Firebase.",
            ],
            [
                "Manajer / Gudang",
                "Beranda, Menu, Stok, Laporan (sesuai izin)",
                "Tambah stok masuk (Beli Baru / Ambil Gudang), hitung sisa (opname) harian, kelola daftar menu, dan pantau bahan menipis.",
            ],
            [
                "Kasir",
                "Layar Kasir Penuh (mode kasir fokus)",
                "Masuk dengan username atau PIN 6-digit, buka shift, catat pesanan, tahan pesanan (hold order), proses bayar tunai/non-tunai, serta tutup shift.",
            ],
        ],
        col_widths_cm=[3.2, 4.3, 6.5],
        caption="Tabel 0.1  Ringkasan Peran Pengguna dan Hak Akses D'Fresto POS",
        font_size=10.0,
    )

    # =========================================================================
    # MAIN CHAPTERS (before final_sect, Arabic pages 1, 2, 3...)
    # =========================================================================
    def h1(title, page_break=True):
        insert_p_before(
            doc,
            final_sect,
            title,
            style_name="Heading 1",
            align=WD_ALIGN_PARAGRAPH.CENTER,
            space_before=0,
            space_after=12,
            line_spacing=1.15,
            page_break_before=page_break,
            keep_with_next=True,
            size_pt=14,
            bold=True,
        )

    def h2(title):
        insert_p_before(
            doc,
            final_sect,
            title,
            style_name="Heading 2",
            align=WD_ALIGN_PARAGRAPH.LEFT,
            space_before=10,
            space_after=4,
            line_spacing=1.25,
            keep_with_next=True,
            size_pt=12,
            bold=True,
        )

    def h3(title):
        insert_p_before(
            doc,
            final_sect,
            title,
            style_name="Heading 3",
            align=WD_ALIGN_PARAGRAPH.LEFT,
            space_before=6,
            space_after=3,
            line_spacing=1.25,
            keep_with_next=True,
            size_pt=12,
            bold=True,
        )

    def p(text, indent=1.0, bold_spans=None):
        insert_p_before(
            doc,
            final_sect,
            text,
            style_name="normal1",
            align=WD_ALIGN_PARAGRAPH.JUSTIFY,
            space_before=0,
            space_after=6,
            line_spacing=1.5,
            indent_cm=indent,
            size_pt=12,
            bold_spans=bold_spans,
        )

    def step(num, title, body_txt):
        insert_p_before(
            doc,
            final_sect,
            f"{num}.\t{title}: {body_txt}",
            style_name="normal1",
            align=WD_ALIGN_PARAGRAPH.JUSTIFY,
            space_before=0,
            space_after=4,
            line_spacing=1.4,
            indent_cm=0.5,
            size_pt=12,
            bold_spans=[f"{num}.\t{title}:"],
        )

    def bullet(lead, body_txt):
        insert_p_before(
            doc,
            final_sect,
            f"•\t{lead}: {body_txt}",
            style_name="normal1",
            align=WD_ALIGN_PARAGRAPH.JUSTIFY,
            space_before=0,
            space_after=4,
            line_spacing=1.4,
            indent_cm=0.5,
            size_pt=12,
            bold_spans=[f"•\t{lead}:"],
        )

    # -------------------------------------------------------------------------
    # BAB I
    # -------------------------------------------------------------------------
    h1("BAB I\nPENDAHULUAN DAN INSTALASI APLIKASI", page_break=False)

    h2("1.1. Tujuan Buku Panduan")
    p(
        "Buku panduan ini disusun sebagai acuan langkah demi langkah bagi pengguna baru maupun "
        "staf gerai dalam memasang, mengamankan, dan mengoperasikan aplikasi D'Fresto POS "
        "versi 1.4.2+24 pada perangkat Android. Seluruh alur ditulis berurutan mulai dari saat "
        "aplikasi pertama kali dibuka menggunakan akun bawaan (default) owner/owner hingga "
        "pengelolaan stok, laporan laba bersih, serta cadangan data."
    )

    h2("1.2. Spesifikasi Perangkat dan Tautan Unduh Resmi")
    p(
        "Aplikasi dibangun secara native untuk Android dengan arsitektur offline-first sehingga "
        "tetap berjalan cepat tanpa internet maupun kuota data. Tabel 1.1 merangkum kebutuhan "
        "minimum perangkat dan berkas rilis resmi yang tersedia."
    )
    add_table_before(
        doc,
        final_sect,
        ["Komponen", "Spesifikasi Minimum / Detail Resmi"],
        [
            ["Sistem Operasi", "Android 7.0 (Nougat) atau lebih baru (disarankan Android 10+)."],
            ["Memori & Penyimpanan", "RAM minimal 2 GB; ruang kosong minimal 50 MB untuk aplikasi & cadangan data."],
            ["Portal Unduhan Resmi", "https://dfresto-pos.vercel.app (aktif 24 jam via Vercel Production)."],
            ["Berkas APK 64-bit (arm64-v8a)", "dfresto.apk — ukuran 9,8 MB (10.317.943 byte), build 2024 (untuk mayoritas HP Android modern)."],
            ["Berkas APK 32-bit (armeabi-v7a)", "dfresto-32bit.apk — ukuran 9,5 MB (9.927.163 byte), build 1024 (untuk HP Android lama)."],
            ["Koneksi Internet", "Tidak wajib saat transaksi; hanya dibutuhkan saat unduh APK, cek update, atau sinkronisasi Firebase."],
        ],
        col_widths_cm=[4.8, 9.2],
        caption="Tabel 1.1  Spesifikasi Minimum dan Tautan Resmi Rilis D'Fresto POS v1.4.2",
        font_size=10.0,
    )

    h2("1.3. Cara Mengunduh dan Memasang APK di Android")
    p(
        "Ikuti langkah berikut untuk memasang aplikasi pada perangkat kasir baru:"
    )
    step(1, "Buka Portal Unduhan", "Jalankan peramban (Chrome) di perangkat Android lalu kunjungi https://dfresto-pos.vercel.app.")
    step(2, "Pilih Berkas APK", "Ketuk tombol unduh APK 64-bit (dfresto.apk) untuk perangkat keluaran terbaru, atau versi 32-bit (dfresto-32bit.apk) jika pemasangan gagal pada perangkat lawas.")
    step(3, "Izinkan Instalasi Aplikasi", "Saat berkas selesai diunduh dan dibuka, aktifkan izin Pasang Aplikasi dari Sumber Tidak Dikenal (Install unknown apps) untuk peramban/pengelola berkas.")
    step(4, "Selesaikan Pemasangan", "Ketuk Pasang (Install) dan tunggu hingga ikon D'Fresto POS muncul di layar utama. Untuk pembaruan versi berikutnya, aplikasi akan memeriksa manifest.json di server Vercel dan menawarkan unduhan update langsung dari dalam aplikasi.")

    # -------------------------------------------------------------------------
    # BAB II
    # -------------------------------------------------------------------------
    h1("BAB II\nPENYIAPAN AWAL DARI AKUN DEFAULT (OWNER)")

    h2("2.1. Login Pertama Kali Memakai Akun Bawaan (owner / owner)")
    p(
        "Pada perangkat yang baru terpasang dan belum memiliki data toko, aplikasi secara otomatis "
        "menyiapkan satu akun pemilik awal dengan username \"owner\" dan password \"owner\". "
        "Layar masuk akan menampilkan tanda \"Perangkat Baru • Akun Awal: owner / owner\" beserta "
        "tombol bantu pengisian cepat seperti terlihat pada Gambar 2.1."
    )
    step(1, "Buka Aplikasi", "Jalankan aplikasi D'Fresto POS hingga tampil layar masuk (Login).")
    step(2, "Isi Kredensial Awal", "Ketuk tombol Isi Otomatis di bagian kotak informasi akun awal (atau ketik manual username: owner dan password: owner).")
    step(3, "Masuk ke Sistem", "Ketuk tombol Masuk ke Kasir. Sistem akan langsung mengarahkan Anda ke tahap penyiapan toko wajib sebelum fitur kasir dan pembuatan akun staf dibuka.")
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/01_login.png",
        "Gambar 2.1  Layar Masuk Awal dengan Informasi Akun Default owner / owner",
        width_cm=4.5,
    )

    h2("2.2. Memilih Jenis Usaha dan Template Menu Awal")
    p(
        "Setelah berhasil masuk pertama kali memakai akun default, sistem menampilkan layar "
        "Pemilihan Jenis Usaha agar label tampilan dan mekanisme stok menyesuaikan karakter gerai, "
        "lalu diikuti Pemilihan Template Menu Awal (Gambar 2.2a dan 2.2b)."
    )
    step(1, "Pilih Jenis Usaha", "Pada layar Pilih Jenis Usaha, ketuk Resto / Kafe / Warung Makan (F&B) untuk gerai khusus makanan dan minuman (seperti D'Fresto Pekojan), atau pilih Usaha Campuran (Resto + Toko) bila gerai juga menjual barang eceran. Ketuk Lanjutkan ke Pilihan Template.")
    step(2, "Pilih Template Menu", "Pada layar Pilih Template Menu Awal, pilih Warung Ayam (Porsi Bersama) untuk langsung mendapatkan contoh menu geprek, bakar, dan penyet yang terhubung ke satu grup stok daging ayam. Anda juga bisa memilih Mulai dari Nol (Kosong) bila ingin mengisi seluruh daftar menu secara manual.")
    step(3, "Terapkan Template", "Ketuk Terapkan & Lanjutkan untuk masuk ke pengamanan akun owner.")
    add_pair_figures_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m01_business_type.png",
        "Gambar 2.2a  Layar Pemilihan Jenis Usaha Awal",
        f"{MANUAL_IMG_DIR}/m02_menu_template.png",
        "Gambar 2.2b  Layar Pemilihan Template Menu Awal",
        each_width_cm=4.4,
    )

    h2("2.3. Onboarding Keamanan 3 Langkah Wajib")
    p(
        "Demi mencegah akun bawaan \"owner/owner\" disalahgunakan karyawan atau pihak luar, "
        "aplikasi mengunci seluruh akses toko sampai pemilik menyelesaikan tiga langkah "
        "pengamanan berikut (Gambar 2.3a, 2.3b, dan 2.4):"
    )
    h3("Langkah 01 dari 03 — Ganti Username dan Password Default")
    step(1, "Isi Username Owner Baru", "Masukkan username pribadi pemilik (tidak boleh tetap bernama \"owner\"), misalnya bos_pekojan.")
    step(2, "Buat Password Kuat", "Masukkan password baru minimal 8 karakter lalu ketik ulang pada kolom Ulangi Password Baru.")
    step(3, "Lanjut ke Pertanyaan", "Ketuk tombol Lanjut → untuk berpindah ke Langkah 02.")

    h3("Langkah 02 dari 03 — Atur Dua Pertanyaan Pemulihan")
    step(1, "Pilih atau Tulis Pertanyaan 1 & 2", "Pilih pertanyaan rahasia dari daftar dropdown yang tersedia, atau pilih opsi tulis pertanyaan sendiri agar tidak mudah ditebak orang lain.")
    step(2, "Masukkan Jawaban Rahasia", "Isi jawaban minimal 4 karakter untuk masing-masing pertanyaan, lalu ketuk Lanjut Buat Kunci Darurat.")

    add_pair_figures_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m03_onboarding_step1.png",
        "Gambar 2.3a  Onboarding Langkah 01: Ganti Kredensial Default",
        f"{MANUAL_IMG_DIR}/m04_onboarding_step2.png",
        "Gambar 2.3b  Onboarding Langkah 02: Dua Pertanyaan Keamanan",
        each_width_cm=4.4,
    )

    h3("Langkah 03 dari 03 — Terbitkan dan Simpan Kunci Darurat (20 Digit)")
    step(1, "Terbitkan Kunci", "Ketuk tombol Terbitkan Kunci Darurat. Sistem akan menghasilkan kode unik 20 karakter berformat DFR-XXXX-XXXX-XXXX-XXXX.")
    step(2, "Catat di Tempat Aman", "Ketuk Salin Kunci Darurat lalu catat di buku catatan pemilik atau simpan di pengelola kata sandi. Kunci ini sangat penting untuk membuka akun saat lupa password maupun saat memulihkan cadangan .zip.")
    step(3, "Konfirmasi dan Masuk Toko", "Centang kotak pernyataan \"Saya telah mencatat & menyimpan Kunci Darurat dan Pertanyaan Keamanan di tempat yang aman\", lalu ketuk Selesai & Buka Aplikasi Toko ✓.")
    add_single_figure_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m05_onboarding_step3.png",
        "Gambar 2.4  Onboarding Langkah 03: Penerbitan Master Recovery Key (Kunci Darurat)",
        width_cm=4.5,
    )

    h2("2.4. Mengenal Halaman Beranda dan Indikator Status")
    p(
        "Setelah onboarding tuntas, pemilik masuk ke halaman Beranda (Gambar 2.5). Bagian atas "
        "menampilkan sapaan akun aktif, ringkasan Omzet Hari Ini, Jumlah Transaksi, peringatan "
        "Bahan Menipis, serta Status Sync Cloud. Di pojok kanan atas terdapat pill status "
        "berwarna kuning/hijau bertuliskan Lokal (0) atau Antre (X) yang menunjukkan mode "
        "penyimpanan lokal serta jumlah data yang menunggu dikirim ke cloud. Di bawahnya "
        "tersedia pintasan cepat ke menu Kasir, Master Menu, Stok Bahan, Pengeluaran, Laporan "
        "Laba, Manajemen Akun, serta Pengaturan."
    )
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/02_beranda.png",
        "Gambar 2.5  Tampilan Beranda Pemilik setelah Setup Awal Selesai",
        width_cm=4.5,
    )

    # -------------------------------------------------------------------------
    # BAB III
    # -------------------------------------------------------------------------
    h1("BAB III\nOPERASIONAL KASIR HARIAN (POS)")

    h2("3.1. Membuka Shift Kasir")
    p(
        "Sebelum mencatat transaksi penjualan di menu Kasir, kasir atau pemilik perlu membuka "
        "shift terlebih dahulu. Ketuk ikon buka/tutup shift pada bilah atas layar Kasir (atau "
        "ikutilah prompt buka shift saat pertama kali membuka tab Kasir), lalu masukkan nominal "
        "modal awal uang tunai di laci kasir. Sistem mencatat waktu mulai shift dan pelaku kasir "
        "untuk perhitungan rekonsiliasi kas di akhir hari."
    )

    h2("3.2. Mencatat Pesanan, Menahan Pesanan (Hold Order), dan Pembayaran")
    p(
        "Layar Kasir dirancang agar cepat dioperasikan pada saat antrean padat (Gambar 3.1a "
        "dan 3.1b). Seluruh perubahan jumlah pesanan dan stok dicek seketika di penyimpanan lokal."
    )
    step(1, "Pilih Menu Pesanan", "Gunakan kotak pencarian \"Cari nama menu...\" atau pilih tab kategori (misal Makanan, Minuman), lalu ketuk tombol Tambah pada kartu menu. Bila item sudah ada di keranjang, tombol berubah menjadi kontrol - dan + untuk mengubah porsi.")
    step(2, "Tahan Pesanan (Opsional)", "Jika pelanggan belum membayar atau ingin memesan tambahan nanti, ketuk tombol ikon jeda (||) di samping tombol Proses Bayar untuk menahan pesanan (hold order). Keranjang akan kosong kembali agar kasir bisa melayani pelanggan berikutnya; pesanan tertahan dapat dipanggil lagi lewat ikon daftar tahanan di pojok kanan atas.")
    step(3, "Proses Pembayaran", "Ketuk tombol Proses Bayar pada bilah keranjang bawah. Pilih jenis pesanan (Makan di Tempat / Takeaway), pilih metode pembayaran (Tunai atau Non-tunai), dan masukkan nominal uang diterima bila pembayaran tunai. Sistem menghitung kembalian secara otomatis.")
    step(4, "Selesaikan Transaksi", "Ketuk tombol konfirmasi bayar. Data transaksi tersimpan ke LocalDbService dalam waktu kurang dari 5 milidetik dan langsung memotong stok bahan terkait.")
    add_pair_figures_before(
        doc,
        final_sect,
        f"{IMG_DIR}/03_kasir.png",
        "Gambar 3.1a  Layar Kasir Utama dan Filter Kategori",
        f"{MANUAL_IMG_DIR}/m06_pos_cart.png",
        "Gambar 3.1b  Keranjang Pesanan Aktif dengan Tombol Tahan & Proses Bayar",
        each_width_cm=4.4,
    )

    h2("3.3. Struk Transaksi Lokal dan Pembatalan Transaksi (Void)")
    p(
        "Begitu pembayaran disimpan, aplikasi menampilkan jendela struk digital (Gambar 3.2) "
        "berisi nomor invoice (contoh INV-20261215-0001), daftar item, total belanja, nominal "
        "bayar, kembalian, nama kasir, status pesanan, serta waktu transaksi."
    )
    bullet(
        "Pembatalan Transaksi (Void)",
        "Apabila terjadi salah input atau pembeli membatalkan pesanan setelah struk tercetak, "
        "pemilik atau staf dengan izin Void dapat mengetuk Batalkan Transaksi (Void) pada struk "
        "atau riwayat transaksi, mengisi alasan pembatalan, lalu mengonfirmasi. Sistem menandai "
        "transaksi sebagai dibatalkan dan otomatis mengembalikan seluruh stok bahan yang sempat terpotong.",
    )
    bullet(
        "Transaksi Baru",
        "Ketuk tombol + Transaksi Baru untuk menutup struk dan kembali ke layar kasir.",
    )
    add_single_figure_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m07_receipt.png",
        "Gambar 3.2  Tampilan Struk Transaksi Lokal dan Tombol Void",
        width_cm=4.5,
    )

    h2("3.4. Menutup Shift dan Rekonsiliasi Kas")
    p(
        "Pada akhir jam operasional atau pergantian kasir, ketuk ikon shift di bilah atas layar "
        "Kasir lalu pilih Tutup Shift. Hitung jumlah uang tunai fisik yang ada di laci kasir dan "
        "masukkan ke kolom kas akhir. Sistem membandingkan modal awal ditambah total penjualan "
        "tunai terhadap kas fisik sehingga selisih kas (lebih atau kurang) langsung tercatat."
    )

    # -------------------------------------------------------------------------
    # BAB IV
    # -------------------------------------------------------------------------
    h1("BAB IV\nPENGELOLAAN STOK, MENU, DAN LAPORAN KEUANGAN")

    h2("4.1. Memahami Tiga Mode Manajemen Stok")
    p(
        "Setiap item menu pada D'Fresto POS dapat diatur pelacakan stoknya ke dalam salah satu "
        "dari tiga mode pada Tabel 4.1 sesuai kebutuhan bahan baku gerai."
    )
    add_table_before(
        doc,
        final_sect,
        ["Mode Stok", "Cara Kerja", "Contoh Penggunaan di Gerai"],
        [
            [
                "Tanpa Stok (none)",
                "Penjualan menu tidak dibatasi dan tidak memotong data bahan baku mana pun (ditandai simbol ∞).",
                "Es Teh Manis, Air Mineral, atau jasa tambahan tanpa pelacakan bahan harian.",
            ],
            [
                "Stok Sendiri (direct)",
                "Satu item menu terhubung langsung ke satu item bahan baku mandiri; setiap 1 porsi terjual memotong 1 satuan stok.",
                "Nasi Box kemasan siap jual, minuman botol, atau barang retail eceran.",
            ],
            [
                "Grup Stok Bersama (pool)",
                "Beberapa varian menu berbagi satu dompet stok (pool) yang sama, termasuk faktor konversi porsi.",
                "Ayam Geprek, Ayam Bakar, dan Paket Hemat Geprek berbagi satu stok Ayam Potong harian.",
            ],
        ],
        col_widths_cm=[3.4, 5.8, 4.8],
        caption="Tabel 4.1  Perbandingan Tiga Mode Manajemen Stok pada D'Fresto POS",
        font_size=10.0,
    )

    h2("4.2. Mengelola Stok Bahan Baku dan Hitung Sisa (Opname)")
    p(
        "Buka tab Stok (Gambar 4.1) untuk memantau sisa bahan dapur maupun Grup Stok Bersama. "
        "Perhatikan perbedaan dua cara penambahan stok serta cara pencatatan susut harian:"
    )
    step(1, "Tambah Stok — Beli Baru", "Ketuk tombol + Stok pada bahan atau grup stok lalu pilih Beli Baru ketika gerai membeli bahan baru dari pasar/pemasok. Selain menambah jumlah stok, sistem otomatis mencatat nilai pembelian sebagai pengeluaran operasional hari itu.")
    step(2, "Tambah Stok — Ambil Gudang", "Pilih Ambil Gudang apabila stok hanya dipindahkan dari persediaan gudang/kulkas yang sudah dibeli sebelumnya. Jumlah stok jual bertambah tanpa menambah catatan pengeluaran ganda.")
    step(3, "Hitung Sisa (Stock Opname)", "Di akhir hari, ketuk Hitung Sisa lalu masukkan jumlah fisik yang benar-benar tersisa di dapur. Bila ada selisih susut/rusak/basi, sistem langsung menyesuaikan angka stok serta mencatat nilai kerugian susut secara transparan.")
    p(
        "Catatan: Hindari menghapus bahan baku atau grup stok yang masih terhubung ke menu aktif "
        "karena seluruh menu terkait akan otomatis berubah ke mode Tanpa Stok."
    )
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/04_stok_bahan.png",
        "Gambar 4.1  Halaman Pengelolaan Stok Bahan Baku dan Grup Stok Bersama",
        width_cm=4.5,
    )

    h2("4.3. Mengelola Master Menu dan Import Excel/CSV")
    p(
        "Tab Menu (Gambar 4.2) dipakai untuk menambah produk baru, mengubah harga jual, "
        "mengelompokkan kategori, mengganti foto menu (otomatis diperkecil menjadi 512 px agar "
        "penyimpanan tetap hemat), serta mengatur keterkaitan mode stok tiap item."
    )
    bullet(
        "Import Massal Excel / CSV",
        "Jika gerai memiliki puluhan menu, ketuk tombol Import di halaman Master Menu untuk "
        "mengunduh format contoh atau mengimpor berkas .xlsx / .csv. Pilih apakah impor bersifat "
        "menambah menu baru atau memperbarui daftar menu yang sudah ada.",
    )
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/05_master_menu.png",
        "Gambar 4.2  Halaman Master Menu untuk Mengatur Harga, Foto, dan Mode Stok",
        width_cm=4.5,
    )

    h2("4.4. Memantau Laporan Omzet, Pengeluaran, dan Laba Bersih")
    p(
        "Tab Laporan (Gambar 4.3) menyajikan ringkasan kinerja keuangan gerai tanpa perlu "
        "menghitung manual memakai kalkulator di akhir shift."
    )
    step(1, "Filter Rentang Tanggal", "Pilih periode Hari Ini, 7 Hari, 30 Hari, atau tentukan tanggal awal hingga akhir secara kustom.")
    step(2, "Catat Biaya Operasional", "Tambahkan pengeluaran harian seperti Gas LPG, listrik, sewa, kemasan, atau gaji staf agar hitungan laba bersih akurat.")
    step(3, "Pantau Grafik & Riwayat", "Tinjau total omzet kotor, total pengeluaran, laba bersih, metode pembayaran terlaris, serta daftar riwayat transaksi (termasuk status transaksi yang di-void).")
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/06_laporan.png",
        "Gambar 4.3  Halaman Laporan Keuangan, Grafik Omzet, dan Riwayat Transaksi",
        width_cm=4.5,
    )

    # -------------------------------------------------------------------------
    # BAB V
    # -------------------------------------------------------------------------
    h1("BAB V\nMANAJEMEN STAF, KEAMANAN, DAN PENGATURAN LANJUTAN")

    h2("5.1. Menambah Akun Staf, PIN Kasir 6-Digit, dan Undangan QR")
    p(
        "Pemilik dapat membatasi hak akses tiap karyawan melalui menu Manajemen Pengguna "
        "(dapat diakses dari pintasan cepat Beranda) dan mengaktifkan login cepat berbasis PIN "
        "6-digit untuk kasir (Gambar 5.1a dan 5.1b)."
    )
    step(1, "Buat Akun Baru", "Pada halaman Manajemen Pengguna, ketuk tombol tambah akun, lalu isi Nama Lengkap, Username, Password, serta PIN 6-digit (opsional untuk login cepat kasir).")
    step(2, "Atur Preset Role & 8 Hak Akses Modular", "Pilih preset role (KASIR, ADMIN, SUPERVISOR, GUDANG, atau nama role khusus), lalu centang delapan izin modular (AppPermission) sesuai kebutuhan: akses Kasir (POS), Menu, Stok, Operasional, Laporan, Kelola Akun, Sinkronisasi Cloud, dan izin Void. Akun yang hanya diberi izin Kasir akan langsung masuk ke mode layar kasir penuh saat login.")
    step(3, "Undang Perangkat Kasir via QR", "Untuk memasang akun staf pada HP kasir kedua, buat tautan/kode QR undangan (dfresto://invite?...) dari halaman Pengguna, lalu pindai atau tempel kodenya pada layar Login di perangkat kasir tersebut.")
    add_pair_figures_before(
        doc,
        final_sect,
        f"{IMG_DIR}/07_pengguna.png",
        "Gambar 5.1a  Halaman Manajemen Pengguna dan Hak Akses Staf",
        f"{MANUAL_IMG_DIR}/m11_cashier_pin.png",
        "Gambar 5.1b  Layar Login Cepat PIN 6-Digit untuk Kasir",
        each_width_cm=4.4,
    )

    h2("5.2. Pengaturan Bahasa (Indonesia/Inggris) dan Mode Gelap (Dark Slate)")
    p(
        "Tab Pengaturan (Gambar 5.2) menyediakan kendali penuh preferensi perangkat, termasuk "
        "pergantian bahasa antarmuka (Bahasa Indonesia atau English lengkap dengan format mata "
        "uang dan tanggal) serta tema tampilan (Mode Terang atau Mode Gelap Dark Slate v1.4.2) "
        "yang langsung diterapkan tanpa perlu restart aplikasi (Gambar 5.3a dan 5.3b)."
    )
    add_single_figure_before(
        doc,
        final_sect,
        f"{IMG_DIR}/08_pengaturan.png",
        "Gambar 5.2  Halaman Pengaturan Aplikasi, Bahasa, Tema, dan Utilitas Data",
        width_cm=4.5,
    )
    add_pair_figures_before(
        doc,
        final_sect,
        f"{IMG_DIR}/09_mode_gelap_inggris.png",
        "Gambar 5.3a  Tampilan Beranda Mode Gelap Penuh (Dark Slate) & Bahasa Inggris",
        f"{IMG_DIR}/10_kasir_gelap.png",
        "Gambar 5.3b  Tampilan Layar Kasir dalam Mode Gelap Penuh v1.4.2",
        each_width_cm=4.4,
    )

    h2("5.3. Backup dan Restore Arsip .zip Terenkripsi serta Migrasi Perangkat")
    p(
        "Untuk mencegah kehilangan data bila perangkat rusak atau hendak berganti HP kasir, "
        "jalankan pencadangan berkala melalui menu Cadangkan Data (Backup) pada Pengaturan "
        "(Gambar 5.4)."
    )
    step(1, "Buat File Backup (.zip)", "Ketuk tombol Simpan File Backup (.zip) untuk memilih folder tujuan sendiri, atau ketuk Simpan Langsung ke Folder Download. Berkas cadangan mengemas seluruh akun, menu, stok, riwayat transaksi, catatan biaya, serta device cookie secara utuh.")
    step(2, "Pulihkan Data (Restore) di HP Baru", "Pada layar Login maupun menu Pengaturan perangkat baru, buka fitur Pulihkan Data / Restore, pilih berkas .zip cadangan (atau tempel data JSON), lalu masukkan Kunci Darurat 20-digit bila file terenkripsi.")
    add_single_figure_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m08_backup_restore.png",
        "Gambar 5.4  Layar Cadangkan Data (Backup) ke Arsip .zip Terenkripsi",
        width_cm=4.5,
    )

    h2("5.4. Menghubungkan Sinkronisasi Cloud Firebase (Opsional)")
    p(
        "Secara bawaan aplikasi beroperasi dalam Mode Database Lokal (Offline). Apabila pemilik "
        "ingin memantau transaksi lintas perangkat atau menyimpan salinan cadangan di cloud, "
        "ketuk pill Lokal (0) di pojok kanan atas atau buka Database & Endpoint Firebase pada "
        "Pengaturan (Gambar 5.5)."
    )
    step(1, "Tempel Konfigurasi Firebase", "Salin blok const firebaseConfig = { apiKey: \"...\", projectId: \"...\" } dari Firebase Console → Project Settings → Web App, lalu tempel ke kolom yang tersedia (Project ID dan API Key akan terdeteksi otomatis) atau isi Project ID secara manual.")
    step(2, "Aktifkan Switch Sinkronisasi", "Nyalakan switch Aktifkan Sinkronisasi Online (Firebase). Secara bawaan sistem menjalankan auto-push setiap 20 detik serta setiap selesai transaksi kasir.")
    step(3, "Uji Koneksi dan Periksa Firestore Rules", "Ketuk Tes & Sync untuk memverifikasi sambungan. Pastikan pada Firebase Console → Firestore Database → Rules izin baca/tulis telah dibuka dan di-Publish agar pengiriman data tidak gagal dengan pesan permission-denied.")
    add_single_figure_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m09_firebase_sync.png",
        "Gambar 5.5  Layar Konfigurasi Database Lokal & Endpoint Firebase Cloud",
        width_cm=4.5,
    )

    h2("5.5. Pemulihan Akses Jika Lupa Password Akun Owner")
    p(
        "Jika pemilik lupa password masuk pada perangkat yang sudah melewati tahap onboarding, "
        "ketuk tautan Bantuan Akses / Lupa Password di layar Login untuk membuka layar Bantuan "
        "Akses Akun Owner (Gambar 5.6)."
    )
    step(1, "Pilih Metode Verifikasi", "Pilih tab Kunci Darurat untuk memasukkan kode 20-digit (DFR-XXXX-XXXX-XXXX-XXXX), atau pilih tab 2 Pertanyaan untuk menjawab dua pertanyaan keamanan yang dibuat saat onboarding.")
    step(2, "Verifikasi dan Buat Password Baru", "Ketuk Verifikasi Akses, lalu masukkan password baru minimal 8 karakter beserta konfirmasinya agar akun pemilik kembali aktif tanpa menghapus data penjualan.")
    add_single_figure_before(
        doc,
        final_sect,
        f"{MANUAL_IMG_DIR}/m10_forgot_credentials.png",
        "Gambar 5.6  Layar Pemulihan Akun Owner Memakai Kunci Darurat atau 2 Pertanyaan",
        width_cm=4.5,
    )

    # -------------------------------------------------------------------------
    # BAB VI
    # -------------------------------------------------------------------------
    h1("BAB VI\nPENANGANAN MASALAH (TROUBLESHOOTING) DAN FAQ")

    h2("6.1. Daftar Kendala Umum dan Cara Mengatasinya")
    p(
        "Tabel 6.1 merangkum pertanyaan dan kendala yang paling sering ditemui saat pemasangan "
        "awal maupun operasional harian di gerai beserta langkah penanganannya."
    )
    add_table_before(
        doc,
        final_sect,
        ["Gejala / Pertanyaan", "Penyebab Umum", "Langkah Penyelesaian"],
        [
            [
                "APK gagal dipasang (\"Aplikasi tidak terpasang\")",
                "Memasang versi 64-bit pada HP Android 32-bit lama, atau ada aplikasi versi debug lama dengan tanda tangan berbeda.",
                "Unduh dan pasang dfresto-32bit.apk dari https://dfresto-pos.vercel.app; jika sebelumnya terpasang versi debug, hapus instalan lama (backup .zip dulu bila ada data).",
            ],
            [
                "Login owner/owner ditolak pada perangkat yang sudah dipakai",
                "Akun bawaan owner/owner sudah diganti saat onboarding pertama kali.",
                "Masuk dengan username & password baru pemilik, atau gunakan menu Lupa Password dengan Kunci Darurat / 2 Pertanyaan keamanan.",
            ],
            [
                "Menu Tambah Akun & fitur toko tidak bisa dibuka setelah login awal",
                "Tahap onboarding 3 langkah wajib belum diselesaikan sampai Langkah 03.",
                "Selesaikan penggantian kredensial, isi 2 pertanyaan keamanan, terbitkan Kunci Darurat, dan centang konfirmasi penyimpanan.",
            ],
            [
                "Akun terkunci sementara setelah beberapa kali salah password",
                "Proteksi anti brute-force mengunci login otomatis setelah ≥5 kali percobaan gagal berturut-turut.",
                "Tunggu hingga durasi lockout berakhir, atau gunakan pemulihan Kunci Darurat bila lupa password.",
            ],
            [
                "Angka pada pill Antre (X) terus bertambah",
                "Perangkat sedang offline atau sinkronisasi cloud aktif tanpa koneksi internet stabil.",
                "Tidak perlu panik—data tetap aman tersimpan di memori lokal HP. Sambungkan Wi-Fi/kuota lalu ketuk pill status untuk sinkronisasi manual.",
            ],
            [
                "Sync Firebase gagal dengan error permission-denied",
                "Firestore Rules pada Firebase Console masih menutup akses tulis.",
                "Buka Firebase Console → Firestore Database → Rules, ubah aturan agar mengizinkan baca/tulis, lalu klik Publish.",
            ],
            [
                "Stok ayam goreng tidak berkurang saat Ayam Geprek terjual",
                "Menu belum dihubungkan ke StockItem atau Grup Stok Bersama (masih mode Tanpa Stok).",
                "Buka tab Menu → edit item terkait → ubah Mode Stok ke Grup Stok Bersama lalu pilih grup stok Ayam Potong.",
            ],
            [
                "Ingin memindahkan seluruh data ke HP kasir baru",
                "Data utama berada di penyimpanan lokal perangkat lama.",
                "Ekspor file .zip dari menu Cadangkan Data (Backup) di HP lama, kirim ke HP baru, lalu impor via menu Pulihkan Data.",
            ],
        ],
        col_widths_cm=[4.2, 4.4, 5.4],
        caption="Tabel 6.1  Panduan Troubleshooting dan FAQ Operasional D'Fresto POS",
        font_size=9.5,
    )

    doc.save(OUT_DOCX)

    # Set <w:updateFields w:val="true"/> in word/settings.xml
    tmp_zip = OUT_DOCX + ".tmp"
    with zipfile.ZipFile(OUT_DOCX, "r") as zin, zipfile.ZipFile(tmp_zip, "w", zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            data = zin.read(item.filename)
            if item.filename == "word/settings.xml":
                root = etree.fromstring(data)
                if root.find(qn("w:updateFields")) is None:
                    uf = etree.Element(qn("w:updateFields"))
                    uf.set(qn("w:val"), "true")
                    root.insert(0, uf)
                data = etree.tostring(root, xml_declaration=True, encoding="UTF-8", standalone="yes")
            zout.writestr(item, data)
    os.replace(tmp_zip, OUT_DOCX)
    print("Saved raw DOCX:", OUT_DOCX)


def finalize_with_uno():
    import uno
    from com.sun.star.beans import PropertyValue
    from com.sun.star.awt.FontSlant import NONE as SLANT_NONE

    port = 2007
    proc = subprocess.Popen(
        [
            "libreoffice",
            "--headless",
            "--norestore",
            "--nofirststartwizard",
            f"--accept=socket,host=127.0.0.1,port={port};urp;StarOffice.ServiceManager",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        local_ctx = uno.getComponentContext()
        res = local_ctx.ServiceManager.createInstanceWithContext(
            "com.sun.star.bridge.UnoUrlResolver", local_ctx
        )
        ctx = None
        for _ in range(40):
            try:
                ctx = res.resolve(
                    f"uno:socket,host=127.0.0.1,port={port};urp;StarOffice.ComponentContext"
                )
                break
            except Exception:
                time.sleep(0.25)
        if ctx is None:
            raise RuntimeError("Could not connect to LibreOffice UNO")

        desktop = ctx.ServiceManager.createInstanceWithContext(
            "com.sun.star.frame.Desktop", ctx
        )
        doc = desktop.loadComponentFromURL(
            uno.systemPathToFileUrl(OUT_DOCX), "_blank", 0, ()
        )

        pstyles = doc.StyleFamilies.getByName("ParagraphStyles")
        for sname in ("Contents 1", "Contents 2", "Contents 3", "Contents Heading", "Index", "User Index 1"):
            if pstyles.hasByName(sname):
                st = pstyles.getByName(sname)
                st.CharFontName = "Times New Roman"
                st.CharHeight = 12.0
                st.CharWeight = 100.0

        txt = doc.Text
        enum = txt.createEnumeration()
        targets = []
        while enum.hasMoreElements():
            el = enum.nextElement()
            if el.supportsService("com.sun.star.text.Paragraph"):
                s = el.getString().strip()
                if s in ("__AUTO_TOC_ISI__", "__AUTO_TOC_GAMBAR__", "__AUTO_TOC_TABEL__"):
                    targets.append((s, el))

        for marker, para in targets:
            cur = txt.createTextCursorByRange(para)
            cur.setString("")
            idx = doc.createInstance("com.sun.star.text.ContentIndex")
            idx.Title = ""
            idx.IsProtected = False
            idx.CreateFromMarks = False
            if marker == "__AUTO_TOC_ISI__":
                idx.CreateFromOutline = True
                idx.Level = 2
            elif marker == "__AUTO_TOC_GAMBAR__":
                idx.CreateFromOutline = False
                idx.CreateFromLevelParagraphStyles = True
                idx.Level = 1
                idx.LevelParagraphStyles.replaceByIndex(
                    0, uno.Any("[]string", ("Keterangan Gambar",))
                )
            elif marker == "__AUTO_TOC_TABEL__":
                idx.CreateFromOutline = False
                idx.CreateFromLevelParagraphStyles = True
                idx.Level = 1
                idx.LevelParagraphStyles.replaceByIndex(
                    0, uno.Any("[]string", ("Keterangan Tabel",))
                )
            txt.insertTextContent(cur, idx, True)
            idx.update()

        doc.reformat()
        idxs = doc.getDocumentIndexes()
        for _ in range(2):
            for i in range(idxs.getCount()):
                idxs.getByIndex(i).update()
            doc.reformat()

        for i in range(idxs.getCount()):
            idx = idxs.getByIndex(i)
            anchor = idx.getAnchor()
            cur = anchor.getText().createTextCursorByRange(anchor)
            cur.CharFontName = "Times New Roman"
            cur.CharHeight = 12.0
            cur.CharWeight = 100.0
            cur.CharPosture = SLANT_NONE

        print("Updated DocumentIndexes count:", idxs.getCount())
        doc.store()
        doc.storeToURL(
            uno.systemPathToFileUrl(OUT_PDF),
            (PropertyValue(Name="FilterName", Value="writer_pdf_Export"),),
        )
        doc.close(True)
    finally:
        proc.terminate()
        proc.wait(timeout=5)

    os.makedirs(DOCS_DIR, exist_ok=True)
    shutil.copyfile(OUT_DOCX, os.path.join(DOCS_DIR, "Manual_Book_DFresto_POS.docx"))
    shutil.copyfile(OUT_PDF, os.path.join(DOCS_DIR, "Manual_Book_DFresto_POS.pdf"))
    print("Copied Manual Book DOCX & PDF to", DOCS_DIR)


def main():
    build_manual_docx()
    finalize_with_uno()


if __name__ == "__main__":
    main()
