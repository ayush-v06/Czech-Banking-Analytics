create table raw.account(
	account_id text ,
	district_id text,
	frequency text,
	date text
);

create table raw.card(
	card_id text,
	disp_id text,
	type text,
	issued text
); 
create table raw.client(
	client_id text,
	birth_number text,
	district_id text
);
create table raw.disp(
	disp_id text,
	client_id text,
	account_id text,
	type text
);
create table raw.district(
	A1 TEXT,
	A2 TEXT,
	A3 TEXT,
	A4 TEXT,
	A5 TEXT,
	A6 TEXT,
	A7 TEXT,
	A8 TEXT,
	A9 TEXT,
	A10 TEXT,
	A11 TEXT,
	A12 TEXT,
	A13 TEXT,
	A14 TEXT,
	A15 TEXT,
	A16 TEXT
);
create table raw.loan(
	loan_id text,
	account_id text,
	date text,
	amount text,
	duration text,
	payments text,
	status text
);
create table raw."order"(
	order_id text,
	account_id text,
	bank_to text,
	account_to text,
	amount text,
	k_symbol text
);
create table raw.trans(
	trans_id text,
	account_id text,
	date text,
	type text,
	operation text,
	amount text,
	balance text,
	k_symbol text,
	bank text,
	account text
);

