-- Cashflow 360 · esquema inicial Supabase
create extension if not exists pgcrypto;

create table if not exists public.accounts (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 name text not null, institution text, country text, currency char(3) not null check (currency in ('ARS','USD','BRL')),
 account_type text not null default 'bank', opening_balance numeric(18,2) not null default 0,
 opening_date date not null default '2026-12-22', is_active boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.categories (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 name text not null, kind text not null check(kind in ('income','expense','transfer')), parent_name text,
 created_at timestamptz not null default now(), unique(user_id,name,kind)
);
create table if not exists public.transactions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 account_id uuid references public.accounts(id) on delete set null, category_id uuid references public.categories(id) on delete set null,
 description text not null, kind text not null check(kind in ('income','expense','transfer')),
 amount numeric(18,2) not null check(amount >= 0), currency char(3) not null check(currency in ('ARS','USD','BRL')),
 transaction_date date not null, status text not null default 'posted' check(status in ('planned','pending','posted','cancelled')),
 transfer_group uuid, notes text, created_at timestamptz not null default now()
);
create table if not exists public.recurring_items (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 name text not null, category text not null, amount numeric(18,2) not null, currency char(3) not null check(currency in ('ARS','USD','BRL')),
 frequency text not null default 'monthly', start_date date not null, end_date date, due_day smallint check(due_day between 1 and 31),
 active boolean not null default true, notes text, created_at timestamptz not null default now()
);
create table if not exists public.cards (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 name text not null, country text, currency char(3) not null check(currency in ('ARS','USD','BRL')),
 due_day smallint check(due_day between 1 and 31), close_day smallint check(close_day between 1 and 31), active boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.card_obligations (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 card_id uuid references public.cards(id) on delete cascade, description text not null, amount numeric(18,2) not null,
 currency char(3) not null check(currency in ('ARS','USD','BRL')), due_date date not null,
 installment_number integer, installment_total integer, status text not null default 'planned', created_at timestamptz not null default now()
);
create table if not exists public.fx_quotes (
 id uuid primary key default gen_random_uuid(), user_id uuid references auth.users(id) on delete cascade,
 quote_date date not null, base_currency char(3) not null, quote_currency char(3) not null,
 rate numeric(20,8) not null check(rate > 0), source text not null, is_manual boolean not null default false,
 created_at timestamptz not null default now(), unique(user_id,quote_date,base_currency,quote_currency,source)
);

alter table public.accounts enable row level security;
alter table public.categories enable row level security;
alter table public.transactions enable row level security;
alter table public.recurring_items enable row level security;
alter table public.cards enable row level security;
alter table public.card_obligations enable row level security;
alter table public.fx_quotes enable row level security;

do $$ declare t text; begin
 foreach t in array array['accounts','categories','transactions','recurring_items','cards','card_obligations','fx_quotes'] loop
  execute format('drop policy if exists "Users manage own %I" on public.%I',t,t);
  execute format('create policy "Users manage own %I" on public.%I for all using (auth.uid() = user_id) with check (auth.uid() = user_id)',t,t);
 end loop;
end $$;
create index if not exists idx_transactions_user_date on public.transactions(user_id,transaction_date desc);
create index if not exists idx_obligations_user_due on public.card_obligations(user_id,due_date);
create index if not exists idx_fx_date on public.fx_quotes(quote_date desc,base_currency,quote_currency);
