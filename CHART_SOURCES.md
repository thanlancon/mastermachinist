# Tap drill chart sources

Shipped drills are the sizes printed on the OSG and Tapmatic tap drill charts. They are not the nearest standard drill to the 75% or 65% hole, and they are not cutting speeds.

The calculated hole and the actual percent still use the formulas below. Only the drill selection changed.

## Rules in the app

- The calculated hole for a cut tap uses **75%** thread: hole = major − (% × pitch / **76.98**).
- The calculated hole for a form tap uses **65%** thread: hole = major − (**0.0068** × % × pitch).
- Pitch and the major diameter are in the same unit. 76.98 is the percent form of the cut-tap constant. OSG USA prints the same relation as `major − 0.01299 × % / TPI`, and `1/76.98` differs from `0.01299` only past the sixth decimal. Those formulas choose the calculated hole and the actual percent. They do not choose the shipped drill.
- **Cutting taps** use the recommended drill OSG prints, including **0.05 mm** sizes (M2.5×0.45 is 2.05 mm, M12×1.75 is 10.2 mm). OSG's recommended drills are millimetres. Tapmatic's Drill and Tap Chart names a number, letter, or fraction drill for inch threads and prints millimetres for metric threads.
- An inch cutting-tap row keeps Tapmatic's drill name when that drill is within **0.05 mm** of OSG's printed size. A difference of 0.05 mm or more is a disagreement, and the row uses OSG's millimetre size. A row Tapmatic does not print also uses OSG.
- **Forming taps.** Tapmatic's Drill and Tap Chart does not list them. OSG prints a 6HX minimum and maximum, not one drill. The shipped drill is the 0.05 mm size inside that closed interval nearest the midpoint. An equal distance takes the larger size. M2×0.4 (1.82–1.84 mm) and M2.5×0.45 (2.31–2.34 mm) contain no 0.05 mm step, so those two rows use the midpoint rounded to 0.01 mm (1.83 mm and 2.33 mm).
- A forming-tap size that neither chart prints uses the 0.05 mm step nearest the 65% hole. A tie takes the larger step. Those sizes are listed below.
- The row shows the actual percent for the shipped drill, which often is not 75 or 65.
- 1 inch UNF is **1-12**, the pitch in OSG's UNF cutting-tap chart and on Tapmatic's chart. 1-14 is not shipped.
- Every row can still be edited, hidden, or replaced. A shop drill replaces the chart drill only when that row is edited.

`scripts/chart_reference.py` is the table of printed sizes. It writes `PublishedTapDrills.swift` and the fixture `swift test` checks. The app does not re-derive the drill at runtime.

## References

1. OSG Europe, *Guide to tap drill sizes*, recommended drill sizes for cutting taps. Metric, metric fine, UNC, and UNF. These are the cutting-tap drills the chart uses.
   - Metric: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-METRIC_0.pdf>
   - Metric fine: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-METRIC%20FINE_1.pdf>
   - UNC: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-UNC.pdf>
   - UNF: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/CUTTING%20TAPS-UNF.pdf>
2. OSG Europe, *Guide to tap drill sizes*, recommended drill sizes for forming taps. The 6HX minimum and maximum.
   - Metric: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-M.pdf>
   - Metric fine: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-MF.pdf>
   - UNC: <https://www.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-UNC.pdf>
   - UNF: <https://eu.osgeurope.com/sites/osg-corporate.dev/files/pdf/product_literature/FORMING%20TAPS-UNF.pdf>
3. OSG USA, *Tapping Guide Vol. 3: Tap Drill Sizes and Pitch Diameter Limits* (2024). The cut-tap formula, the 75/70/65/60% diameter columns, and the note that 55–65% thread is enough for most work. This guide prints theoretical diameters, not a stock drill name, so the named drills above come from the OSG Europe guides. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1717093846/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Chart_-_Tap_Drill_Size_and_Pitch_Diameter_Limit_-_Vol_3_-_2024_-_IA.pdf>
4. Tapmatic, *Drill and Tap Chart*, on the Drill Selection Chart page. Inch and metric cutting taps. The page says the chart assumes a jobber drill cutting about 0.003 in oversize. It does not list forming taps. <https://www.tapmatic.com/drill-selection-chart.php> and <https://www.tapmatic.com/uploads/images/technical_images/drill-tap-chart.png>
5. Tapmatic, *Tapping Formulas*. The same 0.01299 cut-tap constant and the form-tap constant 0.0068. <https://www.tapmatic.com/tapping-formulas.php>

## Where OSG and Tapmatic disagree

The shipped drill is OSG's. Tapmatic's value is the other column. Diameters in parentheses are the Tapmatic drill converted at 25.4 mm per inch. A difference under 0.05 mm is treated as the same recommendation, and an inch row then shows Tapmatic's drill name (1/4-20 stays #7, which is 5.105 mm, next to OSG's 5.1 mm).

| Thread | OSG | Tapmatic | Shipped |
| --- | --- | --- | --- |
| #2-56 UNC | 1.85 mm | #50 (1.778 mm) | 1.85 mm |
| #4-40 UNC | 2.35 mm | #45 (2.083 mm) | 2.35 mm |
| #5-40 UNC | 2.65 mm | #38 (2.578 mm) | 2.65 mm |
| 3/4-10 UNC | 16.5 mm | 21/32 (16.669 mm) | 16.5 mm |
| 7/8-9 UNC | 19.3 mm | 49/64 (19.447 mm) | 19.3 mm |
| #2-64 UNF | 1.85 mm | #50 (1.778 mm) | 1.85 mm |
| #3-56 UNF | 2.15 mm | no row | 2.15 mm |
| #4-48 UNF | 2.4 mm | #44 (2.184 mm) | 2.4 mm |
| #5-44 UNF | 2.7 mm | #37 (2.642 mm) | 2.7 mm |
| #6-40 UNF | 2.95 mm | #33 (2.870 mm) | 2.95 mm |
| #10-32 UNF | 4.1 mm | #21 (4.039 mm) | 4.1 mm |
| 1/4-28 UNF | 5.5 mm | #3 (5.410 mm) | 5.5 mm |
| 3/8-24 UNF | 8.5 mm | Q (8.433 mm) | 8.5 mm |
| 9/16-18 UNF | 12.9 mm | 33/64 (13.097 mm) | 12.9 mm |
| 5/8-18 UNF | 14.5 mm | 37/64 (14.684 mm) | 14.5 mm |
| 7/8-14 UNF | 20.4 mm | 13/16 (20.637 mm) | 20.4 mm |
| 1-12 UNF | 23.25 mm | 59/64 (23.416 mm) | 23.25 mm |
| M8 × 1.25 | 6.8 mm | 6.7 mm, and a second M8×1.25 line at 7.00 mm | 6.8 mm |
| M10 × 1.25 | 8.75 mm | 8.7 mm | 8.75 mm |
| M12 × 1.25 | 10.75 mm | 10.8 mm | 10.75 mm |
| M6 × 0.75 | 5.25 mm | no row | 5.25 mm |
| M8 × 1 | 7 mm | no M8×1 row. The 7.00 mm line is labeled M8×1.25 | 7 mm |
| M10 × 1 | 9 mm | no row | 9 mm |
| M12 × 1.5 | 10.5 mm | no row | 10.5 mm |

## Forming taps neither chart prints as a row

Tapmatic prints no forming-tap rows. OSG's forming-tap guides omit these sizes. Each one uses the 0.05 mm step nearest the 65% hole.

| Thread | 65% hole | Shipped drill |
| --- | --- | --- |
| #2-56 UNC | 1.984 mm | 2 mm |
| #3-48 UNC | 2.281 mm | 2.3 mm |
| #4-40 UNC | 2.564 mm | 2.55 mm |
| #12-24 UNC | 5.019 mm | 5 mm |
| #2-64 UNF | 2.009 mm | 2 mm |
| #3-56 UNF | 2.314 mm | 2.3 mm |
| #4-48 UNF | 2.611 mm | 2.6 mm |
| #5-44 UNF | 2.920 mm | 2.9 mm |
| #8-36 UNF | 3.854 mm | 3.85 mm |
| #12-28 UNF | 5.085 mm | 5.1 mm |
| M24 × 2 | 23.116 mm | 23.1 mm |

Every other forming-tap row is a 0.05 mm drill inside the OSG 6HX window (or the 0.01 mm midpoint, for M2×0.4 and M2.5×0.45). 1/4-20 form is 5.7 mm, inside 5.66–5.76 mm. 1/2-20 UNF form is 12.1 mm, inside 12.04–12.14 mm.
