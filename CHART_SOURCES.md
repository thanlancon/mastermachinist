# Tap drill chart sources

Shipped drills come from the OSG and Tapmatic charts. They are not cutting speeds. Inch rows use a US number, letter, or fraction drill, except five form rows that use a 0.1 mm metric drill as the nearest of any series. Metric rows use a millimetre drill.

The calculated hole and the actual percent still use the formulas below. Only the drill selection changed.

## Rules in the app

- The calculated hole for a cut tap uses **75%** thread: hole = major − (% × pitch / **76.98**).
- The calculated hole for a form tap uses **65%** thread: hole = major − (**0.0068** × % × pitch).
- Pitch and the major diameter are in the same unit. 76.98 is the percent form of the cut-tap constant. OSG USA prints the same relation as `major − 0.01299 × % / TPI`, and `1/76.98` differs from `0.01299` only past the sixth decimal. Those formulas choose the calculated hole and the actual percent. They do not choose the shipped drill.
- **Inch cut rows use a US number, letter, or fraction drill.** OSG USA prints hole diameters in inches and no drill names, so the shipped cut drill is the stock US drill nearest OSG USA's 75% hole. A tie takes the larger drill. The stock list is the number drills #1–#80, the letter drills A–Z, and the fractions in 1/64 in steps.
  - **Cut taps:** OSG USA, *Tapping Guide Vol 3*, the 75% thread column of Tap Drill Diameter, Cut Taps. All 36 UNC and UNF threads print there.
  - **Form taps:** OSG USA, *Decimal Wall Chart Vol 10*, the Form Tap Drill Size column (the 65% recommended hole). The shipped drill is the US drill inside OSG USA's A-XPF window (List 26250, ±0.0005 in for the flyer's 3-decimal Min/Max) that also leaves a 55–75% thread, closest to that hole. If none qualifies, it is the US drill leaving 55–75%, closest to the hole. If no US drill leaves 55–75%, it is the nearest drill of any series (number, letter, fraction, or 0.1 mm metric stock) to the recommended form hole, per Khuong (4 Dec 2026, 8:02 PM America/New_York). Those rows are marked "nearest drill to recommended form hole, any series, per Khuong". Actual percent is shown even if it falls outside 55–75%. A 0.05 mm metric size that is closer is noted, not shipped, unless it is a common stock size and a much better match.
  - **Tapmatic's Drill and Tap Chart** names a US drill for 35 of the 36 cut threads. It would supply a row OSG USA does not print. OSG USA prints every row, so it supplies none. Where Tapmatic names a different drill it is listed below and not shipped. Tapmatic prints no forming taps.
- **Metric rows are unchanged.** Cutting taps use the recommended drill OSG Europe prints, including **0.05 mm** sizes (M2.5×0.45 is 2.05 mm, M12×1.75 is 10.2 mm). Tapmatic's chart prints millimetres for metric threads. A difference of 0.05 mm or more is a disagreement and the row uses OSG's size, as does a row Tapmatic does not print.
- **Metric forming taps.** OSG Europe prints a 6HX minimum and maximum, not one drill. The shipped drill is the 0.05 mm size inside that closed interval nearest the midpoint. An equal distance takes the larger size. M2×0.4 (1.82–1.84 mm) and M2.5×0.45 (2.31–2.34 mm) contain no 0.05 mm step, so those two rows use the midpoint rounded to 0.01 mm (1.83 mm and 2.33 mm). A size neither chart prints uses the 0.05 mm step nearest the 65% hole, and a tie takes the larger step (M24×2 only, below).
- The row shows the actual percent for the shipped drill, which often is not 75 or 65.
- 1 inch UNF is **1-12**, the pitch on both tap makers' charts. 1-14 is not shipped.
- Every row can still be edited, hidden, or replaced. A shop drill replaces the chart drill only when that row is edited.

`scripts/chart_reference.py` is the table of printed sizes. It writes `PublishedTapDrills.swift` and the fixture `swift test` checks. The app does not re-derive the drill at runtime.

## References

1. OSG USA, *Tapping Guide Vol 3: Tap Drill Sizes and Pitch Diameter Limits* (2024). The cut-tap formula and the 80/75/70/65/60% Tap Drill Diameter columns. The inch cut-tap drills use the 75% column. The guide prints diameters only. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1717093846/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Chart_-_Tap_Drill_Size_and_Pitch_Diameter_Limit_-_Vol_3_-_2024_-_IA.pdf>
2. OSG USA, *Decimal Wall Chart Vol 10*. Its Form Tap Drill Size column is the 65% hole for every UNC and UNF thread the app ships. Its UNC and UNF column is the 70% hole and matches the 70% column in Vol 3 and in the OSG USA Pocket Decimal Chart. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1721836644/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Chart_-_Decimal_Wall_Charts_-_Vol_10.pdf>
3. OSG USA, *Pocket Decimal Chart* (2022, reprint 2024). The decimal equivalents of the number, letter, and fraction drills, and the 70% inch tap drill sizes. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1717093714/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Pocket_Decimal_Chart_-_2022_-_Reprint_2024_-_IA.pdf>
4. OSG USA, *A Brand Product Flyer Vol 5*, A-XPF (in) List 26250. The Tap Drill Size Min and Max, in inches, for every UNC and UNF forming tap shipped. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1763397285/Literature/02%20-%20Flyers/01%20-%20Threading/OSG_-_Product_Flyer_-_Tap_-_A-Taps_-_Vol_5_-_Low-compressed.pdf>
5. OSG USA literature index. <https://osgtool.com/literature/charts/>
6. Tapmatic, *Drill and Tap Chart*, on the Drill Selection Chart page. Inch and metric cutting taps. The page says the chart assumes a jobber drill cutting about 0.003 in oversize. It does not list forming taps. <https://www.tapmatic.com/drill-selection-chart.php> and <https://www.tapmatic.com/uploads/images/technical_images/drill-tap-chart.png>
7. Tapmatic, *Tapping Formulas*. The same 0.01299 cut-tap constant and the form-tap constant 0.0068. <https://www.tapmatic.com/tapping-formulas.php>
8. OSG Europe, *Guide to tap drill sizes*. **Metric rows only.** Recommended drill sizes for cutting taps, and the 6HX minimum and maximum for forming taps. OSG Europe's UNC and UNF millimetre drills were used for inch rows through build 1 and are no longer used.
   - Metric cutting: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-METRIC_0.pdf>
   - Metric fine cutting: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-METRIC%20FINE_1.pdf>
   - Metric forming: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-M.pdf>
   - Metric fine forming: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-MF.pdf>

## Where OSG and Tapmatic disagree, inch cut taps

OSG USA decides. Tapmatic's drill is listed with the thread it leaves, using the same percent formula as the app.

| Thread | OSG USA (shipped) | Tapmatic US chart | Why OSG USA |
| --- | --- | --- | --- |
| #4-40 UNC | #43 (0.0890 in), 70.8% | #45 (0.0820 in), 92.4% if the hole is taken as the drill size | Tapmatic's #45 and #44 are not misprints. Tapmatic's chart assumes a jobber drill cutting about 0.003 in oversize, so the finished hole is larger than the named drill and the thread percent is lower than the 92%/96% computed from the drill diameter alone. The app ships OSG USA's #43 and #42 because they give the stated percent without assuming oversize. |
| #4-48 UNF | #42 (0.0935 in), 68.4% | #44 (0.0860 in), 96.1% if the hole is taken as the drill size | Same as #4-40: Tapmatic assumes about 0.003 in oversize. OSG's #42 is shipped so the stated percent does not assume oversize. |
| #3-56 UNF | #45 (0.0820 in), 73.3% | no row | Tapmatic does not print this thread. |

All other inch cut rows name the same drill on both charts. 4-40 and 4-48 are the only rows where Tapmatic's named drill differs. The percent next to Tapmatic's drill is computed from the drill diameter alone, without the 0.003 in oversize Tapmatic assumes.

## Inch cut taps

OSG USA's 75% hole is from *Tapping Guide Vol 3*. The shipped drill is the nearest US drill to it.

| Thread | OSG USA 75% hole (in) | Shipped drill | Decimal (in) | Actual % | Tapmatic US chart |
| --- | --- | --- | --- | --- | --- |
| #2-56 UNC | 0.0686 | #50 | 0.0700 | 69.0% | #50, agrees |
| #3-48 UNC | 0.0787 | #47 | 0.0785 | 75.7% | #47, agrees |
| #4-40 UNC | 0.0876 | #43 | 0.0890 | 70.8% | **#45 (92.4% thread), not shipped** |
| #5-40 UNC | 0.1006 | #38 | 0.1015 | 72.4% | #38, agrees |
| #6-32 UNC | 0.1076 | #36 | 0.1065 | 77.6% | #36, agrees |
| #8-32 UNC | 0.1336 | #29 | 0.1360 | 69.0% | #29, agrees |
| #10-24 UNC | 0.1494 | #25 | 0.1495 | 74.8% | #25, agrees |
| #12-24 UNC | 0.1754 | #16 | 0.1770 | 72.1% | #16, agrees |
| 1/4-20 UNC | 0.2013 | #7 | 0.2010 | 75.4% | #7, agrees |
| 5/16-18 UNC | 0.2584 | F | 0.2570 | 76.9% | F, agrees |
| 3/8-16 UNC | 0.3141 | 5/16 | 0.3125 | 77.0% | 5/16, agrees |
| 7/16-14 UNC | 0.3679 | U | 0.3680 | 74.9% | U, agrees |
| 1/2-13 UNC | 0.4251 | 27/64 | 0.4219 | 78.2% | 27/64, agrees |
| 9/16-12 UNC | 0.4813 | 31/64 | 0.4844 | 72.2% | 31/64, agrees |
| 5/8-11 UNC | 0.5364 | 17/32 | 0.5312 | 79.4% | 17/32, agrees |
| 3/4-10 UNC | 0.6526 | 21/32 | 0.6562 | 72.2% | 21/32, agrees |
| 7/8-9 UNC | 0.7668 | 49/64 | 0.7656 | 75.8% | 49/64, agrees |
| 1-8 UNC | 0.8782 | 7/8 | 0.8750 | 77.0% | 7/8, agrees |
| #2-64 UNF | 0.0708 | #50 | 0.0700 | 78.8% | #50, agrees |
| #3-56 UNF | 0.0816 | #45 | 0.0820 | 73.3% | no row |
| #4-48 UNF | 0.0917 | #42 | 0.0935 | 68.4% | **#44 (96.1% thread), not shipped** |
| #5-44 UNF | 0.1029 | #37 | 0.1040 | 71.1% | #37, agrees |
| #6-40 UNF | 0.1136 | #33 | 0.1130 | 77.0% | #33, agrees |
| #8-36 UNF | 0.1369 | #29 | 0.1360 | 77.6% | #29, agrees |
| #10-32 UNF | 0.1596 | #21 | 0.1590 | 76.4% | #21, agrees |
| #12-28 UNF | 0.1812 | #14 | 0.1820 | 73.3% | #14, agrees |
| 1/4-28 UNF | 0.2152 | #3 | 0.2130 | 79.8% | #3, agrees |
| 5/16-24 UNF | 0.2719 | I | 0.2720 | 74.8% | I, agrees |
| 3/8-24 UNF | 0.3344 | Q | 0.3320 | 79.4% | Q, agrees |
| 7/16-20 UNF | 0.3888 | 25/64 | 0.3906 | 72.2% | 25/64, agrees |
| 1/2-20 UNF | 0.4513 | 29/64 | 0.4531 | 72.2% | 29/64, agrees |
| 9/16-18 UNF | 0.5084 | 33/64 | 0.5156 | 65.0% | 33/64, agrees |
| 5/8-18 UNF | 0.5709 | 37/64 | 0.5781 | 65.0% | 37/64, agrees |
| 3/4-16 UNF | 0.6891 | 11/16 | 0.6875 | 77.0% | 11/16, agrees |
| 7/8-14 UNF | 0.8054 | 13/16 | 0.8125 | 67.4% | 13/16, agrees |
| 1-12 UNF | 0.9188 | 59/64 | 0.9219 | 72.2% | 59/64, agrees |

## Inch form taps

OSG USA's 65% form hole is from *Decimal Wall Chart Vol 10*. Rule, in order: (1) a US drill inside the A-XPF window (List 26250) that leaves a 55–75% thread, closest to the 65% hole; (2) otherwise a US drill leaving 55–75%, closest to the 65% hole; (3) if no US drill leaves 55–75%, the nearest drill of any series to the recommended form hole, per Khuong. A tie takes the larger drill.

The A-XPF window is OSG USA's printed Tap Drill Size Min and Max, to 3 decimals, so **±0.0005 in** of rounding is allowed. That tolerance is what puts 1/4-28 UNF form on 15/64 (0.2344 in). The printed Max is 0.234 in; 15/64 is 0.0004 in over it and still inside 0.2345 in. Without the tolerance the row would ship letter A (0.2340 in), which is strictly inside the printed window.

Rows under rule 1 or 2 leave a 55–75% thread. The five any-series rows are marked **nearest drill to recommended form hole, any series, per Khuong** and show the actual percent even if it falls outside 55–75%. Any row can be edited.

| Thread | OSG USA 65% form hole (in) | Shipped drill | Decimal (in) | Actual % | OSG USA A-XPF range (in) | Inside range | Rule |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #2-56 UNC | 0.0781 | 5/64 | 0.0781 | 64.9% | 0.076–0.080 | yes | 1: in window, 55–75% |
| #3-48 UNC | 0.0898 | #43 | 0.0890 | 70.6% | 0.087–0.092 | yes | 1: in window, 55–75% |
| #4-40 UNC | 0.1010 | #38 | 0.1015 | 61.8% | 0.098–0.103 | yes | 1: in window, 55–75% |
| #5-40 UNC | 0.1140 | #33 | 0.1130 | 70.6% | 0.111–0.115 | yes | 1: in window, 55–75% |
| #6-32 UNC | 0.1243 | 1/8 | 0.1250 | 61.2% | 0.120–0.125 | yes | 1: in window, 55–75% |
| #8-32 UNC | 0.1503 | #25 | 0.1495 | 68.2% | 0.146–0.151 | yes | 1: in window, 55–75% |
| #10-24 UNC | 0.1716 | 11/64 | 0.1719 | 64.0% | 0.166–0.172 | yes | 1: in window, 55–75% |
| #12-24 UNC | 0.1976 | #9 | 0.1960 | 70.6% | 0.192–0.198 | yes | 1: in window, 55–75% |
| 1/4-20 UNC | 0.2279 | #1 | 0.2280 | 64.7% | 0.222–0.227 | **no** | 2: out of window, US drill in 55–75% |
| 5/16-18 UNC | 0.2879 | L | 0.2900 | 59.6% | 0.281–0.288 | **no** | 2: out of window, US drill in 55–75% |
| 3/8-16 UNC | 0.3474 | 11/32 | 0.3438 | 73.5% | 0.339–0.347 | yes | 1: in window, 55–75% |
| 7/16-14 UNC | 0.4059 | Y | 0.4040 | 69.0% | 0.397–0.405 | yes | 1: in window, 55–75% |
| 1/2-13 UNC | 0.4660 | 15/32 | 0.4688 | 59.7% | 0.457–0.465 | **no** | 2: out of window, US drill in 55–75% |
| 9/16-12 UNC | 0.5257 | 17/32 | 0.5312 | 55.1% | 0.515–0.525 | **no** | 2: out of window, US drill in 55–75% |
| 5/8-11 UNC | 0.5848 | 14.9 mm | 0.5866 | 62.1% | 0.574–0.584 | **no** | **nearest drill to recommended form hole, any series, per Khuong** |
| 3/4-10 UNC | 0.7058 | 45/64 | 0.7031 | 68.9% | 0.693–0.704 | yes | 1: in window, 55–75% |
| 7/8-9 UNC | 0.8259 | 53/64 | 0.8281 | 62.0% | 0.812–0.824 | **no** | 2: out of window, US drill in 55–75% |
| 1-8 UNC | 0.9448 | 15/16 | 0.9375 | 73.5% | 0.929–0.942 | yes | 1: in window, 55–75% |
| #2-64 UNF | 0.0791 | #47 | 0.0785 | 70.6% | 0.077–0.080 | yes | 1: in window, 55–75% |
| #3-56 UNF | 0.0911 | 2.3 mm | 0.0906 | 69.6% | 0.089–0.092 | yes | **nearest drill to recommended form hole, any series, per Khuong** |
| #4-48 UNF | 0.1028 | #37 | 0.1040 | 56.5% | 0.100–0.104 | yes | 1: in window, 55–75% |
| #5-44 UNF | 0.1150 | #32 | 0.1160 | 58.2% | 0.112–0.116 | yes | 1: in window, 55–75% |
| #6-40 UNF | 0.1270 | #30 | 0.1285 | 55.9% | 0.124–0.128 | yes | 1: in window, 55–75% |
| #8-36 UNF | 0.1518 | #24 | 0.1520 | 63.5% | 0.148–0.152 | yes | 1: in window, 55–75% |
| #10-32 UNF | 0.1762 | #16 | 0.1770 | 61.2% | 0.172–0.176 | **no** | 2: out of window, US drill in 55–75% |
| #12-28 UNF | 0.2002 | #8 | 0.1990 | 70.0% | 0.196–0.200 | yes | 1: in window, 55–75% |
| 1/4-28 UNF | 0.2342 | 15/64 | 0.2344 | 64.3% | 0.230–0.234 | yes | 1: in window, 55–75% |
| 5/16-24 UNF | 0.2941 | M | 0.2950 | 61.8% | 0.289–0.294 | **no** | 2: out of window, US drill in 55–75% |
| 3/8-24 UNF | 0.3566 | T | 0.3580 | 60.0% | 0.351–0.357 | **no** | 2: out of window, US drill in 55–75% |
| 7/16-20 UNF | 0.4154 | Z | 0.4130 | 72.1% | 0.409–0.415 | yes | 1: in window, 55–75% |
| 1/2-20 UNF | 0.4779 | 12.1 mm | 0.4764 | 69.5% | 0.472–0.477 | yes | **nearest drill to recommended form hole, any series, per Khuong** |
| 9/16-18 UNF | 0.5379 | 13.7 mm | 0.5394 | 61.2% | 0.531–0.538 | **no** | **nearest drill to recommended form hole, any series, per Khuong** |
| 5/8-18 UNF | 0.6004 | 15.3 mm | 0.6024 | 59.9% | 0.594–0.600 | **no** | **nearest drill to recommended form hole, any series, per Khuong** |
| 3/4-16 UNF | 0.7224 | 23/32 | 0.7188 | 73.5% | 0.714–0.722 | yes | 1: in window, 55–75% |
| 7/8-14 UNF | 0.8434 | 27/32 | 0.8438 | 64.3% | 0.835–0.843 | **no** | 2: out of window, US drill in 55–75% |
| 1-12 UNF | 0.9632 | 31/32 | 0.9688 | 55.1% | 0.953–0.962 | **no** | 2: out of window, US drill in 55–75% |

A 0.05 mm metric step would sit closer to the 65% hole than the shipped 0.1 mm drill on four of the five any-series rows: 14.85 mm for 5/8-11 UNC, 12.15 mm for 1/2-20 UNF, 13.65 mm for 9/16-18 UNF, and 15.25 mm for 5/8-18 UNF (15.25 mm is essentially exact). Those sizes are noted, not shipped. 0.1 mm is the common metric stock step at these diameters.

## Where the OSG USA form-tap numbers disagree with each other

The 65% hole (Wall Chart) and the A-XPF range (flyer) are different OSG USA tables. For most rows the 65% hole sits at or just above the top of the A-XPF range, so the nearest stock drill is often a little above the range. Rows marked "no" in the Inside range column have no US drill inside the window that leaves 55–75%, so they use rule 2 or 3. For some threads (for example #3-56 UNF), OSG USA's own A-XPF window reaches past 75%. A drill inside that window is not shipped under rule 1 if it leaves more than 75%.

## Where OSG and Tapmatic disagree, metric (unchanged)

The shipped drill is OSG's. Tapmatic's value is the other column. A difference under 0.05 mm is treated as the same recommendation.

| Thread | OSG | Tapmatic | Shipped |
| --- | --- | --- | --- |
| M8 × 1.25 | 6.8 mm | 6.7 mm, and a second M8×1.25 line at 7.00 mm | 6.8 mm |
| M10 × 1.25 | 8.75 mm | 8.7 mm | 8.75 mm |
| M12 × 1.25 | 10.75 mm | 10.8 mm | 10.75 mm |
| M6 × 0.75 | 5.25 mm | no row | 5.25 mm |
| M8 × 1 | 7 mm | no M8×1 row. The 7.00 mm line is labeled M8×1.25 | 7 mm |
| M10 × 1 | 9 mm | no row | 9 mm |
| M12 × 1.5 | 10.5 mm | no row | 10.5 mm |

## Metric forming tap neither chart prints as a row

Tapmatic prints no forming-tap rows. OSG Europe's forming-tap guides omit this size. It uses the 0.05 mm step nearest the 65% hole.

| Thread | 65% hole | Shipped drill |
| --- | --- | --- |
| M24 × 2 | 23.116 mm | 23.1 mm |

Every other metric forming-tap row is a 0.05 mm drill inside the OSG 6HX window (or the 0.01 mm midpoint, for M2×0.4 and M2.5×0.45).
