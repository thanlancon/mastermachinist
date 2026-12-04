# Tap drill chart sources

The calculated hole still uses the formulas below. The drill on each shipped row is the size the maker charts print, not the nearest-drill rule. It is not a cutting speed.

## Rules in the app

- Cut taps target **75%** thread: hole = major − (% × pitch / **76.98**).
- Form taps target **65%** thread: hole = major − (**0.0068** × % × pitch).
- Pitch and the major diameter are in the same unit. 76.98 is the percent form of the cut-tap constant. OSG USA prints the same relation as `major − 0.01299 × % / TPI`, and `1/76.98` differs from `0.01299` only past the sixth decimal.
- The shipped drill is the one OSG prints. Where Tapmatic prints a different drill, the row uses OSG and the disagreement is listed below.
- Cut rows use OSG Europe's single recommended drill, including 0.05 mm sizes (M12×1.75 is 10.2 mm, M2.5×0.45 is 2.05 mm). Inch cut rows use the metric drill OSG prints for that UNC or UNF thread.
- Form rows: OSG prints a 6HX minimum and maximum, not one drill. Tapmatic's drill chart is the cutting chart; its forming section gives the 0.0068 formula and does not list a drill per thread. The shipped form drill is the midpoint of OSG's 6HX window, rounded to 0.01 mm. Inch form rows use that metric size.
- If neither chart prints the row, the drill is the 65% formula hole rounded to 0.01 mm. Those rows are listed below.
- The row then shows the actual percent for that drill, from the formulas above. It often is not 75 or 65.
- 1 inch UNF is **1-12**, which is the UNF pitch in OSG USA's table and on OSG Europe's UNF cutting chart. Guhring prints 1-14 instead. 1-14 is not shipped.

The chart says so on screen. Every row can be edited, hidden, or replaced. A custom row still uses the nearest standard drill unless the drill is pinned.

## References

1. OSG Europe, *Guide to tap drill sizes — recommended drill sizes for tapping*, cutting taps. UNC, UNF, and metric fine are one page each. Metric coarse is the M column of the 2020 pilot-hole poster.
   - UNC: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-UNC.pdf>
   - UNF: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-UNF.pdf>
   - Metric fine: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-METRIC%20FINE_1.pdf>
   - Metric coarse, and the forming MF column: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/Poster%20pilot%20hole_OSG_EN-EU-2020-V%20final-WEB_0.pdf>
2. OSG Europe forming-tap 6HX windows.
   - Metric coarse: <https://www.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-M.pdf>
   - UNC: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-UNC.pdf>
   - UNF: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-UNF.pdf>
3. OSG USA, *Tapping Guide Vol. 3: Tap Drill Sizes and Pitch Diameter Limits* (2024). The 75/70/65/60% diameter columns and the cut-tap formula. These are target diameters, not the stock drill the Europe charts name. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1717093846/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Chart_-_Tap_Drill_Size_and_Pitch_Diameter_Limit_-_Vol_3_-_2024_-_IA.pdf>
4. Tapmatic, *Tapping Questions* handbook, page 10, "Drill Selection: Inches / Metric". The chart assumes a job drill cutting about 0.003 in oversize. The forming section (page 20 and the formulas on page 34) does not list a forming drill for each thread. <https://securemedia.whydevelop.com/t/www.tapmatic.com/uploads/files/Tapping_Questions_HB.pdf>
5. Tapmatic's same chart on its site, with the same oversize note. <https://www.tapmatic.com/drill-selection-chart.php>

`scripts/chart_reference.py` is a second implementation of these drill choices. `swift test` checks all 128 shipped rows against the fixture that script writes.

## Where OSG and Tapmatic disagree

The row uses OSG.

### Metric cut taps

| Thread | OSG | Tapmatic |
| --- | --- | --- |
| M8 × 1.25 | 6.8 mm | 6.7 mm |
| M10 × 1.25 | 8.75 mm | 8.7 mm |
| M12 × 1.25 | 10.75 mm | 10.8 mm |

The other shipped metric cut rows print the same drill on both charts: M2×0.4 is 1.6 mm, M2.5×0.45 is 2.05 mm, M3×0.5 is 2.5 mm, M3.5×0.6 is 2.9 mm, M4×0.7 is 3.3 mm, M5×0.8 is 4.2 mm, M6×1 is 5 mm, M10×1.5 is 8.5 mm, M12×1.75 is 10.2 mm, M14×2 is 12 mm, M16×2 is 14 mm, M18×2.5 is 15.5 mm, M20×2.5 is 17.5 mm, M22×2.5 is 19.5 mm, M24×3 is 21 mm, M6×0.75 is 5.25 mm, M8×1 is 7 mm, M10×1 is 9 mm, M12×1.5 is 10.5 mm, M14×1.5 is 12.5 mm, M16×1.5 is 14.5 mm, M18×1.5 is 16.5 mm, M20×1.5 is 18.5 mm, M22×1.5 is 20.5 mm, and M24×2 is 22 mm.

### Inch cut taps

OSG Europe prints a metric drill. Tapmatic's page 10 names a number, letter, or fraction drill. Every shipped inch cut row differs, so the chart uses OSG's metric drill.

| Thread | OSG | Tapmatic |
| --- | --- | --- |
| #2-56 UNC | 1.85 mm | not on the Tapmatic tap-size column read here |
| #3-48 UNC | 2 mm | not on the Tapmatic tap-size column read here |
| #4-40 UNC | 2.35 mm | #45 (0.0820 in) |
| #5-40 UNC | 2.65 mm | #38 (0.1015 in) |
| #6-32 UNC | 2.7 mm | #36 (0.1065 in) |
| #8-32 UNC | 3.5 mm | #29 (0.1360 in) |
| #10-24 UNC | 3.8 mm | #25 (0.1495 in) |
| #12-24 UNC | 4.5 mm | #16 (0.1770 in) |
| 1/4-20 UNC | 5.1 mm | #7 (0.2010 in) |
| 5/16-18 UNC | 6.5 mm | F (0.257 in) |
| 3/8-16 UNC | 7.9 mm | 5/16 (0.3125 in) |
| 7/16-14 UNC | 9.3 mm | U (0.368 in) |
| 1/2-13 UNC | 10.7 mm | 27/64 (0.4219 in) |
| 9/16-12 UNC | 12.3 mm | 31/64 (0.4844 in) |
| 5/8-11 UNC | 13.5 mm | 17/32 (0.5312 in) |
| 3/4-10 UNC | 16.5 mm | 21/32 (0.6562 in) |
| 7/8-9 UNC | 19.3 mm | 49/64 (0.7656 in) |
| 1-8 UNC | 22.25 mm | 7/8 (0.875 in) |
| #2-64 UNF | 1.85 mm | not on the Tapmatic tap-size column read here |
| #3-56 UNF | 2.15 mm | not on the Tapmatic tap-size column read here |
| #4-48 UNF | 2.4 mm | #44 (0.0860 in) |
| #5-44 UNF | 2.7 mm | #37 (0.1040 in) |
| #6-40 UNF | 2.95 mm | #33 (0.1130 in) |
| #8-36 UNF | 3.5 mm | #29 (0.1360 in), same row as #8-32 |
| #10-32 UNF | 4.1 mm | #21 (0.1590 in) |
| #12-28 UNF | 4.6 mm | #14 (0.1820 in) |
| 1/4-28 UNF | 5.5 mm | #3 (0.2130 in) |
| 5/16-24 UNF | 6.9 mm | I (0.272 in) |
| 3/8-24 UNF | 8.5 mm | Q (0.332 in) |
| 7/16-20 UNF | 9.9 mm | 25/64 (0.3906 in) |
| 1/2-20 UNF | 11.5 mm | 29/64 (0.4531 in) |
| 9/16-18 UNF | 12.9 mm | 33/64 (0.5156 in) |
| 5/8-18 UNF | 14.5 mm | 37/64 (0.5781 in) |
| 3/4-16 UNF | 17.5 mm | 11/16 (0.6875 in) |
| 7/8-14 UNF | 20.4 mm | 13/16 (0.8125 in) |
| 1-12 UNF | 23.25 mm | 59/64 (0.9219 in) |

#2 and #3 are on the OSG Europe cutting pages. Tapmatic's page 10 number-drill table was read for #4 and larger; #2 and #3 are not called out in the tap-size column that could be read from that page.

### Form taps

Tapmatic does not print a forming drill for each thread. OSG prints a 6HX range. The shipped drill is the midpoint, rounded half up to 0.01 mm.

| Thread | OSG 6HX | Shipped drill |
| --- | --- | --- |
| #5-40 UNC | 2.86–2.93 mm | 2.90 mm |
| #6-32 UNC | 3.09–3.17 mm | 3.13 mm |
| #8-32 UNC | 3.76–3.84 mm | 3.80 mm |
| #10-24 UNC | 4.26–4.35 mm | 4.31 mm |
| 1/4-20 UNC | 5.66–5.76 mm | 5.71 mm |
| 5/16-18 UNC | 7.18–7.29 mm | 7.24 mm |
| 3/8-16 UNC | 8.66–8.78 mm | 8.72 mm |
| 7/16-14 UNC | 10.12–10.27 mm | 10.20 mm |
| 1/2-13 UNC | 11.62–11.78 mm | 11.70 mm |
| 9/16-12 UNC | 13.14–13.28 mm | 13.21 mm |
| 5/8-11 UNC | 14.61–14.76 mm | 14.69 mm |
| 3/4-10 UNC | 17.65–17.80 mm | 17.73 mm |
| 7/8-9 UNC | 20.66–20.84 mm | 20.75 mm |
| 1-8 UNC | 23.63–23.84 mm | 23.74 mm |
| #6-40 UNF | 3.19–3.26 mm | 3.23 mm |
| #10-32 UNF | 4.41–4.47 mm | 4.44 mm |
| 1/4-28 UNF | 5.87–5.94 mm | 5.91 mm |
| 5/16-24 UNF | 7.39–7.47 mm | 7.43 mm |
| 3/8-24 UNF | 8.98–9.06 mm | 9.02 mm |
| 7/16-20 UNF | 10.45–10.55 mm | 10.50 mm |
| 1/2-20 UNF | 12.04–12.14 mm | 12.09 mm |
| 9/16-18 UNF | 13.56–13.64 mm | 13.60 mm |
| 5/8-18 UNF | 15.15–15.23 mm | 15.19 mm |
| 3/4-16 UNF | 18.22–18.30 mm | 18.26 mm |
| 7/8-14 UNF | 21.27–21.38 mm | 21.33 mm |
| 1-12 UNF | 24.26–24.37 mm | 24.32 mm |
| M2 × 0.4 | 1.82–1.84 mm | 1.83 mm |
| M2.5 × 0.45 | 2.31–2.34 mm | 2.33 mm |
| M3 × 0.5 | 2.77–2.81 mm | 2.79 mm |
| M3.5 × 0.6 | 3.23–3.27 mm | 3.25 mm |
| M4 × 0.7 | 3.66–3.72 mm | 3.69 mm |
| M5 × 0.8 | 4.61–4.68 mm | 4.65 mm |
| M6 × 1 | 5.51–5.59 mm | 5.55 mm |
| M8 × 1.25 | 7.37–7.45 mm | 7.41 mm |
| M10 × 1.5 | 9.24–9.33 mm | 9.29 mm |
| M12 × 1.75 | 11.10–11.20 mm | 11.15 mm |
| M14 × 2 | 12.96–13.08 mm | 13.02 mm |
| M16 × 2 | 14.96–15.08 mm | 15.02 mm |
| M18 × 2.5 | 16.66–16.81 mm | 16.74 mm |
| M20 × 2.5 | 18.66–18.81 mm | 18.74 mm |
| M22 × 2.5 | 20.66–20.81 mm | 20.74 mm |
| M24 × 3 | 22.39–22.56 mm | 22.48 mm |
| M6 × 0.75 | 5.65–5.71 mm | 5.68 mm |
| M8 × 1 | 7.51–7.59 mm | 7.55 mm |
| M10 × 1 | 9.51–9.59 mm | 9.55 mm |
| M10 × 1.25 | 9.37–9.45 mm | 9.41 mm |
| M12 × 1.25 | 11.39–11.46 mm | 11.43 mm |
| M12 × 1.5 | 11.25–11.34 mm | 11.30 mm |
| M14 × 1.5 | 13.25–13.34 mm | 13.30 mm |
| M16 × 1.5 | 15.25–15.34 mm | 15.30 mm |
| M18 × 1.5 | 17.25–17.34 mm | 17.30 mm |
| M20 × 1.5 | 19.25–19.34 mm | 19.30 mm |
| M22 × 1.5 | 21.25–21.34 mm | 21.30 mm |

## Rows neither chart prints

OSG's forming pages start at #5 UNC and #6 UNF, and they skip some fine UNF sizes. The metric forming charts do not list M24×2. Tapmatic does not list a forming drill for them either. The drill is the 65% formula hole, rounded half up to 0.01 mm.

| Thread | Shipped drill |
| --- | --- |
| #2-56 UNC form | 1.98 mm |
| #3-48 UNC form | 2.28 mm |
| #4-40 UNC form | 2.56 mm |
| #2-64 UNF form | 2.01 mm |
| #3-56 UNF form | 2.31 mm |
| #4-48 UNF form | 2.61 mm |
| #5-44 UNF form | 2.92 mm |
| #8-36 UNF form | 3.85 mm |
| #12-28 UNF form | 5.09 mm |
| M24 × 2 form | 23.12 mm |
