# SQL Data Cleaning Project

A practice project focused on one core skill: taking messy, inconsistent
data and turning it into something trustworthy enough to analyze — using
raw SQL only (no pandas/Python cleanup), in MySQL Workbench.

## Why this project

Most of my other SQL projects assume the data is already reasonably
clean. In a real job, it usually isn't. This project is entirely about
the part that happens *before* any analysis: profiling a table, finding
what's wrong with it, deciding how to handle each problem, and proving
the fix actually worked.

## The dataset

Two tables, `customers` and `orders`, intentionally seeded with common
real-world data quality problems (see caveat below on how this data was
generated). Roughly:

- `customers` — 317 raw rows
- `orders` — 1,221 raw rows

## Data quality issues found & how they were handled

| Issue | Table / Column | What I found | How I handled it |
|---|---|---|---|
| Inconsistent casing/whitespace | `city`, `state`, `name`, `signup_channel` (customers); `status`, `category`, `discount_code` (orders) | Same value appearing as multiple "different" values, e.g. `Chicago`, `chicago`, `  Chicago ` | Standardized with `TRIM()` + `LOWER()`/`UPPER()` |
| Typo, not just a casing issue | `status` (orders) | `pendng` alongside `pending` — these don't merge with `LOWER()` since they're different strings entirely | Manually corrected with a targeted `UPDATE ... WHERE status = 'pendng'` |
| Mixed date formats in one column | `signup_date` (customers) | 3 formats mixed together: `DD-MMM-YYYY`, `YYYY-MM-DD`, `MM/DD/YYYY` | Parsed into a new `clean_signup_date DATE` column using a `CASE` + `STR_TO_DATE`, matched by exact `LIKE` shape per format. Left the original column in place for comparison. |
| Mixed date formats in one column | `order_date` (orders) | 4 formats mixed together (same 3 as above, plus `YYYY/MM/DD`) | Same approach, into `clean_date` |
| Sentinel/placeholder value instead of a real null | `age` (customers) | `age = -1` used as a stand-in for "unknown" instead of a proper null | Converted every `-1` to `NULL`; a post-fix check confirms 0 rows still carry the placeholder |
| Duplicate rows | `customers` | 16 pairs of rows sharing the same `customer_id` and `email` with identical data | Added a surrogate `row_id` primary key, then deleted the later-inserted copy of each pair (kept the smaller `row_id`), verified 0 duplicate emails remain afterward |
| Numbers stored as formatted strings | `unit_price` (orders) | Some values stored as `$39.99` instead of `39.99` | Stripped `$` and `,` characters, cast to `DECIMAL(10,2)` into `clean_unit_price` |
| Text column used in arithmetic | `quantity` (orders) | Stored as `TEXT`; multiplying it directly caused implicit float conversion and rounding warnings (`Data truncated` on ~48 rows) | Explicitly cast with `CAST(quantity AS SIGNED)` into `clean_quantity` before doing any math with it |
| Derived value doesn't match its inputs | `order_total` (orders) | Stored total didn't always equal `quantity × unit_price`, and was blank on some rows entirely | Recalculated from the cleaned `clean_quantity` and `clean_unit_price` columns into `clean_order_total`, rather than trusting the original |
| Referential integrity | `orders.customer_id` → `customers.customer_id` | **51 orders** (~4.7% of the 1,084-row dataset) reference a `customer_id` that doesn't exist in `customer_clean`. Dug into *why*: of the distinct customer_ids involved, **30 are genuinely fake** and never appear anywhere in the source CSV — real bad data. But **7 belong to real customers who exist in the raw source file** and simply never made it into the table — see import caveat below, this is the same root cause as the orders row loss, just hitting a different column. | Flagged all of them with `is_orphan_customer` rather than deleting — but documented the split so "referential integrity problem" isn't overstated. ~19% of the apparent orphans are an artifact of my own import process, not the source data. |
| Incomplete rows | `product_id` / `product_name` (orders) | **4 orders** have no product info at all | No way to infer this from other columns — documented as a known gap rather than fixed. Excluded from any product-level breakdown, kept in for revenue-only totals. |

## A caveat that matters more than any of the above

When importing `orders.csv` through MySQL Workbench's import wizard, the
table came in with 1,084 rows instead of the expected 1,221.  a loss
of 137 rows, with zero error message. The likely cause is the wizard
auto-detects a column's data type from a sample of its values, decided
`unit_price` was numeric, and then silently rejected/skipped rows where
that column contained a `$`-formatted value it couldn't cast (e.g.
`$39.99`) instead of importing it as text and letting me clean it in SQL.

The same thing happened to `customers.csv`, and I traced it down.
`customers` came in with 309 rows instead of 317 (8 missing). I checked
every missing row against the raw CSV and found all 8 shared exactly one
trait: a blank `age` field. The wizard auto-typed `age` as `INT`, and an
empty string can't cast to an integer — so those rows were silently
dropped on import, same failure mode as `orders`, just a different
column tripping it.

This turned out to matter beyond just the row count: 19% of my
"orphan `customer_id`" findings in `orders` (7 of 37 distinct orphan
IDs) were customers who exist in the source data but got
silently dropped by this same import bug — not a real referential
integrity problem in the source data. The other 30 IDs are true
orphans that never existed anywhere in the raw file. I split this out
explicitly in the table above rather than reporting one combined
number, since conflating "bad source data" with "my import tool ate
some rows" would overstate the actual data quality problem.

I chose to proceed with the reduced datasets (1,084 orders / 293
cleaned customers) rather than fight the import wizard further, since
the point of this project was SQL cleaning technique, not import
tooling. Every row count and percentage in this repo reflects those
reduced datasets, not the original 1,221 / 317. The real fix, if I
revisit this: import every column as `TEXT`/`VARCHAR` regardless of
what the wizard guesses, confirm row counts match the source file, and
only then cast types manually in SQL.

I'm flagging this explicitly rather than presenting the cleaned numbers
as if they represent the full dataset — a silent, tool-driven data loss
that then shows up disguised as a *data quality* finding is exactly the
kind of thing that should get caught and written down, not buried.

## Tools

- MySQL Workbench (local instance)
- SQL only — no external scripting for the cleaning itself

## Files

- `data_cleaning.sql` — the full cleaning script, organized by table and
  by issue, with comments explaining what each block fixes and why
- `customers_raw.csv`, `orders_raw.csv` — original uncleaned source data

## About the dataset itself

This is a synthetic dataset generated specifically for practicing data
cleaning — it isn't from a real company or public dataset. I'm noting
that here so it's not mistaken for real-world data; the problems in it
(mixed formats, dupes, orphan keys, etc.) are realistic even though the
data itself is fake.

## What I'd do differently next time

- Import raw CSVs with every column typed as text first, and only cast
  to numeric/date types after confirming row counts match the source
  file — would have avoided the 137-row import loss entirely
- Set up a primary key / auto-increment column on every table before
  doing any cleaning, not partway through — made the duplicate-row
  cleanup more awkward than it needed to be
