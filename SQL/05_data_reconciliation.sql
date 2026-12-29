---Row Count Reconciliation
with row_counts as (
    select 1 as sort_order, 'District' as table_name,
        (select count(*) from raw.district) as raw_rows,
        (select count(*) from cleaned.district) as cleaned_rows
    union all
    select 2, 'Account',
        (select count(*) from raw.account),
        (select count(*) from cleaned.account)
    union all
    select 3, 'Client',
        (select count(*) from raw.client),
        (select count(*) from cleaned.client)
    union all
    select 4, 'Disposition',
        (select count(*) from raw.disp),
        (select count(*) from cleaned.disp)
    union all
    select 5, 'Card',
        (select count(*) from raw.card),
        (select count(*) from cleaned.card)
    union all
    select 6, 'Loan',
        (select count(*) from raw.loan),
        (select count(*) from cleaned.loan)
    union all
    select 7, 'Permanent Order',
        (select count(*) from raw."order"),
        (select count(*) from cleaned.permanent_order)
    union all
    select 8, 'Transaction',
        (select count(*) from raw.trans),
        (select count(*) from cleaned.trans)
),
final_counts as (
    select sort_order, table_name, raw_rows, cleaned_rows
    from row_counts
    union all
    select 9, 'Total', sum(raw_rows), sum(cleaned_rows)
    from row_counts
)
select
    table_name,
    raw_rows,
    cleaned_rows,
    cleaned_rows - raw_rows as row_difference,
    case
        when raw_rows = cleaned_rows then 'pass'
        else 'fail'
    end as result
from final_counts
order by sort_order;

--- Monetary Reconciliation
with monetary_totals as (
    select
        'Total loan amount' as metric,
        (select sum(amount::numeric) from raw.loan) as raw_total,
        (select sum(loan_amount) from cleaned.loan) as cleaned_total
    union all
    select
        'Sum of monthly loan payments',
        (select sum(payments::numeric) from raw.loan),
        (select sum(monthly_payment) from cleaned.loan)
    union all
    select
        'Total permanent order payment amount',
        (select sum(amount::numeric) from raw."order"),
        (select sum(payment_amount) from cleaned.permanent_order)
    union all
    select
        'Total transaction amount',
        (select sum(amount::numeric) from raw.trans),
        (select sum(amount) from cleaned.trans)
    union all
    select
        'Total credit transaction amount',
        (select sum(amount::numeric) from raw.trans where trim(type) = 'PRIJEM'),
        (select sum(amount) from cleaned.trans where transaction_type = 'Credit')
    union all
    select
        'Total debit transaction amount',
        (select sum(amount::numeric) from raw.trans where trim(type) in ('VYDAJ', 'VYBER')),
        (select sum(amount) from cleaned.trans where transaction_type = 'Debit')
)
select
    metric,
    raw_total,
    cleaned_total,
    cleaned_total - raw_total as monetary_difference,
    case
        when cleaned_total = raw_total then 'pass'
        else 'fail'
    end as result
from monetary_totals;