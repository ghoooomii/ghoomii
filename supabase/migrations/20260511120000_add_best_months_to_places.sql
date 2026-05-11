alter table places add column if not exists best_months integer[] not null default '{}';
