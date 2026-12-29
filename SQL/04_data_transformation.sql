create table cleaned.district (
	district_id int primary key,
	district_name text,
	region text,
	population int,
	municipalities_under_500 int,
	municipalities_500_1999 int,
	municipalities_2000_9999 int,
	municipalities_over_10000 int,
	city_count int,
	urban_population_pct numeric ,
	average_salary numeric,
	unemployment_rate_1995 numeric,
	unemployment_rate_1996 numeric,
	entrepreneurs_per_1000 int,
	crimes_1995 int,
	crimes_1996 int 
);
insert into cleaned.district (
    district_id,
    district_name,
    region,
    population,
    municipalities_under_500,
    municipalities_500_1999,
    municipalities_2000_9999,
    municipalities_over_10000,
    city_count,
    urban_population_pct,
    average_salary,
    unemployment_rate_1995,
    unemployment_rate_1996,
    entrepreneurs_per_1000,
    crimes_1995,
    crimes_1996
)
select
    trim(a1::text)::int,
    trim(a2),
    initcap(trim(a3)),
    trim(a4::text)::int,
    trim(a5::text)::int,
    trim(a6::text)::int,
    trim(a7::text)::int,
    trim(a8::text)::int,
    trim(a9::text)::int,
    trim(a10::text)::numeric,
    trim(a11::text)::int,
    nullif(trim(a12::text), '?')::numeric,
    trim(a13::text)::numeric,
    trim(a14::text)::int,
    nullif(trim(a15::text), '?')::int,
    trim(a16::text)::int
from raw.district;

create table cleaned.account (
    account_id int primary key,
    district_id int not null references cleaned.district(district_id),
    statement_frequency text not null,
    opening_date date not null
);

insert into cleaned.account (
    account_id,
    district_id,
    statement_frequency,
    opening_date
)
select
    account_id::int,
    district_id::int,
    case
        when trim(frequency) = 'POPLATEK MESICNE' then 'Monthly'
        when trim(frequency) = 'POPLATEK TYDNE' then 'Weekly'
        when trim(frequency) = 'POPLATEK PO OBRATU' then 'After Transaction'
    end,
    make_date(
        1900 + substring(date::text, 1, 2)::int,
        substring(date::text, 3, 2)::int,
        substring(date::text, 5, 2)::int
    )
from raw.account;

create table cleaned.client (
    client_id int primary key,
    birth_number text not null,
    birth_date date not null,
    gender text not null,
    district_id int not null references cleaned.district(district_id)
);

with birth_data as (
    select
        client_id::int as client_id,
        lpad(trim(birth_number::text), 6, '0') as birth_number,
        district_id::int as district_id
    from raw.client
),
decoded as (
    select
        *,
        substring(birth_number, 1, 2)::int as birth_year,
        substring(birth_number, 3, 2)::int as encoded_month,
        substring(birth_number, 5, 2)::int as birth_day
    from birth_data
)
insert into cleaned.client (
    client_id,
    birth_number,
    birth_date,
    gender,
    district_id
)
select
    client_id,
    birth_number,
    make_date(
        1900 + birth_year,
        case
            when encoded_month between 51 and 62 then encoded_month - 50
            else encoded_month
        end,
        birth_day
    ),
    case
        when encoded_month between 1 and 12 then 'Male'
        when encoded_month between 51 and 62 then 'Female'
    end,
    district_id
from decoded;

create table cleaned.disp (
    disp_id int primary key,
    client_id int not null references cleaned.client(client_id),
    account_id int not null references cleaned.account(account_id),
    disposition_type text not null
);
insert into cleaned.disp (
    disp_id,
    client_id,
    account_id,
    disposition_type
)
select
    disp_id::int,
    client_id::int,
    account_id::int,
    case
        when trim(type) = 'OWNER' then 'Owner'
        when trim(type) = 'DISPONENT' then 'Authorized User'
    end
from raw.disp;

create table cleaned.card (
    card_id int primary key,
    disp_id int not null references cleaned.disp(disp_id),
    card_type text not null,
    issue_date date not null
);
insert into cleaned.card (
    card_id,
    disp_id,
    card_type,
    issue_date
)
select
    card_id::int,
    disp_id::int,
    initcap(trim(type)),
    make_date(
        1900 + substring(trim(issued::text), 1, 2)::int,
        substring(trim(issued::text), 3, 2)::int,
        substring(trim(issued::text), 5, 2)::int
    )
from raw.card;

create table cleaned.loan (
    loan_id int primary key,
    account_id int not null references cleaned.account(account_id),
    loan_date date not null,
    loan_amount numeric not null,
    duration_months int not null,
    monthly_payment numeric not null,
    loan_status text not null
);

insert into cleaned.loan (
    loan_id,
    account_id,
    loan_date,
    loan_amount,
    duration_months,
    monthly_payment,
    loan_status
)
select
    loan_id::int,
    account_id::int,
    make_date(
        1900 + substring(date::text, 1, 2)::int,
        substring(date::text, 3, 2)::int,
        substring(date::text, 5, 2)::int
    ),
    amount::numeric,
    duration::int,
    payments::numeric,
    case
        when trim(status) = 'A' then 'Completed - Fully Repaid'
        when trim(status) = 'B' then 'Completed - Unpaid'
        when trim(status) = 'C' then 'Active - Performing'
        when trim(status) = 'D' then 'Active - In Debt'
    end
from raw.loan;

create table cleaned.permanent_order (
    order_id int primary key,
    account_id int not null references cleaned.account(account_id),
    recipient_bank text not null,
    recipient_account text not null,
    payment_amount numeric not null,
    payment_purpose text
);
insert into cleaned.permanent_order (
    order_id,
    account_id,
    recipient_bank,
    recipient_account,
    payment_amount,
    payment_purpose
)
select
    order_id::int,
    account_id::int,
    trim(bank_to::text),
    trim(account_to::text),
    amount::numeric,
    case
        when trim(k_symbol) = 'SIPO' then 'Household Payment'
        when trim(k_symbol) = 'UVER' then 'Loan Payment'
        when trim(k_symbol) = 'POJISTNE' then 'Insurance Payment'
        when trim(k_symbol) = 'LEASING' then 'Leasing Payment'
        else nullif(trim(k_symbol), '')
    end
from raw."order";

create table cleaned.trans (
    trans_id int primary key,
    account_id int not null references cleaned.account(account_id),
    transaction_date date not null,
    transaction_type text not null,
    operation text not null,
    amount numeric not null,
    balance numeric not null,
    transaction_purpose text,
    counterparty_bank text,
    counterparty_account text
);
insert into cleaned.trans (
    trans_id,
    account_id,
    transaction_date,
    transaction_type,
    operation,
    amount,
    balance,
    transaction_purpose,
    counterparty_bank,
    counterparty_account
)
select
    t.trans_id::int,
    t.account_id::int,
    make_date(
        1900 + substring(t.date::text, 1, 2)::int,
        substring(t.date::text, 3, 2)::int,
        substring(t.date::text, 5, 2)::int
    ),
    case
        when trim(t.type) = 'PRIJEM' then 'Credit'
        when trim(t.type) in ('VYDAJ', 'VYBER') then 'Debit'
    end,
    case
        when trim(t.operation) = 'VYBER' then 'Cash Withdrawal'
        when trim(t.operation) = 'VKLAD' then 'Cash Deposit'
        when trim(t.operation) = 'PREVOD NA UCET' then 'Transfer Out'
        when trim(t.operation) = 'PREVOD Z UCTU' then 'Transfer In'
        when trim(t.operation) = 'VYBER KARTOU' then 'Card Withdrawal'
        when (t.operation is null or trim(t.operation) = '')
             and trim(t.k_symbol) = 'UROK' then 'Interest Credit'
        else nullif(trim(t.operation), '')
    end,
    t.amount::numeric,
    t.balance::numeric,
    case
        when trim(t.k_symbol) = 'UROK' then 'Interest Credited'
        when trim(t.k_symbol) = 'DUCHOD' then 'Pension'
        when trim(t.k_symbol) = 'SIPO' then 'Household Payment'
        when trim(t.k_symbol) = 'POJISTNE' then 'Insurance Payment'
        when trim(t.k_symbol) = 'UVER' then 'Loan Payment'
        when trim(t.k_symbol) = 'SLUZBY' then 'Statement Fee'
        when trim(t.k_symbol) = 'SANKC. UROK' then 'Penalty Interest'
        else nullif(trim(t.k_symbol), '')
    end,
    nullif(trim(t.bank::text), ''),
    case
        when nullif(trim(t.account::text), '') is null then null
        when trim(t.account::text) = '0'
             and trim(t.operation) in ('VYBER', 'VYBER KARTOU') then null
        else trim(t.account::text)
    end
from raw.trans t;

select
    count(*) as total_transactions,
    count(distinct t.trans_id) as distinct_transaction_ids,
    count(*) filter (where a.account_id is null) as orphan_account_references,
    count(*) filter (where t.amount < 0) as negative_transaction_amounts,
    count(*) filter (
        where t.operation is null or trim(t.operation) = ''
    ) as missing_operations,
    count(*) filter (
        where t.operation = 'Interest Credit'
    ) as interest_credit_transactions,
    count(*) filter (
        where t.counterparty_bank is null
    ) as null_counterparty_banks,
    count(*) filter (
        where t.counterparty_account is null
    ) as null_counterparty_accounts,
    count(*) filter (
        where t.transaction_purpose is null
    ) as null_transaction_purposes,
    count(*) filter (
        where t.transaction_date < a.opening_date
    ) as transactions_before_account_opening
from cleaned.trans t
left join cleaned.account a
    on t.account_id = a.account_id;














































































