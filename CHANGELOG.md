# Changelog

## 3.10.0 - 2026-12-04

- Tables now render in Quarto docx documents executed with QuartoNotebookRunner, via the `QuartoNotebookRunner/openxml` MIME type [#174](https://github.com/PumasAI/SummaryTables.jl/pull/174).
- Word tables no longer pick up paragraph spacing or default table style borders from the document they are inserted into [#174](https://github.com/PumasAI/SummaryTables.jl/pull/174).
- Added `width` to `DocxDefaults` for setting the width of Word tables, also globally via `defaults!` [#174](https://github.com/PumasAI/SummaryTables.jl/pull/174).

## 3.9.0 - 2026-12-03

- Added the `annotate`, `exclude_from_summary` and `exclusion_prefix` keywords to `listingtable`, which add footnotes to listed values and, for excluded values, leave them out of the summaries [#171](https://github.com/PumasAI/SummaryTables.jl/pull/171).
- `Annotated` accepts several annotations via `SummaryTables.Multiple`, each with its own footnote [#171](https://github.com/PumasAI/SummaryTables.jl/pull/171).
- Typst tables now have the same row height and line spacing in multiline cells for every font [#166](https://github.com/PumasAI/SummaryTables.jl/pull/166).
- Fixed `table_one` with `show_pvalues = true` throwing a `DimensionMismatch` when a categorical column stored as a plain vector has a level absent from one group; such levels now count as zero in the chi-square test [#165](https://github.com/PumasAI/SummaryTables.jl/pull/165).

## 3.8.0 - 2026-09-11

- Added a plain text renderer, used by `show(io, MIME"text/plain"(), table)` and therefore by the REPL display of `Table` [#161](https://github.com/PumasAI/SummaryTables.jl/pull/161).
- `Table` now errors for `header` or `footer` indices that lie outside the table or overlap each other, instead of silently producing broken output [#160](https://github.com/PumasAI/SummaryTables.jl/pull/160).
- Added optional pagination to `summarytable` via a `Pagination` argument, which returns a `PaginatedTable`, matching `listingtable` [#144](https://github.com/PumasAI/SummaryTables.jl/pull/144).
- Added optional pagination to `table_one` via a `Pagination` argument, which returns a `PaginatedTable`, matching `listingtable` and `summarytable` [#147](https://github.com/PumasAI/SummaryTables.jl/pull/147).

## 3.7.1 - 2026-09-04

- Allowed `HypothesisTests` 0.12 [#158](https://github.com/PumasAI/SummaryTables.jl/pull/158).

## 3.7.0 - 2026-09-03

- Added `Table` settings `outer_rule_width`, `inner_rule_width`, `cell_rule_width`, `column_padding`, `row_padding`, `footnote_size` and `footnote_halign` (also available as global defaults), using font-relative (`em`) or absolute (`pt`) lengths that render consistently across all backends; `to_docx` gained an optional `DocxDefaults` argument whose `base_fontsize` resolves relative lengths for Word [#155](https://github.com/PumasAI/SummaryTables.jl/pull/155).
- The cell `indent` and the `rowgaps`/`colgaps` values now accept `em` and `pt` lengths (bare numbers still mean points); the `indent_pt` keyword is deprecated in favor of `indent` [#155](https://github.com/PumasAI/SummaryTables.jl/pull/155).

## 3.6.1 - 2026-08-07

- Fixed misalignment of `overview_table` category bars in HTML output when the environment overrides the table's line-height [#152](https://github.com/PumasAI/SummaryTables.jl/pull/152).

## 3.6.0 - 2026-08-06

- The category bars in `overview_table`'s HTML, typst and latex output now line up with the corresponding text lines [#149](https://github.com/PumasAI/SummaryTables.jl/pull/149).
- Added `NumberFormat` for formatting numbers per value, per column (`simple_table`), per variable (`listingtable`) or per table, with new settings for prefixes and suffixes, scaling, display limits like `<0.001`, magnitude suffixes like `5.4K` and exponent style [#139](https://github.com/PumasAI/SummaryTables.jl/pull/139).
  - Exponential notation now renders like `1.5 × 10⁶` instead of `1.5e6` by default, which can be changed back with the `exponent_style = :e` setting.
  - Added the `exponent_thresholds` setting which controls the range of base 10 exponents that are displayed without exponential notation.
  - `round_mode = :sigdigits` now shows `1234` as `1.23 × 10³` instead of `1230` at 3 digits, so that every displayed digit is a significant one.
  - `trailing_zeros` now defaults to `:auto`, which means `false` for `round_mode = :auto` and `true` for `:digits` and `:sigdigits`, so the exact modes display exactly the requested precision.
  - `trailing_zeros = true` now pads numbers to the requested precision in the `:auto` and `:sigdigits` modes, for example `1.50` at 3 significant digits.
  - Trailing zeros are now also stripped from e-notation mantissas and negative numbers.
- Corrected the `annotation_labels` docstring which listed the nonexistent `:lowercase` and `:uppercase` variants instead of `:letters_lower` and `:letters_upper` [#137](https://github.com/PumasAI/SummaryTables.jl/pull/137).

## 3.5.1 - 2026-01-23

- Corrected the docstring of `table_one` which erroneously listed `show_testnames` and not `show_tests` [#126](https://github.com/PumasAI/SummaryTables.jl/pull/126).
- Fixed inconsistent classification of categorical data, now the rules are the same for `table_one` and `overview_table`. A numeric column is a column with some non-missing values, all of which are subtypes of `Real` but not `Bool`. All other columns are categorical [#126](https://github.com/PumasAI/SummaryTables.jl/pull/126).

## 3.5.0 - 2025-12-08

- Simplified typst escaping, all custom rules were removed and text is simply wrapped in `""` with `\"` as the only escaped character. This avoids bugs where some text is interpreted as special typst markup [#110](https://github.com/PumasAI/SummaryTables.jl/pull/110).
- Added `recursive = false` keyword to `Replace` postprocessor which causes it to recurse into SummaryTables' own wrapper types like `Concat` and `Multiline`. `ReplaceMissing` is set to be recursive by default and is considered a bugfix as the intent was always to replace all missings, not just top-level [#119](https://github.com/PumasAI/SummaryTables.jl/pull/119). 
- Added `numeric_default` and `categorical_default` keywords to `table_one` to change the default analyses for all columns in a table at once. These parameters can also be changed globally with `defaults!` [#117](https://github.com/PumasAI/SummaryTables.jl/pull/117).
- All table functions now use the `"label"` column metadata as a label by default if it's present. A different key can be set as the default setting `label_key`, or `nothing` to disable the feature [#111](https://github.com/PumasAI/SummaryTables.jl/pull/111).

## 3.4.0 - 2025-09-26

- Added global defaults system which allows to override float rounding behavior and annotation label styles, among others [#108](https://github.com/PumasAI/SummaryTables.jl/pull/108). 

## 3.3.3 - 2025-07-17

- Fixed internal alignment of `Multiline` in the LaTeX backend so that it matches the cell alignment [#98](https://github.com/PumasAI/SummaryTables.jl/pull/98).
- Fixed unintended enumeration markup in `overview_table` rendered with Typst [#99](https://github.com/PumasAI/SummaryTables.jl/pull/99).

## 3.3.2 - 2025-07-16

- Fixed rendering of concat/styled annotations and footnotes in docx [#97](https://github.com/PumasAI/SummaryTables.jl/pull/97).

## 3.3.1 - 2025-05-23

- Fixed `overview_table` in the presence of all-missing columns [#91](https://github.com/PumasAI/SummaryTables.jl/pull/91).

## 3.3.0 - 2025-03-12

- Added the `overview_table` function which creates a quick summary of all columns from a tabular data source, styled after the `dfSummary` function from R's `summarytools` package [#85](https://github.com/PumasAI/SummaryTables.jl/pull/85).

## 3.2.0 - 2025-02-24

- Added `Styled` struct for partial styling of text within a cell, including bold, italic, underline and text color. Note that you need to add `\usepackage{xcolor}` to use colored text in LaTeX. [#84](https://github.com/PumasAI/SummaryTables.jl/pull/84).

## 3.1.0 - 2025-02-20

- Added `header` function to typst output such that the header section can repeat after page breaks [#79](https://github.com/PumasAI/SummaryTables.jl/pull/79).
- Added `simple_table` function for the display of raw tabular data [#76](https://github.com/PumasAI/SummaryTables.jl/pull/76).
- Changed html output to use a unique id instead of a class for the table so that SummaryTables' CSS takes priority over class-based settings from Documenter and others. This fixes the look of SummaryTables within Documenter dark mode, for example [#77](https://github.com/PumasAI/SummaryTables.jl/pull/77).

## 3.0.3 - 2025-01-31

- Added `show` method for `MIME"QuartoNotebookRunner/typst"` to support typst directly in the native quarto julia engine [#69](https://github.com/PumasAI/SummaryTables.jl/pull/69).
- Allowed `String`s as column identifiers in addition to `Symbol`s [#63](https://github.com/PumasAI/SummaryTables.jl/pull/63).
- Made HTML tables dark mode compatible by reusing foreground color for the lines [#62](https://github.com/PumasAI/SummaryTables.jl/pull/62).

## 3.0.2 - 2024-11-27

- Added extra escape characters to Typst [#54](https://github.com/PumasAI/SummaryTables.jl/pull/54).

## 3.0.1 - 2024-10-24

- Added single-argument method to `table_one` which summarizes all columns in the passed table except those used for grouping [#48](https://github.com/PumasAI/SummaryTables.jl/pull/48).
- Fixed issue with using `missing` as a group in `table_one`. This PR also removes redundant group totals if there's just one subgroup to do a total over [#47](https://github.com/PumasAI/SummaryTables.jl/pull/47).

## 3.0.0 - 2024-09-23

- **Breaking** Footnotes are by default separated with linebreaks now. This can be changed by setting the new `Table` option `linebreak_footnotes = false` [#34](https://github.com/PumasAI/SummaryTables.jl/pull/34).
- **Breaking** Changed `show_overall` keyword of `table_one` to `show_total`. The name of all total columns was changed from `"Overall"` to `"Total"` as well but this can be changed using the new `total_name` keyword.
- Added ability to show "Total" statistics for subgroups in `table_one` [#30](https://github.com/PumasAI/SummaryTables.jl/pull/30).
- Fixed tagging of header rows in docx output, such that the header section is now repeated across pages as expected [#32](https://github.com/PumasAI/SummaryTables.jl/pull/32).

## 2.0.2 - 2024-09-16

- Fixed issue where cells would not merge if they stored a `Multiline` value [#29](https://github.com/PumasAI/SummaryTables.jl/pull/29).

## 2.0.1 - 2024-09-16

- Fixed incorrect order of column group keys in `summarytable` and `listingtable` when some row/col group combinations were missing [#25](https://github.com/PumasAI/SummaryTables.jl/pull/25).

## 2.0.0 - 2024-05-03

- **Breaking** Changed generated Typst code to use the native table functionality available starting with Typst v0.11. Visual output should not change.
