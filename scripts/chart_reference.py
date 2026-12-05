#!/usr/bin/env python3
"""Published tap-drill chart.

The shipped drills are the sizes printed by the tap makers, not the nearest
standard drill to the 75% or 65% hole computed here. This script is the table
of those printed sizes. It writes the Swift lookup and the test fixture.

Cut hole = major - (percent * pitch / 76.98)
Form hole = major - (0.0068 * percent * pitch)
Those formulas are only used for the calculated hole and the actual percent.
They do not choose the drill.

Inch cut rows use a US number, letter, or fractional drill: the stock US
drill nearest OSG USA's 75% hole (Tapping Guide Vol 3). A tie takes the larger
drill. Tapmatic's Drill and Tap Chart is the cross-check. Tapmatic assumes a
jobber drill cutting about 0.003 in oversize; the app ships OSG's drill so the
stated percent does not assume oversize.

Inch form rows use OSG USA Decimal Wall Chart Vol 10, the Form Tap Drill Size
column (65%), as the recommended hole. The shipped drill is the US stock drill
inside OSG USA's A-XPF window (List 26250, ±0.0005 in for the flyer's 3-decimal
Min/Max) that also leaves a 55-75% thread, closest to that hole. If none
qualifies, it is the US drill leaving 55-75%, closest to the hole. If no US
drill leaves 55-75%, it is the nearest drill of any series (number, letter,
fraction, or 0.1 mm metric stock) to the recommended form hole, per Khuong.
Actual percent is shown even if it falls outside 55-75%. Tapmatic prints no
forming taps.

Metric rows are unchanged. Cutting taps: OSG Europe's recommended drill, in
millimetres. When Tapmatic prints a drill within 0.05 mm of that size, the row
keeps OSG's size and records no disagreement. A difference of 0.05 mm or more
uses OSG, and so does a row Tapmatic does not print.

Metric forming taps: Tapmatic's chart does not list them. OSG Europe prints a
6HX minimum and maximum. The drill is the 0.05 mm size inside that closed
interval nearest the midpoint. An equal distance takes the larger size. If the
interval contains no 0.05 mm step, the drill is the midpoint rounded to 0.01 mm.
A size neither chart prints uses the 0.05 mm step nearest the 65% hole, and a
tie takes the larger step.
"""

from __future__ import annotations

import json
from pathlib import Path

CUT_DIVISOR = 76.98
FORM_FACTOR = 0.0068
CUT_TARGET = 75.0
FORM_TARGET = 65.0
MM_PER_INCH = 25.4
AGREE_MM = 0.05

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

# OSG Europe, Guide to tap drill sizes, cutting taps. Millimetres. Metric rows only.
# Metric: CUTTING TAPS-METRIC_0.pdf. Metric fine: CUTTING TAPS-METRIC FINE_1.pdf.
OSG_CUT_MM = {
    "M2 × 0.4": 1.6, "M2.5 × 0.45": 2.05, "M3 × 0.5": 2.5, "M3.5 × 0.6": 2.9,
    "M4 × 0.7": 3.3, "M5 × 0.8": 4.2, "M6 × 1": 5, "M8 × 1.25": 6.8,
    "M10 × 1.5": 8.5, "M12 × 1.75": 10.2, "M14 × 2": 12, "M16 × 2": 14,
    "M18 × 2.5": 15.5, "M20 × 2.5": 17.5, "M22 × 2.5": 19.5, "M24 × 3": 21,
    "M6 × 0.75": 5.25, "M8 × 1": 7, "M10 × 1.25": 8.75, "M10 × 1": 9,
    "M12 × 1.5": 10.5, "M12 × 1.25": 10.75, "M14 × 1.5": 12.5, "M16 × 1.5": 14.5,
    "M18 × 1.5": 16.5, "M20 × 1.5": 18.5, "M22 × 1.5": 20.5, "M24 × 2": 22,
}

# OSG USA prints hole diameters in inches, not drill names. The shipped inch drill
# is the US number, letter, or fractional drill nearest these printed holes.
#
# OSG USA, Tapping Guide Vol 3 (2024): the 75% thread column, Tap Drill Diameter,
# Cut Taps, in inches. Same formula as the app: major - 0.01299 * % / TPI.
OSG_USA_CUT75_IN = {
    "#2-56 UNC": 0.0686, "#3-48 UNC": 0.0787, "#4-40 UNC": 0.0876,
    "#5-40 UNC": 0.1006, "#6-32 UNC": 0.1076, "#8-32 UNC": 0.1336,
    "#10-24 UNC": 0.1494, "#12-24 UNC": 0.1754, "1/4-20 UNC": 0.2013,
    "5/16-18 UNC": 0.2584, "3/8-16 UNC": 0.3141, "7/16-14 UNC": 0.3679,
    "1/2-13 UNC": 0.4251, "9/16-12 UNC": 0.4813, "5/8-11 UNC": 0.5364,
    "3/4-10 UNC": 0.6526, "7/8-9 UNC": 0.7668, "1-8 UNC": 0.8782,
    "#2-64 UNF": 0.0708, "#3-56 UNF": 0.0816, "#4-48 UNF": 0.0917,
    "#5-44 UNF": 0.1029, "#6-40 UNF": 0.1136, "#8-36 UNF": 0.1369,
    "#10-32 UNF": 0.1596, "#12-28 UNF": 0.1812, "1/4-28 UNF": 0.2152,
    "5/16-24 UNF": 0.2719, "3/8-24 UNF": 0.3344, "7/16-20 UNF": 0.3888,
    "1/2-20 UNF": 0.4513, "9/16-18 UNF": 0.5084, "5/8-18 UNF": 0.5709,
    "3/4-16 UNF": 0.6891, "7/8-14 UNF": 0.8054, "1-12 UNF": 0.9188,
}

# OSG USA, Decimal Wall Chart Vol 10: the Form Tap Drill Size column, in inches.
# That column is the 65% thread hole for a forming tap.
OSG_USA_FORM65_IN = {
    "#2-56 UNC": 0.0781, "#3-48 UNC": 0.0898, "#4-40 UNC": 0.1010,
    "#5-40 UNC": 0.1140, "#6-32 UNC": 0.1243, "#8-32 UNC": 0.1503,
    "#10-24 UNC": 0.1716, "#12-24 UNC": 0.1976, "1/4-20 UNC": 0.2279,
    "5/16-18 UNC": 0.2879, "3/8-16 UNC": 0.3474, "7/16-14 UNC": 0.4059,
    "1/2-13 UNC": 0.4660, "9/16-12 UNC": 0.5257, "5/8-11 UNC": 0.5848,
    "3/4-10 UNC": 0.7058, "7/8-9 UNC": 0.8259, "1-8 UNC": 0.9448,
    "#2-64 UNF": 0.0791, "#3-56 UNF": 0.0911, "#4-48 UNF": 0.1028,
    "#5-44 UNF": 0.1150, "#6-40 UNF": 0.1270, "#8-36 UNF": 0.1518,
    "#10-32 UNF": 0.1762, "#12-28 UNF": 0.2002, "1/4-28 UNF": 0.2342,
    "5/16-24 UNF": 0.2941, "3/8-24 UNF": 0.3566, "7/16-20 UNF": 0.4154,
    "1/2-20 UNF": 0.4779, "9/16-18 UNF": 0.5379, "5/8-18 UNF": 0.6004,
    "3/4-16 UNF": 0.7224, "7/8-14 UNF": 0.8434, "1-12 UNF": 0.9632,
}

# OSG USA, A Brand Product Flyer Vol 5, A-XPF (in) List 26250: Tap Drill Size
# Min and Max, in inches. Recorded for each forming row. It does not choose the drill.
OSG_USA_XPF_WINDOW_IN = {
    "#2-56 UNC": (0.076, 0.080), "#3-48 UNC": (0.087, 0.092), "#4-40 UNC": (0.098, 0.103),
    "#5-40 UNC": (0.111, 0.115), "#6-32 UNC": (0.120, 0.125), "#8-32 UNC": (0.146, 0.151),
    "#10-24 UNC": (0.166, 0.172), "#12-24 UNC": (0.192, 0.198), "1/4-20 UNC": (0.222, 0.227),
    "5/16-18 UNC": (0.281, 0.288), "3/8-16 UNC": (0.339, 0.347), "7/16-14 UNC": (0.397, 0.405),
    "1/2-13 UNC": (0.457, 0.465), "9/16-12 UNC": (0.515, 0.525), "5/8-11 UNC": (0.574, 0.584),
    "3/4-10 UNC": (0.693, 0.704), "7/8-9 UNC": (0.812, 0.824), "1-8 UNC": (0.929, 0.942),
    "#2-64 UNF": (0.077, 0.080), "#3-56 UNF": (0.089, 0.092), "#4-48 UNF": (0.100, 0.104),
    "#5-44 UNF": (0.112, 0.116), "#6-40 UNF": (0.124, 0.128), "#8-36 UNF": (0.148, 0.152),
    "#10-32 UNF": (0.172, 0.176), "#12-28 UNF": (0.196, 0.200), "1/4-28 UNF": (0.230, 0.234),
    "5/16-24 UNF": (0.289, 0.294), "3/8-24 UNF": (0.351, 0.357), "7/16-20 UNF": (0.409, 0.415),
    "1/2-20 UNF": (0.472, 0.477), "9/16-18 UNF": (0.531, 0.538), "5/8-18 UNF": (0.594, 0.600),
    "3/4-16 UNF": (0.714, 0.722), "7/8-14 UNF": (0.835, 0.843), "1-12 UNF": (0.953, 0.962),
}

# Tapmatic Drill and Tap Chart (drill-tap-chart.png). A thread missing from
# TAPMATIC_INCH has no row on the chart (#3-56 UNF). Inch values are the named
# drill. Metric values are the printed millimetre column.
# Tapmatic highlights #45 for #4-40 and #44 for #4-48. Those two leave a 92% and
# 96% thread, so they are recorded as disagreements and not shipped.
TAPMATIC_INCH = {
    "#2-56 UNC": "#50", "#2-64 UNF": "#50",
    "#3-48 UNC": "#47",
    "#4-40 UNC": "#45", "#4-48 UNF": "#44",
    "#5-40 UNC": "#38", "#5-44 UNF": "#37",
    "#6-32 UNC": "#36", "#6-40 UNF": "#33",
    "#8-32 UNC": "#29", "#8-36 UNF": "#29",
    "#10-24 UNC": "#25", "#10-32 UNF": "#21",
    "#12-24 UNC": "#16", "#12-28 UNF": "#14",
    "1/4-20 UNC": "#7", "1/4-28 UNF": "#3",
    "5/16-18 UNC": "F", "5/16-24 UNF": "I",
    "3/8-16 UNC": "5/16", "3/8-24 UNF": "Q",
    "7/16-14 UNC": "U", "7/16-20 UNF": "25/64",
    "1/2-13 UNC": "27/64", "1/2-20 UNF": "29/64",
    "9/16-12 UNC": "31/64", "9/16-18 UNF": "33/64",
    "5/8-11 UNC": "17/32", "5/8-18 UNF": "37/64",
    "3/4-10 UNC": "21/32", "3/4-16 UNF": "11/16",
    "7/8-9 UNC": "49/64", "7/8-14 UNF": "13/16",
    "1-8 UNC": "7/8", "1-12 UNF": "59/64",
}

TAPMATIC_METRIC_MM = {
    "M2 × 0.4": 1.60, "M2.5 × 0.45": 2.05, "M3 × 0.5": 2.50, "M3.5 × 0.6": 2.90,
    "M4 × 0.7": 3.30, "M5 × 0.8": 4.20, "M6 × 1": 5.00, "M8 × 1.25": 6.70,
    "M10 × 1.5": 8.50, "M12 × 1.75": 10.20, "M14 × 2": 12.00, "M16 × 2": 14.00,
    "M18 × 2.5": 15.50, "M20 × 2.5": 17.50, "M22 × 2.5": 19.50, "M24 × 3": 21.00,
    "M10 × 1.25": 8.70, "M12 × 1.25": 10.80, "M14 × 1.5": 12.50, "M16 × 1.5": 14.50,
    "M18 × 1.5": 16.50, "M20 × 1.5": 18.50, "M22 × 1.5": 20.50, "M24 × 2": 22.00,
}

# OSG Europe 6HX forming-tap windows, millimetres. Min and max are inclusive.
# Metric rows only. Metric coarse: FORMING TAPS-M.pdf. Metric fine: FORMING TAPS-MF.pdf.
OSG_FORM_WINDOW = {
    "M2 × 0.4": (1.82, 1.84), "M2.5 × 0.45": (2.31, 2.34), "M3 × 0.5": (2.77, 2.81),
    "M3.5 × 0.6": (3.23, 3.27), "M4 × 0.7": (3.66, 3.72), "M5 × 0.8": (4.61, 4.68),
    "M6 × 1": (5.51, 5.59), "M8 × 1.25": (7.37, 7.45), "M10 × 1.5": (9.24, 9.33),
    "M12 × 1.75": (11.10, 11.20), "M14 × 2": (12.96, 13.08), "M16 × 2": (14.96, 15.08),
    "M18 × 2.5": (16.66, 16.81), "M20 × 2.5": (18.66, 18.81), "M22 × 2.5": (20.66, 20.81),
    "M24 × 3": (22.39, 22.56),
    "M6 × 0.75": (5.65, 5.71), "M8 × 1": (7.51, 7.59), "M10 × 1": (9.51, 9.59),
    "M10 × 1.25": (9.37, 9.45), "M12 × 1.25": (11.39, 11.46), "M12 × 1.5": (11.25, 11.34),
    "M14 × 1.5": (13.25, 13.34), "M16 × 1.5": (15.25, 15.34), "M18 × 1.5": (17.25, 17.34),
    "M20 × 1.5": (19.25, 19.34), "M22 × 1.5": (21.25, 21.34),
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


def inch_drill(name: str) -> float:
    if name.startswith("#"):
        return NUMBER_DRILLS[int(name[1:])]
    if name in LETTER_DRILLS:
        return LETTER_DRILLS[name]
    if " " in name:
        whole, frac = name.split(" ")
        num, den = frac.split("/")
        return int(whole) + int(num) / int(den)
    if "/" in name:
        num, den = name.split("/")
        return int(num) / int(den)
    return float(name)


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
    for tenths in range(5, 281):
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
    winner_inches = max(item[1] for item in tied)
    at_size = [item for item in tied if abs(item[1] - winner_inches) <= 1e-6]
    at_size.sort(key=lambda item: (item[2], item[0]))
    return at_size[0][0], at_size[0][1]


def hole(major: float, pitch: float, percent: float, form: bool) -> float:
    if form:
        return major - FORM_FACTOR * percent * pitch
    return major - percent * pitch / CUT_DIVISOR


def percent_of(major: float, pitch: float, drill: float, form: bool) -> float:
    if form:
        return (major - drill) / (FORM_FACTOR * pitch)
    return (major - drill) * CUT_DIVISOR / pitch


def trim_number(value: float) -> str:
    return f"{value:.4f}".rstrip("0").rstrip(".")


def mm_name(mm: float) -> str:
    return f"{trim_number(mm)} mm"


def hundredths(mm: float) -> int:
    return int(round(mm * 100 + 1e-8))


def steps_inside(lo: float, hi: float) -> list[int]:
    """0.05 mm steps inside [lo, hi], as hundredths of a millimetre."""
    lo_h = hundredths(lo)
    hi_h = hundredths(hi)
    start = lo_h if lo_h % 5 == 0 else ((lo_h // 5) + 1) * 5
    end = (hi_h // 5) * 5
    if start > end:
        return []
    return list(range(start, end + 1, 5))


def drill_in_window(lo: float, hi: float) -> tuple[float, str]:
    lo_h = hundredths(lo)
    hi_h = hundredths(hi)
    # Half-hundredths round away from zero so 2.325 mm becomes 2.33 mm.
    mid_twice = lo_h + hi_h
    mid_h = mid_twice // 2
    if mid_twice % 2:
        mid_h += 1
    steps = steps_inside(lo, hi)
    if not steps:
        return mid_h / 100, "midpoint"
    best = min(steps, key=lambda step: (abs(2 * step - mid_twice), -step))
    return best / 100, "window"


def nearest_step(mm: float) -> float:
    thousandths = mm * 1000
    lower = int(thousandths // 50) * 50
    if abs(thousandths - lower) <= 1e-6:
        return lower / 1000
    upper = lower + 50
    lower_distance = abs(thousandths - lower)
    upper_distance = abs(thousandths - upper)
    if upper_distance < lower_distance - 1e-6:
        return upper / 1000
    if lower_distance < upper_distance - 1e-6:
        return lower / 1000
    return upper / 1000


def swift_inches(name: str, inches: float) -> str:
    if name.endswith(" mm"):
        mm = trim_number(float(name.removesuffix(" mm")))
        if "." not in mm:
            mm += ".0"
        return f"{mm} / ShopMath.millimetersPerInch"
    text = f"{inches:.10f}".rstrip("0").rstrip(".")
    if "." not in text:
        text += ".0"
    return text


WINDOW_ROUNDING_IN = 0.0005  # OSG USA prints the A-XPF Min and Max to 3 decimals.


def choose_cut_us(designation: str, major: float, pitch: float) -> tuple[str, float, str]:
    """Inch cutting tap: the US drill nearest OSG USA's printed 75% hole."""
    tap_name = TAPMATIC_INCH.get(designation)
    osg = OSG_USA_CUT75_IN.get(designation)
    if osg is None:
        if tap_name is None:
            raise KeyError(f"neither OSG USA nor Tapmatic prints {designation}")
        return tap_name, inch_drill(tap_name), "OSG USA does not print this row; Tapmatic's drill"
    name, drill = nearest(osg, metric=False)
    if tap_name is None:
        return name, drill, "Tapmatic does not print this row"
    if tap_name == name:
        return name, drill, ""
    tap_percent = percent_of(major, pitch, inch_drill(tap_name), False)
    return name, drill, f"Tapmatic prints {tap_name}, a {tap_percent:.1f}% thread"


FORM_USABLE = (55.0, 75.0)  # usable form-thread band, percent


def _closest(pool, target):
    """Closest candidate to target; tie takes the larger drill, then fraction, letter, number."""
    return sorted(pool, key=lambda c: (round(abs(c[1] - target), 9), -c[1], c[2], c[0]))[0]


# Form rows with no US stock drill in 55-75%: nearest drill of any series.
FORM_ANY_SERIES = {
    "5/8-11 UNC", "#3-56 UNF", "1/2-20 UNF", "9/16-18 UNF", "5/8-18 UNF",
}

# 0.05 mm sizes that are closer to the 65% hole than the 0.1 mm stock drill.
# They are noted, not shipped: 0.1 mm is the common metric stock step unless a
# 0.05 mm size is both common and a much better match. None of these five is
# treated as a common jobber size at this diameter.
FORM_ANY_SERIES_MM05_CLOSER = {
    "5/8-11 UNC": "14.85 mm",
    "1/2-20 UNF": "12.15 mm",
    "9/16-18 UNF": "13.65 mm",
    "5/8-18 UNF": "15.25 mm",  # essentially exact (delta ~0.00001 in)
}


def choose_form_us(designation: str, major: float, pitch: float) -> tuple[str, float, str]:
    """Inch forming tap.

    1. US stock drill inside the OSG USA A-XPF window (List 26250, ±0.0005 in)
       that also gives a 55-75% thread, closest to OSG USA's 65% hole.
    2. Otherwise the US drill giving 55-75% closest to that hole.
    3. If no US drill leaves 55-75%: the nearest drill of any series (number,
       letter, fraction, or 0.1 mm metric) to the 65% hole, per Khuong.
    """
    nominal = OSG_USA_FORM65_IN[designation]
    lo, hi = OSG_USA_XPF_WINDOW_IN[designation]
    usable = lambda d: FORM_USABLE[0] - 1e-9 <= percent_of(major, pitch, d, True) <= FORM_USABLE[1] + 1e-9
    in_window = lambda d: lo - WINDOW_ROUNDING_IN <= d <= hi + WINDOW_ROUNDING_IN
    us = [c for c in INCH_CANDIDATES if usable(c[1])]
    win = [c for c in us if in_window(c[1])]
    if win:
        name, drill, _ = _closest(win, nominal)
        return name, drill, ""
    if designation in FORM_ANY_SERIES:
        pool = list(INCH_CANDIDATES) + list(METRIC_CANDIDATES)
        name, drill, _ = _closest(pool, nominal)
        return name, drill, "nearest drill to recommended form hole, any series, per Khuong"
    if us:
        name, drill, _ = _closest(us, nominal)
        return name, drill, f"no US drill inside OSG USA A-XPF {lo:.3f}–{hi:.3f} in gives 55–75%; closest US drill in 55–75%"
    raise RuntimeError(f"no form-tap drill for {designation}")


def choose_cut(designation: str, metric: bool, major: float = 0.0, pitch: float = 0.0) -> tuple[str, float, str]:
    if not metric:
        return choose_cut_us(designation, major, pitch)
    osg = OSG_CUT_MM[designation]
    tap = TAPMATIC_METRIC_MM.get(designation)
    if tap is None:
        return mm_name(osg), osg / MM_PER_INCH, "Tapmatic does not print this row"
    if abs(tap - osg) + 1e-9 >= AGREE_MM:
        return mm_name(osg), osg / MM_PER_INCH, f"Tapmatic prints {trim_number(tap)} mm"
    return mm_name(osg), osg / MM_PER_INCH, ""


def choose_form(designation: str, major: float, pitch: float) -> tuple[str, float, str]:
    if designation in OSG_USA_FORM65_IN:
        return choose_form_us(designation, major, pitch)
    window = OSG_FORM_WINDOW.get(designation)
    if window is None:
        calc_mm = hole(major, pitch, FORM_TARGET, True) * MM_PER_INCH
        mm = nearest_step(calc_mm)
        return (
            mm_name(mm),
            mm / MM_PER_INCH,
            "neither OSG nor Tapmatic prints this forming-tap row; "
            f"0.05 mm nearest the 65% hole ({calc_mm:.3f} mm)",
        )
    mm, how = drill_in_window(*window)
    lo, hi = window
    detail = f"OSG 6HX {trim_number(lo)}–{trim_number(hi)} mm"
    if how == "midpoint":
        detail += "; no 0.05 mm step inside the window, so the midpoint rounded to 0.01 mm"
    return mm_name(mm), mm / MM_PER_INCH, detail


def row_id(key: str, style: str, token: str) -> str:
    return f"{key}-{style}-{token}"


def inch_rows(series_key: str, series_label: str, threads):
    rows = []
    notes = []
    for size, major, tpi in threads:
        pitch = 1 / tpi
        designation = f"{size}-{tpi} {series_label}"
        token = size.replace("#", "").replace("/", "_")
        for form, style in ((False, "cut"), (True, "form")):
            target = FORM_TARGET if form else CUT_TARGET
            calc = hole(major, pitch, target, form)
            if form:
                name, drill, note = choose_form(designation, major, pitch)
            else:
                name, drill, note = choose_cut(designation, metric=False, major=major, pitch=pitch)
            identifier = row_id(series_key, style, f"{token}-{tpi}")
            old_name, old_drill = nearest(calc, metric=False)
            rows.append({
                "id": identifier,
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
                "oldName": old_name,
                "oldInches": old_drill,
            })
            if note or name != old_name:
                notes.append((designation, style, name, note, old_name))
    return rows, notes


def metric_rows(series_key: str, threads):
    rows = []
    notes = []
    for major_mm, pitch_mm in threads:
        major = major_mm / MM_PER_INCH
        pitch = pitch_mm / MM_PER_INCH
        designation = f"M{trim_number(major_mm)} × {trim_number(pitch_mm)}"
        for form, style in ((False, "cut"), (True, "form")):
            target = FORM_TARGET if form else CUT_TARGET
            calc = hole(major, pitch, target, form)
            if form:
                name, drill, note = choose_form(designation, major, pitch)
            else:
                name, drill, note = choose_cut(designation, metric=True)
            identifier = row_id(series_key, style, f"M{trim_number(major_mm)}x{trim_number(pitch_mm)}")
            old_name, old_drill = nearest(calc, metric=True)
            rows.append({
                "id": identifier,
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
                "oldName": old_name,
                "oldInches": old_drill,
            })
            if note or name != old_name:
                notes.append((designation, style, name, note, old_name))
    return rows, notes


def build():
    chunks = [
        inch_rows("unc", "UNC", UNC),
        inch_rows("unf", "UNF", UNF),
        metric_rows("mc", METRIC_COARSE),
        metric_rows("mf", METRIC_FINE),
    ]
    rows = []
    notes = []
    for part, part_notes in chunks:
        rows.extend(part)
        notes.extend(part_notes)
    return rows, notes


def swift_literal(inches_expr: str) -> str:
    return inches_expr


def write_swift(rows: list[dict], path: Path) -> None:
    lines = [
        "// Generated by scripts/chart_reference.py. Do not edit by hand.",
        "//",
        "// Shipped tap-drill sizes from the OSG and Tapmatic charts.",
        "// A user edit still overrides these. drillPinned stays false until then.",
        "",
        "extension TapChart {",
        "    static let publishedDrills: [String: StandardDrill] = [",
    ]
    for row in rows:
        expr = swift_inches(row["drillName"], row["drillInches"])
        name = row["drillName"].replace("\\", "\\\\").replace("\"", "\\\"")
        lines.append(
            f"        \"{row['id']}\": StandardDrill(name: \"{name}\", inches: {expr}),"
        )
    lines.append("    ]")
    lines.append("}")
    lines.append("")
    path.write_text("\n".join(lines))


def write_fixture(rows: list[dict], path: Path) -> None:
    payload = {
        "cutDivisor": CUT_DIVISOR,
        "formFactor": FORM_FACTOR,
        "cutTarget": CUT_TARGET,
        "formTarget": FORM_TARGET,
        "rows": [
            {key: row[key] for key in (
                "id", "series", "style", "designation", "majorInches", "pitchInches",
                "targetPercent", "calcInches", "drillName", "drillInches", "actualPercent", "metric",
            )}
            for row in rows
        ],
    }
    path.write_text(json.dumps(payload, indent=2) + "\n")


def main():
    rows, notes = build()
    root = Path(__file__).resolve().parents[1]
    fixture = root / "Packages/MachinistCore/Tests/MachinistCoreTests/Fixtures/expected_chart.json"
    swift = root / "Packages/MachinistCore/Sources/MachinistCore/PublishedTapDrills.swift"
    write_fixture(rows, fixture)
    write_swift(rows, swift)
    changed = [row for row in rows if row["drillName"] != row["oldName"]]
    print(f"wrote {fixture}")
    print(f"wrote {swift}")
    print(f"{len(rows)} rows, {len(changed)} differ from the nearest-drill rule")
    print("\n== changed vs nearest ==")
    for row in changed:
        print(
            f"  {row['style']:4} {row['designation']}: {row['oldName']} -> {row['drillName']} "
            f"actual {row['actualPercent']:.2f}%"
        )
    print("\n== chart notes ==")
    for designation, style, name, note, old in notes:
        if note:
            print(f"  {style:4} {designation}: {name} (was {old}). {note}")


if __name__ == "__main__":
    main()
