#!/usr/bin/env python3
"""Generate 5 classic monochrome, clean-canvas diagrams (SVG -> PNG via rsvg-convert)
for the D'Fresto POS MPPL Final Report (no embedded titles, subtitles, or legends).
"""

import math
import os
import subprocess
import xml.etree.ElementTree as ET

ROOT = "/home/alstear/Projek/dfresto_mobile"
OUT_DIR = f"{ROOT}/docs/diagrams"
os.makedirs(OUT_DIR, exist_ok=True)

FONT = "Liberation Sans, Arial, DejaVu Sans, sans-serif"
MONO = "DejaVu Sans Mono, monospace"


def svg_root(w, h):
    root = ET.Element(
        "svg",
        xmlns="http://www.w3.org/2000/svg",
        width=str(w),
        height=str(h),
        viewBox=f"0 0 {w} {h}",
    )
    defs = ET.SubElement(root, "defs")

    # Classic solid black arrowhead
    m = ET.SubElement(
        defs, "marker", id="arrow-black", markerWidth="9", markerHeight="9",
        refX="7", refY="3.5", orient="auto", markerUnits="strokeWidth"
    )
    ET.SubElement(m, "path", d="M0,0 L0,7 L8,3.5 z", fill="#000000")

    # Classic open arrowhead for <<include>> / <<extend>> / UML dependency
    m_open = ET.SubElement(
        defs, "marker", id="arrow-open", markerWidth="10", markerHeight="10",
        refX="8", refY="4", orient="auto"
    )
    ET.SubElement(
        m_open, "path", d="M0,1 L8,4 L0,7", fill="none",
        stroke="#000000", **{"stroke-width": "1.5"}
    )

    ET.SubElement(root, "rect", x="0", y="0", width=str(w), height=str(h), fill="#FFFFFF")
    return root


def add_text(parent, x, y, text, size=11, weight="normal", color="#000000",
             anchor="start", style="normal", family=FONT, underline=False):
    attrs = {
        "font-size": str(size),
        "font-weight": weight,
        "font-style": style,
        "fill": color,
        "text-anchor": anchor,
        "font-family": family,
    }
    if underline:
        attrs["text-decoration"] = "underline"
    el = ET.SubElement(parent, "text", x=str(x), y=str(y), **attrs)
    el.text = text
    return el


def save_svg_png(root, name, png_width=2100):
    svg_path = os.path.join(OUT_DIR, f"{name}.svg")
    png_path = os.path.join(OUT_DIR, f"{name}.png")
    ET.ElementTree(root).write(svg_path, xml_declaration=True, encoding="utf-8")
    subprocess.run(
        ["rsvg-convert", "-w", str(png_width), svg_path, "-o", png_path],
        check=True,
    )
    print(f"Generated {png_path}")


# ============================================================================
# 1. GANTT CHART — MICROSOFT PROJECT CLASSIC STYLE (No Title/Legend inside)
# ============================================================================
def build_gantt():
    import datetime

    # Exact 54 Mon-Fri working days: 01 Okt 2026 - 15 Des 2026
    wdays = []
    cur = datetime.date(2026, 10, 1)
    while cur <= datetime.date(2026, 12, 15):
        if cur.weekday() < 5:
            wdays.append(cur)
        cur += datetime.timedelta(days=1)

    def fmt_d(day_idx):
        return wdays[day_idx].strftime("%d/%m/%y")

    def fmt_short(day_idx):
        return wdays[day_idx].strftime("%d/%m")

    W = 1480
    rows = [
        # (id, wbs, label, days, d0, d1, is_phase, ms_date)
        (1,  "1",   "Fase 1: Inisiasi & Konseptual",                 11, 0,  11, True,  None),
        (2,  "1.1", "Penyusunan Project Charter & Pengesahan",        3, 0,  3,  False, None),
        (3,  "1.2", "Observasi & Wawancara Gerai D'Fresto Pekojan",   3, 3,  6,  False, None),
        (4,  "1.3", "Studi Literatur POS Offline & Keamanan Lokal",   2, 6,  8,  False, None),
        (5,  "1.4", "Analisis Kebutuhan Fungsional (F-01..F-10)",     3, 8,  11, False, "MS-01"),
        (6,  "2",   "Fase 2: Desain & Arsitektur Sistem",             7, 11, 18, True,  None),
        (7,  "2.1", "Desain Wireframe UI/UX Flutter POS",             2, 11, 13, False, None),
        (8,  "2.2", "Perancangan Skema 15 Entitas LocalDbService",    2, 13, 15, False, None),
        (9,  "2.3", "Desain Keamanan ChaCha20 & 3-Mode Stok",         2, 15, 17, False, None),
        (10, "2.4", "Desain Kontrak Sync Firebase & Backup ZIP",      1, 17, 18, False, "MS-02"),
        (11, "3",   "Fase 3: Implementasi Inti (Coding)",            15, 18, 33, True,  None),
        (12, "3.1", "Koding LocalDbService (Gzip+ChaCha20) & Auth",   4, 18, 22, False, None),
        (13, "3.2", "Koding Engine 3-Mode Stok & Import Excel/CSV",   3, 22, 25, False, None),
        (14, "3.3", "Frontend Flutter POS, Shift, Void & Laporan",    5, 25, 30, False, None),
        (15, "3.4", "Modul Backup ZIP, QR Migrasi, Firebase & ID/EN", 3, 30, 33, False, "MS-03"),
        (16, "4",   "Fase 4: Pengujian & Evaluasi",                  13, 33, 46, True,  None),
        (17, "4.1", "Penyusunan 161 Test Case White-Box & Black-Box", 2, 33, 35, False, None),
        (18, "4.2", "Pengujian UAT Lapangan Bersama Mitra Pekojan",   4, 35, 39, False, None),
        (19, "4.3", "Uji Keamanan, Offline Resiliency & Performa",    4, 39, 43, False, None),
        (20, "4.4", "Bug Fixing, Split-ABI Build & Optimasi UI",      3, 43, 46, False, "MS-04"),
        (21, "5",   "Fase 5: Deployment & Laporan Akhir",             8, 46, 54, True,  None),
        (22, "5.1", "Penyusunan Laporan Implementasi Proyek MPPL",    3, 46, 49, False, None),
        (23, "5.2", "Instalasi APK Release pada Perangkat Gerai",     2, 49, 51, False, "MS-05"),
        (24, "5.3", "Pelatihan Kasir & Panduan Operasional Mitra",    2, 51, 53, False, None),
        (25, "5.4", "Serah Terima Resmi Proyek / Handover",           1, 53, 54, False, "MS-06"),
    ]

    ROW_H = 24
    HDR_Y = 12
    HDR_H = 44
    TOP = HDR_Y + HDR_H
    H = TOP + len(rows) * ROW_H + 14
    root = svg_root(W, H)

    # MS Project split-pane columns:
    # ID (32) | Task Name (324) | Duration (66) | Start (74) | Finish (74) || Gantt Chart
    C_ID_X = 12
    C_NAME_X = 44
    C_DUR_X = 368
    C_START_X = 434
    C_FIN_X = 508
    X_CHART = 584
    RIGHT_PAD = 56
    CHART_W = W - X_CHART - RIGHT_PAD
    TOTAL_DAYS = 54.0

    def day_x(d):
        return X_CHART + (d / TOTAL_DAYS) * CHART_W

    TBL_RIGHT = day_x(54)

    # Arrowhead marker in classic MS Project blue/dark for dependency lines
    defs = root.find("defs")
    m_dep = ET.SubElement(
        defs, "marker", id="arrow-dep", markerWidth="6", markerHeight="6",
        refX="5", refY="3", orient="auto", markerUnits="strokeWidth"
    )
    ET.SubElement(m_dep, "path", d="M0,0 L0,6 L6,3 z", fill="#3B5998")

    # Left sheet header (MS Project classic light slate-gray header)
    ET.SubElement(
        root, "rect", x=str(C_ID_X), y=str(HDR_Y), width=str(X_CHART - C_ID_X), height=str(HDR_H),
        fill="#F3F4F6", stroke="#9CA3AF", **{"stroke-width": "1"}
    )
    for lx, lbl, anc in [
        (C_ID_X + 16, "ID", "middle"),
        (C_NAME_X + 8, "Task Name", "start"),
        (C_DUR_X + 33, "Duration", "middle"),
        (C_START_X + 37, "Start", "middle"),
        (C_FIN_X + 37, "Finish", "middle"),
    ]:
        add_text(root, lx, HDR_Y + 27, lbl, size=10, weight="bold", color="#111827", anchor=anc)

    # Right Gantt timescale (2-tier: Months on top, Weeks below)
    months = [
        ("Oktober 2026", 0, 22),
        ("November 2026", 22, 43),
        ("Desember 2026", 43, 54),
    ]
    for mlabel, d0, d1 in months:
        x0, x1 = day_x(d0), day_x(d1)
        ET.SubElement(
            root, "rect", x=f"{x0:.1f}", y=str(HDR_Y), width=f"{x1 - x0:.1f}", height="22",
            fill="#F3F4F6", stroke="#9CA3AF", **{"stroke-width": "1"}
        )
        add_text(root, (x0 + x1) / 2, HDR_Y + 15, mlabel, size=10, weight="bold", color="#111827", anchor="middle")

    weeks = [(i * 5, min((i + 1) * 5, 54), wdays[i * 5].strftime("%d/%m")) for i in range(11)]
    for d0, d1, wlbl in weeks:
        x0, x1 = day_x(d0), day_x(d1)
        ET.SubElement(
            root, "rect", x=f"{x0:.1f}", y=str(HDR_Y + 22), width=f"{x1 - x0:.1f}", height="22",
            fill="#F9FAFB", stroke="#9CA3AF", **{"stroke-width": "1"}
        )
        add_text(root, (x0 + x1) / 2, HDR_Y + 37, wlbl, size=9, color="#374151", anchor="middle")
        # Faint vertical week gridlines inside Gantt area
        ET.SubElement(
            root, "line", x1=f"{x0:.1f}", y1=str(TOP), x2=f"{x0:.1f}", y2=str(TOP + len(rows) * ROW_H),
            stroke="#E5E7EB", **{"stroke-width": "0.8"}
        )

    # Rows
    for i, (tid, wbs, label, dur, d0, d1, is_phase, ms) in enumerate(rows):
        y = TOP + i * ROW_H
        bg = "#F8FAFC" if is_phase else "#FFFFFF"
        # Left sheet row bg
        ET.SubElement(
            root, "rect", x=str(C_ID_X), y=str(y), width=str(X_CHART - C_ID_X), height=str(ROW_H),
            fill=bg
        )
        # Horizontal gridline across sheet + gantt
        ET.SubElement(
            root, "line", x1=str(C_ID_X), y1=str(y + ROW_H), x2=f"{TBL_RIGHT:.1f}", y2=str(y + ROW_H),
            stroke="#E5E7EB", **{"stroke-width": "0.8"}
        )

        # Sheet text
        add_text(root, C_ID_X + 16, y + 16, str(tid), size=9.5, color="#4B5563", anchor="middle")
        name_x = C_NAME_X + (8 if is_phase else 20)
        add_text(root, name_x, y + 16, label, size=9.8, weight="bold" if is_phase else "normal", color="#111827")
        add_text(root, C_DUR_X + 33, y + 16, f"{dur} hari", size=9.5,
                 weight="bold" if is_phase else "normal", color="#1F2937", anchor="middle")
        add_text(root, C_START_X + 37, y + 16, fmt_d(d0), size=9, color="#374151", anchor="middle")
        add_text(root, C_FIN_X + 37, y + 16, fmt_d(d1 - 1), size=9, color="#374151", anchor="middle")

        # Gantt bars
        bx0, bx1 = day_x(d0), day_x(d1)
        bw = max(bx1 - bx0, 7)
        if is_phase:
            # Classic MS Project Summary Task Bracket: thin top bar + downward triangles at ends
            bar_y = y + 7
            bar_h = 5
            ET.SubElement(root, "rect", x=f"{bx0:.1f}", y=str(bar_y), width=f"{bw:.1f}", height=str(bar_h), fill="#111827")
            # Left triangle
            ET.SubElement(root, "polygon", points=f"{bx0:.1f},{bar_y + bar_h} {bx0 + 6:.1f},{bar_y + bar_h} {bx0:.1f},{bar_y + bar_h + 6}", fill="#111827")
            # Right triangle
            ET.SubElement(root, "polygon", points=f"{bx1:.1f},{bar_y + bar_h} {bx1 - 6:.1f},{bar_y + bar_h} {bx1:.1f},{bar_y + bar_h + 6}", fill="#111827")
        else:
            # Classic MS Project blue task bar
            ET.SubElement(
                root, "rect", x=f"{bx0:.1f}", y=str(y + 6), width=f"{bw:.1f}", height="12",
                fill="#5B9BD5", stroke="#2F5597", **{"stroke-width": "0.9"}
            )

        if ms:
            mx = bx1
            my = y + ROW_H / 2
            pts = f"{mx},{my - 5} {mx + 5},{my} {mx},{my + 5} {mx - 5},{my}"
            ET.SubElement(root, "polygon", points=pts, fill="#111827", stroke="#111827", **{"stroke-width": "1"})
            add_text(root, mx + 8, y + 15.5, fmt_short(d1 - 1), size=8.5, weight="bold", color="#111827", anchor="start")

    # Classic MS Project Finish-to-Start (FS) dependency arrows between sequential tasks
    for idx in range(len(rows) - 1):
        tid, wbs, _, _, d0, d1, is_phase, _ = rows[idx]
        if is_phase:
            continue
        # Find next non-phase task
        next_idx = idx + 1
        while next_idx < len(rows) and rows[next_idx][6]:
            next_idx += 1
        if next_idx >= len(rows):
            continue
        nd0 = rows[next_idx][4]
        if nd0 == d1:
            x_end = day_x(d1)
            y_start = TOP + idx * ROW_H + 12
            x_next = day_x(nd0) + 5
            y_next_top = TOP + next_idx * ROW_H + 5
            ET.SubElement(
                root, "polyline",
                points=f"{x_end:.1f},{y_start:.1f} {x_next:.1f},{y_start:.1f} {x_next:.1f},{y_next_top:.1f}",
                fill="none", stroke="#3B5998",
                **{"stroke-width": "1.0", "marker-end": "url(#arrow-dep)"}
            )

    # Column separators on left sheet
    for vx in [C_NAME_X, C_DUR_X, C_START_X, C_FIN_X]:
        ET.SubElement(
            root, "line", x1=str(vx), y1=str(HDR_Y), x2=str(vx), y2=str(TOP + len(rows) * ROW_H),
            stroke="#D1D5DB", **{"stroke-width": "0.9"}
        )

    # Thick split-pane divider between sheet and Gantt timeline
    ET.SubElement(
        root, "line", x1=str(X_CHART), y1=str(HDR_Y), x2=str(X_CHART), y2=str(TOP + len(rows) * ROW_H),
        stroke="#6B7280", **{"stroke-width": "1.8"}
    )

    # Outer table border
    ET.SubElement(
        root, "rect", x=str(C_ID_X), y=str(HDR_Y), width=f"{TBL_RIGHT - C_ID_X:.1f}",
        height=str(HDR_H + len(rows) * ROW_H),
        fill="none", stroke="#9CA3AF", **{"stroke-width": "1.2"}
    )

    save_svg_png(root, "gantt_chart", png_width=2200)


# ============================================================================
# 2. USE CASE DIAGRAM (Classic Monochrome, No Title/Legend inside image)
# ============================================================================
def draw_actor(root, cx, cy, name, sub=""):
    ET.SubElement(root, "circle", cx=str(cx), cy=str(cy - 26), r="11",
                  fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.8"})
    ET.SubElement(root, "line", x1=str(cx), y1=str(cy - 15), x2=str(cx), y2=str(cy + 14),
                  stroke="#000000", **{"stroke-width": "1.8"})
    ET.SubElement(root, "line", x1=str(cx - 16), y1=str(cy - 4), x2=str(cx + 16), y2=str(cy - 4),
                  stroke="#000000", **{"stroke-width": "1.8"})
    ET.SubElement(root, "line", x1=str(cx), y1=str(cy + 14), x2=str(cx - 13), y2=str(cy + 34),
                  stroke="#000000", **{"stroke-width": "1.8"})
    ET.SubElement(root, "line", x1=str(cx), y1=str(cy + 14), x2=str(cx + 13), y2=str(cy + 34),
                  stroke="#000000", **{"stroke-width": "1.8"})
    add_text(root, cx, cy + 50, name, size=11, weight="bold", color="#000000", anchor="middle")
    if sub:
        add_text(root, cx, cy + 64, sub, size=9.5, color="#333333", anchor="middle")


def build_use_case():
    W, H = 1240, 760
    root = svg_root(W, H)

    bx, by, bw, bh = 230, 18, 760, 722
    ET.SubElement(root, "rect", x=str(bx), y=str(by), width=str(bw), height=str(bh),
                  fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.8"})
    add_text(root, bx + bw / 2, by + 24,
             "«System» Aplikasi Android D'Fresto POS (Offline-First)",
             size=12.5, weight="bold", color="#000000", anchor="middle")

    actors = {
        "kasir": (105, 120, "Kasir", "(Izin: pos)"),
        "gudang": (105, 290, "Staf Gudang", "(Izin: stok)"),
        "manajer": (105, 460, "Manajer / Admin", "(Izin Operasional)"),
        "owner": (105, 640, "Owner", "(Akses Penuh)"),
        "firebase": (1120, 450, "Firebase Cloud", "(Opsional Sync)"),
    }
    for _, (ax, ay, nm, sb) in actors.items():
        draw_actor(root, ax, ay, nm, sb)

    ucs = {
        "UC01": (440, 82, 148, 28, "UC-01: Login PIN 6-Digit / Password", ""),
        "UC02": (780, 82, 158, 28, "UC-02: Onboarding & Kunci Darurat", "(20-Digit + 2 Pertanyaan)"),
        "UC03": (440, 162, 148, 28, "UC-03: Kelola Katalog & Master Menu", "(Foto 512px + Mode Stok)"),
        "UC04": (440, 242, 148, 28, "UC-04: Stok Bahan & Grup Pool", "(Mutasi, Rekonsiliasi Susut)"),
        "UC05": (440, 326, 148, 30, "UC-05: Transaksi Kasir (POS) & Shift", "(Tunai/QRIS/Transfer/Hold)"),
        "UC06": (780, 242, 158, 28, "UC-06: Potong Stok & Simpan Lokal", "(JSON + Gzip + ChaCha20)"),
        "UC07": (780, 330, 158, 28, "UC-07: Void Transaksi & Koreksi", "(Kembalikan Stok Otomatis)"),
        "UC08": (440, 418, 148, 28, "UC-08: Biaya Operasional & Laporan", "(Omzet, Laba Bersih, KPI)"),
        "UC09": (440, 498, 148, 28, "UC-09: Import Excel / CSV Menu & Stok", "(Pure Dart XLSX Parser)"),
        "UC10": (780, 450, 158, 28, "UC-10: Antrean Sync Firebase Cloud", "(Firestore / RTDB Opsional)"),
        "UC11": (440, 580, 148, 28, "UC-11: Manajemen Akun & 8 Izin", "(Undangan QR Staf & Audit Log)"),
        "UC12": (780, 580, 158, 28, "UC-12: Backup ZIP, Migrasi QR & Tema", "(Restore Terenkripsi, ID/EN)"),
    }

    def oval_edge(uc_key, target_x, target_y):
        cx, cy, rx, ry, _, _ = ucs[uc_key]
        dx, dy = target_x - cx, target_y - cy
        ang = math.atan2(dy, dx)
        return cx + rx * math.cos(ang), cy + ry * math.sin(ang)

    assocs = [
        ("kasir", "UC01"), ("kasir", "UC05"),
        ("gudang", "UC01"), ("gudang", "UC04"),
        ("manajer", "UC01"), ("manajer", "UC03"), ("manajer", "UC04"),
        ("manajer", "UC05"), ("manajer", "UC08"), ("manajer", "UC09"),
        ("owner", "UC01"), ("owner", "UC03"), ("owner", "UC04"),
        ("owner", "UC08"), ("owner", "UC09"), ("owner", "UC11"),
    ]
    for ak, uk in assocs:
        ax, ay, _, _ = actors[ak]
        sx = ax + 22 if ax < 500 else ax - 22
        cx, cy, rx, _, _, _ = ucs[uk]
        tx, ty = (cx - rx, cy) if sx < cx else (cx + rx, cy)
        ET.SubElement(root, "line", x1=f"{sx:.1f}", y1=f"{ay:.1f}", x2=f"{tx:.1f}", y2=f"{ty:.1f}",
                      stroke="#000000", **{"stroke-width": "1.2"})

    ox, oy = actors["owner"][0] + 20, actors["owner"][1] + 8
    tx12, ty12 = ucs["UC12"][0], ucs["UC12"][1] + ucs["UC12"][3]
    ET.SubElement(root, "polyline",
                  points=f"{ox},{oy} 610,680 {tx12},{ty12 + 28} {tx12},{ty12}",
                  fill="none", stroke="#000000", **{"stroke-width": "1.2"})

    fx, fy = actors["firebase"][0] - 20, actors["firebase"][1]
    ux10, uy10 = oval_edge("UC10", fx, fy)
    ET.SubElement(root, "line", x1=f"{fx:.1f}", y1=f"{fy:.1f}", x2=f"{ux10:.1f}", y2=f"{uy10:.1f}",
                  stroke="#000000", **{"stroke-width": "1.4"})

    for _, (cx, cy, rx, ry, t1, t2) in ucs.items():
        ET.SubElement(root, "ellipse", cx=str(cx), cy=str(cy), rx=str(rx), ry=str(ry),
                      fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.5"})
        if t2:
            add_text(root, cx, cy - 3, t1, size=10, weight="bold", color="#000000", anchor="middle")
            add_text(root, cx, cy + 12, t2, size=8.8, color="#333333", anchor="middle")
        else:
            add_text(root, cx, cy + 4, t1, size=10, weight="bold", color="#000000", anchor="middle")

    def dashed_rel(from_k, to_k, label, label_dx=0, label_dy=-8):
        fx2, fy2, _, _, _, _ = ucs[from_k]
        tx2, ty2, _, _, _, _ = ucs[to_k]
        p1x, p1y = oval_edge(from_k, tx2, ty2)
        p2x, p2y = oval_edge(to_k, fx2, fy2)
        ET.SubElement(root, "line", x1=f"{p1x:.1f}", y1=f"{p1y:.1f}", x2=f"{p2x:.1f}", y2=f"{p2y:.1f}",
                      stroke="#000000", **{"stroke-width": "1.4", "stroke-dasharray": "5,4",
                                           "marker-end": "url(#arrow-open)"})
        mx, my = (p1x + p2x) / 2 + label_dx, (p1y + p2y) / 2 + label_dy
        ET.SubElement(root, "rect", x=f"{mx - 36:.1f}", y=f"{my - 10:.1f}", width="72", height="14",
                      fill="#FFFFFF")
        add_text(root, mx, my + 1, label, size=9.5, weight="bold", color="#000000", anchor="middle")

    dashed_rel("UC01", "UC02", "«extend»", label_dy=-8)
    dashed_rel("UC05", "UC06", "«include»", label_dy=-10)
    dashed_rel("UC07", "UC05", "«extend»", label_dy=-8)

    ET.SubElement(
        root, "polyline",
        points="938,450 968,450 968,242 940,242",
        fill="none", stroke="#000000",
        **{"stroke-width": "1.4", "stroke-dasharray": "5,4", "marker-end": "url(#arrow-open)"}
    )
    ET.SubElement(root, "rect", x="932", y="335", width="68", height="15", fill="#FFFFFF")
    add_text(root, 966, 346, "«extend»", size=9.5, weight="bold", color="#000000", anchor="middle")

    save_svg_png(root, "use_case", png_width=2100)


# ============================================================================
# 3. ACTIVITY DIAGRAM (Classic Monochrome, No Title inside image)
# ============================================================================
def add_action(root, cx, cy, w, h, line1, line2=""):
    ET.SubElement(root, "rect", x=str(cx - w / 2), y=str(cy - h / 2), width=str(w), height=str(h),
                  rx="12", fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.5"})
    if line2:
        add_text(root, cx, cy - 4, line1, size=10.5, weight="bold", color="#000000", anchor="middle")
        add_text(root, cx, cy + 12, line2, size=9.5, color="#333333", anchor="middle")
    else:
        add_text(root, cx, cy + 4, line1, size=10.5, weight="bold", color="#000000", anchor="middle")


def add_diamond(root, cx, cy, rx, ry, label1, label2=""):
    pts = f"{cx},{cy - ry} {cx + rx},{cy} {cx},{cy + ry} {cx - rx},{cy}"
    ET.SubElement(root, "polygon", points=pts, fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.6"})
    if label2:
        add_text(root, cx, cy - 3, label1, size=9.5, weight="bold", color="#000000", anchor="middle")
        add_text(root, cx, cy + 11, label2, size=9.5, weight="bold", color="#000000", anchor="middle")
    else:
        add_text(root, cx, cy + 4, label1, size=9.5, weight="bold", color="#000000", anchor="middle")


def arrow(root, pts, label="", lx=0, ly=0):
    pstr = " ".join(f"{x},{y}" for x, y in pts)
    ET.SubElement(root, "polyline", points=pstr, fill="none", stroke="#000000",
                  **{"stroke-width": "1.5", "marker-end": "url(#arrow-black)"})
    if label:
        w = max(54, len(label) * 6.5 + 10)
        ET.SubElement(root, "rect", x=str(lx - w / 2), y=str(ly - 10), width=str(w), height="15",
                      fill="#FFFFFF")
        add_text(root, lx, ly + 1, label, size=9.5, weight="bold", color="#000000", anchor="middle")


def build_activity():
    W, H = 1140, 740
    root = svg_root(W, H)

    lanes = [
        (24, 360, "KASIR / PENGGUNA"),
        (384, 372, "APLIKASI FLUTTER (LocalDbService)"),
        (756, 360, "SYNC QUEUE & FIREBASE (OPSIONAL)"),
    ]
    top_y, bot_y = 18, 720
    for lx, lw, title in lanes:
        ET.SubElement(root, "rect", x=str(lx), y=str(top_y), width=str(lw), height=str(bot_y - top_y),
                      fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.5"})
        ET.SubElement(root, "rect", x=str(lx), y=str(top_y), width=str(lw), height="34",
                      fill="#EEEEEE", stroke="#000000", **{"stroke-width": "1.5"})
        add_text(root, lx + lw / 2, top_y + 22, title, size=11, weight="bold", color="#000000", anchor="middle")

    c1, c2, c3 = 204, 570, 936

    ET.SubElement(root, "circle", cx=str(c1), cy="80", r="11", fill="#000000")
    add_action(root, c1, 138, 260, 44, "Login PIN 6-Digit / Akun &", "Buka Shift (Modal Awal Kas)")
    add_action(root, c2, 138, 280, 44, "Verifikasi Hash SHA-256 + Pepper", "& Cek Izin Modular (pos)")
    add_action(root, c1, 226, 260, 46, "Pilih Menu, Catatan, Dine-In/", "Takeaway & Metode Pembayaran")
    add_action(root, c2, 226, 280, 46, "Hitung Subtotal, Diskon, Total,", "& Kembalian Otomatis")

    add_diamond(root, c2, 324, 92, 34, "Stok Porsi /", "Pool Cukup?")
    add_action(root, c1, 324, 240, 44, "Tampilkan Peringatan", "InsufficientStock / Ubah Item")

    add_action(root, c2, 420, 290, 50, "Potong Stok (Direct / Pool) & Simpan", "Lokal Gzip + ChaCha20+HMAC (< 5 ms)")
    add_action(root, c1, 520, 260, 46, "Tampilkan Struk Invoice Lokal", "& Serahkan Pesanan Pelanggan")

    add_action(root, c3, 420, 270, 46, "Catat Perubahan ke", "Tabel Antrean sync_queue Lokal")
    add_diamond(root, c3, 520, 96, 36, "Cloud Sync Aktif", "& Online?")
    add_action(root, c3, 618, 276, 46, "Push JSON ke Firestore / RTDB", "& Tandai synced = true")

    ET.SubElement(root, "circle", cx=str(c1), cy="618", r="14", fill="#FFFFFF", stroke="#000000", **{"stroke-width": "2"})
    ET.SubElement(root, "circle", cx=str(c1), cy="618", r="8", fill="#000000")
    add_text(root, c1 - 24, 622, "Transaksi Selesai", size=10.5, weight="bold", color="#000000", anchor="end")

    arrow(root, [(c1, 91), (c1, 116)])
    arrow(root, [(c1 + 130, 138), (c2 - 140, 138)])
    arrow(root, [(c2, 160), (c2, 182), (c1, 182), (c1, 203)])
    arrow(root, [(c1 + 130, 226), (c2 - 140, 226)])
    arrow(root, [(c2, 249), (c2, 290)])

    arrow(root, [(c2 - 92, 324), (c1 + 120, 324)], label="[Tidak]", lx=386, ly=310)
    arrow(root, [(c1, 302), (c1, 249)])

    arrow(root, [(c2, 358), (c2, 395)], label="[Ya]", lx=c2 + 26, ly=374)

    arrow(root, [(c2, 445), (c2, 520), (c1 + 130, 520)])
    arrow(root, [(c2 + 145, 420), (c3 - 135, 420)])

    arrow(root, [(c3, 443), (c3, 484)])
    arrow(root, [(c3, 556), (c3, 595)], label="[Ya]", lx=c3 + 26, ly=574)
    arrow(root, [(c3 - 96, 520), (c3 - 135, 520), (c3 - 135, 670), (c1 + 42, 670), (c1 + 42, 618), (c1 + 15, 618)],
          label="[Tidak / Offline]", lx=712, ly=658)
    arrow(root, [(c3, 641), (c3, 696), (c1, 696), (c1, 633)])
    arrow(root, [(c1, 543), (c1, 603)])

    save_svg_png(root, "activity_diagram", png_width=2100)


# ============================================================================
# 4. CLASS DIAGRAM (Classic Monochrome, No Title inside image)
# ============================================================================
def draw_uml_class(root, x, y, w, title, attrs, methods):
    row_h = 15
    pad = 8
    h_hdr = 26
    h_attr = max(1, len(attrs)) * row_h + pad
    h_meth = max(1, len(methods)) * row_h + pad
    total_h = h_hdr + h_attr + h_meth

    ET.SubElement(root, "rect", x=str(x), y=str(y), width=str(w), height=str(total_h),
                  fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.5"})
    ET.SubElement(root, "rect", x=str(x), y=str(y), width=str(w), height=str(h_hdr),
                  fill="#EEEEEE", stroke="#000000", **{"stroke-width": "1.5"})
    add_text(root, x + w / 2, y + 17, title, size=11, weight="bold", color="#000000", anchor="middle")

    y_mid = y + h_hdr + h_attr
    ET.SubElement(root, "line", x1=str(x), y1=str(y_mid), x2=str(x + w), y2=str(y_mid),
                  stroke="#000000", **{"stroke-width": "1"})

    for i, a in enumerate(attrs):
        add_text(root, x + 8, y + h_hdr + 14 + i * row_h, a, size=9, color="#000000", family=MONO)
    for i, m in enumerate(methods):
        add_text(root, x + 8, y_mid + 14 + i * row_h, m, size=9, color="#000000", weight="bold", family=MONO)
    return total_h


def build_class_diagram():
    W, H = 1280, 770
    root = svg_root(W, H)

    draw_uml_class(root, 26, 20, 265, "AppUser", [
        "+ id: String",
        "+ username: String",
        "+ password: String (v3 hash)",
        "+ pinHash: String?",
        "+ role: String",
        "+ permissions: List<String>",
        "+ mustChangeCredentials: bool",
    ], [
        "+ hasPermission(perm): bool",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 345, 20, 270, "TransactionModel", [
        "+ id: String",
        "+ invoice: String",
        "+ userId: String",
        "+ date: String",
        "+ total: int",
        "+ cashReceived: int",
        "+ discount: int",
        "+ paymentMethod: String",
        "+ voided: bool",
        "+ synced: bool",
    ], [
        "+ isVoided: bool",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 670, 20, 265, "OrderItemModel", [
        "+ menuId: String",
        "+ name: String",
        "+ price: int",
        "+ qty: int",
        "+ note: String",
    ], [
        "+ subtotal: int",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 990, 20, 260, "MenuItemModel", [
        "+ id: String",
        "+ name: String",
        "+ price: int",
        "+ category: String",
        "+ stockMode: StockMode",
        "+ stockItemId: String?",
        "+ stockPoolId: String?",
        "+ photo: String",
    ], [
        "+ copyWith(...): MenuItemModel",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 26, 314, 265, "ShiftModel", [
        "+ id: String",
        "+ cashierId: String",
        "+ cashierName: String",
        "+ openedAt: String",
        "+ openingCash: int",
        "+ closedAt: String",
        "+ closingCash: int",
    ], [
        "+ isOpen: bool",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 345, 314, 270, "StockItemModel", [
        "+ id: String",
        "+ name: String",
        "+ category: String",
        "+ unit: String",
        "+ minStock: int",
        "+ currentStock: int",
        "+ pricePerUnit: int",
    ], [
        "+ isEmpty: bool",
        "+ isLow: bool",
    ])

    draw_uml_class(root, 670, 314, 265, "StockPoolModel", [
        "+ id: String",
        "+ name: String",
        "+ qty: int",
        "+ unit: String",
        "+ perUnit: int",
        "+ linkedItemId: String?",
    ], [
        "+ copyWith(...): StockPoolModel",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 990, 314, 260, "ExpenseModel", [
        "+ id: String",
        "+ name: String",
        "+ category: String",
        "+ date: String",
        "+ amount: int",
        "+ description: String",
    ], [
        "+ copyWith(...): ExpenseModel",
        "+ toMap(): Map",
    ])

    draw_uml_class(root, 180, 544, 420, "LocalDbService (Singleton Repository)", [
        "- _file: File (dfresto_mobile_db.json)",
        "- _data: Map<String, dynamic>",
        "- _storageLocked: bool",
    ], [
        "+ authenticate(user, pass): AppUser?",
        "+ saveTransaction(cashier, cart, ...): Future",
        "+ voidTransaction(trxId, reason): Future",
        "+ addPoolStock() / reconcilePool(): Future",
        "+ exportEncryptedBackupZip(): Future<File>",
    ])

    draw_uml_class(root, 670, 544, 440, "SecurityService & ChaCha20 / Sha256", [
        "+ defaultUsername = 'owner'",
        "- _rng: Random.secure()",
    ], [
        "+ hashPassword(pwd, salt, pepper): String",
        "+ verifyPassword(pwd, storedHash): bool",
        "+ generateRecoveryKey(): String (DFR-XXXX-...)",
        "+ encryptDatabase(json): Map (ChaCha20+HMAC)",
        "+ decryptDatabase(envelope): Map",
    ])

    def conn(pts, c1="", c2="", p1=(0, 0), p2=(0, 0), dashed=False):
        pstr = " ".join(f"{x},{y}" for x, y in pts)
        kw = {"stroke-width": "1.4"}
        if dashed:
            kw["stroke-dasharray"] = "5,4"
        ET.SubElement(root, "polyline", points=pstr, fill="none", stroke="#000000", **kw)
        if c1:
            add_text(root, p1[0], p1[1], c1, size=9.5, weight="bold", color="#000000")
        if c2:
            add_text(root, p2[0], p2[1], c2, size=9.5, weight="bold", color="#000000")

    conn([(291, 104), (345, 104)], "1", "0..*", (298, 98), (320, 98))
    conn([(615, 104), (670, 104)], "1", "1..*", (622, 98), (642, 98))
    conn([(935, 104), (990, 104)], "0..*", "1", (940, 98), (976, 98))
    conn([(158, 210), (158, 314)], "1", "0..*", (164, 228), (164, 304))
    conn([(1060, 218), (1060, 268), (480, 268), (480, 314)], "0..*", "0..1", (1066, 236), (486, 304))
    conn([(1130, 218), (1130, 284), (802, 284), (802, 314)], "0..*", "0..1", (1136, 236), (808, 304))
    conn([(670, 394), (615, 394)], "0..*", "0..1", (642, 388), (620, 388))
    conn([(600, 619), (670, 619)], "uses", "", (614, 612), (0, 0), dashed=True)
    conn([(390, 544), (390, 504), (240, 504), (240, 484)], "1", "", (396, 534), (0, 0), dashed=True)
    conn([(520, 544), (520, 504), (1120, 504), (1120, 482)], "", "0..*", (0, 0), (1126, 498), dashed=True)

    save_svg_png(root, "class_diagram", png_width=2100)


# ============================================================================
# 5. LRS 15 ENTITAS (Classic Monochrome, No Title/Legend inside image)
# ============================================================================
def draw_lrs_box(root, x, y, w, name, fields):
    hdr_h = 24
    row_h = 14
    pad = 8
    h = hdr_h + len(fields) * row_h + pad
    ET.SubElement(root, "rect", x=str(x), y=str(y), width=str(w), height=str(h),
                  fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.5"})
    ET.SubElement(root, "rect", x=str(x), y=str(y), width=str(w), height=str(hdr_h),
                  fill="#EEEEEE", stroke="#000000", **{"stroke-width": "1.5"})
    add_text(root, x + w / 2, y + 16, name, size=10.5, weight="bold", color="#000000", anchor="middle")

    for i, (fname, tag) in enumerate(fields):
        ry = y + hdr_h + 13 + i * row_h
        if tag:
            prefix = f"[{tag}] "
            add_text(root, x + 8, ry, prefix, size=8, weight="bold", color="#000000", family=MONO)
            offset = 8 + len(prefix) * 5.2
            add_text(root, x + offset, ry, fname, size=9, color="#000000",
                     weight="bold" if tag == "PK" else "normal",
                     family=MONO, underline=(tag == "PK"))
        else:
            add_text(root, x + 10, ry, fname, size=9, color="#1A1A1A", family=MONO)
    return h


def build_erd_lrs():
    W, H = 1360, 790
    root = svg_root(W, H)

    cols_x = [24, 290, 556, 822, 1088]
    bw = 244

    row1 = [
        ("users", [
            ("id", "PK"), ("username", ""), ("password", ""), ("pin_hash", ""),
            ("name", ""), ("role", ""), ("permissions[]", ""), ("must_change_creds", ""), ("created_at", "")
        ]),
        ("shifts", [
            ("id", "PK"), ("cashier_id", "FK"), ("cashier_name", ""),
            ("opened_at", ""), ("opening_cash", ""), ("closed_at", ""), ("closing_cash", "")
        ]),
        ("transactions", [
            ("id", "PK"), ("invoice", ""), ("user_id", "FK"), ("cashier_name", ""),
            ("date", ""), ("total", ""), ("cash_received", ""), ("discount", ""),
            ("payment", ""), ("takeaway", ""), ("voided", ""), ("synced", "")
        ]),
        ("order_items (details)", [
            ("menu_id", "FK"), ("trx_id", "FK"), ("name", ""),
            ("price", ""), ("qty", ""), ("note", ""), ("subtotal", "")
        ]),
        ("held_orders", [
            ("id", "PK"), ("label", ""), ("cashier_id", "FK"),
            ("cashier_name", ""), ("takeaway", ""), ("details[]", ""), ("created_at", "")
        ]),
    ]

    row2 = [
        ("menus", [
            ("id", "PK"), ("name", ""), ("price", ""), ("category", ""),
            ("stock_mode", ""), ("stock_item_id", "FK*"), ("stock_pool_id", "FK*"),
            ("photo", ""), ("created_at", "")
        ]),
        ("stock_items", [
            ("id", "PK"), ("name", ""), ("category", ""), ("unit", ""),
            ("min_stock", ""), ("current_stock", ""), ("price_per_unit", ""), ("created_at", "")
        ]),
        ("stock_pools", [
            ("id", "PK"), ("name", ""), ("qty", ""), ("unit", ""),
            ("per_unit", ""), ("linked_item_id", "FK*"), ("conversion_factor", "")
        ]),
        ("stock_history", [
            ("id", "PK"), ("stock_item_id", "FK"), ("item_name", ""),
            ("type (in/out)", ""), ("qty", ""), ("price_per_unit", ""),
            ("reason", ""), ("created_by", ""), ("created_at", "")
        ]),
        ("expenses", [
            ("id", "PK"), ("name", ""), ("category", ""),
            ("date", ""), ("amount", ""), ("description", ""), ("created_at", "")
        ]),
    ]

    row3 = [
        ("security_recovery", [
            ("user_id", "FK"), ("master_key_hash", ""), ("question_1", ""),
            ("answer_1_hash", ""), ("question_2", ""), ("answer_2_hash", ""),
            ("pepper_id", ""), ("failed_attempts", ""), ("locked_until", "")
        ]),
        ("activity_logs", [
            ("id", "PK"), ("actor_id", "FK"), ("actor_name", ""),
            ("actor_role", ""), ("action", ""), ("target", ""),
            ("detail", ""), ("created_at", "")
        ]),
        ("app_config", [
            ("is_online_enabled", ""), ("auto_sync", ""), ("sync_interval_sec", ""),
            ("project_id", ""), ("sync_schedule", ""), ("active_payments[]", ""),
            ("photo_storage_kind", ""), ("business_type (meta)", "")
        ]),
        ("sync_queue", [
            ("id", "PK"), ("collection", ""), ("doc_id", ""),
            ("action (upsert/del)", ""), ("data (JSON)", ""), ("created_at", "")
        ]),
        ("menu_photos (media)", [
            ("menu_id", "FK"), ("local_path", ""), ("format (JPG 512px)", ""),
            ("cloud_url", ""), ("storage_bucket", "")
        ]),
    ]

    y_rows = [20, 288, 554]
    for r_idx, row in enumerate([row1, row2, row3]):
        ry = y_rows[r_idx]
        for c_idx, (name, fields) in enumerate(row):
            draw_lrs_box(root, cols_x[c_idx], ry, bw, name, fields)

    def lrs_link(pts, c1="1", c2="N", p1=(0, 0), p2=(0, 0)):
        pstr = " ".join(f"{x},{y}" for x, y in pts)
        ET.SubElement(root, "polyline", points=pstr, fill="none", stroke="#000000",
                      **{"stroke-width": "1.3", "marker-end": "url(#arrow-black)"})
        if c1:
            add_text(root, p1[0], p1[1], c1, size=9, weight="bold", color="#000000")
        if c2:
            add_text(root, p2[0], p2[1], c2, size=9, weight="bold", color="#000000")

    lrs_link([(268, 78), (290, 78)], "1", "N", (271, 72), (281, 92))
    lrs_link([(146, 178), (146, 240), (620, 240), (620, 220)], "1", "N", (151, 194), (625, 234))
    lrs_link([(800, 103), (822, 103)], "1", "N", (803, 97), (813, 117))
    lrs_link([(180, 178), (180, 254), (1210, 254), (1210, 150)], "1", "N", (185, 194), (1215, 168))
    lrs_link([(190, 288), (190, 268), (944, 268), (944, 150)], "1", "N", (195, 283), (949, 168))
    lrs_link([(290, 368), (268, 368)], "1", "N", (280, 362), (271, 382))
    lrs_link([(678, 418), (678, 470), (146, 470), (146, 446)], "1", "N", (683, 436), (151, 464))
    lrs_link([(534, 368), (556, 368)], "1", "N", (537, 362), (547, 382))
    lrs_link([(412, 432), (412, 488), (944, 488), (944, 446)], "1", "N", (417, 446), (949, 464))
    lrs_link([(24, 108), (12, 108), (12, 628), (24, 628)], "1", "1", (14, 102), (14, 622))
    lrs_link([(240, 178), (240, 224), (279, 224), (279, 608), (290, 608)], "1", "N", (245, 194), (281, 600))
    lrs_link([(80, 446), (80, 508), (1210, 508), (1210, 554)], "1", "0..1", (85, 464), (1215, 544))

    save_svg_png(root, "erd_lrs", png_width=2200)


if __name__ == "__main__":
    build_gantt()
    build_use_case()
    build_activity()
    build_class_diagram()
    build_erd_lrs()
