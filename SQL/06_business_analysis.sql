--- Executive KPI Summary
with clients as (
    select count(*) as total_clients
    from cleaned.client
),
accounts as (
    select count(*) as total_accounts
    from cleaned.account
),
cards as (
    select
        count(*) as total_cards,
        count(distinct d.account_id) as accounts_with_cards
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
),
loans as (
    select
        count(*) as total_loans,
        count(distinct account_id) as accounts_with_loans,
        round(sum(loan_amount), 2) as total_loan_amount,
        round(avg(loan_amount), 2) as avg_loan_amount
    from cleaned.loan
),
transactions as (
    select
        count(*) as total_transactions,
        coalesce(sum(amount) filter (
            where transaction_type = 'Credit'
        ), 0) as total_credit_amount,
        coalesce(sum(amount) filter (
            where transaction_type = 'Debit'
        ), 0) as total_debit_amount
    from cleaned.trans
)
select
    c.total_clients,
    a.total_accounts,
    cd.total_cards,
    l.total_loans,
    t.total_transactions,
    l.total_loan_amount,
    round(t.total_credit_amount, 2) as total_credit_amount,
    round(t.total_debit_amount, 2) as total_debit_amount,
    round(t.total_credit_amount - t.total_debit_amount, 2) as net_transaction_flow,
    l.avg_loan_amount,
    round(
        100.0 * l.accounts_with_loans / nullif(a.total_accounts, 0),
        2
    ) as loan_penetration_pct,
    round(
        100.0 * cd.accounts_with_cards / nullif(a.total_accounts, 0),
        2
    ) as card_penetration_pct
from clients c
cross join accounts a
cross join cards cd
cross join loans l
cross join transactions t;

--- Annual Banking Performance and Growth 
with activity_years as (
    select extract(year from opening_date)::int as year from cleaned.account
    union
    select extract(year from issue_date)::int from cleaned.card
    union
    select extract(year from loan_date)::int from cleaned.loan
    union
    select extract(year from transaction_date)::int from cleaned.trans
),
year_range as (
    select generate_series(min(year), max(year)) as year
    from activity_years
),
account_yearly as (
    select
        extract(year from opening_date)::int as year,
        count(*) as new_accounts
    from cleaned.account
    group by 1
),
card_yearly as (
    select
        extract(year from issue_date)::int as year,
        count(*) as cards_issued
    from cleaned.card
    group by 1
),
loan_yearly as (
    select
        extract(year from loan_date)::int as year,
        count(*) as loans_issued,
        sum(loan_amount) as total_loan_amount
    from cleaned.loan
    group by 1
),
transaction_yearly as (
    select
        extract(year from transaction_date)::int as year,
        count(*) as total_transactions,
        sum(amount) filter (where transaction_type = 'Credit') as credit_amount,
        sum(amount) filter (where transaction_type = 'Debit') as debit_amount
    from cleaned.trans
    group by 1
),
annual_data as (
    select
        y.year,
        coalesce(a.new_accounts, 0) as new_accounts,
        coalesce(c.cards_issued, 0) as cards_issued,
        coalesce(l.loans_issued, 0) as loans_issued,
        coalesce(l.total_loan_amount, 0) as total_loan_amount,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.credit_amount, 0) as credit_amount,
        coalesce(t.debit_amount, 0) as debit_amount
    from year_range y
    left join account_yearly a on y.year = a.year
    left join card_yearly c on y.year = c.year
    left join loan_yearly l on y.year = l.year
    left join transaction_yearly t on y.year = t.year
),
annual_metrics as (
    select
        *,
        sum(new_accounts) over (
            order by year
            rows between unbounded preceding and current row
        ) as cumulative_accounts,
        credit_amount - debit_amount as net_transaction_flow,
        credit_amount + debit_amount as transaction_volume
    from annual_data
),
growth_data as (
    select
        *,
        lag(transaction_volume) over (order by year) as previous_transaction_volume,
        lag(total_loan_amount) over (order by year) as previous_loan_amount
    from annual_metrics
)
select
    year,
    new_accounts,
    cumulative_accounts,
    cards_issued,
    loans_issued,
    round(total_loan_amount, 2) as total_loan_amount,
    total_transactions,
    round(credit_amount, 2) as credit_amount,
    round(debit_amount, 2) as debit_amount,
    round(net_transaction_flow, 2) as net_transaction_flow,
    round(transaction_volume, 2) as transaction_volume,
    round(
        100.0 * (transaction_volume - previous_transaction_volume)
        / nullif(previous_transaction_volume, 0),
        2
    ) as transaction_volume_yoy_pct,
    round(
        100.0 * (total_loan_amount - previous_loan_amount)
        / nullif(previous_loan_amount, 0),
        2
    ) as loan_amount_yoy_pct
from growth_data
order by year;


with all_dates as (
    select 'Account' as table_name, opening_date as activity_date
    from cleaned.account
    union all
    select 'Card', issue_date
    from cleaned.card
    union all
    select 'Loan', loan_date
    from cleaned.loan
    union all
    select 'Transaction', transaction_date
    from cleaned.trans
),
annual_coverage as (
    select
        table_name,
        extract(year from activity_date)::int as year,
        count(*) as total_records,
        count(distinct extract(month from activity_date)) as months_covered,
        string_agg(
            distinct to_char(activity_date, 'MM'),
            ', ' order by to_char(activity_date, 'MM')
        ) as months_present,
        min(activity_date) as annual_min_date,
        max(activity_date) as annual_max_date
    from all_dates
    group by table_name, extract(year from activity_date)
)
select
    table_name,
    year,
    min(annual_min_date) over (partition by table_name) as overall_min_date,
    max(annual_max_date) over (partition by table_name) as overall_max_date,
    annual_min_date,
    annual_max_date,
    total_records,
    months_covered,
    months_present
from annual_coverage
order by table_name, year;

--- Data Coverage and Analytical Limitations 
with all_dates as (
    select 'Account' as table_name, opening_date as activity_date
    from cleaned.account
    union all
    select 'Card', issue_date
    from cleaned.card
    union all
    select 'Loan', loan_date
    from cleaned.loan
    union all
    select 'Transaction', transaction_date
    from cleaned.trans
),
annual_coverage as (
    select
        table_name,
        extract(year from activity_date)::int as year,
        count(*) as total_records,
        count(distinct extract(month from activity_date)) as months_covered,
        string_agg(
            distinct to_char(activity_date, 'MM'),
            ', ' order by to_char(activity_date, 'MM')
        ) as months_present,
        min(activity_date) as annual_min_date,
        max(activity_date) as annual_max_date
    from all_dates
    group by table_name, extract(year from activity_date)
)
select
    table_name,
    year,
    min(annual_min_date) over (partition by table_name) as overall_min_date,
    max(annual_max_date) over (partition by table_name) as overall_max_date,
    annual_min_date,
    annual_max_date,
    total_records,
    months_covered,
    months_present
from annual_coverage
order by table_name, year;

--- Transaction Intensity & Customer Engagement 
with years as (
    select generate_series(1993, 1998) as year
),
account_yearly as (
    select
        y.year,
        count(a.account_id) as cumulative_accounts
    from years y
    left join cleaned.account a
        on a.opening_date < make_date(y.year + 1, 1, 1)
    group by y.year
),
transaction_yearly as (
    select
        extract(year from transaction_date)::int as year,
        count(*) as total_transactions,
        count(distinct account_id) as active_accounts,
        coalesce(sum(amount) filter (
            where transaction_type in ('Credit', 'Debit')
        ), 0) as transaction_volume,
        avg(amount) as avg_transaction_amount
    from cleaned.trans
    group by 1
),
annual_data as (
    select
        y.year,
        a.cumulative_accounts,
        coalesce(t.active_accounts, 0) as active_accounts,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.transaction_volume, 0) as transaction_volume,
        t.avg_transaction_amount
    from years y
    join account_yearly a on y.year = a.year
    left join transaction_yearly t on y.year = t.year
),
metrics as (
    select
        *,
        100.0 * active_accounts / nullif(cumulative_accounts, 0) as active_account_pct,
        total_transactions::numeric / nullif(active_accounts, 0) as transactions_per_active_account,
        transaction_volume / nullif(active_accounts, 0) as volume_per_active_account
    from annual_data
),
growth as (
    select
        *,
        lag(transactions_per_active_account) over (
            order by year
        ) as previous_transaction_frequency
    from metrics
)
select
    year,
    cumulative_accounts,
    active_accounts,
    round(active_account_pct, 2) as active_account_pct,
    total_transactions,
    round(transactions_per_active_account, 2) as transactions_per_active_account,
    round(transaction_volume, 2) as transaction_volume,
    round(volume_per_active_account, 2) as volume_per_active_account,
    round(avg_transaction_amount, 2) as avg_transaction_amount,
    round(
        100.0 * (
            transactions_per_active_account - previous_transaction_frequency
        ) / nullif(previous_transaction_frequency, 0),
        2
    ) as transaction_frequency_yoy_pct
from growth
order by year;

--- Customer Age Profilling 
with client_ages as (
    select
        client_id,
        gender,
        extract(year from age('1998-12-31'::date, birth_date))::int as age
    from cleaned.client
),
age_groups as (
    select
        *,
        case
            when age < 25 then 'Under 25'
            when age between 25 and 34 then '25–34'
            when age between 35 and 44 then '35–44'
            when age between 45 and 54 then '45–54'
            when age between 55 and 64 then '55–64'
            else '65+'
        end as age_group,
        case
            when age < 25 then 1
            when age between 25 and 34 then 2
            when age between 35 and 44 then 3
            when age between 45 and 54 then 4
            when age between 55 and 64 then 5
            else 6
        end as sort_order
    from client_ages
),
owners as (
    select distinct client_id
    from cleaned.disp
    where disposition_type = 'Owner'
)
select
    a.age_group,
    count(distinct a.client_id) as total_clients,
    count(distinct a.client_id) filter (where a.gender = 'Male') as male_clients,
    count(distinct a.client_id) filter (where a.gender = 'Female') as female_clients,
    round(
        100.0 * count(distinct a.client_id) /
        (select count(*) from cleaned.client),
        2
    ) as client_share_pct,
    round(avg(a.age), 2) as avg_age,
    count(distinct o.client_id) as account_owners,
    round(
        100.0 * count(distinct o.client_id) /
        nullif(count(distinct a.client_id), 0),
        2
    ) as ownership_pct
from age_groups a
left join owners o
    on a.client_id = o.client_id
group by a.age_group, a.sort_order
order by a.sort_order;

--- FInancial Behaviour by Age Segment 
with client_ages as (
    select
        client_id,
        extract(year from age('1998-12-31'::date, birth_date))::int as age
    from cleaned.client
),
age_groups as (
    select
        client_id,
        case
            when age < 25 then 'Under 25'
            when age between 25 and 34 then '25–34'
            when age between 35 and 44 then '35–44'
            when age between 45 and 54 then '45–54'
            when age between 55 and 64 then '55–64'
            else '65+'
        end as age_group,
        case
            when age < 25 then 1
            when age between 25 and 34 then 2
            when age between 35 and 44 then 3
            when age between 45 and 54 then 4
            when age between 55 and 64 then 5
            else 6
        end as sort_order
    from client_ages
),
owned_accounts as (
    select
        d.account_id,
        d.client_id,
        a.age_group,
        a.sort_order
    from cleaned.disp d
    join age_groups a on d.client_id = a.client_id
    where d.disposition_type = 'Owner'
),
closing_balances as (
    select distinct on (account_id)
        account_id,
        balance as closing_balance
    from cleaned.trans
    where transaction_date <= '1998-12-31'
    order by account_id, transaction_date desc, trans_id desc
),
transactions_1998 as (
    select
        account_id,
        count(*) as total_transactions,
        sum(amount) filter (where transaction_type = 'Credit') as credit_amount,
        sum(amount) filter (where transaction_type = 'Debit') as debit_amount
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
    group by account_id
),
account_metrics as (
    select
        a.age_group,
        a.sort_order,
        a.account_id,
        b.closing_balance,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.credit_amount, 0) as credit_amount,
        coalesce(t.debit_amount, 0) as debit_amount
    from owned_accounts a
    left join closing_balances b on a.account_id = b.account_id
    left join transactions_1998 t on a.account_id = t.account_id
),
segment_metrics as (
    select
        age_group,
        sort_order,
        count(distinct account_id) as total_accounts,
        count(distinct account_id) filter (
            where total_transactions > 0
        ) as active_accounts,
        sum(closing_balance) as total_closing_balance,
        avg(closing_balance) as avg_closing_balance,
        percentile_cont(0.5) within group (
            order by closing_balance
        ) as median_closing_balance,
        sum(total_transactions) as total_transactions,
        avg(total_transactions::numeric) as avg_transactions_per_account,
        sum(credit_amount) as total_credit_amount,
        sum(debit_amount) as total_debit_amount
    from account_metrics
    group by age_group, sort_order
)
select
    age_group,
    total_accounts,
    active_accounts,
    round(total_closing_balance, 2) as total_closing_balance,
    round(avg_closing_balance, 2) as avg_closing_balance,
    round(median_closing_balance::numeric, 2) as median_closing_balance,
    round(
        100.0 * total_closing_balance /
        nullif(sum(total_closing_balance) over (), 0),
        2
    ) as balance_share_pct,
    total_transactions,
    round(avg_transactions_per_account, 2) as avg_transactions_per_account,
    round(total_credit_amount, 2) as total_credit_amount,
    round(total_debit_amount, 2) as total_debit_amount,
    round(total_credit_amount - total_debit_amount, 2) as net_transaction_flow,
    round(total_credit_amount + total_debit_amount, 2) as transaction_volume
from segment_metrics
order by sort_order;

--- Banking Product Adoption by Age Segment
with client_ages as (
    select
        client_id,
        extract(year from age('1998-12-31'::date, birth_date))::int as age
    from cleaned.client
),
age_groups as (
    select
        client_id,
        case
            when age < 25 then 'Under 25'
            when age between 25 and 34 then '25–34'
            when age between 35 and 44 then '35–44'
            when age between 45 and 54 then '45–54'
            when age between 55 and 64 then '55–64'
            else '65+'
        end as age_group,
        case
            when age < 25 then 1
            when age between 25 and 34 then 2
            when age between 35 and 44 then 3
            when age between 45 and 54 then 4
            when age between 55 and 64 then 5
            else 6
        end as sort_order
    from client_ages
),
owned_accounts as (
    select
        d.account_id,
        a.age_group,
        a.sort_order
    from cleaned.disp d
    join age_groups a
        on d.client_id = a.client_id
    where d.disposition_type = 'Owner'
),
card_accounts as (
    select distinct
        d.account_id
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
),
loan_accounts as (
    select
        account_id,
        sum(loan_amount) as total_loan_amount,
        count(*) as loan_count
    from cleaned.loan
    group by account_id
),
account_products as (
    select
        a.age_group,
        a.sort_order,
        a.account_id,
        case when c.account_id is not null then 1 else 0 end as has_card,
        case when l.account_id is not null then 1 else 0 end as has_loan,
        coalesce(l.total_loan_amount, 0) as loan_amount,
        coalesce(l.loan_count, 0) as loan_count
    from owned_accounts a
    left join card_accounts c
        on a.account_id = c.account_id
    left join loan_accounts l
        on a.account_id = l.account_id
)
select
    age_group,
    count(*) as total_accounts,
    sum(has_card) as accounts_with_cards,
    round(
        100.0 * sum(has_card) / nullif(count(*), 0),
        2
    ) as card_penetration_pct,
    sum(has_loan) as accounts_with_loans,
    round(
        100.0 * sum(has_loan) / nullif(count(*), 0),
        2
    ) as loan_penetration_pct,
    count(*) filter (
        where has_card = 1 and has_loan = 1
    ) as accounts_with_both,
    count(*) filter (
        where has_card = 0 and has_loan = 0
    ) as accounts_with_neither,
    round(
        100.0 * count(*) filter (
            where has_card = 1 and has_loan = 1
        ) / nullif(count(*), 0),
        2
    ) as cross_product_penetration_pct,
    round(sum(loan_amount), 2) as total_loan_amount,
    round(
        sum(loan_amount) / nullif(sum(loan_count), 0),
        2
    ) as avg_loan_amount
from account_products
group by age_group, sort_order
order by sort_order;

--- Customer Concentration Analysis
with transactions_1998 as (
    select
        account_id,
        count(*) as total_transactions,
        sum(amount) as transaction_volume
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
    group by account_id
),
closing_balances as (
    select distinct on (account_id)
        account_id,
        balance as closing_balance
    from cleaned.trans
    where transaction_date <= '1998-12-31'
    order by account_id, transaction_date desc, trans_id desc
),
card_accounts as (
    select distinct d.account_id
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
),
loan_accounts as (
    select distinct account_id
    from cleaned.loan
),
account_metrics as (
    select
        a.account_id,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.transaction_volume, 0) as transaction_volume,
        b.closing_balance,
        case when c.account_id is not null then 1 else 0 end as has_card,
        case when l.account_id is not null then 1 else 0 end as has_loan
    from cleaned.account a
    left join transactions_1998 t
        on a.account_id = t.account_id
    left join closing_balances b
        on a.account_id = b.account_id
    left join card_accounts c
        on a.account_id = c.account_id
    left join loan_accounts l
        on a.account_id = l.account_id
),
ranked_accounts as (
    select
        *,
        ntile(10) over (
            order by transaction_volume desc, account_id asc
        ) as decile
    from account_metrics
),
decile_metrics as (
    select
        decile,
        count(*) as total_accounts,
        sum(total_transactions) as total_transactions,
        sum(transaction_volume) as total_transaction_volume,
        avg(transaction_volume) as avg_volume_per_account,
        avg(closing_balance) as avg_closing_balance,
        100.0 * sum(has_card) / nullif(count(*), 0) as card_penetration_pct,
        100.0 * sum(has_loan) / nullif(count(*), 0) as loan_penetration_pct
    from ranked_accounts
    group by decile
),
final_metrics as (
    select
        *,
        100.0 * total_transaction_volume /
        nullif(sum(total_transaction_volume) over (), 0) as volume_share_pct
    from decile_metrics
)
select
    decile,
    total_accounts,
    total_transactions,
    round(total_transaction_volume, 2) as total_transaction_volume,
    round(avg_volume_per_account, 2) as avg_volume_per_account,
    round(volume_share_pct, 2) as volume_share_pct,
    round(
        sum(volume_share_pct) over (
            order by decile
            rows between unbounded preceding and current row
        ),
        2
    ) as cumulative_volume_share_pct,
    round(avg_closing_balance, 2) as avg_closing_balance,
    round(card_penetration_pct, 2) as card_penetration_pct,
    round(loan_penetration_pct, 2) as loan_penetration_pct
from final_metrics
order by decile;

--- Product Ownership & Financial Behaviour 
with card_accounts as (
    select distinct d.account_id
    from cleaned.card c
    join cleaned.disp d on c.disp_id = d.disp_id
    where c.issue_date <= '1998-12-31'
),
loan_accounts as (
    select distinct account_id
    from cleaned.loan
    where loan_date <= '1998-12-31'
),
account_segments as (
    select
        a.account_id,
        case
            when c.account_id is not null and l.account_id is not null then 'Both Products'
            when c.account_id is not null then 'Card Only'
            when l.account_id is not null then 'Loan Only'
            else 'Neither Product'
        end as product_segment
    from cleaned.account a
    left join card_accounts c on a.account_id = c.account_id
    left join loan_accounts l on a.account_id = l.account_id
),
closing_balances as (
    select distinct on (account_id)
        account_id,
        balance as closing_balance
    from cleaned.trans
    where transaction_date <= '1998-12-31'
    order by account_id, transaction_date desc, trans_id desc
),
transactions_1998 as (
    select
        account_id,
        count(*) as total_transactions,
        coalesce(sum(amount) filter (where transaction_type = 'Credit'), 0) as credit_amount,
        coalesce(sum(amount) filter (where transaction_type = 'Debit'), 0) as debit_amount
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
    group by account_id
),
account_metrics as (
    select
        s.account_id,
        s.product_segment,
        b.closing_balance,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.credit_amount, 0) as credit_amount,
        coalesce(t.debit_amount, 0) as debit_amount
    from account_segments s
    left join closing_balances b on s.account_id = b.account_id
    left join transactions_1998 t on s.account_id = t.account_id
),
segment_metrics as (
    select
        product_segment,
        count(*) as total_accounts,
        avg(closing_balance) as avg_closing_balance,
        percentile_cont(0.5) within group (
            order by closing_balance
        ) as median_closing_balance,
        sum(total_transactions) as total_transactions,
        avg(total_transactions::numeric) as avg_transactions_per_account,
        sum(credit_amount + debit_amount) as total_transaction_volume,
        avg(credit_amount + debit_amount) as avg_volume_per_account,
        avg(credit_amount - debit_amount) as avg_net_transaction_flow
    from account_metrics
    group by product_segment
)
select
    product_segment,
    total_accounts,
    round(
        100.0 * total_accounts / nullif(sum(total_accounts) over (), 0),
        2
    ) as account_share_pct,
    round(avg_closing_balance, 2) as avg_closing_balance,
    round(median_closing_balance::numeric, 2) as median_closing_balance,
    total_transactions,
    round(avg_transactions_per_account, 2) as avg_transactions_per_account,
    round(total_transaction_volume, 2) as total_transaction_volume,
    round(avg_volume_per_account, 2) as avg_volume_per_account,
    round(avg_net_transaction_flow, 2) as avg_net_transaction_flow,
    round(
        100.0 * total_transaction_volume /
        nullif(sum(total_transaction_volume) over (), 0),
        2
    ) as transaction_volume_share_pct
from segment_metrics
order by avg_volume_per_account desc;

--- Transaction Composition Analysis
with transactions_1998 as (
    select
        account_id,
        transaction_type,
        operation,
        amount
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
),
overall_totals as (
    select
        count(*) as total_transactions,
        sum(amount) as total_volume
    from transactions_1998
),
type_totals as (
    select
        transaction_type,
        sum(amount) as type_total
    from transactions_1998
    group by transaction_type
),
operation_metrics as (
    select
        transaction_type,
        operation,
        count(*) as total_transactions,
        count(distinct account_id) as distinct_accounts,
        sum(amount) as total_amount,
        avg(amount) as avg_transaction_amount,
        percentile_cont(0.5) within group (
            order by amount
        ) as median_transaction_amount
    from transactions_1998
    group by transaction_type, operation
)
select
    o.transaction_type,
    o.operation,
    o.total_transactions,
    o.distinct_accounts,
    round(o.total_amount, 2) as total_amount,
    round(o.avg_transaction_amount, 2) as avg_transaction_amount,
    round(o.median_transaction_amount::numeric, 2) as median_transaction_amount,
    round(
        100.0 * o.total_transactions / nullif(t.total_transactions, 0),
        2
    ) as transaction_count_share_pct,
    round(
        100.0 * o.total_amount / nullif(t.total_volume, 0),
        2
    ) as transaction_volume_share_pct,
    round(
        100.0 * o.total_amount / nullif(tt.type_total, 0),
        2
    ) as share_within_type_pct
from operation_metrics o
cross join overall_totals t
join type_totals tt
    on o.transaction_type = tt.transaction_type
order by o.total_amount desc;

--- Monthly Transaction Trends
with monthly_data as (
    select
        date_trunc('month', transaction_date)::date as month,
        count(distinct account_id) as active_accounts,
        count(*) as total_transactions,
        count(*) filter (
            where operation <> 'Interest Credit'
        ) as non_interest_transactions,
        coalesce(sum(amount) filter (
            where transaction_type = 'Credit'
        ), 0) as credit_amount,
        coalesce(sum(amount) filter (
            where transaction_type = 'Debit'
        ), 0) as debit_amount
    from cleaned.trans
    where transaction_date >= '1997-01-01'
      and transaction_date < '1999-01-01'
    group by 1
),
monthly_metrics as (
    select
        *,
        credit_amount - debit_amount as net_transaction_flow,
        credit_amount + debit_amount as transaction_volume
    from monthly_data
),
comparison as (
    select
        *,
        lag(transaction_volume) over (
            order by month
        ) as previous_month_volume,
        lag(transaction_volume, 12) over (
            order by month
        ) as previous_year_volume
    from monthly_metrics
)
select
    month,
    active_accounts,
    total_transactions,
    non_interest_transactions,
    round(credit_amount, 2) as credit_amount,
    round(debit_amount, 2) as debit_amount,
    round(net_transaction_flow, 2) as net_transaction_flow,
    round(transaction_volume, 2) as transaction_volume,
    round(
        transaction_volume / nullif(active_accounts, 0),
        2
    ) as volume_per_active_account,
    round(previous_month_volume, 2) as previous_month_volume,
    round(
        100.0 * (transaction_volume - previous_month_volume)
        / nullif(previous_month_volume, 0),
        2
    ) as volume_mom_pct,
    round(previous_year_volume, 2) as previous_year_volume,
    round(
        100.0 * (transaction_volume - previous_year_volume)
        / nullif(previous_year_volume, 0),
        2
    ) as volume_yoy_pct
from comparison
where month >= '1998-01-01'
  and month < '1999-01-01'
order by month;

--- Account Inactivity & Dormancy Risk
with qualifying_transactions as (
    select
        account_id,
        transaction_date
    from cleaned.trans
    where transaction_date <= '1998-12-31'
      and operation <> 'Interest Credit'
      and (
          transaction_purpose is null
          or transaction_purpose not in ('Statement Fee', 'Penalty Interest')
      )
),
last_activity as (
    select
        account_id,
        max(transaction_date) as last_activity_date
    from qualifying_transactions
    group by account_id
),
qualifying_1998 as (
    select
        account_id,
        count(*) as qualifying_transactions_1998
    from qualifying_transactions
    where transaction_date >= '1998-01-01'
    group by account_id
),
closing_balances as (
    select distinct on (account_id)
        account_id,
        balance as closing_balance
    from cleaned.trans
    where transaction_date <= '1998-12-31'
    order by account_id, transaction_date desc, trans_id desc
),
card_accounts as (
    select distinct d.account_id
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
    where c.issue_date <= '1998-12-31'
),
loan_accounts as (
    select distinct account_id
    from cleaned.loan
    where loan_date <= '1998-12-31'
),
account_activity as (
    select
        a.account_id,
        '1998-12-31'::date - l.last_activity_date as days_since_activity,
        b.closing_balance,
        coalesce(q.qualifying_transactions_1998, 0) as qualifying_transactions_1998,
        case when c.account_id is not null then 1 else 0 end as has_card,
        case when ln.account_id is not null then 1 else 0 end as has_loan
    from cleaned.account a
    left join last_activity l on a.account_id = l.account_id
    left join qualifying_1998 q on a.account_id = q.account_id
    left join closing_balances b on a.account_id = b.account_id
    left join card_accounts c on a.account_id = c.account_id
    left join loan_accounts ln on a.account_id = ln.account_id
),
classified as (
    select
        *,
        case
            when days_since_activity is null then 'No Recorded Activity'
            when days_since_activity between 0 and 30 then 'Recently Active'
            when days_since_activity between 31 and 90 then 'Moderately Active'
            when days_since_activity between 91 and 180 then 'At Risk of Inactivity'
            else 'Prolonged Inactivity'
        end as activity_segment,
        case
            when days_since_activity is null then 5
            when days_since_activity between 0 and 30 then 1
            when days_since_activity between 31 and 90 then 2
            when days_since_activity between 91 and 180 then 3
            else 4
        end as sort_order
    from account_activity
)
select
    activity_segment,
    count(*) as total_accounts,
    round(
        100.0 * count(*) / (select count(*) from cleaned.account),
        2
    ) as account_share_pct,
    round(avg(days_since_activity), 2) as avg_days_since_activity,
    round(sum(closing_balance), 2) as total_closing_balance,
    round(avg(closing_balance), 2) as avg_closing_balance,
    sum(qualifying_transactions_1998) as total_qualifying_transactions_1998,
    round(avg(qualifying_transactions_1998::numeric), 2) as avg_qualifying_transactions_1998,
    sum(has_card) as accounts_with_cards,
    sum(has_loan) as accounts_with_loans
from classified
group by activity_segment, sort_order
order by sort_order;

--- Negative Balance & Financial Stress Analysis
with transactions_1998 as (
    select
        account_id,
        count(*) as total_transactions,
        count(distinct transaction_date) filter (
            where balance < 0
        ) as negative_balance_days,
        min(balance) as worst_balance,
        count(*) filter (
            where balance < 0
        ) as negative_transactions
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
    group by account_id
),
closing_balances as (
    select distinct on (account_id)
        account_id,
        balance as closing_balance
    from cleaned.trans
    where transaction_date <= '1998-12-31'
    order by account_id, transaction_date desc, trans_id desc
),
loan_accounts as (
    select distinct account_id
    from cleaned.loan
    where loan_date <= '1998-12-31'
),
account_metrics as (
    select
        a.account_id,
        coalesce(t.total_transactions, 0) as total_transactions,
        coalesce(t.negative_balance_days, 0) as negative_balance_days,
        t.worst_balance,
        coalesce(t.negative_transactions, 0) as negative_transactions,
        b.closing_balance,
        case
            when l.account_id is not null then 1
            else 0
        end as has_loan
    from cleaned.account a
    left join transactions_1998 t
        on a.account_id = t.account_id
    left join closing_balances b
        on a.account_id = b.account_id
    left join loan_accounts l
        on a.account_id = l.account_id
),
classified as (
    select
        *,
        case
            when total_transactions = 0 then 'No Recorded Activity'
            when closing_balance < 0 then 'Currently Negative'
            when negative_transactions > 0 then 'Recovered'
            else 'Never Negative'
        end as balance_segment,
        case
            when total_transactions = 0 then 1
            when negative_transactions = 0 and closing_balance >= 0 then 2
            when negative_transactions > 0 and closing_balance >= 0 then 3
            when closing_balance < 0 then 4
            else 5
        end as sort_order
    from account_metrics
)
select
    balance_segment,
    count(*) as total_accounts,
    round(
        100.0 * count(*) /
        (select count(*) from cleaned.account),
        2
    ) as account_share_pct,
    round(avg(negative_balance_days::numeric), 2) as avg_negative_balance_days,
    round(min(worst_balance), 2) as worst_observed_balance,
    round(avg(closing_balance), 2) as avg_closing_balance,
    count(*) filter (
        where closing_balance < 0
    ) as negative_closing_balance_accounts,
    round(
        coalesce(sum(abs(closing_balance)) filter (
            where closing_balance < 0
        ), 0),
        2
    ) as total_negative_closing_balance,
    sum(has_loan) as accounts_with_loans
from classified
group by balance_segment, sort_order
order by sort_order;

--- Transaction Purpose and Payment Behaviour 
with debit_transactions as (
    select
        account_id,
        coalesce(transaction_purpose, 'Unspecified') as transaction_purpose,
        amount
    from cleaned.trans
    where transaction_date >= '1998-01-01'
      and transaction_date < '1999-01-01'
      and transaction_type = 'Debit'
),
debit_totals as (
    select
        count(*) as total_debit_transactions,
        sum(amount) as total_debit_volume
    from debit_transactions
),
purpose_metrics as (
    select
        transaction_purpose,
        count(*) as total_transactions,
        count(distinct account_id) as distinct_accounts,
        sum(amount) as total_debit_amount,
        avg(amount) as avg_transaction_amount,
        percentile_cont(0.5) within group (
            order by amount
        ) as median_transaction_amount
    from debit_transactions
    group by transaction_purpose
)
select
    p.transaction_purpose,
    p.total_transactions,
    p.distinct_accounts,
    round(
        100.0 * p.distinct_accounts / 4500,
        2
    ) as account_penetration_pct,
    round(p.total_debit_amount, 2) as total_debit_amount,
    round(p.avg_transaction_amount, 2) as avg_transaction_amount,
    round(p.median_transaction_amount::numeric, 2) as median_transaction_amount,
    round(
        p.total_debit_amount / nullif(p.distinct_accounts, 0),
        2
    ) as avg_amount_per_account,
    round(
        100.0 * p.total_transactions /
        nullif(t.total_debit_transactions, 0),
        2
    ) as debit_count_share_pct,
    round(
        100.0 * p.total_debit_amount /
        nullif(t.total_debit_volume, 0),
        2
    ) as debit_volume_share_pct
from purpose_metrics p
cross join debit_totals t
order by p.total_debit_amount desc;

--- Loan Portfolio Performance
---PART A
with loan_summary as (
    select
        loan_status,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(duration_months) as avg_duration_months,
        avg(monthly_payment) as avg_monthly_payment
    from cleaned.loan
    group by loan_status
)
select
    loan_status,
    total_loans,
    round(
        100.0 * total_loans / nullif(sum(total_loans) over (), 0),
        2
    ) as loan_share_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(
        100.0 * total_loan_amount /
        nullif(sum(total_loan_amount) over (), 0),
        2
    ) as loan_amount_share_pct,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_duration_months, 2) as avg_duration_months,
    round(avg_monthly_payment, 2) as avg_monthly_payment
from loan_summary
order by total_loans desc;
--- PART B
with portfolio_summary as (
    select
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        coalesce(sum(loan_amount) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ), 0) as adverse_status_loan_amount
    from cleaned.loan
)
select
    total_loans,
    round(total_loan_amount, 2) as total_loan_amount,
    completed_loans,
    active_loans,
    completed_unpaid_loans,
    active_in_debt_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as overall_adverse_status_rate_pct,
    round(adverse_status_loan_amount, 2) as adverse_status_loan_amount,
    round(
        100.0 * adverse_status_loan_amount /
        nullif(total_loan_amount, 0),
        2
    ) as adverse_status_loan_amount_share_pct
from portfolio_summary;

--- Loan Origination & Vintage Performance Analysis
with loan_data as (
    select
        extract(year from loan_date)::int as origination_year,
        loan_amount,
        duration_months,
        loan_status,
        (
            extract(year from age('1998-12-31'::date, loan_date)) * 12
            + extract(month from age('1998-12-31'::date, loan_date))
        ) as loan_age_months
    from cleaned.loan
),
yearly_summary as (
    select
        origination_year,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(duration_months) as avg_duration_months,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        avg(loan_age_months) as avg_loan_age_months
    from loan_data
    group by origination_year
)
select
    y.origination_year,
    y.total_loans,
    round(y.total_loan_amount, 2) as total_loan_amount,
    round(
        100.0 * (y.total_loan_amount - p.total_loan_amount)
        / nullif(p.total_loan_amount, 0),
        2
    ) as loan_amount_yoy_pct,
    round(y.avg_loan_amount, 2) as avg_loan_amount,
    round(y.avg_duration_months, 2) as avg_duration_months,
    y.completed_loans,
    y.completed_unpaid_loans,
    round(
        100.0 * y.completed_unpaid_loans / nullif(y.completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    y.active_loans,
    y.active_in_debt_loans,
    round(
        100.0 * y.active_in_debt_loans / nullif(y.active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * y.adverse_status_loans / nullif(y.total_loans, 0),
        2
    ) as adverse_status_rate_pct,
    round(y.avg_loan_age_months, 2) as avg_loan_age_months
from yearly_summary y
left join yearly_summary p
    on p.origination_year = y.origination_year - 1
order by y.origination_year;

--- Loan Amount, Duration & Credit Risk
--- PART A
with loan_data as (
    select
        *,
        case
            when loan_amount < 50000 then 'Small'
            when loan_amount < 100000 then 'Lower Medium'
            when loan_amount < 200000 then 'Upper Medium'
            when loan_amount < 300000 then 'Large'
            else 'Very Large'
        end as loan_amount_band,
        case
            when loan_amount < 50000 then 1
            when loan_amount < 100000 then 2
            when loan_amount < 200000 then 3
            when loan_amount < 300000 then 4
            else 5
        end as sort_order,
        extract(year from age('1998-12-31'::date, loan_date)) * 12
        + extract(month from age('1998-12-31'::date, loan_date)) as loan_age_months
    from cleaned.loan
),
loan_summary as (
    select
        loan_amount_band,
        sort_order,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(monthly_payment) as avg_monthly_payment,
        avg(loan_age_months) as avg_loan_age_months,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        coalesce(sum(loan_amount) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ), 0) as adverse_loan_amount
    from loan_data
    group by loan_amount_band, sort_order
)
select
    loan_amount_band,
    total_loans,
    round(total_loan_amount, 2) as total_loan_amount,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_monthly_payment, 2) as avg_monthly_payment,
    round(avg_loan_age_months, 2) as avg_loan_age_months,
    completed_loans,
    completed_unpaid_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    active_loans,
    active_in_debt_loans,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct,
    round(
        100.0 * adverse_loan_amount / nullif(total_loan_amount, 0),
        2
    ) as adverse_status_loan_amount_share_pct
from loan_summary
order by sort_order;
--- PART B
with loan_data as (
    select
        *,
        extract(year from age('1998-12-31'::date, loan_date)) * 12
        + extract(month from age('1998-12-31'::date, loan_date)) as loan_age_months
    from cleaned.loan
),
loan_summary as (
    select
        duration_months,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(monthly_payment) as avg_monthly_payment,
        avg(loan_age_months) as avg_loan_age_months,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        coalesce(sum(loan_amount) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ), 0) as adverse_loan_amount
    from loan_data
    group by duration_months
)
select
    duration_months,
    total_loans,
    round(total_loan_amount, 2) as total_loan_amount,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_monthly_payment, 2) as avg_monthly_payment,
    round(avg_loan_age_months, 2) as avg_loan_age_months,
    completed_loans,
    completed_unpaid_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    active_loans,
    active_in_debt_loans,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct,
    round(
        100.0 * adverse_loan_amount / nullif(total_loan_amount, 0),
        2
    ) as adverse_status_loan_amount_share_pct
from loan_summary
order by duration_months;

--- Borrower Demographic Analysis
---PART A
with borrower_loans as (
    select
        l.*,
        extract(year from age(l.loan_date, c.birth_date))::int as borrower_age,
        extract(year from age('1998-12-31'::date, l.loan_date)) * 12
        + extract(month from age('1998-12-31'::date, l.loan_date)) as loan_age_months
    from cleaned.loan l
    join cleaned.disp d
        on l.account_id = d.account_id
        and d.disposition_type = 'Owner'
    join cleaned.client c
        on d.client_id = c.client_id
),
age_groups as (
    select
        *,
        case
            when borrower_age < 25 then 'Under 25'
            when borrower_age between 25 and 34 then '25–34'
            when borrower_age between 35 and 44 then '35–44'
            when borrower_age between 45 and 54 then '45–54'
            when borrower_age between 55 and 64 then '55–64'
            else '65+'
        end as age_group,
        case
            when borrower_age < 25 then 1
            when borrower_age between 25 and 34 then 2
            when borrower_age between 35 and 44 then 3
            when borrower_age between 45 and 54 then 4
            when borrower_age between 55 and 64 then 5
            else 6
        end as sort_order
    from borrower_loans
),
loan_summary as (
    select
        age_group,
        sort_order,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(monthly_payment) as avg_monthly_payment,
        avg(duration_months) as avg_duration_months,
        avg(loan_age_months) as avg_loan_age_months,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans
    from age_groups
    group by age_group, sort_order
)
select
    age_group,
    total_loans,
    round(
        100.0 * total_loans / nullif(sum(total_loans) over (), 0),
        2
    ) as loan_share_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_monthly_payment, 2) as avg_monthly_payment,
    round(avg_duration_months, 2) as avg_duration_months,
    round(avg_loan_age_months, 2) as avg_loan_age_months,
    completed_loans,
    completed_unpaid_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    active_loans,
    active_in_debt_loans,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct
from loan_summary
order by sort_order;
--- PART B
with borrower_loans as (
    select
        l.*,
        c.gender,
        extract(year from age('1998-12-31'::date, l.loan_date)) * 12
        + extract(month from age('1998-12-31'::date, l.loan_date)) as loan_age_months
    from cleaned.loan l
    join cleaned.disp d
        on l.account_id = d.account_id
        and d.disposition_type = 'Owner'
    join cleaned.client c
        on d.client_id = c.client_id
),
loan_summary as (
    select
        gender,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(monthly_payment) as avg_monthly_payment,
        avg(duration_months) as avg_duration_months,
        avg(loan_age_months) as avg_loan_age_months,
        count(*) filter (
            where loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans
    from borrower_loans
    group by gender
)
select
    gender,
    total_loans,
    round(
        100.0 * total_loans / nullif(sum(total_loans) over (), 0),
        2
    ) as loan_share_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_monthly_payment, 2) as avg_monthly_payment,
    round(avg_duration_months, 2) as avg_duration_months,
    round(avg_loan_age_months, 2) as avg_loan_age_months,
    completed_loans,
    completed_unpaid_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    active_loans,
    active_in_debt_loans,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct
from loan_summary
order by gender;

--- Pre-loan Financial Behaviour Analysis
--- STEP 1: Loan-level analytical dataset
with latest_pre_loan_balance as (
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
tx_90d as (
    select
        l.loan_id,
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
        count(t.trans_id) as transaction_count_90d,
        count(distinct t.transaction_date) filter (where t.balance < 0) as negative_balance_days_90d
    from cleaned.loan l
    left join cleaned.trans t
        on l.account_id = t.account_id
        and t.transaction_date >= l.loan_date - interval '90 days'
        and t.transaction_date < l.loan_date
    group by l.loan_id
),
loan_dataset as (
select
    l.loan_id,
    l.account_id,
    l.loan_date,
    l.loan_status,
    l.loan_amount,
    l.monthly_payment,
    round(lb.pre_loan_balance, 2) as pre_loan_balance,
    round(tx.avg_observed_balance_90d, 2) as avg_observed_balance_90d,
    round(tx.min_balance_90d, 2) as min_balance_90d,
    round(tx.credit_amount_90d, 2) as credit_amount_90d,
    round(tx.debit_amount_90d, 2) as debit_amount_90d,
    round(tx.credit_amount_90d - tx.debit_amount_90d, 2) as net_flow_90d,
    tx.transaction_count_90d,
    tx.negative_balance_days_90d,
    round(tx.credit_amount_90d / 3.0, 2) as avg_monthly_credit,
    round(
        100.0 * l.monthly_payment / nullif(tx.credit_amount_90d / 3.0, 0),
        2
    ) as payment_to_credit_pct,
    (l.loan_date - a.opening_date) as account_history_days
from cleaned.loan l
left join cleaned.account a
    on l.account_id = a.account_id
left join latest_pre_loan_balance lb
    on l.loan_id = lb.loan_id
left join tx_90d tx
    on l.loan_id = tx.loan_id )
select
    loan_status,
    count(*) as total_loans,
    round(sum(loan_amount), 2) as total_loan_amount,
    round(avg(pre_loan_balance), 2) as avg_pre_loan_balance,
    round(
        (percentile_cont(0.5) within group (order by pre_loan_balance))::numeric,
        2
    ) as median_pre_loan_balance,
    round(avg(avg_observed_balance_90d), 2) as avg_observed_balance_90d,
    round(avg(avg_monthly_credit), 2) as avg_monthly_credit,
    round(avg(monthly_payment), 2) as avg_monthly_payment,
    round(avg(net_flow_90d), 2) as avg_net_flow_90d,
    round(avg(transaction_count_90d), 2) as avg_transaction_count_90d,
    count(*) filter (where negative_balance_days_90d > 0) as loans_with_negative_balance,
    round(
        100.0 * count(*) filter (where negative_balance_days_90d > 0) / nullif(count(*), 0),
        2
    ) as negative_balance_incidence_pct,
    round(avg(payment_to_credit_pct), 2) as avg_payment_to_credit_pct,
    round(
        (percentile_cont(0.5) within group (order by payment_to_credit_pct))::numeric,
        2
    ) as median_payment_to_credit_pct
from loan_dataset
group by loan_status
order by loan_status;

--- Credit Risk Segmentation
with latest_pre_loan_balance as (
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
tx_90d as (
    select
        l.loan_id,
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
        count(t.trans_id) as transaction_count_90d,
        count(distinct t.transaction_date) filter (where t.balance < 0) as negative_balance_days_90d
    from cleaned.loan l
    left join cleaned.trans t
        on l.account_id = t.account_id
        and t.transaction_date >= l.loan_date - interval '90 days'
        and t.transaction_date < l.loan_date
    group by l.loan_id
),
loan_dataset as (
    select
        l.loan_id,
        l.account_id,
        l.loan_date,
        l.loan_status,
        l.loan_amount,
        l.monthly_payment,
        round(lb.pre_loan_balance, 2) as pre_loan_balance,
        round(tx.avg_observed_balance_90d, 2) as avg_observed_balance_90d,
        round(tx.min_balance_90d, 2) as min_balance_90d,
        round(tx.credit_amount_90d, 2) as credit_amount_90d,
        round(tx.debit_amount_90d, 2) as debit_amount_90d,
        round(tx.credit_amount_90d - tx.debit_amount_90d, 2) as net_flow_90d,
        tx.transaction_count_90d,
        tx.negative_balance_days_90d,
        round(tx.credit_amount_90d / 3.0, 2) as avg_monthly_credit,
        round(
            100.0 * l.monthly_payment / nullif(tx.credit_amount_90d / 3.0, 0),
            2
        ) as payment_to_credit_pct,
        (l.loan_date - a.opening_date) as account_history_days
    from cleaned.loan l
    left join cleaned.account a
        on l.account_id = a.account_id
    left join latest_pre_loan_balance lb
        on l.loan_id = lb.loan_id
    left join tx_90d tx
        on l.loan_id = tx.loan_id
),
scored_loans as (
    select
        *,
        case
            when transaction_count_90d = 0
                or payment_to_credit_pct is null
                or net_flow_90d is null
            then null
            else
                (case when negative_balance_days_90d > 0 then 1 else 0 end)
                + (case when payment_to_credit_pct >= 30 then 1 else 0 end)
                + (case when net_flow_90d < 0 then 1 else 0 end)
        end as stress_score
    from loan_dataset
),
segment_summary as (
    select
        coalesce(stress_score, 99) as sort_order,
        case stress_score
            when 0 then 'No Indicators'
            when 1 then 'One Indicator'
            when 2 then 'Two Indicators'
            when 3 then 'Three Indicators'
            else 'Insufficient Data'
        end as stress_segment,
        count(*) as total_loans,
        sum(loan_amount) as total_loan_amount,
        avg(loan_amount) as avg_loan_amount,
        avg(pre_loan_balance) as avg_pre_loan_balance,
        (percentile_cont(0.5) within group (order by payment_to_credit_pct))::numeric as median_payment_to_credit_pct,
        count(*) filter (where loan_status = 'Completed - Unpaid') as completed_unpaid_loans,
        count(*) filter (where loan_status = 'Active - In Debt') as active_in_debt_loans,
        count(*) filter (
            where loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        coalesce(
            sum(loan_amount) filter (
                where loan_status in ('Completed - Unpaid', 'Active - In Debt')
            ),
            0
        ) as adverse_status_loan_amount
    from scored_loans
    group by stress_score
)
select
    stress_segment,
    total_loans,
    round(
        100.0 * total_loans / nullif(sum(total_loans) over (), 0),
        2
    ) as loan_share_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_pre_loan_balance, 2) as avg_pre_loan_balance,
    round(median_payment_to_credit_pct, 2) as median_payment_to_credit_pct,
    completed_unpaid_loans,
    active_in_debt_loans,
    adverse_status_loans,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct,
    round(
        100.0 * adverse_status_loans / nullif(sum(adverse_status_loans) over (), 0),
        2
    ) as adverse_status_capture_pct,
    round(adverse_status_loan_amount, 2) as adverse_status_loan_amount
from segment_summary
order by sort_order;

--- Geographic Banking Footprint
with client_by_district as (
    select
        district_id,
        count(*) as client_count
    from cleaned.client
    group by district_id
),
account_by_district as (
    select
        district_id,
        count(*) as account_count
    from cleaned.account
    group by district_id
),
region_summary as (
    select
        d.region,
        count(d.district_id) as total_districts,
        count(d.district_id) filter (
            where coalesce(a.account_count, 0) > 0
        ) as districts_with_accounts,
        sum(d.population) as total_population,
        coalesce(sum(c.client_count), 0) as total_clients,
        coalesce(sum(a.account_count), 0) as total_accounts
    from cleaned.district d
    left join client_by_district c
        on d.district_id = c.district_id
    left join account_by_district a
        on d.district_id = a.district_id
    group by d.region
)
select
    region,
    total_districts,
    districts_with_accounts,
    round(
        100.0 * districts_with_accounts / nullif(total_districts, 0),
        2
    ) as district_coverage_pct,
    total_population,
    total_clients,
    total_accounts,
    round(
        100.0 * total_clients / nullif(sum(total_clients) over (), 0),
        2
    ) as client_share_pct,
    round(
        100.0 * total_accounts / nullif(sum(total_accounts) over (), 0),
        2
    ) as account_share_pct,
    round(
        100.0 * total_population / nullif(sum(total_population) over (), 0),
        2
    ) as population_share_pct,
    round(
        1000.0 * total_clients / nullif(total_population, 0),
        2
    ) as clients_per_1000_inhabitants,
    round(
        1000.0 * total_accounts / nullif(total_population, 0),
        2
    ) as accounts_per_1000_inhabitants,
    round(
        (1.0 * total_accounts / nullif(sum(total_accounts) over (), 0))
        / nullif(1.0 * total_population / nullif(sum(total_population) over (), 0), 0),
        2
    ) as account_representation_index
from region_summary
order by total_accounts desc;

--- Regional Financial Performance
with tx_1998 as (
    select
        account_id,
        count(*) as tx_count_1998,
        coalesce(
            sum(amount) filter (where transaction_type = 'Credit'),
            0
        ) as credit_amount_1998,
        coalesce(
            sum(amount) filter (where transaction_type = 'Debit'),
            0
        ) as debit_amount_1998
    from cleaned.trans
    where transaction_date >= '1998-01-01'::date
        and transaction_date <= '1998-12-31'::date
    group by account_id
),
latest_balance as (
    select
        account_id,
        balance as closing_balance
    from (
        select
            account_id,
            balance,
            row_number() over (
                partition by account_id
                order by transaction_date desc, trans_id desc
            ) as rn
        from cleaned.trans
        where transaction_date <= '1998-12-31'::date
    ) ranked
    where rn = 1
),
card_accounts as (
    select distinct
        d.account_id
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
    where c.issue_date <= '1998-12-31'::date
),
loan_accounts as (
    select distinct
        account_id
    from cleaned.loan
    where loan_date <= '1998-12-31'::date
),
region_summary as (
    select
        dist.region,
        count(a.account_id) as total_accounts,
        count(t.account_id) as active_accounts_1998,
        coalesce(sum(t.tx_count_1998), 0) as total_transactions,
        coalesce(sum(t.credit_amount_1998), 0) as total_credit_amount,
        coalesce(sum(t.debit_amount_1998), 0) as total_debit_amount,
        coalesce(sum(lb.closing_balance), 0) as total_closing_balance,
        avg(lb.closing_balance) as avg_closing_balance,
        count(ca.account_id) as accounts_with_cards,
        count(la.account_id) as accounts_with_loans
    from cleaned.account a
    join cleaned.district dist
        on a.district_id = dist.district_id
    left join tx_1998 t
        on a.account_id = t.account_id
    left join latest_balance lb
        on a.account_id = lb.account_id
    left join card_accounts ca
        on a.account_id = ca.account_id
    left join loan_accounts la
        on a.account_id = la.account_id
    group by dist.region
)
select
    region,
    total_accounts,
    active_accounts_1998,
    round(
        100.0 * active_accounts_1998 / nullif(total_accounts, 0),
        2
    ) as active_account_pct,
    total_transactions,
    round(
        1.0 * total_transactions / nullif(active_accounts_1998, 0),
        2
    ) as avg_transactions_per_active_account,
    round(total_credit_amount, 2) as total_credit_amount,
    round(total_debit_amount, 2) as total_debit_amount,
    round(total_credit_amount - total_debit_amount, 2) as net_transaction_flow,
    round(total_credit_amount + total_debit_amount, 2) as transaction_volume,
    round(
        100.0 * (total_credit_amount + total_debit_amount)
        / nullif(sum(total_credit_amount + total_debit_amount) over (), 0),
        2
    ) as transaction_volume_share_pct,
    round(
        (total_credit_amount + total_debit_amount) / nullif(total_accounts, 0),
        2
    ) as avg_volume_per_account,
    round(total_closing_balance, 2) as total_closing_balance,
    round(avg_closing_balance, 2) as avg_closing_balance,
    round(
        100.0 * total_closing_balance / nullif(sum(total_closing_balance) over (), 0),
        2
    ) as balance_share_pct,
    round(
        100.0 * accounts_with_cards / nullif(total_accounts, 0),
        2
    ) as card_penetration_pct,
    round(
        100.0 * accounts_with_loans / nullif(total_accounts, 0),
        2
    ) as loan_penetration_pct
from region_summary
order by transaction_volume desc;

--- Regional Loan Performance & Credit Risk
with region_accounts as (
    select
        d.region,
        count(a.account_id) as total_accounts
    from cleaned.district d
    left join cleaned.account a
        on d.district_id = a.district_id
    group by d.region
),
region_loans as (
    select
        d.region,
        count(l.loan_id) as total_loans,
        count(distinct l.account_id) as accounts_with_loans,
        sum(l.loan_amount) as total_loan_amount,
        avg(l.loan_amount) as avg_loan_amount,
        avg(l.duration_months) as avg_duration_months,
        avg(
            extract(year from age('1998-12-31'::date, l.loan_date)) * 12
            + extract(month from age('1998-12-31'::date, l.loan_date))
        ) as avg_loan_age_months,
        count(*) filter (
            where l.loan_status in ('Completed - Fully Repaid', 'Completed - Unpaid')
        ) as completed_loans,
        count(*) filter (
            where l.loan_status = 'Completed - Unpaid'
        ) as completed_unpaid_loans,
        count(*) filter (
            where l.loan_status in ('Active - Performing', 'Active - In Debt')
        ) as active_loans,
        count(*) filter (
            where l.loan_status = 'Active - In Debt'
        ) as active_in_debt_loans,
        count(*) filter (
            where l.loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans,
        coalesce(
            sum(l.loan_amount) filter (
                where l.loan_status in ('Completed - Unpaid', 'Active - In Debt')
            ),
            0
        ) as adverse_status_loan_amount
    from cleaned.loan l
    join cleaned.account a
        on l.account_id = a.account_id
    join cleaned.district d
        on a.district_id = d.district_id
    group by d.region
),
regional_summary as (
    select
        ra.region,
        ra.total_accounts,
        coalesce(rl.total_loans, 0) as total_loans,
        coalesce(rl.accounts_with_loans, 0) as accounts_with_loans,
        coalesce(rl.total_loan_amount, 0) as total_loan_amount,
        rl.avg_loan_amount,
        rl.avg_duration_months,
        rl.avg_loan_age_months,
        coalesce(rl.completed_loans, 0) as completed_loans,
        coalesce(rl.completed_unpaid_loans, 0) as completed_unpaid_loans,
        coalesce(rl.active_loans, 0) as active_loans,
        coalesce(rl.active_in_debt_loans, 0) as active_in_debt_loans,
        coalesce(rl.adverse_status_loans, 0) as adverse_status_loans,
        coalesce(rl.adverse_status_loan_amount, 0) as adverse_status_loan_amount
    from region_accounts ra
    left join region_loans rl
        on ra.region = rl.region
)
select
    region,
    total_accounts,
    total_loans,
    round(
        100.0 * accounts_with_loans / nullif(total_accounts, 0),
        2
    ) as loan_penetration_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(
        100.0 * total_loan_amount / nullif(sum(total_loan_amount) over (), 0),
        2
    ) as loan_amount_share_pct,
    round(avg_loan_amount, 2) as avg_loan_amount,
    round(avg_duration_months, 2) as avg_duration_months,
    round(avg_loan_age_months, 2) as avg_loan_age_months,
    completed_loans,
    completed_unpaid_loans,
    round(
        100.0 * completed_unpaid_loans / nullif(completed_loans, 0),
        2
    ) as completed_non_repayment_rate_pct,
    active_loans,
    active_in_debt_loans,
    round(
        100.0 * active_in_debt_loans / nullif(active_loans, 0),
        2
    ) as active_in_debt_rate_pct,
    adverse_status_loans,
    round(
        100.0 * adverse_status_loans / nullif(total_loans, 0),
        2
    ) as adverse_status_rate_pct,
    round(adverse_status_loan_amount, 2) as adverse_status_loan_amount,
    round(
        100.0 * adverse_status_loan_amount / nullif(total_loan_amount, 0),
        2
    ) as adverse_status_amount_share_pct,
    round(
        (1.0 * adverse_status_loans / nullif(total_loans, 0))
        / nullif(
            1.0 * sum(adverse_status_loans) over () / nullif(sum(total_loans) over (), 0),
            0
        ),
        2
    ) as risk_concentration_index
from regional_summary
order by adverse_status_rate_pct desc;

---  Strategic Regional Opportunity Assessment
with region_demographics as (
    select
        region,
        sum(population) as total_population,
        sum(population * average_salary) filter (
            where average_salary is not null
        ) / nullif(
            sum(population) filter (where average_salary is not null),
            0
        ) as weighted_avg_salary,
        sum(population * unemployment_rate_1996) filter (
            where unemployment_rate_1996 is not null
        ) / nullif(
            sum(population) filter (where unemployment_rate_1996 is not null),
            0
        ) as weighted_unemployment_rate_1996,
        sum(population * urban_population_pct) filter (
            where urban_population_pct is not null
        ) / nullif(
            sum(population) filter (where urban_population_pct is not null),
            0
        ) as urban_population_pct
    from cleaned.district
    group by region
),
tx_1998 as (
    select
        account_id,
        coalesce(
            sum(amount) filter (where transaction_type in ('Credit', 'Debit')),
            0
        ) as tx_volume_1998
    from cleaned.trans
    where transaction_date >= '1998-01-01'::date
        and transaction_date <= '1998-12-31'::date
    group by account_id
),
latest_balance as (
    select
        account_id,
        balance as closing_balance
    from (
        select
            account_id,
            balance,
            row_number() over (
                partition by account_id
                order by transaction_date desc, trans_id desc
            ) as rn
        from cleaned.trans
        where transaction_date <= '1998-12-31'::date
    ) ranked
    where rn = 1
),
card_accounts as (
    select distinct
        d.account_id
    from cleaned.card c
    join cleaned.disp d
        on c.disp_id = d.disp_id
    where c.issue_date <= '1998-12-31'::date
),
loan_accounts as (
    select distinct
        account_id
    from cleaned.loan
    where loan_date <= '1998-12-31'::date
),
region_activity as (
    select
        dist.region,
        count(a.account_id) as total_accounts,
        coalesce(sum(t.tx_volume_1998), 0) as total_tx_volume_1998,
        avg(lb.closing_balance) as avg_closing_balance,
        count(ca.account_id) as accounts_with_cards,
        count(la.account_id) as accounts_with_loans
    from cleaned.account a
    join cleaned.district dist
        on a.district_id = dist.district_id
    left join tx_1998 t
        on a.account_id = t.account_id
    left join latest_balance lb
        on a.account_id = lb.account_id
    left join card_accounts ca
        on a.account_id = ca.account_id
    left join loan_accounts la
        on a.account_id = la.account_id
    group by dist.region
),
region_loans as (
    select
        dist.region,
        count(l.loan_id) as total_loans,
        sum(l.loan_amount) as total_loan_amount,
        count(*) filter (
            where l.loan_status in ('Completed - Unpaid', 'Active - In Debt')
        ) as adverse_status_loans
    from cleaned.loan l
    join cleaned.account a
        on l.account_id = a.account_id
    join cleaned.district dist
        on a.district_id = dist.district_id
    where l.loan_date <= '1998-12-31'::date
    group by dist.region
),
regional_metrics as (
    select
        rd.region,
        rd.total_population,
        coalesce(ra.total_accounts, 0) as total_accounts,
        (
            1.0 * coalesce(ra.total_accounts, 0)
            / nullif(sum(coalesce(ra.total_accounts, 0)) over (), 0)
        ) / nullif(
            1.0 * rd.total_population
            / nullif(sum(rd.total_population) over (), 0),
            0
        ) as account_representation_index,
        rd.weighted_avg_salary,
        rd.weighted_unemployment_rate_1996,
        rd.urban_population_pct,
        coalesce(ra.total_tx_volume_1998, 0)
            / nullif(coalesce(ra.total_accounts, 0), 0) as avg_volume_per_account,
        ra.avg_closing_balance,
        100.0 * coalesce(ra.accounts_with_cards, 0)
            / nullif(coalesce(ra.total_accounts, 0), 0) as card_penetration_pct,
        100.0 * coalesce(ra.accounts_with_loans, 0)
            / nullif(coalesce(ra.total_accounts, 0), 0) as loan_penetration_pct,
        coalesce(rl.total_loan_amount, 0) as total_loan_amount,
        100.0 * coalesce(rl.adverse_status_loans, 0)
            / nullif(coalesce(rl.total_loans, 0), 0) as adverse_status_rate_pct,
        (
            1.0 * coalesce(rl.adverse_status_loans, 0)
            / nullif(coalesce(rl.total_loans, 0), 0)
        ) / nullif(
            1.0 * sum(coalesce(rl.adverse_status_loans, 0)) over ()
            / nullif(sum(coalesce(rl.total_loans, 0)) over (), 0),
            0
        ) as risk_concentration_index
    from region_demographics rd
    left join region_activity ra
        on rd.region = ra.region
    left join region_loans rl
        on rd.region = rl.region
)
select
    region,
    total_population,
    total_accounts,
    round(account_representation_index, 2) as account_representation_index,
    round(weighted_avg_salary, 2) as weighted_avg_salary,
    round(weighted_unemployment_rate_1996, 2) as weighted_unemployment_rate_1996,
    round(urban_population_pct, 2) as urban_population_pct,
    round(avg_volume_per_account, 2) as avg_volume_per_account,
    round(avg_closing_balance, 2) as avg_closing_balance,
    round(card_penetration_pct, 2) as card_penetration_pct,
    round(loan_penetration_pct, 2) as loan_penetration_pct,
    round(total_loan_amount, 2) as total_loan_amount,
    round(adverse_status_rate_pct, 2) as adverse_status_rate_pct,
    round(risk_concentration_index, 2) as risk_concentration_index,
    case
        when account_representation_index < 1 and risk_concentration_index <= 1
            then 'Expansion Candidate'
        when account_representation_index < 1 and risk_concentration_index > 1
            then 'Selective Expansion Review'
        when account_representation_index >= 1 and risk_concentration_index <= 1
            then 'Relationship Development'
        when account_representation_index >= 1 and risk_concentration_index > 1
            then 'Risk Management Focus'
    end as strategic_segment
from regional_metrics
order by strategic_segment, total_accounts desc;






























