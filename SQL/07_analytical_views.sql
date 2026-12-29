create schema if not exists analytics;
create or replace view analytics.dim_account as
select
    a.account_id,
    a.opening_date,
    a.statement_frequency,
    a.district_id as account_district_id,
    dist.district_name as account_district_name,
    dist.region as account_region,
    d.client_id as owner_client_id,
    c.birth_date as owner_birth_date,
    c.gender as owner_gender,
    c.district_id as owner_district_id
from cleaned.account a
left join cleaned.district dist
    on a.district_id = dist.district_id
left join cleaned.disp d
    on a.account_id = d.account_id
    and d.disposition_type = 'Owner'
left join cleaned.client c
    on d.client_id = c.client_id;

select
    count(*) as total_rows,
    count(distinct account_id) as distinct_accounts,
    count(*) filter (
        where owner_client_id is null
    ) as missing_owners
from analytics.dim_account;


create or replace view analytics.dim_date as
select
    d::date as date,
    extract(year from d)::int as year,
    extract(quarter from d)::int as quarter_number,
    'Q' || extract(quarter from d)::int as quarter_name,
    extract(month from d)::int as month_number,
    to_char(d, 'FMMonth') as month_name,
    date_trunc('month', d)::date as month_start,
    to_char(d, 'YYYY-MM') as year_month,
    to_char(d, 'YYYYMM')::int as year_month_sort,
    extract(isodow from d)::int as day_of_week_number,
    to_char(d, 'FMDay') as day_name,
    extract(isodow from d) in (6, 7) as is_weekend
from generate_series(
    '1993-01-01'::date,
    '1998-12-31'::date,
    interval '1 day'
) as d;

select
    count(*) as total_rows,
    count(distinct date) as distinct_dates,
    min(date) as start_date,
    max(date) as end_date
from analytics.dim_date;


create or replace view analytics.fact_transactions as
select
    trans_id,
    account_id,
    transaction_date,
    transaction_type,
    operation,
    amount,
    case
        when transaction_type = 'Credit' then amount
        when transaction_type = 'Debit' then -amount
    end as signed_amount,
    balance,
    transaction_purpose,
    counterparty_bank
from cleaned.trans;

select
    count(*) as total_rows,
    count(distinct trans_id) as distinct_transactions,
    sum(amount) as total_transaction_volume,
    sum(signed_amount) as net_transaction_flow,
    min(transaction_date) as start_date,
    max(transaction_date) as end_date
from analytics.fact_transactions;


create or replace view analytics.fact_loans as
select
    loan_id,
    account_id,
    loan_date,
    loan_amount,
    duration_months,
    monthly_payment,
    loan_status,
    case
        when loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
            then 'Completed'
        when loan_status in ('Active - Performing', 'Active - In Debt')
            then 'Active'
    end as loan_stage,
    case
        when loan_status in ('Completed - Unpaid', 'Active - In Debt')
            then true
        when loan_status in ('Completed - Fully Repaid', 'Active - Performing')
            then false
    end as is_adverse_status
from cleaned.loan;

select
    count(*) as total_loans,
    count(distinct loan_id) as distinct_loans,
    sum(loan_amount) as total_loan_amount,
    count(*) filter (
        where loan_stage = 'Completed'
    ) as completed_loans,
    count(*) filter (
        where loan_stage = 'Active'
    ) as active_loans,
    count(*) filter (
        where is_adverse_status
    ) as adverse_status_loans
from analytics.fact_loans;


create or replace view analytics.fact_cards as
select
    c.card_id,
    c.disp_id,
    d.account_id,
    d.client_id as cardholder_client_id,
    d.disposition_type,
    c.card_type,
    c.issue_date
from cleaned.card c
left join cleaned.disp d
    on c.disp_id = d.disp_id;

select
    count(*) as total_cards,
    count(distinct card_id) as distinct_cards,
    count(*) filter (
        where account_id is null
    ) as missing_accounts
from analytics.fact_cards;


create or replace view analytics.fact_permanent_orders as
select
    order_id,
    account_id,
    recipient_bank,
    payment_amount,
    payment_purpose
from cleaned.permanent_order;

select
    count(*) as total_orders,
    count(distinct order_id) as distinct_orders,
    round(sum(payment_amount), 2) as total_order_amount
from analytics.fact_permanent_orders;


create or replace view analytics.dim_client as
with owner_clients as (
    select distinct
        client_id
    from cleaned.disp
    where disposition_type = 'Owner'
),
client_ages as (
    select
        c.client_id,
        c.birth_date,
        c.gender,
        c.district_id,
        d.district_name,
        d.region,
        extract(year from age('1998-12-31'::date, c.birth_date))::int as age_at_1998,
        (oc.client_id is not null) as is_account_owner
    from cleaned.client c
    left join cleaned.district d
        on c.district_id = d.district_id
    left join owner_clients oc
        on c.client_id = oc.client_id
)
select
    client_id,
    birth_date,
    gender,
    district_id,
    district_name,
    region,
    age_at_1998,
    case
        when age_at_1998 < 25 then 'Under 25'
        when age_at_1998 between 25 and 34 then '25–34'
        when age_at_1998 between 35 and 44 then '35–44'
        when age_at_1998 between 45 and 54 then '45–54'
        when age_at_1998 between 55 and 64 then '55–64'
        else '65+'
    end as age_group,
    case
        when age_at_1998 < 25 then 1
        when age_at_1998 between 25 and 34 then 2
        when age_at_1998 between 35 and 44 then 3
        when age_at_1998 between 45 and 54 then 4
        when age_at_1998 between 55 and 64 then 5
        else 6
    end as age_group_sort,
    is_account_owner
from client_ages;

select
    count(*) as total_clients,
    count(distinct client_id) as distinct_clients,
    count(*) filter (
        where gender = 'Male'
    ) as male_clients,
    count(*) filter (
        where gender = 'Female'
    ) as female_clients,
    count(*) filter (
        where is_account_owner
    ) as account_owners
from analytics.dim_client;


create or replace view analytics.bridge_client_account as
select
    disp_id,
    client_id,
    account_id,
    disposition_type
from cleaned.disp;

select
    count(*) as total_relationships,
    count(distinct disp_id) as distinct_dispositions,
    count(distinct client_id) as distinct_clients,
    count(distinct account_id) as distinct_accounts,
    count(*) filter (
        where disposition_type = 'Owner'
    ) as owners,
    count(*) filter (
        where disposition_type = 'Authorized User'
    ) as authorized_users
from analytics.bridge_client_account;


create or replace view analytics.fact_loan_risk as
with pre_loan_latest_balance as (
    select
        loan_id,
        balance as pre_loan_balance
    from (
        select
            l.loan_id,
            t.balance,
            row_number() over (
                partition by l.loan_id
                order by t.transaction_date desc, t.trans_id desc
            ) as rn
        from cleaned.loan l
        join cleaned.trans t
            on l.account_id = t.account_id
            and t.transaction_date < l.loan_date
    ) ranked
    where rn = 1
),
pre_loan_90d as (
    select
        l.loan_id,
        count(t.trans_id) as transaction_count_90d,
        avg(t.balance) as avg_observed_balance_90d,
        min(t.balance) as min_balance_90d,
        coalesce(
            sum(t.amount) filter (where t.transaction_type = 'Credit'),
            0
        ) as credit_amount_90d,
        coalesce(
            sum(t.amount) filter (where t.transaction_type = 'Debit'),
            0
        ) as debit_amount_90d,
        count(distinct t.transaction_date) filter (
            where t.balance < 0
        ) as negative_balance_days_90d
    from cleaned.loan l
    left join cleaned.trans t
        on l.account_id = t.account_id
        and t.transaction_date >= l.loan_date - interval '90 days'
        and t.transaction_date < l.loan_date
    group by l.loan_id
),
loan_metrics as (
    select
        l.loan_id,
        l.account_id,
        l.loan_date,
        l.loan_status,
        l.loan_amount,
        l.monthly_payment,
        lb.pre_loan_balance,
        p.avg_observed_balance_90d,
        p.min_balance_90d,
        p.credit_amount_90d,
        p.debit_amount_90d,
        (p.credit_amount_90d - p.debit_amount_90d) as net_flow_90d,
        (p.credit_amount_90d / 3.0) as avg_monthly_credit,
        p.transaction_count_90d,
        p.negative_balance_days_90d,
        (l.loan_date - a.opening_date) as account_history_days,
        100.0 * l.monthly_payment / nullif(p.credit_amount_90d / 3.0, 0) as payment_to_credit_pct,
        l.loan_status in ('Completed - Unpaid', 'Active - In Debt') as is_adverse_status
    from cleaned.loan l
    join cleaned.account a
        on l.account_id = a.account_id
    left join pre_loan_latest_balance lb
        on l.loan_id = lb.loan_id
    left join pre_loan_90d p
        on l.loan_id = p.loan_id
),
scored as (
    select
        *,
        case
            when transaction_count_90d = 0 or payment_to_credit_pct is null
                then null
            else
                (case when min_balance_90d < 0 then 1 else 0 end)
                + (case when net_flow_90d < 0 then 1 else 0 end)
                + (case when payment_to_credit_pct >= 30 then 1 else 0 end)
        end as stress_score
    from loan_metrics
)
select
    loan_id,
    account_id,
    loan_date,
    loan_status,
    loan_amount,
    monthly_payment,
    round(pre_loan_balance, 2) as pre_loan_balance,
    round(avg_observed_balance_90d, 2) as avg_observed_balance_90d,
    round(min_balance_90d, 2) as min_balance_90d,
    round(credit_amount_90d, 2) as credit_amount_90d,
    round(debit_amount_90d, 2) as debit_amount_90d,
    round(net_flow_90d, 2) as net_flow_90d,
    round(avg_monthly_credit, 2) as avg_monthly_credit,
    transaction_count_90d,
    negative_balance_days_90d,
    account_history_days,
    round(payment_to_credit_pct, 2) as payment_to_credit_pct,
    stress_score,
    case
        when stress_score is null then 'Insufficient Data'
        when stress_score = 0 then 'No Indicators'
        when stress_score = 1 then 'One Indicator'
        when stress_score = 2 then 'Two Indicators'
        when stress_score = 3 then 'Three Indicators'
    end as stress_segment,
    is_adverse_status
from scored;

select
    stress_segment,
    count(*) as total_loans,
    count(*) filter (
        where is_adverse_status
    ) as adverse_status_loans
from analytics.fact_loan_risk
group by stress_segment;


create or replace view analytics.dim_region as
select
    region,
    count(district_id) as total_districts,
    sum(population) as total_population,
    round(
        sum(population * average_salary) filter (
            where average_salary is not null
        ) / nullif(
            sum(population) filter (where average_salary is not null),
            0
        ),
        2
    ) as weighted_avg_salary,
    round(
        sum(population * unemployment_rate_1996) filter (
            where unemployment_rate_1996 is not null
        ) / nullif(
            sum(population) filter (where unemployment_rate_1996 is not null),
            0
        ),
        2
    ) as weighted_unemployment_rate_1996,
    round(
        sum(population * urban_population_pct) filter (
            where urban_population_pct is not null
        ) / nullif(
            sum(population) filter (where urban_population_pct is not null),
            0
        ),
        2
    ) as urban_population_pct
from cleaned.district
group by region;

select
    count(*) as total_regions,
    count(distinct region) as distinct_regions,
    sum(total_districts) as total_districts,
    sum(total_population) as total_population
from analytics.dim_region;