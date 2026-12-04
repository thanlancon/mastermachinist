#!/usr/bin/env python3
"""Independent tap-drill chart implementation.

This is not the app. It exists so the Swift chart can be checked against a
second implementation of the same rules, and against published drill sizes.

Cut hole = major - (percent * pitch / 76.98)
Form hole = major - (0.0068 * percent * pitch)
The calculated hole still uses those formulas. The shipped drill is the size
OSG prints. Where Tapmatic prints a different drill, OSG wins.
Form rows use the midpoint of OSG's 6HX window, rounded to 0.01 mm, because
OSG prints a range and Tapmatic does not print a per-size forming drill.
A row neither chart prints uses the 65% formula hole rounded to 0.01 mm.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

CUT_DIVISOR = 76.98
FORM_FACTOR = 0.0068
CUT_TARGET = 75.0
FORM_TARGET = 65.0
MM_PER_INCH = 25.4

NUMBER_DRILLS = {
    1: 0.2280, 2: 0.2210, 3: 0.2130, 4: 0.2090, 5: 0.2055, 6: 0.2040, 7: 0.2010,
    8: 0.1990, 9: 0.1960, 10: 0.1935, 11: 0.1910, 12: 0.1890, 13: 0.1850, 14: 0.1820,
    15: 0.1800, 16: 0.1770, 17: 0.1730, 18: 0.1695, 19: 0.1660, 20: 0.1610, 21: 0.1590,
    22: 0.1570, 23: 0.1540, 24: 0.1520, 25: 0.1495, 26: 0.1470, 27: 0.1440, 28: 0.1405,
    29: 0.1360, 30: 0.1285, 31: 0.1200, 32: 0.1160, 33: 0.1130, 34: 0.1110, 35: 0.1100,
    36: 0.1065, 37: 0.1040, 38: 0.1015, 39: 0.0995, 40: 0.0980, 41: 0.0960, 42: 0.0935,
    43: 0.0890, 44: 0.0860, 45: 0.0820, 46: 0.0810, 47: 0.0785, 48: 0.0760, 49: 0.0730,
    50: 0.0700, 51: 0.0670, 52: 0.0635, 53: 0.0595, 54: 0.0550, 55: 0.0520, 56: 0.0465,
    57: 0.0430, 58: 0.0420, 59: 0.0410, 60: 0.0400, 61: 0.0390, 62: 0.0380, 63: 0.0370,
    64: 0.0360, 65: 0.0350, 66: 0.0330, 67: 0.0320, 68: 0.0310, 69: 0.0292, 70: 0.0280,
    71: 0.0260, 72: 0.0250, 73: 0.0240, 74: 0.0225, 75: 0.0210, 76: 0.0200, 77: 0.0180,
    78: 0.0160, 79: 0.0145, 80: 0.0135,
}

LETTER_DRILLS = {
    "A": 0.234, "B": 0.238, "C": 0.242, "D": 0.246, "E": 0.250, "F": 0.257,
    "G": 0.261, "H": 0.266, "I": 0.272, "J": 0.277, "K": 0.281, "L": 0.290,
    "M": 0.295, "N": 0.302, "O": 0.316, "P": 0.323, "Q": 0.332, "R": 0.339,
    "S": 0.348, "T": 0.358, "U": 0.368, "V": 0.377, "W": 0.386, "X": 0.397,
    "Y": 0.404, "Z": 0.413,
}


def gcd(a: int, b: int) -> int:
    while b:
        a, b = b, a % b
    return a


def fraction_name(inches: float) -> str | None:
    n = round(inches / (1 / 64))
    if abs(inches - n / 64) > 1e-8 or n <= 0:
        return None
    g = gcd(n, 64)
    num, den = n // g, 64 // g
    whole, rem = divmod(num, den)
    if whole and rem:
        return f"{whole} {rem}/{den}"
    if whole:
        return str(whole)
    return f"{num}/{den}"


def inch_candidates():
    out = []
    for num, inches in NUMBER_DRILLS.items():
        out.append((f"#{num}", inches, 2))
    for letter, inches in LETTER_DRILLS.items():
        out.append((letter, inches, 1))
    for n in range(1, 97):
        inches = n / 64
        name = fraction_name(inches)
        if name:
            out.append((name, inches, 0))
    return out


def metric_candidates():
    out = []
    for tenths in range(5, 281):  # 0.5 mm through 28.0 mm
        mm = tenths / 10
        name = f"{tenths // 10} mm" if tenths % 10 == 0 else f"{mm:.1f} mm"
        out.append((name, mm / MM_PER_INCH, 0))
    return out


INCH_CANDIDATES = inch_candidates()
METRIC_CANDIDATES = metric_candidates()


def nearest(target_inches: float, metric: bool):
    pool = METRIC_CANDIDATES if metric else INCH_CANDIDATES
    best = min(abs(inches - target_inches) for _, inches, _ in pool)
    tied = [item for item in pool if abs(abs(item[1] - target_inches) - best) <= 1e-9]
    # A distance tie goes to the larger drill, then to the preferred name
    # (fraction, then letter, then number).
    winner_inches = max(item[1] for item in tied)
    at_size = [item for item in tied if abs(item[1] - winner_inches) <= 1e-6]
    at_size.sort(key=lambda item: (item[2], item[0]))
    return at_size[0][0], at_size[0][1]


def hole(major: float, pitch: float, percent: float, form: bool) -> float:
    if form:
        return major - FORM_FACTOR * percent * pitch
    return major - percent * pitch / CUT_DIVISOR


def osg_cut_hole(major: float, pitch: float, percent: float = 75.0) -> float:
    """OSG's printed constant, 0.01299, which is 1.299 / 100."""
    return major - 0.01299 * percent * pitch


def percent_of(major: float, pitch: float, drill: float, form: bool) -> float:
    if form:
        return (major - drill) / (FORM_FACTOR * pitch)
    return (major - drill) * CUT_DIVISOR / pitch


def trim_number(value: float) -> str:
    text = f"{value:.4f}".rstrip("0").rstrip(".")
    return text


# size token, major inches, tpi
UNC = [
    ("#2", 0.086, 56), ("#3", 0.099, 48), ("#4", 0.112, 40), ("#5", 0.125, 40),
    ("#6", 0.138, 32), ("#8", 0.164, 32), ("#10", 0.190, 24), ("#12", 0.216, 24),
    ("1/4", 0.250, 20), ("5/16", 0.3125, 18), ("3/8", 0.375, 16), ("7/16", 0.4375, 14),
    ("1/2", 0.500, 13), ("9/16", 0.5625, 12), ("5/8", 0.625, 11), ("3/4", 0.750, 10),
    ("7/8", 0.875, 9), ("1", 1.000, 8),
]
UNF = [
    ("#2", 0.086, 64), ("#3", 0.099, 56), ("#4", 0.112, 48), ("#5", 0.125, 44),
    ("#6", 0.138, 40), ("#8", 0.164, 36), ("#10", 0.190, 32), ("#12", 0.216, 28),
    ("1/4", 0.250, 28), ("5/16", 0.3125, 24), ("3/8", 0.375, 24), ("7/16", 0.4375, 20),
    ("1/2", 0.500, 20), ("9/16", 0.5625, 18), ("5/8", 0.625, 18), ("3/4", 0.750, 16),
    ("7/8", 0.875, 14), ("1", 1.000, 12),
]
METRIC_COARSE = [
    (2, 0.4), (2.5, 0.45), (3, 0.5), (3.5, 0.6), (4, 0.7), (5, 0.8), (6, 1),
    (8, 1.25), (10, 1.5), (12, 1.75), (14, 2), (16, 2), (18, 2.5), (20, 2.5),
    (22, 2.5), (24, 3),
]
METRIC_FINE = [
    (6, 0.75), (8, 1), (10, 1.25), (10, 1), (12, 1.5), (12, 1.25), (14, 1.5),
    (16, 1.5), (18, 1.5), (20, 1.5), (22, 1.5), (24, 2),
]

# OSG USA Tapping Guide Vol. 3 (2024), 75% column, as transcribed from the
# maker chart (and the same cells republished by WhatSizeBolt, Nov 2026).
OSG_75_INCH = {
    "#4-40 UNC": 0.0876, "#5-40 UNC": 0.1006, "#6-32 UNC": 0.1076, "#8-32 UNC": 0.1336,
    "#10-24 UNC": 0.1494, "#12-24 UNC": 0.1754, "1/4-20 UNC": 0.2013, "5/16-18 UNC": 0.2584,
    "3/8-16 UNC": 0.3141, "7/16-14 UNC": 0.3679, "1/2-13 UNC": 0.4251, "9/16-12 UNC": 0.4813,
    "5/8-11 UNC": 0.5364, "3/4-10 UNC": 0.6526, "7/8-9 UNC": 0.7668, "1-8 UNC": 0.8782,
    "#4-48 UNF": 0.0917, "#5-44 UNF": 0.1029, "#6-40 UNF": 0.1136, "#8-36 UNF": 0.1369,
    "#10-32 UNF": 0.1596, "#12-28 UNF": 0.1812, "1/4-28 UNF": 0.2152, "5/16-24 UNF": 0.2719,
    "3/8-24 UNF": 0.3344, "7/16-20 UNF": 0.3888, "1/2-20 UNF": 0.4513, "9/16-18 UNF": 0.5084,
    "5/8-18 UNF": 0.5709, "3/4-16 UNF": 0.6891, "7/8-14 UNF": 0.8054, "1-12 UNF": 0.9188,
}

# Consensus cutting-tap drill from OSG, Walter, Guhring, and Tapmatic, via the
# WhatSizeBolt compilation of those printed charts (checked by that author
# against the maker PDFs on 2026-10-30). Where the US charts agree, that drill
# is listed. Metric values are the drill most of those four charts print.
PUBLISHED_CUT_DRILL = {
    "#2-56 UNC": "#50", "#2-64 UNF": "#50", "#3-48 UNC": "#47", "#3-56 UNF": "#45",
    "#4-40 UNC": "#43", "#4-48 UNF": "#42", "#5-40 UNC": "#38", "#5-44 UNF": "#37",
    "#6-32 UNC": "#36", "#6-40 UNF": "#33", "#8-32 UNC": "#29", "#8-36 UNF": "#29",
    "#10-24 UNC": "#25", "#10-32 UNF": "#21", "#12-24 UNC": "#16", "#12-28 UNF": "#14",
    "1/4-20 UNC": "#7", "1/4-28 UNF": "#3", "5/16-18 UNC": "F", "5/16-24 UNF": "I",
    "3/8-16 UNC": "5/16", "3/8-24 UNF": "Q", "7/16-14 UNC": "U", "7/16-20 UNF": "25/64",
    "1/2-13 UNC": "27/64", "1/2-20 UNF": "29/64", "9/16-12 UNC": "31/64", "9/16-18 UNF": "33/64",
    "5/8-11 UNC": "17/32", "5/8-18 UNF": "37/64", "3/4-10 UNC": "21/32", "3/4-16 UNF": "11/16",
    "7/8-9 UNC": "49/64", "7/8-14 UNF": "13/16", "1-8 UNC": "7/8", "1-12 UNF": "59/64",
    "M2 × 0.4": "1.6 mm", "M2.5 × 0.45": "2.05 mm", "M3 × 0.5": "2.5 mm", "M4 × 0.7": "3.3 mm",
    "M5 × 0.8": "4.2 mm", "M6 × 1": "5 mm", "M8 × 1.25": "6.8 mm", "M10 × 1.5": "8.5 mm",
    "M12 × 1.75": "10.2 mm", "M14 × 2": "12 mm", "M16 × 2": "14 mm", "M18 × 2.5": "15.5 mm",
    "M20 × 2.5": "17.5 mm", "M22 × 2.5": "19.5 mm", "M24 × 3": "21 mm",
    "M8 × 1": "7 mm", "M10 × 1": "9 mm", "M10 × 1.25": "8.75 mm", "M12 × 1.25": "10.75 mm",
    "M12 × 1.5": "10.5 mm", "M14 × 1.5": "12.5 mm", "M16 × 1.5": "14.5 mm", "M18 × 1.5": "16.5 mm",
    "M20 × 1.5": "18.5 mm", "M22 × 1.5": "20.5 mm", "M24 × 2": "22 mm",
}

# Forming-tap comparisons. OSG 6HX pre-hole ranges and Walter pilot drills are
# millimetres. Jarvis's worked examples use the 0.0068 formula directly.
FORM_REFERENCES = {
    "M3 × 0.5": "OSG 6HX 2.77–2.81 mm; Walter 2.8 mm",
    "M4 × 0.7": "OSG 6HX 3.66–3.72 mm; Walter 3.7 mm",
    "M5 × 0.8": "OSG 6HX 4.61–4.68 mm; Walter 4.65 mm",
    "M6 × 1": "OSG 6HX 5.51–5.59 mm; Walter 5.55 mm",
    "M8 × 1.25": "OSG 6HX 7.37–7.45 mm; Walter 7.4 mm; Jarvis formula 7.448 mm → 7.4 mm",
    "M10 × 1.5": "OSG 6HX 9.24–9.33 mm; Walter 9.3 mm",
    "M12 × 1.75": "OSG 6HX 11.10–11.20 mm; Walter 11.2 mm",
    "M14 × 2": "OSG 6HX 12.96–13.08 mm; Walter 13.1 mm",
    "M16 × 2": "OSG 6HX 14.96–15.08 mm; Walter 15.1 mm",
    "M20 × 2.5": "OSG 6HX 18.66–18.81 mm",
    "1/4-20 UNC": "Jarvis 0.2279 in → #1 (0.2280); Balax stocks 5.75 mm; OSG 6HX 5.66–5.76 mm",
    "#6-32 UNC": "OSG 6HX 3.09–3.17 mm",
    "#8-32 UNC": "OSG 6HX 3.76–3.84 mm",
    "#10-24 UNC": "OSG 6HX 4.26–4.35 mm",
    "5/16-18 UNC": "OSG 6HX 7.18–7.29 mm",
    "3/8-16 UNC": "OSG 6HX 8.66–8.78 mm",
    "1/2-13 UNC": "OSG 6HX 11.62–11.78 mm",
    "#10-32 UNF": "OSG 6HX 4.41–4.47 mm",
    "1/4-28 UNF": "OSG 6HX 5.87–5.94 mm",
    "5/16-24 UNF": "OSG 6HX 7.39–7.47 mm",
    "3/8-24 UNF": "OSG 6HX 8.98–9.06 mm",
    "1/2-20 UNF": "OSG 6HX 12.04–12.14 mm",
}


def mm_name(mm: float) -> str:
    text = f"{mm:.2f}".rstrip("0").rstrip(".")
    return f"{text} mm"


def round_hundredth(mm: float) -> float:
    return math.floor(mm * 100 + 0.5 + 1e-9) / 100


def range_midpoint_mm(low: float, high: float) -> float:
    low_cents = int(round(low * 100))
    high_cents = int(round(high * 100))
    total = low_cents + high_cents
    return ((total + 1) // 2) / 100


# OSG Europe "Guide to tap drill sizes", cutting taps. Millimetres.
# UNC/UNF: CUTTING TAPS-UNC.pdf and CUTTING TAPS-UNF.pdf.
# Metric coarse: OSG Europe pilot-hole poster, 2020, column M.
# Metric fine: CUTTING TAPS-METRIC FINE_1.pdf.
OSG_CUT_MM = {
    "#2-56 UNC": 1.85, "#3-48 UNC": 2, "#4-40 UNC": 2.35, "#5-40 UNC": 2.65,
    "#6-32 UNC": 2.7, "#8-32 UNC": 3.5, "#10-24 UNC": 3.8, "#12-24 UNC": 4.5,
    "1/4-20 UNC": 5.1, "5/16-18 UNC": 6.5, "3/8-16 UNC": 7.9, "7/16-14 UNC": 9.3,
    "1/2-13 UNC": 10.7, "9/16-12 UNC": 12.3, "5/8-11 UNC": 13.5, "3/4-10 UNC": 16.5,
    "7/8-9 UNC": 19.3, "1-8 UNC": 22.25,
    "#2-64 UNF": 1.85, "#3-56 UNF": 2.15, "#4-48 UNF": 2.4, "#5-44 UNF": 2.7,
    "#6-40 UNF": 2.95, "#8-36 UNF": 3.5, "#10-32 UNF": 4.1, "#12-28 UNF": 4.6,
    "1/4-28 UNF": 5.5, "5/16-24 UNF": 6.9, "3/8-24 UNF": 8.5, "7/16-20 UNF": 9.9,
    "1/2-20 UNF": 11.5, "9/16-18 UNF": 12.9, "5/8-18 UNF": 14.5, "3/4-16 UNF": 17.5,
    "7/8-14 UNF": 20.4, "1-12 UNF": 23.25,
    "M2 × 0.4": 1.6, "M2.5 × 0.45": 2.05, "M3 × 0.5": 2.5, "M3.5 × 0.6": 2.9,
    "M4 × 0.7": 3.3, "M5 × 0.8": 4.2, "M6 × 1": 5, "M8 × 1.25": 6.8,
    "M10 × 1.5": 8.5, "M12 × 1.75": 10.2, "M14 × 2": 12, "M16 × 2": 14,
    "M18 × 2.5": 15.5, "M20 × 2.5": 17.5, "M22 × 2.5": 19.5, "M24 × 3": 21,
    "M6 × 0.75": 5.25, "M8 × 1": 7, "M10 × 1.25": 8.75, "M10 × 1": 9,
    "M12 × 1.5": 10.5, "M12 × 1.25": 10.75, "M14 × 1.5": 12.5, "M16 × 1.5": 14.5,
    "M18 × 1.5": 16.5, "M20 × 1.5": 18.5, "M22 × 1.5": 20.5, "M24 × 2": 22,
}

# OSG Europe forming-tap 6HX windows, millimetres.
# Coarse metric and the small sizes: FORMING TAPS-M.pdf.
# UNC: FORMING TAPS-UNC.pdf. UNF: FORMING TAPS-UNF.pdf.
# Metric fine: the 2020 pilot-hole poster, forming-tap MF column.
OSG_FORM_RANGE_MM = {
    "#5-40 UNC": (2.86, 2.93), "#6-32 UNC": (3.09, 3.17), "#8-32 UNC": (3.76, 3.84),
    "#10-24 UNC": (4.26, 4.35), "1/4-20 UNC": (5.66, 5.76), "5/16-18 UNC": (7.18, 7.29),
    "3/8-16 UNC": (8.66, 8.78), "7/16-14 UNC": (10.12, 10.27), "1/2-13 UNC": (11.62, 11.78),
    "9/16-12 UNC": (13.14, 13.28), "5/8-11 UNC": (14.61, 14.76), "3/4-10 UNC": (17.65, 17.80),
    "7/8-9 UNC": (20.66, 20.84), "1-8 UNC": (23.63, 23.84),
    "#6-40 UNF": (3.19, 3.26), "#10-32 UNF": (4.41, 4.47), "1/4-28 UNF": (5.87, 5.94),
    "5/16-24 UNF": (7.39, 7.47), "3/8-24 UNF": (8.98, 9.06), "7/16-20 UNF": (10.45, 10.55),
    "1/2-20 UNF": (12.04, 12.14), "9/16-18 UNF": (13.56, 13.64), "5/8-18 UNF": (15.15, 15.23),
    "3/4-16 UNF": (18.22, 18.30), "7/8-14 UNF": (21.27, 21.38), "1-12 UNF": (24.26, 24.37),
    "M2 × 0.4": (1.82, 1.84), "M2.5 × 0.45": (2.31, 2.34), "M3 × 0.5": (2.77, 2.81),
    "M3.5 × 0.6": (3.23, 3.27), "M4 × 0.7": (3.66, 3.72), "M5 × 0.8": (4.61, 4.68),
    "M6 × 1": (5.51, 5.59), "M8 × 1.25": (7.37, 7.45), "M10 × 1.5": (9.24, 9.33),
    "M12 × 1.75": (11.10, 11.20), "M14 × 2": (12.96, 13.08), "M16 × 2": (14.96, 15.08),
    "M18 × 2.5": (16.66, 16.81), "M20 × 2.5": (18.66, 18.81), "M22 × 2.5": (20.66, 20.81),
    "M24 × 3": (22.39, 22.56),
    "M6 × 0.75": (5.65, 5.71), "M8 × 1": (7.51, 7.59), "M10 × 1.25": (9.37, 9.45),
    "M10 × 1": (9.51, 9.59), "M12 × 1.5": (11.25, 11.34), "M12 × 1.25": (11.39, 11.46),
    "M14 × 1.5": (13.25, 13.34), "M16 × 1.5": (15.25, 15.34), "M18 × 1.5": (17.25, 17.34),
    "M20 × 1.5": (19.25, 19.34), "M22 × 1.5": (21.25, 21.34),
}


def published_drill(designation: str, form: bool, major: float, pitch: float):
    if not form:
        mm = OSG_CUT_MM[designation]
        return mm_name(mm), mm / MM_PER_INCH
    window = OSG_FORM_RANGE_MM.get(designation)
    if window is not None:
        mm = range_midpoint_mm(window[0], window[1])
        return mm_name(mm), mm / MM_PER_INCH
    calc_mm = hole(major, pitch, FORM_TARGET, True) * MM_PER_INCH
    mm = round_hundredth(calc_mm)
    return mm_name(mm), mm / MM_PER_INCH


def inch_rows(series_key: str, series_label: str, threads):
    rows = []
    for size, major, tpi in threads:
        pitch = 1 / tpi
        designation = f"{size}-{tpi} {series_label}"
        token = size.replace("#", "").replace("/", "_")
        for form, style in ((False, "cut"), (True, "form")):
            target = FORM_TARGET if form else CUT_TARGET
            calc = hole(major, pitch, target, form)
            name, drill = published_drill(designation, form, major, pitch)
            rows.append({
                "id": f"{series_key}-{style}-{token}-{tpi}",
                "series": series_key,
                "style": style,
                "designation": designation,
                "majorInches": major,
                "pitchInches": pitch,
                "targetPercent": target,
                "calcInches": calc,
                "drillName": name,
                "drillInches": drill,
                "actualPercent": percent_of(major, pitch, drill, form),
                "metric": False,
            })
    return rows


def metric_rows(series_key: str, threads):
    rows = []
    for major_mm, pitch_mm in threads:
        major = major_mm / MM_PER_INCH
        pitch = pitch_mm / MM_PER_INCH
        designation = f"M{trim_number(major_mm)} × {trim_number(pitch_mm)}"
        for form, style in ((False, "cut"), (True, "form")):
            target = FORM_TARGET if form else CUT_TARGET
            calc = hole(major, pitch, target, form)
            name, drill = published_drill(designation, form, major, pitch)
            rows.append({
                "id": f"{series_key}-{style}-M{trim_number(major_mm)}x{trim_number(pitch_mm)}",
                "series": "metricCoarse" if series_key == "mc" else "metricFine",
                "style": style,
                "designation": designation,
                "majorInches": major,
                "pitchInches": pitch,
                "targetPercent": target,
                "calcInches": calc,
                "drillName": name,
                "drillInches": drill,
                "actualPercent": percent_of(major, pitch, drill, form),
                "metric": True,
            })
    return rows


def build_rows():
    return (
        inch_rows("unc", "UNC", UNC)
        + inch_rows("unf", "UNF", UNF)
        + metric_rows("mc", METRIC_COARSE)
        + metric_rows("mf", METRIC_FINE)
    )


def main():
    rows = build_rows()
    root = Path(__file__).resolve().parents[1]
    fixture = root / "Packages/MachinistCore/Tests/MachinistCoreTests/Fixtures/expected_chart.json"
    payload = {
        "cutDivisor": CUT_DIVISOR,
        "formFactor": FORM_FACTOR,
        "cutTarget": CUT_TARGET,
        "formTarget": FORM_TARGET,
        "rows": rows,
    }
    fixture.write_text(json.dumps(payload, indent=2) + "\n")
    print(f"wrote {fixture} ({len(rows)} rows)")

    print("\n== OSG 75% inch diameters vs 76.98 formula ==")
    for row in rows:
        if row["style"] != "cut" or row["metric"]:
            continue
        published = OSG_75_INCH.get(row["designation"])
        if published is None:
            continue
        rounded = round(row["calcInches"] + 1e-12, 4)
        flag = "OK" if abs(rounded - published) <= 0.00005 else "DIFF"
        if flag != "OK":
            print(f"  {flag} {row['designation']}: ours {rounded:.4f} osg {published:.4f}")
    print("  (silent means every transcribed OSG 75% cell matches at 4 decimals)")

    print("\n== Cut drill vs published consensus ==")
    for row in rows:
        if row["style"] != "cut":
            continue
        published = PUBLISHED_CUT_DRILL.get(row["designation"])
        if published is None:
            print(f"  NO REF {row['designation']}: ours {row['drillName']} calc {row['calcInches']:.5f} in actual {row['actualPercent']:.2f}%")
            continue
        if published != row["drillName"]:
            print(
                f"  DIFFER {row['designation']}: ours {row['drillName']} "
                f"({row['actualPercent']:.1f}%) published {published} "
                f"calc_in {row['calcInches']:.5f}"
            )

    print("\n== Form rows with a published note ==")
    for row in rows:
        if row["style"] != "form":
            continue
        note = FORM_REFERENCES.get(row["designation"])
        if not note:
            continue
        calc_mm = row["calcInches"] * MM_PER_INCH
        drill_mm = row["drillInches"] * MM_PER_INCH
        print(
            f"  {row['designation']}: calc {calc_mm:.3f} mm / {row['calcInches']:.4f} in, "
            f"drill {row['drillName']} ({drill_mm:.3f} mm), actual {row['actualPercent']:.1f}%. {note}"
        )


if __name__ == "__main__":
    main()
