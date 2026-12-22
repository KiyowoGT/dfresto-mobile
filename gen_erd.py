#!/usr/bin/env python3
"""Generate classic monochrome Chen-Notation Entity-Relationship Diagram
(docs/erd.svg & docs/erd.png) — clean canvas with no embedded title or legend.
"""

import os
import subprocess
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.abspath(__file__))
DOCS = os.path.join(ROOT, "docs")
os.makedirs(DOCS, exist_ok=True)
SVG_PATH = os.path.join(DOCS, "erd.svg")
PNG_PATH = os.path.join(DOCS, "erd.png")

FONT = "Liberation Sans, Arial, DejaVu Sans, sans-serif"
MONO = "DejaVu Sans Mono, monospace"


def add_text(parent, x, y, text, size=10.5, weight="normal", color="#000000",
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


def draw_entity(root, x, y, w, name, attrs):
    """Draw classic monochrome entity box with sharp corners and header divider."""
    hdr_h = 26
    row_h = 16
    pad_b = 10
    h = hdr_h + len(attrs) * row_h + pad_b

    ET.SubElement(
        root, "rect", x=str(x), y=str(y), width=str(w), height=str(h),
        fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.6"}
    )
    ET.SubElement(
        root, "rect", x=str(x), y=str(y), width=str(w), height=str(hdr_h),
        fill="#EEEEEE", stroke="#000000", **{"stroke-width": "1.6"}
    )
    add_text(root, x + w / 2, y + 17, name, size=11, weight="bold", color="#000000", anchor="middle")

    for i, (aname, tag) in enumerate(attrs):
        ry = y + hdr_h + 15 + i * row_h
        if tag:
            prefix = f"[{tag}] "
            add_text(
                root, x + 10, ry, prefix, size=8.5, weight="bold",
                color="#000000", family=MONO
            )
            offset = 10 + len(prefix) * 5.6
            add_text(
                root, x + offset, ry, aname, size=9.5,
                weight="bold" if tag == "PK" else "normal",
                color="#000000", family=MONO, underline=(tag == "PK")
            )
        else:
            add_text(root, x + 12, ry, aname, size=9.5, color="#1A1A1A", family=MONO)

    return (x, y, w, h)


def draw_diamond(root, cx, cy, rx, ry, label):
    """Draw classic monochrome Chen relationship diamond."""
    pts = f"{cx},{cy - ry} {cx + rx},{cy} {cx},{cy + ry} {cx - rx},{cy}"
    ET.SubElement(
        root, "polygon", points=pts, fill="#FFFFFF", stroke="#000000", **{"stroke-width": "1.6"}
    )
    lines = label.split("\n")
    if len(lines) == 1:
        add_text(root, cx, cy + 4, lines[0], size=10, weight="bold", color="#000000", anchor="middle")
    else:
        add_text(root, cx, cy - 2, lines[0], size=9.5, weight="bold", color="#000000", anchor="middle")
        add_text(root, cx, cy + 11, lines[1], size=9.5, weight="bold", color="#000000", anchor="middle")


def draw_conn(root, pts, dashed=False):
    attrs = {
        "fill": "none",
        "stroke": "#000000",
        "stroke-width": "1.6",
        "stroke-linecap": "square",
        "stroke-linejoin": "miter",
    }
    if dashed:
        attrs["stroke-dasharray"] = "5,4"
    ET.SubElement(root, "polyline", points=" ".join(f"{x},{y}" for x, y in pts), **attrs)


def card_label(root, x, y, label):
    """Clean white-masked cardinality text without decorative boxes."""
    w = max(16, len(label) * 7 + 6)
    ET.SubElement(
        root, "rect", x=str(x - w / 2), y=str(y - 9), width=str(w), height="15",
        fill="#FFFFFF"
    )
    add_text(root, x, y + 3, label, size=10, weight="bold", color="#000000", anchor="middle")


def main():
    W, H = 1690, 1020
    root = ET.Element(
        "svg",
        xmlns="http://www.w3.org/2000/svg",
        width=str(W),
        height=str(H),
        viewBox=f"0 0 {W} {H}",
    )

    ET.SubElement(root, "rect", x="0", y="0", width=str(W), height=str(H), fill="#FFFFFF")

    # ── ROW 1 (y=24) ────────────────────────────────────────────────────────
    draw_entity(root, 100, 28, 255, "security_recovery", [
        ("user_id", "FK"), ("master_key_hash", ""), ("question_1 / answer_1", ""),
        ("question_2 / answer_2", ""), ("pepper_id", ""), ("failed_attempts / locked", ""),
    ])

    draw_entity(root, 720, 22, 250, "users", [
        ("id", "PK"), ("username", ""), ("password", ""), ("pin_hash", ""),
        ("name", ""), ("role", ""), ("permissions[]", ""), ("created_at", ""),
    ])

    draw_entity(root, 1335, 28, 255, "shifts", [
        ("id", "PK"), ("cashier_id", "FK"), ("cashier_name", ""),
        ("opened_at", ""), ("opening_cash", ""), ("closed_at / closing_cash", ""),
    ])

    # Row 1 links + diamonds
    draw_conn(root, [(355, 92), (720, 92)])
    draw_diamond(root, 538, 92, 64, 30, "dilindungi")
    card_label(root, 386, 92, "1")
    card_label(root, 690, 92, "1")

    draw_conn(root, [(970, 92), (1335, 92)])
    draw_diamond(root, 1152, 92, 60, 30, "membuka")
    card_label(root, 1002, 92, "1")
    card_label(root, 1304, 92, "N")

    # ── ROW 2 (y=328) ───────────────────────────────────────────────────────
    draw_entity(root, 24, 332, 240, "activity_logs", [
        ("id", "PK"), ("actor_id", "FK"), ("actor_name", ""),
        ("actor_role", ""), ("action / target", ""), ("detail", ""), ("created_at", ""),
    ])

    draw_entity(root, 326, 332, 240, "expenses", [
        ("id", "PK"), ("name", ""), ("category", ""),
        ("date", ""), ("amount", ""), ("description", ""), ("created_at", ""),
    ])

    draw_entity(root, 720, 328, 250, "transactions", [
        ("id", "PK"), ("invoice", ""), ("user_id", "FK"), ("cashier_name", ""),
        ("date", ""), ("total / discount", ""), ("cash_received / payment", ""),
        ("takeaway / voided / synced", ""),
    ])

    draw_entity(root, 1140, 334, 242, "order_items", [
        ("menu_id", "FK"), ("trx_id", "FK"), ("name", ""),
        ("price", ""), ("qty", ""), ("note / subtotal", ""),
    ])

    draw_entity(root, 1430, 332, 236, "held_orders", [
        ("id", "PK"), ("label", ""), ("cashier_id", "FK"),
        ("cashier_name", ""), ("takeaway", ""), ("details[] / created_at", ""),
    ])

    # Row 1 -> Row 2 connectors (users bottom = 22 + 26 + 8*16 + 10 = 186)
    draw_conn(root, [(745, 186), (745, 212), (144, 212), (144, 332)])
    draw_diamond(root, 144, 264, 56, 26, "mencatat")
    card_label(root, 745, 199, "1")
    card_label(root, 144, 314, "N")

    draw_conn(root, [(790, 186), (790, 234), (446, 234), (446, 332)])
    draw_diamond(root, 446, 276, 58, 26, "input\nbiaya")
    card_label(root, 790, 212, "1")
    card_label(root, 446, 314, "N")

    draw_conn(root, [(845, 186), (845, 328)])
    draw_diamond(root, 845, 256, 62, 28, "melakukan")
    card_label(root, 845, 204, "1")
    card_label(root, 845, 310, "N")

    draw_conn(root, [(925, 186), (925, 212), (1548, 212), (1548, 332)])
    draw_diamond(root, 1548, 264, 58, 26, "menahan")
    card_label(root, 925, 199, "1")
    card_label(root, 1548, 314, "N")

    draw_conn(root, [(970, 404), (1140, 404)])
    draw_diamond(root, 1055, 404, 50, 26, "memuat")
    card_label(root, 988, 404, "1")
    card_label(root, 1122, 404, "N")

    # ── ROW 3 (y=600) ───────────────────────────────────────────────────────
    draw_entity(root, 24, 604, 234, "stock_history", [
        ("id", "PK"), ("stock_item_id", "FK"), ("item_name", ""),
        ("type (in/out)", ""), ("qty / price_per_unit", ""), ("reason", ""),
        ("created_by / created_at", ""),
    ])

    draw_entity(root, 396, 600, 242, "stock_items", [
        ("id", "PK"), ("name", ""), ("category", ""),
        ("unit", ""), ("min_stock", ""), ("current_stock", ""),
        ("price_per_unit", ""), ("created_at", ""),
    ])

    draw_entity(root, 774, 604, 234, "stock_pools", [
        ("id", "PK"), ("name", ""), ("qty", ""),
        ("unit", ""), ("per_unit", ""), ("linked_item_id", "FK*"),
        ("conversion_factor", ""),
    ])

    draw_entity(root, 1140, 598, 242, "menus", [
        ("id", "PK"), ("name", ""), ("price / category", ""),
        ("stock_mode", ""), ("stock_item_id", "FK*"),
        ("stock_pool_id", "FK*"), ("photo / created_at", ""),
    ])

    draw_entity(root, 1468, 610, 200, "menu_photos", [
        ("menu_id", "FK"), ("local_path", ""),
        ("format (JPG 512px)", ""), ("cloud_url", ""), ("storage_bucket", ""),
    ])

    # order_items (bottom=334+26+6*16+10=466) -> menus (top=598)
    draw_conn(root, [(1261, 466), (1261, 598)])
    draw_diamond(root, 1261, 532, 56, 26, "dipesan")
    card_label(root, 1261, 484, "N")
    card_label(root, 1261, 580, "1")

    # Row 3 horizontal links
    draw_conn(root, [(396, 676), (258, 676)])
    draw_diamond(root, 327, 676, 48, 25, "mutasi")
    card_label(root, 382, 676, "1")
    card_label(root, 272, 676, "N")

    draw_conn(root, [(638, 676), (774, 676)], dashed=True)
    draw_diamond(root, 706, 676, 46, 25, "dipool")
    card_label(root, 652, 676, "1")
    card_label(root, 760, 676, "N")

    draw_conn(root, [(1008, 676), (1140, 676)], dashed=True)
    draw_diamond(root, 1074, 676, 46, 25, "dipakai")
    card_label(root, 1022, 676, "1")
    card_label(root, 1126, 676, "N")

    draw_conn(root, [(1382, 676), (1468, 676)])
    draw_diamond(root, 1425, 676, 32, 22, "foto")
    card_label(root, 1390, 676, "1")
    card_label(root, 1456, 676, "0..1")

    # stock_items (bottom=600+26+8*16+10=764) -> menus (bottom=598+26+7*16+10=746)
    draw_conn(root, [(517, 764), (517, 814), (1261, 814), (1261, 746)], dashed=True)
    draw_diamond(root, 889, 814, 74, 25, "bahan langsung")
    card_label(root, 517, 782, "1")
    card_label(root, 1261, 766, "N")

    # ── ROW 4 (y=866) ───────────────────────────────────────────────────────
    draw_entity(root, 24, 866, 255, "app_config", [
        ("is_online_enabled", ""), ("auto_sync / interval", ""),
        ("project_id", ""), ("active_payments[]", ""),
        ("photo_storage_kind", ""), ("business_type", ""),
    ])

    draw_entity(root, 470, 866, 255, "sync_queue", [
        ("id", "PK"), ("collection", ""), ("doc_id", ""),
        ("action (upsert/del)", ""), ("data (JSON)", ""), ("created_at", ""),
    ])

    draw_conn(root, [(279, 932), (470, 932)], dashed=True)
    draw_diamond(root, 374, 932, 60, 26, "mengatur")
    card_label(root, 298, 932, "1")
    card_label(root, 452, 932, "N")

    ET.ElementTree(root).write(SVG_PATH, xml_declaration=True, encoding="utf-8")
    subprocess.run(["rsvg-convert", "-w", "2200", SVG_PATH, "-o", PNG_PATH], check=True)
    print(f"Saved {SVG_PATH} and {PNG_PATH}")


if __name__ == "__main__":
    main()
