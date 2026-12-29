-- Cashflow 360 — actualización consolidada para el esquema inicial existente
-- Ejecutar UNA SOLA VEZ en Supabase SQL Editor, después de haber aplicado supabase/schema.sql.
-- Es compatible con el esquema inicial entregado con Cashflow 360.
-- No borra movimientos, cuentas ni saldos existentes.

begin;

-- Extiende las tablas existentes y crea el ledger y las tablas auxiliares.
create extension if not exists pgcrypto;

alter table public.accounts add column if not exists ownership text not null default 'personal';
alter table public.accounts add column if not exists notes text;
alter table public.accounts add column if not exists active boolean not null default true;
alter table public.accounts add column if not exists institution text;
alter table public.accounts add column if not exists country text;
alter table public.accounts add column if not exists opening_date date not null default '2026-12-22';
alter table public.accounts add column if not exists is_active boolean not null default true;
alter table public.accounts drop constraint if exists accounts_ownership_check;
alter table public.accounts add constraint accounts_ownership_check check (ownership in ('personal','cnpj'));

alter table public.transactions add column if not exists destination_account_id uuid references public.accounts(id) on delete restrict;
alter table public.transactions add column if not exists payment_method text;
alter table public.transactions add column if not exists card_id uuid references public.cards(id) on delete restrict;
alter table public.transactions add column if not exists recurring_item_id uuid;
alter table public.transactions add column if not exists installment_group uuid;
alter table public.transactions add column if not exists updated_at timestamptz not null default now();
alter table public.transactions drop constraint if exists transactions_kind_check;
alter table public.transactions add constraint transactions_kind_check check (kind in ('income','expense','transfer','investment','debt_payment','debt_drawdown','receivable_collection','adjustment','card_payment'));
alter table public.transactions drop constraint if exists transactions_payment_method_check;
alter table public.transactions add constraint transactions_payment_method_check check (payment_method is null or payment_method in ('debit','credit','transfer','cash','investment','none'));

alter table public.cards add column if not exists linked_account_id uuid references public.accounts(id) on delete set null;
alter table public.recurring_items add column if not exists kind text not null default 'expense';
alter table public.recurring_items add column if not exists account_id uuid references public.accounts(id) on delete set null;
alter table public.recurring_items add column if not exists payment_method text;
alter table public.recurring_items add column if not exists ownership text not null default 'personal';
alter table public.cards add column if not exists close_day smallint;
alter table public.cards add column if not exists active boolean not null default true;
alter table public.card_obligations add column if not exists installment_group uuid;
alter table public.card_obligations add column if not exists transaction_id uuid references public.transactions(id) on delete set null;

create table if not exists public.ledger_entries (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 transaction_id uuid not null references public.transactions(id) on delete cascade,
 account_id uuid not null references public.accounts(id) on delete restrict,
 entry_type text not null check(entry_type in ('debit','credit')),
 amount numeric(20,4) not null check(amount>0), currency char(3) not null check(currency in ('ARS','USD','BRL')),
 created_at timestamptz not null default now()
);
create table if not exists public.scheduled_occurrences (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 recurring_item_id uuid references public.recurring_items(id) on delete cascade, description text not null,
 kind text not null, amount numeric(20,4) not null check(amount>0), currency char(3) not null,
 due_date date not null, status text not null default 'planned' check(status in ('planned','confirmed','postponed','cancelled')),
 transaction_id uuid references public.transactions(id) on delete set null, account_id uuid references public.accounts(id) on delete set null,
 payment_method text, created_at timestamptz not null default now(), unique(recurring_item_id,due_date)
);
create table if not exists public.financial_positions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 name text not null, kind text not null check(kind in ('debt','receivable')), currency char(3) not null check(currency in ('ARS','USD','BRL')),
 original_amount numeric(20,4) not null check(original_amount>0), outstanding_amount numeric(20,4) not null check(outstanding_amount>=0),
 counterparty text, due_date date, notes text, created_at timestamptz not null default now()
);
create table if not exists public.position_schedules (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 position_id uuid not null references public.financial_positions(id) on delete cascade,
 due_date date not null, amount numeric(20,4) not null check(amount>0),
 status text not null default 'planned' check(status in ('planned','confirmed','cancelled')),
 transaction_id uuid references public.transactions(id) on delete set null, unique(position_id,due_date)
);
create table if not exists public.fx_quotes (
 id uuid primary key default gen_random_uuid(), user_id uuid references auth.users(id) on delete cascade,
 quote_date date not null, base_currency char(3) not null, quote_currency char(3) not null,
 rate numeric(24,10) not null check(rate>0), source text not null, is_manual boolean not null default false,
 created_at timestamptz not null default now(), unique(user_id,quote_date,base_currency,quote_currency,source)
);

-- RLS for added tables
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['ledger_entries','scheduled_occurrences','financial_positions','position_schedules'] LOOP
  EXECUTE format('alter table public.%I enable row level security',t);
  EXECUTE format('drop policy if exists owner_all_%I on public.%I',t,t);
  EXECUTE format('create policy owner_all_%I on public.%I for all using (auth.uid()=user_id) with check (auth.uid()=user_id)',t,t);
 END LOOP;
END $$;
alter table public.fx_quotes enable row level security;
drop policy if exists owner_fx_quotes on public.fx_quotes;
create policy owner_fx_quotes on public.fx_quotes for all using (user_id is null or auth.uid()=user_id) with check (user_id is null or auth.uid()=user_id);

create or replace view public.account_balances as
select a.id account_id,a.user_id,a.name,a.currency,a.opening_balance + coalesce(sum(case when l.entry_type='credit' then l.amount else -l.amount end),0) balance
from public.accounts a left join public.ledger_entries l on l.account_id=a.id
group by a.id,a.user_id,a.name,a.currency,a.opening_balance;

-- Atomic posting: transaction and its ledger effects are committed together.
create or replace function public.cashflow_post_transaction(
 p_description text,p_kind text,p_amount numeric,p_currency text,p_date date,
 p_payment_method text default 'none',p_account_id uuid default null,p_destination_account_id uuid default null,
 p_card_id uuid default null,p_category_id uuid default null,p_notes text default null,p_installments integer default 1,p_destination_amount numeric default null
) returns uuid language plpgsql security invoker set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_id uuid; v_currency text; v_due_day integer; v_close_day integer; v_base numeric; v_cents bigint; v_i integer; v_due date; v_group uuid:=gen_random_uuid();
begin
 if v_uid is null then raise exception 'No authenticated user'; end if;
 if p_amount is null or p_amount<=0 then raise exception 'Amount must be positive'; end if;
 if p_currency not in ('ARS','USD','BRL') then raise exception 'Unsupported currency'; end if;
 if p_kind='transfer' then
  if p_account_id is null or p_destination_account_id is null or p_account_id=p_destination_account_id then raise exception 'Transfer requires two different accounts'; end if;
  if not exists(select 1 from accounts where id=p_account_id and user_id=v_uid and currency=p_currency) then raise exception 'Invalid source account or currency'; end if;
  select currency into v_currency from accounts where id=p_destination_account_id and user_id=v_uid;
  if v_currency is null then raise exception 'Invalid destination account'; end if;
  if v_currency=p_currency and p_destination_amount is not null and p_destination_amount<>p_amount then raise exception 'Same-currency transfer amounts must match'; end if;
  if v_currency<>p_currency and (p_destination_amount is null or p_destination_amount<=0) then raise exception 'For FX transfers enter the amount credited to the destination account'; end if;
 elsif p_payment_method='credit' then
  if p_card_id is null or not exists(select 1 from cards where id=p_card_id and user_id=v_uid and currency=p_currency) then raise exception 'Select a valid card in the transaction currency'; end if;
  if p_installments is null or p_installments<1 or p_installments>120 then raise exception 'Invalid installment count'; end if;
  select coalesce(due_day,15),close_day into v_due_day,v_close_day from cards where id=p_card_id and user_id=v_uid;
 elsif p_account_id is null or not exists(select 1 from accounts where id=p_account_id and user_id=v_uid and currency=p_currency) then
  raise exception 'Select a valid account in the transaction currency';
 end if;
 insert into transactions(user_id,description,kind,amount,currency,transaction_date,status,payment_method,account_id,destination_account_id,card_id,category_id,notes)
 values(v_uid,p_description,p_kind,p_amount,p_currency,p_date,'posted',p_payment_method,p_account_id,p_destination_account_id,p_card_id,p_category_id,p_notes) returning id into v_id;
 if p_payment_method='credit' and p_kind='expense' then
  v_cents:=round(p_amount*100)::bigint; v_base:=floor(v_cents/p_installments)::numeric/100;
  for v_i in 1..p_installments loop
   v_due:=date_trunc('month',p_date)::date + make_interval(months => (case when v_close_day is not null and extract(day from p_date)>v_close_day then 2 else 1 end)+v_i-2);
   v_due:=make_date(extract(year from v_due)::int,extract(month from v_due)::int,least(v_due_day,extract(day from (date_trunc('month',v_due)+interval '1 month - 1 day'))::int));
   insert into card_obligations(user_id,card_id,description,amount,currency,due_date,installment_number,installment_total,status,installment_group,transaction_id)
   values(v_uid,p_card_id,p_description,case when v_i=p_installments then (v_cents-(round(v_base*100)::bigint*(p_installments-1)))/100.0 else v_base end,p_currency,v_due,v_i,p_installments,'planned',v_group,v_id);
  end loop;
 elsif p_kind='transfer' then
  insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values
  (v_uid,v_id,p_account_id,'debit',p_amount,p_currency),(v_uid,v_id,p_destination_account_id,'credit',coalesce(p_destination_amount,p_amount),v_currency);
 elsif p_payment_method<>'credit' then
  if p_kind in ('income','debt_drawdown','receivable_collection') then
   insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values(v_uid,v_id,p_account_id,'credit',p_amount,p_currency);
  elsif p_kind in ('expense','investment','debt_payment','card_payment','adjustment') then
   insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values(v_uid,v_id,p_account_id,'debit',p_amount,p_currency);
  end if;
 end if;
 return v_id;
end $$;

-- Confirm a scheduled occurrence by posting its real transaction atomically.
create or replace function public.cashflow_confirm_occurrence(p_occurrence_id uuid,p_account_id uuid default null,p_card_id uuid default null)
returns uuid language plpgsql security invoker set search_path=public as $$
declare o scheduled_occurrences%rowtype; v_tx uuid; v_method text;
begin
 select * into o from scheduled_occurrences where id=p_occurrence_id and user_id=auth.uid() for update;
 if not found then raise exception 'Occurrence not found'; end if;
 if o.status='confirmed' then raise exception 'Occurrence already confirmed'; end if;
 if o.status in ('cancelled') then raise exception 'Occurrence is cancelled'; end if;
 v_method:=coalesce(o.payment_method,'debit');
 v_tx:=cashflow_post_transaction(o.description,o.kind,o.amount,o.currency,o.due_date,v_method,coalesce(p_account_id,o.account_id),null,coalesce(p_card_id,null),null,'Confirmed from scheduled occurrence');
 update scheduled_occurrences set status='confirmed',transaction_id=v_tx where id=o.id;
 return v_tx;
end $$;


-- Completa pagos, liquidaciones, cotizaciones y operaciones atómicas con RLS.

alter table public.card_obligations
  add column if not exists paid_amount numeric(20,4) not null default 0,
  add column if not exists last_payment_transaction_id uuid references public.transactions(id) on delete set null;
update public.card_obligations set paid_amount=amount where status='paid' and paid_amount=0;
alter table public.card_obligations drop constraint if exists card_obligations_status_check;
alter table public.card_obligations add constraint card_obligations_status_check check (status in ('planned','partial','paid','cancelled'));
create index if not exists idx_card_obligations_open on public.card_obligations(user_id,card_id,due_date) where status in ('planned','partial');

alter table public.position_schedules
  add column if not exists account_id uuid references public.accounts(id) on delete set null,
  add column if not exists payment_method text not null default 'debit';
create index if not exists idx_position_schedules_open on public.position_schedules(user_id,position_id,due_date) where status='planned';
create index if not exists idx_ledger_user_account on public.ledger_entries(user_id,account_id);
create index if not exists idx_occurrences_user_due on public.scheduled_occurrences(user_id,due_date) where status in ('planned','postponed');

create or replace function public.cashflow_post_transaction(
 p_description text,p_kind text,p_amount numeric,p_currency text,p_date date,
 p_payment_method text default 'none',p_account_id uuid default null,p_destination_account_id uuid default null,
 p_card_id uuid default null,p_category_id uuid default null,p_notes text default null,p_installments integer default 1,p_destination_amount numeric default null
) returns uuid language plpgsql security invoker set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_id uuid; v_currency text; v_due_day integer; v_close_day integer; v_base numeric; v_cents bigint; v_i integer; v_due date; v_group uuid:=gen_random_uuid();
begin
 if v_uid is null then raise exception 'No authenticated user'; end if;
 if p_amount is null or p_amount<=0 then raise exception 'Amount must be positive'; end if;
 if p_currency not in ('ARS','USD','BRL') then raise exception 'Unsupported currency'; end if;
 if p_kind='transfer' then
  if p_account_id is null or p_destination_account_id is null or p_account_id=p_destination_account_id then raise exception 'Transfer requires two different accounts'; end if;
  if not exists(select 1 from accounts where id=p_account_id and user_id=v_uid and currency=p_currency) then raise exception 'Invalid source account or currency'; end if;
  select currency into v_currency from accounts where id=p_destination_account_id and user_id=v_uid;
  if v_currency is null then raise exception 'Invalid destination account'; end if;
  if v_currency=p_currency and p_destination_amount is not null and p_destination_amount<>p_amount then raise exception 'Same-currency transfer amounts must match'; end if;
  if v_currency<>p_currency and (p_destination_amount is null or p_destination_amount<=0) then raise exception 'For FX transfers enter the amount credited to the destination account'; end if;
 elsif p_payment_method='none' then
  null;
 elsif p_payment_method='credit' then
  if p_card_id is null or not exists(select 1 from cards where id=p_card_id and user_id=v_uid and currency=p_currency) then raise exception 'Select a valid card in the transaction currency'; end if;
  if p_installments is null or p_installments<1 or p_installments>120 then raise exception 'Invalid installment count'; end if;
  select coalesce(due_day,15),close_day into v_due_day,v_close_day from cards where id=p_card_id and user_id=v_uid;
 elsif p_payment_method<>'none' and (p_account_id is null or not exists(select 1 from accounts where id=p_account_id and user_id=v_uid and currency=p_currency)) then
  raise exception 'Select a valid account in the transaction currency';
 end if;
 insert into transactions(user_id,description,kind,amount,currency,transaction_date,status,payment_method,account_id,destination_account_id,card_id,category_id,notes)
 values(v_uid,p_description,p_kind,p_amount,p_currency,p_date,'posted',p_payment_method,p_account_id,p_destination_account_id,p_card_id,p_category_id,p_notes) returning id into v_id;
 if p_payment_method='credit' and p_kind='expense' then
  v_cents:=round(p_amount*100)::bigint; v_base:=floor(v_cents/p_installments)::numeric/100;
  for v_i in 1..p_installments loop
   v_due:=date_trunc('month',p_date)::date + make_interval(months => (case when v_close_day is not null and extract(day from p_date)>v_close_day then 2 else 1 end)+v_i-2);
   v_due:=make_date(extract(year from v_due)::int,extract(month from v_due)::int,least(v_due_day,extract(day from (date_trunc('month',v_due)+interval '1 month - 1 day'))::int));
   insert into card_obligations(user_id,card_id,description,amount,currency,due_date,installment_number,installment_total,status,installment_group,transaction_id)
   values(v_uid,p_card_id,p_description,case when v_i=p_installments then (v_cents-(round(v_base*100)::bigint*(p_installments-1)))/100.0 else v_base end,p_currency,v_due,v_i,p_installments,'planned',v_group,v_id);
  end loop;
 elsif p_kind='transfer' then
  insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values
  (v_uid,v_id,p_account_id,'debit',p_amount,p_currency),(v_uid,v_id,p_destination_account_id,'credit',coalesce(p_destination_amount,p_amount),v_currency);
 elsif p_payment_method not in ('credit','none') then
  if p_kind in ('income','debt_drawdown','receivable_collection') then
   insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values(v_uid,v_id,p_account_id,'credit',p_amount,p_currency);
  elsif p_kind in ('expense','investment','debt_payment','card_payment','adjustment') then
   insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency) values(v_uid,v_id,p_account_id,'debit',p_amount,p_currency);
  end if;
 end if;
 return v_id;
end $$;

-- Make the balance view respect the caller's RLS policies (Postgres 15+ / Supabase).
create or replace view public.account_balances
with (security_invoker=true) as
select a.id account_id,a.user_id,a.name,a.currency,
       a.opening_balance + coalesce(sum(case when l.entry_type='credit' then l.amount else -l.amount end),0) balance
from public.accounts a left join public.ledger_entries l on l.account_id=a.id and l.user_id=a.user_id
group by a.id,a.user_id,a.name,a.currency,a.opening_balance;

create or replace function public.cashflow_pay_card_statement(
  p_card_id uuid, p_account_id uuid, p_amount numeric, p_date date,
  p_description text default 'Pago de resumen de tarjeta'
) returns uuid
language plpgsql security invoker set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_card cards%rowtype; v_account accounts%rowtype;
        v_tx uuid; v_left numeric(20,4); v_due numeric(20,4); v_take numeric(20,4); o record;
begin
  if v_uid is null then raise exception 'No authenticated user'; end if;
  if p_amount is null or p_amount<=0 then raise exception 'El importe debe ser positivo'; end if;
  select * into v_card from cards where id=p_card_id and user_id=v_uid and active=true for update;
  if not found then raise exception 'Tarjeta inexistente o inactiva'; end if;
  select * into v_account from accounts where id=p_account_id and user_id=v_uid and active=true for update;
  if not found or v_account.currency<>v_card.currency then raise exception 'La cuenta de pago debe existir y tener la misma moneda que la tarjeta'; end if;
  select coalesce(sum(amount-paid_amount),0) into v_due from card_obligations
   where user_id=v_uid and card_id=p_card_id and status in ('planned','partial')
     and due_date<=((date_trunc('month',p_date)+interval '1 month - 1 day')::date);
  if p_amount>v_due then raise exception 'El pago supera el saldo pendiente de la tarjeta (%).',v_due; end if;
  insert into transactions(user_id,description,kind,amount,currency,transaction_date,status,payment_method,account_id,card_id,notes)
  values(v_uid,coalesce(nullif(trim(p_description),''),'Pago de resumen de tarjeta'),'card_payment',p_amount,v_card.currency,p_date,'posted','debit',p_account_id,p_card_id,'Pago aplicado a obligaciones existentes') returning id into v_tx;
  insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency)
  values(v_uid,v_tx,p_account_id,'debit',p_amount,v_account.currency);
  v_left:=p_amount;
  for o in select id,amount,paid_amount from card_obligations
    where user_id=v_uid and card_id=p_card_id and status in ('planned','partial')
      and due_date<=((date_trunc('month',p_date)+interval '1 month - 1 day')::date)
    order by due_date,installment_number,id for update
  loop
    exit when v_left<=0;
    v_take:=least(v_left,o.amount-o.paid_amount);
    update card_obligations set paid_amount=paid_amount+v_take,
      status=case when paid_amount+v_take>=amount then 'paid' else 'partial' end,
      last_payment_transaction_id=v_tx where id=o.id and user_id=v_uid;
    v_left:=v_left-v_take;
  end loop;
  return v_tx;
end $$;

create or replace function public.cashflow_settle_position(
  p_position_id uuid,p_account_id uuid,p_amount numeric,p_date date,
  p_description text default null
) returns uuid
language plpgsql security invoker set search_path=public as $$
declare v_uid uuid:=auth.uid(); p financial_positions%rowtype; a accounts%rowtype; v_tx uuid; v_kind text;
begin
  if v_uid is null then raise exception 'No authenticated user'; end if;
  if p_amount is null or p_amount<=0 then raise exception 'El importe debe ser positivo'; end if;
  select * into p from financial_positions where id=p_position_id and user_id=v_uid for update;
  if not found then raise exception 'Posición financiera inexistente'; end if;
  if p_amount>p.outstanding_amount then raise exception 'El importe supera el saldo pendiente (%).',p.outstanding_amount; end if;
  select * into a from accounts where id=p_account_id and user_id=v_uid and active=true for update;
  if not found or a.currency<>p.currency then raise exception 'Seleccioná una cuenta activa en la misma moneda'; end if;
  v_kind:=case when p.kind='debt' then 'debt_payment' else 'receivable_collection' end;
  insert into transactions(user_id,description,kind,amount,currency,transaction_date,status,payment_method,account_id,notes)
  values(v_uid,coalesce(nullif(trim(p_description),''),case when p.kind='debt' then 'Pago de deuda: ' else 'Cobro: ' end||p.name),v_kind,p_amount,p.currency,p_date,'posted','debit',p_account_id,'Aplicación a posición financiera') returning id into v_tx;
  insert into ledger_entries(user_id,transaction_id,account_id,entry_type,amount,currency)
  values(v_uid,v_tx,p_account_id,case when p.kind='debt' then 'debit' else 'credit' end,p_amount,p.currency);
  update financial_positions set outstanding_amount=outstanding_amount-p_amount where id=p.id and user_id=v_uid;
  return v_tx;
end $$;

create or replace function public.cashflow_confirm_position_schedule(
  p_schedule_id uuid,p_account_id uuid
) returns uuid
language plpgsql security invoker set search_path=public as $$
declare s position_schedules%rowtype; p financial_positions%rowtype; v_tx uuid;
begin
  select * into s from position_schedules where id=p_schedule_id and user_id=auth.uid() for update;
  if not found then raise exception 'Cuota no encontrada'; end if;
  if s.status<>'planned' then raise exception 'La cuota ya fue procesada o cancelada'; end if;
  select * into p from financial_positions where id=s.position_id and user_id=auth.uid() for update;
  if not found then raise exception 'Posición financiera no encontrada'; end if;
  if s.amount>p.outstanding_amount then raise exception 'La cuota supera el saldo pendiente'; end if;
  v_tx:=cashflow_settle_position(p.id,p_account_id,s.amount,s.due_date,p.name);
  update position_schedules set status='confirmed',transaction_id=v_tx,account_id=p_account_id where id=s.id;
  return v_tx;
end $$;


-- FX quote visibility: shared rows may be read, but users can only mutate their own rows.
drop policy if exists owner_fx_quotes on public.fx_quotes;
drop policy if exists fx_quotes_read on public.fx_quotes;
drop policy if exists fx_quotes_insert_own on public.fx_quotes;
drop policy if exists fx_quotes_update_own on public.fx_quotes;
drop policy if exists fx_quotes_delete_own on public.fx_quotes;
create policy fx_quotes_read on public.fx_quotes for select using (user_id is null or auth.uid()=user_id);
create policy fx_quotes_insert_own on public.fx_quotes for insert with check (auth.uid()=user_id);
create policy fx_quotes_update_own on public.fx_quotes for update using (auth.uid()=user_id) with check (auth.uid()=user_id);
create policy fx_quotes_delete_own on public.fx_quotes for delete using (auth.uid()=user_id);

-- Safe, owner-scoped manual quote upsert. Existing dates are not overwritten unless the
-- same quote source is explicitly re-entered; manual history remains auditable.
create or replace function public.cashflow_save_fx_quote(
  p_quote_date date,p_base_currency text,p_quote_currency text,p_rate numeric,p_source text default 'manual'
) returns uuid
language plpgsql security invoker set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_id uuid;
begin
  if v_uid is null then raise exception 'No authenticated user'; end if;
  if p_base_currency not in ('ARS','USD','BRL') or p_quote_currency not in ('ARS','USD','BRL') or p_base_currency=p_quote_currency then raise exception 'Par de monedas inválido'; end if;
  if p_rate is null or p_rate<=0 then raise exception 'Cotización inválida'; end if;
  insert into fx_quotes(user_id,quote_date,base_currency,quote_currency,rate,source,is_manual)
  values(v_uid,p_quote_date,p_base_currency,p_quote_currency,p_rate,coalesce(nullif(trim(p_source),''),'manual'),true)
  on conflict(user_id,quote_date,base_currency,quote_currency,source)
  do update set rate=excluded.rate,is_manual=true returning id into v_id;
  return v_id;
end $$;

revoke all on function public.cashflow_pay_card_statement(uuid,uuid,numeric,date,text) from public;
revoke all on function public.cashflow_settle_position(uuid,uuid,numeric,date,text) from public;
revoke all on function public.cashflow_confirm_position_schedule(uuid,uuid) from public;
revoke all on function public.cashflow_save_fx_quote(date,text,text,numeric,text) from public;
grant execute on function public.cashflow_pay_card_statement(uuid,uuid,numeric,date,text) to authenticated;
grant execute on function public.cashflow_settle_position(uuid,uuid,numeric,date,text) to authenticated;
grant execute on function public.cashflow_confirm_position_schedule(uuid,uuid) to authenticated;
grant execute on function public.cashflow_save_fx_quote(date,text,text,numeric,text) to authenticated;


commit;
