<h1>SQL Data Cleaning Project</h1>
<p>A practice project focused on one skill: taking messy, inconsistent data and turning it into something trustworthy enough to analyze. SQL only, no pandas or Python, all done in MySQL Workbench.</p>
<h2>Why this project</h2>
<p>Most of my other projects assume the data is already reasonably clean. In a real job it usually isn't, so I wanted a project that was entirely about the part that happens before any analysis, profiling a table, finding what's wrong with it, deciding how to handle each problem, and proving the fix actually worked.</p>
<h2>The dataset</h2>
<p>Two tables, customers and orders, intentionally seeded with common real-world data quality problems. This is a synthetic dataset I generated specifically for practicing cleaning, not from a real company. Raw source data is 317 customer rows and 1,221 order rows, though as you'll see below the numbers I actually ended up cleaning were smaller than that, and that's its own story.</p>
<h2>What's in this repo</h2>
<ul>
  <li>data_cleaning.sql — the full cleaning script, organized by table and by issue, with comments explaining what each block fixes and why</li>
  <li>customers_raw.csv, orders_raw.csv — original uncleaned source data</li>
  <li>README.md — this file</li>
</ul>
<h2>What I did</h2>
<ul>
  <li>Standardized inconsistent casing and whitespace across city, state, name, and signup_channel in customers, and status, category, and discount_code in orders, same value showing up as three different strings like Chicago, chicago, and "  Chicago  "</li>
  <li>Caught a real typo in the status column, pendng alongside pending, that TRIM and LOWER wouldn't have caught since they're just different strings, so I fixed it with a targeted UPDATE instead</li>
  <li>Parsed mixed date formats in signup_date, three formats mixed in one column, into a new clean_signup_date column using a CASE and STR_TO_DATE matched by shape, left the original column in place so you can compare</li>
  <li>Did the same for order_date in orders, which had four formats mixed together instead of three</li>
  <li>Found age using -1 as a placeholder for unknown instead of an actual null, converted every -1 to NULL and confirmed afterward that zero rows still carry the placeholder</li>
  <li>Found 16 pairs of duplicate customer rows sharing the same customer_id and email, added a surrogate row_id primary key and deleted the later-inserted copy of each pair</li>
  <li>Cleaned up unit_price where some values were stored as $39.99 instead of 39.99, stripped the dollar sign and commas and cast to decimal</li>
  <li>Found quantity was stored as text, multiplying it directly caused implicit conversion and rounding warnings on about 48 rows, so I explicitly cast it before doing any math with it</li>
  <li>Recalculated order_total from the cleaned quantity and price instead of trusting the original, since the stored total didn't always match quantity times price and was blank on some rows entirely</li>
  <li>Documented 4 orders with no product info at all as a known gap rather than trying to fix it, excluded from any product-level breakdown but kept in for revenue totals</li>
</ul>
<h2>The part where I almost got it wrong</h2>
<p>When I checked referential integrity between orders and customers, I found 51 orders, about 4.7% of the dataset, referencing a customer_id that didn't exist in the cleaned customers table. My first instinct was to just write that up as a data quality problem in the source file and move on.</p>
<p>But before I did, I wanted to know why. Of the 37 distinct customer_ids behind those orphaned orders, 30 are genuinely fake, they never show up anywhere in the raw source file. That part's a real data quality issue. But 7 of them belong to actual customers who exist in the raw CSV and just never made it into my customers table at all. That's not bad source data, that's my own import process eating rows.</p>
<p>Here's what happened. When I imported orders.csv through the MySQL Workbench import wizard, the table came in with 1,084 rows instead of the expected 1,221, a loss of 137 rows, with no error message at all. The wizard auto-detects a column's type from a sample of its values, decided unit_price was numeric, then silently skipped every row where that column had a $-formatted value it couldn't cast, instead of just importing it as text and letting me clean it in SQL like I'd planned.</p>
<p>The same thing happened to customers.csv. It came in with 309 rows instead of 317. I checked all 8 missing rows against the raw file and every one of them had exactly one thing in common, a blank age field. The wizard typed age as an integer, and an empty string can't cast to an integer, so those rows got dropped silently on import, same failure, different column.</p>
<p>That's where the 7 real customers behind my "orphan" orders went, they were in the source data the whole time, my import tool just quietly dropped them before I ever started cleaning. If I'd reported all 51 orphaned orders as a referential integrity problem in the data without checking, I'd have been overstating the actual issue by about a fifth. So I split it out in the write-up instead of combining it into one number.</p>
<p>I chose to keep working with the reduced datasets, 1,084 orders and 293 cleaned customers, rather than fight the import wizard further, since the point of this project was the SQL cleaning technique, not import tooling. Every row count in this repo reflects those reduced numbers, not the original 1,221 and 317. If I revisited this, the real fix is importing every column as text regardless of what the wizard guesses, confirming the row count matches the source file, and only casting types manually in SQL after that.</p>
<h2>Tools</h2>
<p>MySQL Workbench, SQL only, no external scripting for the cleaning itself.</p>
<h2>What I'd do differently next time</h2>
<ul>
  <li>Import raw CSVs with every column typed as text first, and only cast to numeric or date types after confirming row counts match the source file, would have avoided the 137-row import loss entirely</li>
  <li>Set up a primary key or auto-increment column on every table before doing any cleaning, not partway through, the duplicate-row cleanup was more awkward than it needed to be because of that</li>
</ul>
