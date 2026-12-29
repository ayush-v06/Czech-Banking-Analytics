# Czech Banking Analytics | 1993–1998

An end-to-end banking analytics portfolio project using PostgreSQL and Power BI to examine banking activity, customer engagement, lending risk and regional opportunities. The project uses the historical Berka financial dataset from the PKDD'99 Discovery Challenge. All monetary figures are in Czech koruna (CZK).

## Executive summary

- Transaction volume reached approximately **CZK 1.89 billion in 1998**, up **12.23%** year over year.
- Loan originations declined **19.08%** in amount in 1998, to **CZK 24.87 million**.
- Across the historical portfolio, **76 of 682 loans (11.14%)** had an adverse observed status.
- The account-based product penetration rates were **19.82% for cards** and **15.16% for loans**.
- Regional representation and risk indices identify areas for further investigation, not automatic lending or expansion decisions.

## Dashboard

### 1. Executive overview
1998 performance, closing balances, year-over-year movements and long-term transaction and lending trends.

![Executive overview](Screenshots/01_executive_overview.png)

### 2. Transactions and customer engagement
Monthly credit/debit flows, transaction counts and regional average volume per transacting account.

![Customer engagement](Screenshots/02_customer_engagement.png)

### 3. Lending and credit risk
Loan status distribution, adverse rates by duration and exploratory pre-loan behavioural stress segmentation.

![Lending and credit risk](Screenshots/03_lending_credit_risk.png)

### 4. Regional strategy and opportunities
Relative account representation, product penetration and a two-index strategic opportunity matrix.

![Regional strategy](Screenshots/04_regional_strategy.png)

## Dataset coverage

| Entity | Records |
|---|---:|
| Transactions | 1,056,320 |
| Accounts | 4,500 |
| Clients | 5,369 |
| Client–account dispositions | 5,369 |
| Loans | 682 |
| Cards | 892 |
| Permanent orders | 6,471 |
| Districts | 77 |
| Regions (aggregated) | 8 |

### Dataset source

- **Dataset:** Berka Financial Dataset
- **Origin:** PKDD'99 Discovery Challenge, Prague, Czech Republic
- **Period:** 1993–1998
- **Academic repository:** [CTU Relational Dataset Repository](https://relational.fel.cvut.cz/dataset/Financial)
- **Original-format dataset mirror:** [Berka Dataset](https://github.com/jlacko/berka-dataset)

The analysis uses eight original relational files: `account.asc`,
`card.asc`, `client.asc`, `disp.asc`, `district.asc`, `loan.asc`,
`order.asc` and `trans.asc`.

Raw data and the imported Power BI model are not redistributed
in this repository. Obtain the source data independently and
respect its applicable usage terms.

## Workflow

1. Land source data in eight text-based raw tables.
2. Audit key uniqueness, referential integrity, missing values, date formats and domain values.
3. Transform to typed relational tables; decode dates and demographic codes, translate transaction and loan categories and handle missing values.
4. Reconcile row counts and monetary totals between raw and cleaned layers.
5. Analyse 23 business topics plus a coverage/limitations section using joins, CTEs, filtered aggregates and window functions.
6. Build ten reporting views (four dimensions, five facts and one client–account bridge).
7. Build a Power BI semantic model with directed relationships, a date dimension, reusable DAX, four report pages and four hidden validation pages.

## Key findings

| Finding | Interpretation |
|---|---|
| 1998: 322,277 transactions; 4,492 transacting accounts; net inflow CZK 27.15M | Transaction activity continued growing despite lower annual lending. Net flow is not revenue or profit. |
| Portfolio: CZK 103.26M originated; adverse amount share 15.09% | Adverse loans represent a greater share of original principal than of loan count; this is not loss or current exposure. |
| No stress indicators: 17/300 adverse (5.67%); two or more: 26/68 (38.24%) | Observed risk differs across exploratory pre-loan stress groups. The three-indicator group contains just six loans. |
| South Moravia: representation index 0.87, risk index 0.90, card penetration 16.45% | A candidate for investigating customer/product opportunities; validate demand and economics before acting. |
| North Moravia: representation index 0.92, risk index 1.38 | Underrepresentation coexists with higher observed adverse-rate concentration; investigate selectively. |

## Reproduce the analysis

- Install PostgreSQL and a SQL client (the project was developed in DBeaver). Create or select a fresh database.
- Run scripts 01 and 02 in order. Import the eight original source files into the matching raw tables, preserving text and leading zeros, mapping headers to the fields in script 02 and checking delimiters against the source files.
- Run scripts 03–07 in sequence. Inspect quality and reconciliation results; do not proceed on unexplained failures. These scripts are intended for a fresh database rather than repeated execution on an existing populated database.
- Connect Power BI Desktop to the ten views in the `analytics` schema. The original local PBIX can be opened with its imported data; refresh requires an accessible PostgreSQL instance and your own connection settings.

| Script | Purpose |
|---|---|
| [01](SQL/01_database_setup.sql) | Schema setup |
| [02](SQL/02_raw_tables.sql) | Raw table definitions |
| [03](SQL/03_data_quality.sql) | Data quality audits |
| [04](SQL/04_data_transformation.sql) | Typed tables and transformations |
| [05](SQL/05_data_reconciliation.sql) | Row and monetary reconciliation |
| [06](SQL/06_business_analysis.sql) | Business analysis |
| [07](SQL/07_analytical_views.sql) | Reporting views and validation |

See [data dictionary](Documentation/data_dictionary.md) and [methodology](Documentation/methodology.md) for the model, metric definitions, validation totals and limitations.

## Limitations

Historical, descriptive analysis only. Loan statuses are observed at the dataset cutoff, not at a common time since origination. The population benchmark is not market share. Only granted loans are observed; no predictive model, profitability analysis, causal inference or production underwriting rule is claimed.
