-- Creates the ai usage logs table storing metadata only without user text.
create table if not exists public.ai_usage_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  feature text not null check (
    feature in ('ocr_structure', 'narrative_reformulation', 'warranty_explanation')
  ),
  idempotency_key text not null,
  usage_date date not null default current_date,
  status text not null default 'pending' check (status in ('pending', 'completed', 'failed')),
  request_id text not null,
  duration_ms integer null,
  created_at timestamptz not null default now(),
  unique (user_id, feature, idempotency_key)
);

-- Creates targeted indexes for per-user and global daily quota checks.
create index if not exists idx_ai_usage_logs_user_date_status
  on public.ai_usage_logs (user_id, usage_date, status);

create index if not exists idx_ai_usage_logs_date_status
  on public.ai_usage_logs (usage_date, status);

-- Grants explicit schema and table privileges to service_role and authenticated.
grant usage on schema public to service_role, authenticated;
grant all on table public.ai_usage_logs to service_role;
grant select on table public.ai_usage_logs to authenticated;

-- Enables row-level security so users can only read their own quota logs.
alter table public.ai_usage_logs enable row level security;

drop policy if exists "ai_usage_logs_select_own" on public.ai_usage_logs;
create policy "ai_usage_logs_select_own"
  on public.ai_usage_logs
  for select
  to authenticated
  using (auth.uid() = user_id);
