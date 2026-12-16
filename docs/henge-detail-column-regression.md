# Detail column — layout regression

Guards against regressions in the override **detail column** (header, JSON editor, bottom toolbar).

**日本語:** [ja/henge-detail-column-regression.md](ja/henge-detail-column-regression.md)

| Failure | Pass when |
|---------|-----------|
| Bottom toolbar missing | Regular layout (macOS / regular-width iPad): Validate / Format / Save / Reset stay visible with the editor. Compact iOS: Save / Reset stay visible on detail; Validate / Format / Save stay visible on the Response JSON screen |
| Header crushed or hidden | Regular layout: Operation ID, tags, parameters (when present), and status chips remain readable; when status candidates do not fit on one row, they switch to a vertical list without horizontal scrolling, keeping selection, `P` primary badge, and spec-effective border distinct. Compact iOS: Response Status and JSON preview lead; Options and Endpoint info expand cleanly via disclosures |
| Long JSON hides chrome | Regular layout: toolbar stays fixed and only the JSON area scrolls. Compact iOS: Response JSON screen keeps its toolbar fixed while only the editor scrolls |

Numeric layout: `DetailColumnLayoutCoreTests` (#118). **Preview** covers stateless layout only; **manual** checks below cover the rest.

## Preview (DemoApp, stateless)

Open `Example/DemoApp/DemoAppUI/DetailColumnPreviews.swift` (DemoApp scheme).

| | Pass when |
|---|-----------|
| Sparse metadata | Header + toolbar visible together; PARAMETERS with query (`getGreeting`-like) |
| Request body documented | REQUEST BODY band after PARAMETERS; toolbar still visible (`createItem`-like POST) |
| Security heavy | PARAMETERS (path / query / header), long SECURITY; toolbar still visible |
| Long JSON | Toolbar visible; JSON scrolls inside the editor |

Not in Preview: mock off, dirty/save errors, chip apply, sheets — exercise in Henge manually.

## Manual (DemoServer + Henge)

| | Pass when |
|---|-----------|
| `getGreeting` | Same as sparse row above on a live server |
| `listItems` | Toolbar fixed while the header scrolls |
| Long JSON on any op | Toolbar fixed; editor body scrolls |
| Del on a saved row | One tap removes the matching saved row on the server (no extra disable-then-delete step) |
| Turn off but keep row | Inactive chip + Save keeps the row disabled with JSON preserved |
| Compact iOS detail & JSON screen | Response Status and JSON preview appear first; tapping preview or `Edit JSON` pushes `Response JSON` with Validate / Format / Save; `Options` and `Endpoint info` fold/expand cleanly |

## See also

- [#119](https://github.com/novr/Kawarimi/issues/119)
- [#118](https://github.com/novr/Kawarimi/pull/118)
