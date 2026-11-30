-- APPLIED 2026-11-30. anon/authenticated have no grants (default privileges); verified.
-- Approve Fruitstand Analysis report access by (verified) email instead of Auth user UUID.
-- The MCP server allows a caller if their UUID is in FRUITSTAND_ANALYSIS_USER_IDS (legacy)
-- OR their verified email is listed here with active = true.
-- To approve:  insert into public.fruitstand_analysis_access(email, note) values ('name@fruitstandny.com', 'why');
-- To revoke:   update public.fruitstand_analysis_access set active = false where email = 'name@fruitstandny.com';

create table if not exists public.fruitstand_analysis_access (
  email      text primary key check (email = lower(btrim(email)) and email like '%@%'),
  active     boolean not null default true,
  note       text,
  added_at   timestamptz not null default now()
);

alter table public.fruitstand_analysis_access enable row level security;
grant select on public.fruitstand_analysis_access to fruitstand_ai_reader;
create policy fruitstand_ai_read on public.fruitstand_analysis_access
  for select to fruitstand_ai_reader using (true);

comment on table public.fruitstand_analysis_access is
  'Emails approved for Fruitstand Analysis (read-only Meta reporting). Checked by the MCP server on every request.';

insert into public.fruitstand_analysis_access (email, note)
values ('shreyas@fruitstandny.com', 'admin')
on conflict (email) do nothing;
