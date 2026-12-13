begin;

create view public.public_budget_summary with(security_invoker=true) as
select
  b.id,
  b.village_id,
  b.fiscal_year,
  b.code,
  b.title,
  b.category,
  b.allocated_amount,
  b.description,
  b.source_label,
  b.source_date,
  b.published,
  b.is_demo,
  coalesce(sum(r.amount),0) as realized_amount,
  case when b.allocated_amount>0 then round(coalesce(sum(r.amount),0)*100/b.allocated_amount,2) else null end as realization_percent
from public.budgets b
join public.villages v on v.id=b.village_id and v.active and v.is_demo
left join public.budget_realizations r on r.budget_id=b.id
  and r.village_id=b.village_id
  and r.published
  and r.is_demo
  and r.transaction_date<=(now() at time zone 'Asia/Jakarta')::date
  and extract(year from r.transaction_date)=b.fiscal_year
where b.published and b.is_demo
group by b.id;

revoke all on public.public_budget_summary from public,anon,authenticated;
grant select on public.public_budget_summary to anon,authenticated;

commit;
