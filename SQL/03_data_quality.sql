---primary key validation 
WITH all_ids AS (
    SELECT 'Account' AS table_name, account_id::TEXT AS id FROM raw.account
    UNION ALL
    SELECT 'Card', card_id::TEXT FROM raw.card
    UNION ALL
    SELECT 'Client', client_id::TEXT FROM raw.client
    UNION ALL
    SELECT 'Disposition', disp_id::TEXT FROM raw.disp
    UNION ALL
    SELECT 'District', a1::TEXT FROM raw.district
    UNION ALL
    SELECT 'Loan', loan_id::TEXT FROM raw.loan
    UNION ALL
    SELECT 'Order', order_id::TEXT FROM raw."order"
    UNION ALL
    SELECT 'Transaction', trans_id::TEXT FROM raw.trans
),
validation AS (
    SELECT
        table_name,
        COUNT(*) AS total_rows,
        COUNT(DISTINCT id) AS distinct_ids,
        COUNT(*) FILTER (WHERE id IS NULL) AS null_ids,
        COUNT(*) FILTER (WHERE TRIM(id) = '') AS blank_ids
    FROM all_ids
    GROUP BY table_name
)
SELECT
    table_name,
    total_rows,
    distinct_ids,
    null_ids,
    blank_ids,
    CASE
        WHEN total_rows = distinct_ids
             AND null_ids = 0
             AND blank_ids = 0
        THEN 'YES'
        ELSE 'NO'
    END AS valid_pk
FROM validation
ORDER BY table_name;

---refrential integrity check
SELECT
    'Account' AS child_table,
    'district_id' AS foreign_key,
    'District' AS parent_table,
    COUNT(*) AS orphan_records
FROM raw.account a
WHERE a.district_id IS NOT NULL
  AND NOT EXISTS (
      SELECT 1
      FROM raw.district d
      WHERE d.a1 = a.district_id
  )
UNION ALL
SELECT
    'Client',
    'district_id',
    'District',
    COUNT(*)
FROM raw.client c
WHERE c.district_id IS NOT NULL
  AND NOT EXISTS (
      SELECT 1
      FROM raw.district d
      WHERE d.a1 = c.district_id
  )
UNION ALL
SELECT
    'Card',
    'disp_id',
    'Disposition',
    COUNT(*)
FROM raw.card c
WHERE c.disp_id IS NOT NULL
  AND NOT EXISTS (
      SELECT 1
      FROM raw.disp dp
      WHERE dp.disp_id = c.disp_id
  )
UNION ALL
SELECT
    'Disposition',
    'client_id',
    'Client',
    COUNT(*)
FROM raw.disp dp
WHERE dp.client_id IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM raw.client c
    WHERE c.client_id = dp.client_id
)
UNION ALL
SELECT
    'Disposition',
    'account_id',
    'Account',
    COUNT(*)
FROM raw.disp dp
WHERE dp.account_id IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM raw.account a
    WHERE a.account_id = dp.account_id
)
UNION ALL
SELECT
    'Loan',
    'account_id',
    'Account',
    COUNT(*)
FROM raw.loan l
WHERE l.account_id IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM raw.account a
    WHERE a.account_id = l.account_id
)
UNION ALL
SELECT
    'Order',
    'account_id',
    'Account',
    COUNT(*)
FROM raw."order" o
WHERE o.account_id IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM raw.account a
    WHERE a.account_id = o.account_id
)
UNION ALL
SELECT
    'Transaction',
    'account_id',
    'Account',
    COUNT(*)
FROM raw.trans t
WHERE t.account_id IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM raw.account a
    WHERE a.account_id = t.account_id
);
--- checking for null and blank values in foreign keys 
WITH fk_check AS (
    SELECT 'Account' AS child_table,
           'district_id' AS foreign_key,
           district_id::TEXT AS fk_value
    FROM raw.account
    UNION ALL
    SELECT 'Client', 'district_id', district_id::TEXT
    FROM raw.client
    UNION ALL
    SELECT 'Disposition', 'client_id', client_id::TEXT
    FROM raw.disp
    UNION ALL
    SELECT 'Disposition', 'account_id', account_id::TEXT
    FROM raw.disp
    UNION ALL
    SELECT 'Card', 'disp_id', disp_id::TEXT
    FROM raw.card
    UNION ALL
    SELECT 'Loan', 'account_id', account_id::TEXT
    FROM raw.loan
    UNION ALL
    SELECT 'Order', 'account_id', account_id::TEXT
    FROM raw."order"
    UNION ALL
    SELECT 'Transaction', 'account_id', account_id::TEXT
    FROM raw.trans
)
SELECT
    child_table,
    foreign_key,
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (
        WHERE fk_value IS NULL
    ) AS null_fks,
    COUNT(*) FILTER (
        WHERE fk_value IS NOT NULL
          AND TRIM(fk_value) = ''
    ) AS blank_fks
FROM fk_check
GROUP BY child_table, foreign_key
ORDER BY child_table, foreign_key;

---Missing Value Analysis
WITH all_data AS (
    SELECT 'account' AS table_name, TO_JSONB(a) AS row_data
    FROM raw.account a
    UNION ALL
    SELECT 'client', TO_JSONB(c)
    FROM raw.client c
    UNION ALL
    SELECT 'disposition', TO_JSONB(d)
    FROM raw.disp d
    UNION ALL
    SELECT 'card', TO_JSONB(c)
    FROM raw.card c
    UNION ALL
    SELECT 'district', TO_JSONB(d)
    FROM raw.district d
    UNION ALL
    SELECT 'loan', TO_JSONB(l)
    FROM raw.loan l
    UNION ALL
    SELECT 'order', TO_JSONB(o)
    FROM raw."order" o
    UNION ALL
    SELECT 'trans', TO_JSONB(t)
    FROM raw.trans t
),
columns_data AS (
    SELECT
        a.table_name,
        j.key AS column_name,
        j.value AS column_value
    FROM all_data a
    CROSS JOIN LATERAL JSONB_EACH_TEXT(a.row_data) j
    WHERE (a.table_name, j.key) NOT IN (
        ('account', 'account_id'),
        ('account', 'district_id'),
        ('client', 'client_id'),
        ('client', 'district_id'),
        ('disposition', 'disp_id'),
        ('disposition', 'client_id'),
        ('disposition', 'account_id'),
        ('card', 'card_id'),
        ('card', 'disp_id'),
        ('district', 'district_id'),
        ('loan', 'loan_id'),
        ('loan', 'account_id'),
        ('order', 'order_id'),
        ('order', 'account_id'),
        ('trans', 'trans_id'),
        ('trans', 'account_id')
    )
),
missing_analysis AS (
    SELECT
        table_name,
        column_name,
        COUNT(*) AS total_rows,
        COUNT(*) FILTER (
            WHERE column_value IS NULL
        ) AS null_count,
        COUNT(*) FILTER (
            WHERE column_value IS NOT NULL
              AND TRIM(column_value) = ''
        ) AS blank_count
    FROM columns_data
    GROUP BY table_name, column_name
)
SELECT
    table_name,
    column_name,
    total_rows,
    null_count,
    blank_count,
    null_count + blank_count AS missing_count,
    ROUND(
        100.0 * (null_count + blank_count)
        / NULLIF(total_rows, 0),
        2
    ) AS missing_pct
FROM missing_analysis
ORDER BY missing_pct DESC, table_name, column_name;

---
SELECT
    type,
    operation,
    COUNT(*) AS total_transactions,
    COUNT(*) FILTER (
        WHERE bank IS NULL OR TRIM(bank) = ''
    ) AS missing_bank_count,
    COUNT(*) FILTER (
        WHERE account IS NULL OR TRIM(account::TEXT) = ''
    ) AS missing_account_count,
    COUNT(*) FILTER (
        WHERE operation IS NULL OR TRIM(operation) = ''
    ) AS missing_operation_count
FROM raw.trans
GROUP BY type, operation
ORDER BY total_transactions DESC;

---
SELECT
    k_symbol,
    COUNT(*) AS total_transactions,
    SUM(amount::NUMERIC) AS total_amount,
    ROUND(AVG(amount::NUMERIC), 2) AS avg_amount
FROM raw.trans
WHERE operation IS NULL
   OR TRIM(operation) = ''
GROUP BY k_symbol
ORDER BY total_transactions DESC;

---
WITH all_data AS (
    SELECT 'account' AS table_name, TO_JSONB(a) AS row_data FROM raw.account a
    UNION ALL
    SELECT 'card', TO_JSONB(c) FROM raw.card c
    UNION ALL
    SELECT 'client', TO_JSONB(c) FROM raw.client c
    UNION ALL
    SELECT 'disp', TO_JSONB(d) FROM raw.disp d
    UNION ALL
    SELECT 'district', TO_JSONB(d) FROM raw.district d
    UNION ALL
    SELECT 'loan', TO_JSONB(l) FROM raw.loan l
    UNION ALL
    SELECT 'order', TO_JSONB(o) FROM raw."order" o
    UNION ALL
    SELECT 'trans', TO_JSONB(t) FROM raw.trans t
),
placeholder_check AS (
    SELECT
        a.table_name,
        j.key AS column_name,
        UPPER(TRIM(j.value)) AS placeholder_value
    FROM all_data a
    CROSS JOIN LATERAL JSONB_EACH_TEXT(a.row_data) AS j
    WHERE UPPER(TRIM(j.value)) IN ('?', 'NA', 'N/A', 'NULL')
)
SELECT
    table_name,
    column_name,
    placeholder_value,
    COUNT(*) AS placeholder_count
FROM placeholder_check
GROUP BY table_name, column_name, placeholder_value
ORDER BY placeholder_count DESC, table_name, column_name;

---
SELECT
    'account_id' AS column_name,
    'Non-numeric ID' AS validation,
    account_id::TEXT AS column_value,
    COUNT(*) AS record_count
FROM raw.account
WHERE account_id::TEXT !~ '^[0-9]+$'
GROUP BY account_id
UNION ALL
SELECT
    'district_id',
    'Non-numeric ID',
    district_id::TEXT,
    COUNT(*)
FROM raw.account
WHERE district_id::TEXT !~ '^[0-9]+$'
GROUP BY district_id
UNION ALL
SELECT
    'date',
    'Invalid YYMMDD format',
    date::TEXT,
    COUNT(*)
FROM raw.account
WHERE date IS NULL
   OR date::TEXT !~ '^[0-9]{6}$'
GROUP BY date
UNION ALL
SELECT
    'frequency',
    'Distinct frequency',
    frequency::TEXT,
    COUNT(*)
FROM raw.account
GROUP BY frequency
ORDER BY column_name, record_count DESC;

---
WITH date_check AS (
    SELECT
        date::TEXT AS raw_date,
        CASE
            WHEN date::TEXT ~ '^[0-9]{6}$'
             AND SUBSTRING(date::TEXT, 3, 2) BETWEEN '01' AND '12'
             AND SUBSTRING(date::TEXT, 5, 2) BETWEEN '01' AND '31'
            THEN MAKE_DATE(
                1900 + SUBSTRING(date::TEXT, 1, 2)::INT,
                SUBSTRING(date::TEXT, 3, 2)::INT,
                1
            ) + (SUBSTRING(date::TEXT, 5, 2)::INT - 1)
        END AS parsed_date
    FROM raw.account
),
validation AS (
    SELECT
        raw_date,
        parsed_date,
        CASE
            WHEN parsed_date IS NOT NULL
             AND TO_CHAR(parsed_date, 'YYMMDD') = raw_date
            THEN TRUE
            ELSE FALSE
        END AS is_valid
    FROM date_check
)
SELECT
    MIN(parsed_date) FILTER (WHERE is_valid) AS min_opening_date,
    MAX(parsed_date) FILTER (WHERE is_valid) AS max_opening_date,
    COUNT(*) FILTER (WHERE NOT is_valid) AS invalid_date_count,
    ARRAY_AGG(DISTINCT raw_date) FILTER (
        WHERE NOT is_valid
    ) AS invalid_dates
FROM validation;

---
WITH all_data AS (
    SELECT 'card' AS table_name, TO_JSONB(c) AS row_data FROM raw.card c
    UNION ALL
    SELECT 'client', TO_JSONB(c) FROM raw.client c
    UNION ALL
    SELECT 'disp', TO_JSONB(d) FROM raw.disp d
    UNION ALL
    SELECT 'district', TO_JSONB(d) FROM raw.district d
    UNION ALL
    SELECT 'loan', TO_JSONB(l) FROM raw.loan l
    UNION ALL
    SELECT 'order', TO_JSONB(o) FROM raw."order" o
),
columns_data AS (
    SELECT
        a.table_name,
        j.key AS column_name,
        TRIM(j.value) AS column_value
    FROM all_data a
    CROSS JOIN LATERAL JSONB_EACH_TEXT(a.row_data) j
),
classified AS (
    SELECT
        *,
        CASE
            WHEN table_name = 'client' AND column_name = 'birth_number'
                THEN 'birth_number'
            WHEN (table_name = 'loan' AND column_name = 'date')
              OR (table_name = 'card' AND column_name = 'issued')
                THEN 'date'
            WHEN (table_name = 'loan' AND column_name IN ('amount', 'payments'))
              OR (table_name = 'order' AND column_name = 'amount')
              OR (table_name = 'district' AND column_name IN ('a10', 'a12', 'a13'))
                THEN 'numeric'
            WHEN column_name LIKE '%_id'
              OR (table_name = 'order' AND column_name = 'account_to')
              OR (table_name = 'loan' AND column_name = 'duration')
              OR (table_name = 'district' AND column_name IN (
                  'a1', 'a4', 'a5', 'a6', 'a7', 'a8', 'a9',
                  'a11', 'a14', 'a15', 'a16'
              ))
                THEN 'integer'
            ELSE 'categorical'
        END AS validation_type
    FROM columns_data
),
prepared AS (
    SELECT
        *,
        CASE
            WHEN table_name = 'card' AND column_name = 'issued'
                THEN SPLIT_PART(column_value, ' ', 1)
            ELSE column_value
        END AS date_value
    FROM classified
),
date_parts AS (
    SELECT
        *,
        CASE
            WHEN validation_type IN ('date', 'birth_number')
             AND date_value ~ '^[0-9]{6}$'
            THEN SUBSTRING(date_value, 3, 2)::INT
        END AS encoded_month
    FROM prepared
),
decoded AS (
    SELECT
        *,
        CASE
            WHEN validation_type IN ('date', 'birth_number')
             AND date_value ~ '^[0-9]{6}$'
             AND (
                 (validation_type = 'date' AND encoded_month BETWEEN 1 AND 12)
                 OR
                 (validation_type = 'birth_number' AND (
                     encoded_month BETWEEN 1 AND 12
                     OR encoded_month BETWEEN 51 AND 62
                 ))
             )
            THEN MAKE_DATE(
                1900 + SUBSTRING(date_value, 1, 2)::INT,
                CASE
                    WHEN validation_type = 'birth_number' AND encoded_month > 50
                        THEN encoded_month - 50
                    ELSE encoded_month
                END,
                1
            ) + (SUBSTRING(date_value, 5, 2)::INT - 1)
        END AS decoded_date
    FROM date_parts
),
validation AS (
    SELECT
        *,
        CASE
            WHEN validation_type = 'integer' THEN
                CASE
                    WHEN column_value ~ '^[0-9]+$'
                    THEN column_value::NUMERIC BETWEEN 0 AND 2147483647
                    ELSE FALSE
                END
            WHEN validation_type = 'numeric' THEN
                column_value ~ '^[+-]?[0-9]+(\.[0-9]+)?$'
            WHEN validation_type = 'date' THEN
                decoded_date IS NOT NULL
                AND TO_CHAR(decoded_date, 'YYMMDD') = date_value
                AND (
                    table_name <> 'card'
                    OR column_value ~ '^[0-9]{6} 00:00:00$'
                )
            WHEN validation_type = 'birth_number' THEN
                decoded_date IS NOT NULL
                AND TO_CHAR(decoded_date, 'YY') = LEFT(date_value, 2)
                AND TO_CHAR(decoded_date, 'DD') = RIGHT(date_value, 2)
                AND EXTRACT(MONTH FROM decoded_date)::INT =
                    CASE
                        WHEN encoded_month > 50 THEN encoded_month - 50
                        ELSE encoded_month
                    END
            ELSE NULL
        END AS is_valid
    FROM decoded
),
final_results AS (
    SELECT
        table_name,
        column_name,
        validation_type,
        column_value,
        COUNT(*) AS record_count,
        'INVALID' AS result
    FROM validation
    WHERE validation_type <> 'categorical'
      AND column_value IS NOT NULL
      AND is_valid IS NOT TRUE
    GROUP BY table_name, column_name, validation_type, column_value
    UNION ALL
    SELECT
        table_name,
        column_name,
        validation_type,
        COALESCE(column_value, '<NULL>'),
        COUNT(*),
        'FREQUENCY'
    FROM validation
    WHERE validation_type = 'categorical'
    GROUP BY table_name, column_name, validation_type, column_value
)
SELECT
    table_name,
    column_name,
    validation_type,
    column_value,
    record_count,
    result
FROM final_results
ORDER BY table_name, column_name, record_count DESC;

WITH columns_data AS (
    SELECT
        j.key AS column_name,
        TRIM(j.value) AS column_value
    FROM raw.trans t
    CROSS JOIN LATERAL JSONB_EACH_TEXT(TO_JSONB(t)) j
),
classified AS (
    SELECT
        *,
        CASE
            WHEN column_name IN ('trans_id', 'account_id') THEN 'integer'
            WHEN column_name IN ('amount', 'balance') THEN 'numeric'
            WHEN column_name = 'date' THEN 'date'
            ELSE 'categorical'
        END AS validation_type
    FROM columns_data
),
decoded AS (
    SELECT
        *,
        CASE
            WHEN validation_type = 'date'
             AND column_value ~ '^[0-9]{6}$'
             AND SUBSTRING(column_value, 3, 2) BETWEEN '01' AND '12'
            THEN MAKE_DATE(
                1900 + SUBSTRING(column_value, 1, 2)::INT,
                SUBSTRING(column_value, 3, 2)::INT,
                1
            ) + (SUBSTRING(column_value, 5, 2)::INT - 1)
        END AS decoded_date
    FROM classified
),
validation AS (
    SELECT
        *,
        CASE
            WHEN validation_type = 'integer' THEN
                CASE
                    WHEN column_value ~ '^[0-9]+$'
                    THEN
                        LENGTH(COALESCE(NULLIF(LTRIM(column_value, '0'), ''), '0')) < 10
                        OR (
                            LENGTH(COALESCE(NULLIF(LTRIM(column_value, '0'), ''), '0')) = 10
                            AND COALESCE(NULLIF(LTRIM(column_value, '0'), ''), '0') <= '2147483647'
                        )
                    ELSE FALSE
                END
            WHEN validation_type = 'numeric' THEN
                column_value ~ '^[+-]?[0-9]+(\.[0-9]+)?$'
            WHEN validation_type = 'date' THEN
                decoded_date IS NOT NULL
                AND TO_CHAR(decoded_date, 'YYMMDD') = column_value
            ELSE NULL
        END AS is_valid
    FROM decoded
),
final_results AS (
    SELECT
        'trans' AS table_name,
        column_name,
        validation_type,
        column_value,
        COUNT(*) AS record_count,
        'INVALID' AS result
    FROM validation
    WHERE validation_type <> 'categorical'
      AND column_value IS NOT NULL
      AND is_valid IS NOT TRUE
    GROUP BY column_name, validation_type, column_value
    UNION ALL
    SELECT
        'trans',
        column_name,
        validation_type,
        COALESCE(column_value, '<NULL>'),
        COUNT(*),
        'FREQUENCY'
    FROM validation
    WHERE validation_type = 'categorical'
    GROUP BY column_name, validation_type, column_value
)
SELECT
    column_name,
    validation_type,
    COUNT(*) AS total_records,
    COUNT(*) FILTER (
        WHERE is_valid IS NOT TRUE
    ) AS invalid_records
FROM validation
WHERE validation_type <> 'categorical'
GROUP BY column_name, validation_type
ORDER BY column_name;

---
SELECT
    type,
    operation,
    COUNT(*) AS total_records
FROM raw.trans
WHERE TRIM(account) = '0'
GROUP BY type, operation;

---
WITH validation AS (
    SELECT
        'One owner per account' AS validation_rule,
        COUNT(*) AS violations_count
    FROM (
        SELECT a.account_id
        FROM raw.account a
        LEFT JOIN raw.disp d ON a.account_id = d.account_id
        GROUP BY a.account_id
        HAVING COUNT(*) FILTER (WHERE d.type = 'OWNER') <> 1
    ) x
    UNION ALL
    SELECT
        'Valid card issue date',
        COUNT(*)
    FROM raw.card c
    JOIN raw.disp d ON c.disp_id = d.disp_id
    JOIN raw.account a ON d.account_id = a.account_id
    WHERE LEFT(TRIM(c.issued::TEXT), 6) < a.date::TEXT
    UNION ALL
    SELECT
        'Valid client birth date',
        COUNT(*)
    FROM raw.client c
    JOIN raw.disp d ON c.client_id = d.client_id
    JOIN raw.account a ON d.account_id = a.account_id
    WHERE LEFT(c.birth_number::TEXT, 2)
        || LPAD((
            SUBSTRING(c.birth_number::TEXT, 3, 2)::INT
            - CASE
                WHEN SUBSTRING(c.birth_number::TEXT, 3, 2)::INT > 50
                THEN 50
                ELSE 0
              END
        )::TEXT, 2, '0')
        || RIGHT(c.birth_number::TEXT, 2) >= a.date::TEXT
    UNION ALL
    SELECT
        'Valid disposition types',
        COUNT(*)
    FROM raw.disp
    WHERE type IS NULL
       OR TRIM(type) NOT IN ('OWNER', 'DISPONENT')
    UNION ALL
    SELECT
        'Valid loan date',
        COUNT(*)
    FROM raw.loan l
    JOIN raw.account a ON l.account_id = a.account_id
    WHERE l.date::TEXT < a.date::TEXT
    UNION ALL
    SELECT
        'Positive loan values',
        COUNT(*)
    FROM raw.loan
    WHERE amount::NUMERIC <= 0
       OR duration::NUMERIC <= 0
       OR payments::NUMERIC <= 0
    UNION ALL
    SELECT
        'Maximum one loan per account',
        COUNT(*)
    FROM (
        SELECT account_id
        FROM raw.loan
        GROUP BY account_id
        HAVING COUNT(*) > 1
    ) x
    UNION ALL
    SELECT
        'Positive order amount',
        COUNT(*)
    FROM raw."order"
    WHERE amount::NUMERIC <= 0
    UNION ALL
    SELECT
        'Valid transaction date',
        COUNT(*)
    FROM raw.trans t
    JOIN raw.account a ON t.account_id = a.account_id
    WHERE t.date::TEXT < a.date::TEXT
    UNION ALL
    SELECT
        'Non-negative transaction amount',
        COUNT(*)
    FROM raw.trans
    WHERE amount::NUMERIC < 0
)
SELECT
    validation_rule,
    violations_count,
    CASE
        WHEN violations_count = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS result
FROM validation;