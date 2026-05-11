alter table places add column if not exists closed_months integer[] not null default '{}';
alter table places add column if not exists is_manually_closed boolean not null default false;
