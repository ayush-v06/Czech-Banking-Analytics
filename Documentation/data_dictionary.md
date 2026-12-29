# Data dictionary

## Source and cleaned layers

| Raw → cleaned table | Grain / primary key | Main attributes |
|---|---|---|
| account → account | Account / account_id | district_id, statement_frequency, opening_date |
| client → client | Person / client_id | birth_number, birth_date, gender, district_id |
| disp → disp | Client–account relationship / disp_id | client_id, account_id, disposition_type |
| district → district | District / district_id | name, region, population, salary, urban share, unemployment, municipality and crime statistics |
| card → card | Issued card / card_id | disp_id, card_type, issue_date |
| loan → loan | Granted loan / loan_id | account_id, loan_date, loan_amount, duration_months, monthly_payment, loan_status |
| order → permanent_order | Payment instruction / order_id | account_id, recipient_bank, recipient_account, payment_amount, payment_purpose |
| trans → trans | Posted transaction / trans_id | account_id, transaction_date, transaction_type, operation, amount, balance, purpose, counterparty fields |

Raw columns are text; the cleaned layer applies types and primary/foreign keys. Selected district '?' values become NULL; optional blank transaction fields can remain NULL. Birth dates and counterparty identifiers are sensitive-style attributes; do not publish detailed rows without authorization.

## Reporting views (analytics schema)

| View | Grain / key | Other columns |
|---|---|---|
| dim_account | Account / account_id | opening_date, statement_frequency, account_district_id, account_district_name, account_region, owner_client_id, owner_birth_date, owner_gender, owner_district_id |
| dim_date | Day / date | year, quarter_number, quarter_name, month_number, month_name, month_start, year_month, year_month_sort, day_of_week_number, day_name, is_weekend |
| dim_client | Client / client_id | birth_date, gender, district_id, district_name, region, age_at_1998, age_group, age_group_sort, is_account_owner |
| dim_region | Region / region | total_districts, total_population, weighted_avg_salary, weighted_unemployment_rate_1996, urban_population_pct |
| bridge_client_account | Disposition / disp_id | client_id, account_id, disposition_type |
| fact_transactions | Transaction / trans_id | account_id, transaction_date, transaction_type, operation, amount, signed_amount, balance, transaction_purpose, counterparty_bank |
| fact_loans | Loan / loan_id | account_id, loan_date, loan_amount, duration_months, monthly_payment, loan_status, loan_stage, is_adverse_status |
| fact_cards | Card / card_id | disp_id, account_id, cardholder_client_id, disposition_type, card_type, issue_date |
| fact_permanent_orders | Order / order_id | account_id, recipient_bank, payment_amount, payment_purpose |
| fact_loan_risk | Loan / loan_id | account_id, loan_date, loan_status, loan_amount, monthly_payment, pre_loan_balance, avg_observed_balance_90d, min_balance_90d, credit_amount_90d, debit_amount_90d, net_flow_90d, avg_monthly_credit, transaction_count_90d, negative_balance_days_90d, account_history_days, payment_to_credit_pct, stress_score, stress_segment, is_adverse_status |

| Raw loan status | Cleaned status | Adverse |
|---|---|---|
| A | Completed - Fully Repaid | No |
| B | Completed - Unpaid | Yes |
| C | Active - Performing | No |
| D | Active - In Debt | Yes |

Amounts are CZK; signed transaction amount is positive for credits and negative for debits. Loan amounts are original principal, payment amounts are scheduled amounts, and balance is the recorded post-transaction balance. Duration is in months. SQL percentage columns use percentage-point values (30 means 30%); Power BI ratio measures use percentage formatting.
