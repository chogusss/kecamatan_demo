begin;

create function public.validate_budget_realization() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  b public.budgets;
  recorded_total numeric;
begin
  if tg_op='UPDATE' then
    if new.budget_id is distinct from old.budget_id or new.village_id is distinct from old.village_id then
      raise exception 'Budget ownership cannot be changed' using errcode='22023';
    end if;
  end if;
  select * into b from public.budgets where id=new.budget_id and village_id=new.village_id and is_demo for update;
  if not found then raise exception 'Budget unavailable' using errcode='22023'; end if;
  if new.transaction_date is null or extract(year from new.transaction_date)<>b.fiscal_year then
    raise exception 'Transaction date must match the fiscal year' using errcode='22023';
  end if;
  if new.amount is null or new.amount<=0 then
    raise exception 'Transaction amount must be positive' using errcode='22023';
  end if;
  select coalesce(sum(r.amount),0) into recorded_total from public.budget_realizations r
  where r.budget_id=b.id and r.village_id=b.village_id and r.id is distinct from new.id;
  if recorded_total+new.amount>b.allocated_amount then
    raise exception 'Total realization exceeds allocated budget' using errcode='22023';
  end if;
  new.description:=trim(coalesce(new.description,''));
  new.reference_label:=trim(coalesce(new.reference_label,''));
  return new;
end;
$$;

create trigger budget_realization_integrity before insert or update on public.budget_realizations
for each row execute function public.validate_budget_realization();

create function public.validate_budget_revision() returns trigger
language plpgsql security definer set search_path='' as $$
declare recorded_total numeric;
begin
  if new.id is distinct from old.id or new.village_id is distinct from old.village_id then
    raise exception 'Budget ownership cannot be changed' using errcode='22023';
  end if;
  select coalesce(sum(amount),0) into recorded_total from public.budget_realizations where budget_id=old.id;
  if new.allocated_amount<recorded_total then
    raise exception 'Allocation cannot be lower than recorded realizations' using errcode='22023';
  end if;
  if new.fiscal_year is distinct from old.fiscal_year and exists(select 1 from public.budget_realizations where budget_id=old.id) then
    raise exception 'Fiscal year cannot change after transactions are recorded' using errcode='22023';
  end if;
  return new;
end;
$$;

create trigger budget_revision_integrity before update on public.budgets
for each row execute function public.validate_budget_revision();

revoke all on function public.validate_budget_realization(),public.validate_budget_revision() from public,anon,authenticated;

commit;
