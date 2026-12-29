# Analytical methodology

## Model and filtering

Region filters account via account_region; account filters the five facts and bridge via account_id. Date filters transactions (transaction_date), loans and loan-risk (loan_date), and cards (issue_date). Client filters the bridge via client_id. Relationships use a single filter direction; client geography does not automatically filter account facts. Permanent orders have no event date, and the account and client dimensions are not directly date-filtered.

Executive Overview uses 1998 by default, with annual trends intentionally retaining all years; engagement uses the selected year for monthly trends. Lending filters by origination year, not default year. Regional strategy retains all years. Four hidden validation pages retain checks.

## KPI definitions

| Metric | Definition |
|---|---|
| Transaction volume | Sum of unsigned credit and debit amounts |
| Net transaction flow | Credits minus debits |
| Transacting accounts | Distinct accounts with transactions in context |
| Average transaction amount | Volume / transaction count |
| Average volume per transacting account | Volume / transacting accounts |
| YoY growth | (Current period − prior-year value) / prior-year value |
| Closing balance | Sum of latest account balances on or before cutoff; ties broken by transaction ID |
| Average closing balance | Average of those per-account balances, excluding missing values |
| Adverse loan rate | Adverse-status loans / all loans |
| Adverse loan amount share | Adverse original principal / total original principal |
| Completed non-repayment rate | Completed unpaid / completed |
| Active in-debt rate | Active in debt / active |
| Product penetration | Distinct accounts with product / account base |
| Segment adverse rate | Segment adverse loans / analysed segment loans |
| Risk lift | Segment adverse rate / overall adverse rate |
| Account representation index | Regional account share / regional population share |
| Regional risk concentration index | Regional adverse rate / all-region adverse rate |

## Behavioural segmentation

Use 90 calendar days strictly preceding origination. Three flags contribute one point each: minimum observed balance below zero, negative net flow, scheduled monthly payment at least 30% of average monthly credit (90-day credit / 3). If no transactions or payment-to-credit ratio is undefined, score is insufficient data. Latest pre-loan balance is calculated strictly before origination. Negative-balance days are distinct observed transaction dates with negative balances, not every calendar day.

| Indicators | Loans | Adverse | Rate |
|---|---:|---:|---:|
| 0 | 300 | 17 | 5.67% |
| 1 | 314 | 33 | 10.51% |
| 2 | 62 | 20 | 32.26% |
| 3 | 6 | 6 | 100% |
| Total | 682 | 76 | 11.14% |

Retrospective descriptive groups; no calibrated predictive model. Credit is not necessarily income; sample sizes and short account histories limit conclusions.

## Validation targets

These are recorded project validation figures, not a fresh database execution. Compare matching SQL and Power BI contexts and check row-level reconciliations in scripts 03 and 05.

| Metric (all years, all regions) | Expected |
|---|---:|
| Transactions | 1,056,320 |
| Transaction volume | 6,257,793,560.30 |
| Net flow | 197,151,288.70 |
| Accounts | 4,500 |
| Loans | 682 |
| Loan amount | 103,261,740 |
| Adverse loans | 76 |
| Adverse loan amount | 15,580,152 |
| Completed loans | 234 |
| Active loans | 448 |
| Closing balance at end of 1998 | 197,140,234.20 |
| Accounts with cards | 892 |
| Accounts with permanent orders | 3,758 |
| Population | 10,309,137 |

Combined cross-filter test (1998 / South Moravia): 778 total accounts, 776 transacting accounts, 55,571 transactions, CZK 316,618,018.30 volume, CZK 34,019,614.50 closing balance. The account denominator is undated.

## Regional framework

| Representation | Risk concentration | Exploratory interpretation |
|---|---|---|
| Below 1 | At/below 1 | Investigate expansion |
| Below 1 | Above 1 | Selective expansion review |
| At/above 1 | At/below 1 | Relationship development |
| At/above 1 | Above 1 | Risk management focus |

Use unrounded indices to classify. The all-region benchmark ignores regional context, not other relevant filters. Population is not addressable market or market share. Only granted loans are observed; outcomes have unequal follow-up. Loan amounts are not outstanding exposure or credit losses. Net flow is not profit. Findings do not establish causality, fairness, future risk or profitability.
