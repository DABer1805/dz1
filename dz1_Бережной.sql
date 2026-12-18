--- Задача 1
SET search_path TO dz1;

with purchase as (
	select o.customer_id, date_trunc('month', o.created_at)::date as p_month
	from orders o
	where o.status <> 'cancelled'
	group by o.customer_id, p_month
), cohort as (
	select customer_id, p_month, min(p_month) over (partition by customer_id) as c_month
	from purchase
), differ as (
	select customer_id, c_month,
	(extract(year from p_month) - extract(year from c_month)) * 12 +
	(extract(month from p_month) - extract(month from c_month)) as m_differ from cohort
), size as (
	select c_month, count(distinct customer_id) as cs
	from differ
	group by c_month
), alive as (
	select c_month, m_differ, count(distinct customer_id) as al
	from differ where m_differ between 0 and 6
	group by c_month, m_differ
)
select s.c_month, s.cs,
round(100.0 * al_0.al / s.cs, 1) as m_0,
round(100.0 * al_1.al / s.cs, 1) as m_1,
round(100.0 * al_2.al / s.cs, 1) as m_2,
round(100.0 * al_3.al / s.cs, 1) as m_3,
round(100.0 * al_4.al / s.cs, 1) as m_4,
round(100.0 * al_5.al / s.cs, 1) as m_5,
round(100.0 * al_6.al / s.cs, 1) as m_6
from size s
left join alive al_0 on al_0.c_month = s.c_month and al_0.m_differ = 0
left join alive al_1 on al_1.c_month = s.c_month and al_1.m_differ = 1
left join alive al_2 on al_2.c_month = s.c_month and al_2.m_differ = 2
left join alive al_3 on al_3.c_month = s.c_month and al_3.m_differ = 3
left join alive al_4 on al_4.c_month = s.c_month and al_4.m_differ = 4
left join alive al_5 on al_5.c_month = s.c_month and al_5.m_differ = 5
left join alive al_6 on al_6.c_month = s.c_month and al_6.m_differ = 6
order by s.c_month;

--- Задача 2а
SET search_path TO dz1;

with steps as (
	select 1 as step, 'view' as event_type union all
	select 2, 'cart' union all
	select 3, 'order'
),
funnel as (
	select s.step, s.event_type,
		count(distinct e.customer_id) as customers
	from steps s
	left join events e on e.event_type = s.event_type
	group by s.step, s.event_type
)
select step, event_type, customers,
	round(100.0 * customers / lag(customers) over (order by step), 1) as from_prev_pct,
	round(100.0 * customers / first_value(customers) over (order by step), 1) as from_first_pct
from funnel order by step;

--- Задача 2б
SET search_path TO dz1;

with steps as (
	select 1 as step, 'view' as event_type union all
	select 2, 'cart' union all
	select 3, 'order'
),
weeks as (
	select distinct date_trunc('week', created_at)::date as week
	from events
),
week_steps as (
	select w.week, s.step, s.event_type
	from weeks w
	cross join steps s
),
funnel as (
	select ws.week, ws.step, ws.event_type,
		count(distinct e.customer_id) as customers
	from week_steps ws
	left join events e on e.event_type = ws.event_type and date_trunc('week', e.created_at)::date = ws.week
	group by ws.week, ws.step, ws.event_type
),
days as (
	select date_trunc('week', e.created_at)::date as week,
		count(distinct created_at::date) as event_days
	from events e
	group by date_trunc('week', e.created_at)::date
),
grouped as (
	select week,
		max(customers) filter (where step = 1) as v,
		max(customers) filter (where step = 2) as c,
		max(customers) filter (where step = 3) as o
	from funnel
	group by week
)
select g.week, d.event_days, g.v, g.c, g.o,
	round(100.0 * g.c / nullif(g.v, 0), 1) as view_to_cart_pct,
	round(100.0 * g.o / nullif(g.c, 0), 1) cart_to_order_pct,
	round(100.0 * g.o / nullif(g.v, 0), 1) as view_to_order_pct
from grouped g
join days d using(week)
order by g.week;

--- Задача 3а
SET search_path TO dz1;

with all_days as (
	select ('2024-01-01'::date + i) as day
	from generate_series(0, 365) as i
),
daily as (
	select o.created_at::date as day, sum(oi.quantity * oi.unit_price) as revenue
	FROM orders o
	JOIN order_items oi ON oi.order_id = o.order_id
	WHERE o.status <> 'cancelled' and o.created_at >= '2024-01-01' and o.created_at < '2025-01-01'
	GROUP BY 1
)
select ad.day,
	coalesce(d.revenue, 0) as reveneue,
	round(avg(coalesce(d.revenue, 0)) over (
		order by ad.day
		rows between 6 preceding and current row
	), 2) as avg_7d,
	round(sum(coalesce(d.revenue, 0)) over (
	partition by date_trunc('month', ad.day)
		order by ad.day
		rows between unbounded preceding and current row
	), 2) as mtd
from all_days as ad
left join daily d using (day)
order by ad.day;

--- Задача 3б
SET search_path TO dz1;

with monthly as (
	select date_trunc('month', o.created_at)::date as month,
		pr.category, sum(oi.quantity * oi.unit_price) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id
	join products pr on pr.product_id = oi.product_id
	where o.status <> 'cancelled' and o.created_at >= '2024-01-01' and o.created_at < '2025-01-01'
	group by 1, 2 
),
total_monthly as (
	select month, sum(revenue) as total_rev
	from monthly
	group by 1
),
ranks as (
	select m.month, m.category, m.revenue, tm.total_rev,
		row_number() over (partition by m.month order by m.revenue desc) as r
	from monthly m
	join total_monthly tm using(month)
),
best3 as (
	select month, r as pos, category, revenue, total_rev,
		round(100.0 * revenue / total_rev, 1) as proportion
	from ranks where r <= 3
)
select b.month, b.pos, b.category, round(b.revenue, 2) as revenue,
	b.proportion, round(100.0 * (b.revenue - prev.revenue) / nullif(prev.revenue, 0), 1) as change
from best3 b
left join monthly prev on prev.category = b.category and prev.month = (b.month - interval '1 month')::date
order by b.month, b.pos;

--- Задача 4
create index events_idx_created_at on events(created_at);
--EXPLAIN (ANALYZE, BUFFERS)
SELECT event_type, count(*)
FROM events
WHERE created_at >= '2024-12-10' and created_at < '2024-12-11'
GROUP BY event_type;

create index events_idx_customer_actions ON events(customer_id, created_at DESC);
--EXPLAIN (ANALYZE, BUFFERS)
SELECT event_id, event_type, product_id, created_at
FROM events
WHERE customer_id = 777
ORDER BY created_at DESC
LIMIT 20;

create index customers_idx_lower_email ON customers(lower(email));
--EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM customers
WHERE lower(email) = 'user4242@example.com';
