-- Creates the vehicles table owned by individual policyholders.
create table if not exists public.vehicles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  plate_number text not null,
  brand text not null,
  model text not null,
  year integer null check (year is null or (year >= 1950 and year <= 2100)),
  vin text null,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creates the insurance policies table linked to a vehicle.
create table if not exists public.policies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  vehicle_id uuid not null references public.vehicles(id) on delete restrict,
  insurer_name text not null,
  policy_number text not null,
  start_date date not null,
  end_date date not null check (end_date >= start_date),
  coverages text[] not null default '{}',
  deductible_amount numeric(10, 2) null,
  is_verified boolean not null default false,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creates the policy documents table for traceable private attachments.
create table if not exists public.policy_documents (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  vehicle_id uuid null references public.vehicles(id) on delete restrict,
  policy_id uuid null references public.policies(id) on delete restrict,
  document_type text not null check (document_type in ('carte_grise', 'attestation', 'contrat_pdf', 'autre')),
  file_path text not null,
  file_name text not null,
  mime_type text not null,
  file_size_bytes integer not null check (file_size_bytes > 0 and file_size_bytes <= 5242880),
  verification_status text not null default 'a_verifier' check (verification_status in ('a_verifier', 'verifie', 'a_remplacer')),
  is_active boolean not null default true,
  replaced_by_id uuid null references public.policy_documents(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creates targeted indexes for list pagination and expiry queries.
create index if not exists idx_vehicles_owner_archived_created
  on public.vehicles (owner_id, is_archived, created_at desc);

create index if not exists idx_policies_owner_archived_end_date
  on public.policies (owner_id, is_archived, end_date asc);

create index if not exists idx_policy_documents_owner_policy_active
  on public.policy_documents (owner_id, policy_id, is_active);

-- Attaches automatic timestamp triggers to vehicles, policies, and documents.
drop trigger if exists trg_vehicles_updated_at on public.vehicles;
create trigger trg_vehicles_updated_at
  before update on public.vehicles
  for each row
  execute function public.set_updated_at();

drop trigger if exists trg_policies_updated_at on public.policies;
create trigger trg_policies_updated_at
  before update on public.policies
  for each row
  execute function public.set_updated_at();

drop trigger if exists trg_policy_documents_updated_at on public.policy_documents;
create trigger trg_policy_documents_updated_at
  before update on public.policy_documents
  for each row
  execute function public.set_updated_at();

-- Prevents policyholders from self-verifying policies or changing ownership.
create or replace function public.guard_policy_integrity()
returns trigger
language plpgsql
as $$
declare
  caller_role text;
begin
  if tg_op = 'UPDATE' and new.owner_id is distinct from old.owner_id then
    raise exception 'Owner modification is not permitted';
  end if;

  caller_role := public.current_user_role();
  if caller_role not in ('gestionnaire', 'admin')
     and current_user not in ('postgres', 'supabase_admin', 'service_role') then
    if new.is_verified is true then
      raise exception 'Only staff can mark a policy as verified';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_guard_policy_integrity on public.policies;
create trigger trg_guard_policy_integrity
  before insert or update on public.policies
  for each row
  execute function public.guard_policy_integrity();

-- Prevents policyholders from self-verifying documents or changing ownership.
create or replace function public.guard_policy_document_integrity()
returns trigger
language plpgsql
as $$
declare
  caller_role text;
begin
  if tg_op = 'UPDATE' and new.owner_id is distinct from old.owner_id then
    raise exception 'Owner modification is not permitted';
  end if;

  caller_role := public.current_user_role();
  if caller_role not in ('gestionnaire', 'admin')
     and current_user not in ('postgres', 'supabase_admin', 'service_role') then
    if new.verification_status = 'verifie' then
      raise exception 'Only staff can mark a document as verified';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_guard_policy_document_integrity on public.policy_documents;
create trigger trg_guard_policy_document_integrity
  before insert or update on public.policy_documents
  for each row
  execute function public.guard_policy_document_integrity();

-- Grants table privileges to authenticated users.
grant select, insert, update, delete on table public.vehicles to authenticated;
grant select, insert, update, delete on table public.policies to authenticated;
grant select, insert, update, delete on table public.policy_documents to authenticated;

-- Enables row-level security on all three tables.
alter table public.vehicles enable row level security;
alter table public.policies enable row level security;
alter table public.policy_documents enable row level security;

-- Allows policyholders to read their own vehicles and staff to read all vehicles.
drop policy if exists "vehicles_select_own_or_staff" on public.vehicles;
create policy "vehicles_select_own_or_staff"
  on public.vehicles
  for select
  to authenticated
  using (
    auth.uid() = owner_id
    or public.current_user_role() in ('gestionnaire', 'admin')
  );

-- Allows policyholders to insert only their own vehicles.
drop policy if exists "vehicles_insert_own" on public.vehicles;
create policy "vehicles_insert_own"
  on public.vehicles
  for insert
  to authenticated
  with check (auth.uid() = owner_id);

-- Allows policyholders to update only their own vehicles.
drop policy if exists "vehicles_update_own" on public.vehicles;
create policy "vehicles_update_own"
  on public.vehicles
  for update
  to authenticated
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

-- Allows policyholders to delete only their own vehicles.
drop policy if exists "vehicles_delete_own" on public.vehicles;
create policy "vehicles_delete_own"
  on public.vehicles
  for delete
  to authenticated
  using (auth.uid() = owner_id);

-- Allows policyholders to read their own policies and staff to read all policies.
drop policy if exists "policies_select_own_or_staff" on public.policies;
create policy "policies_select_own_or_staff"
  on public.policies
  for select
  to authenticated
  using (
    auth.uid() = owner_id
    or public.current_user_role() in ('gestionnaire', 'admin')
  );

-- Allows policyholders to insert policies only for vehicles they own.
drop policy if exists "policies_insert_own_vehicle" on public.policies;
create policy "policies_insert_own_vehicle"
  on public.policies
  for insert
  to authenticated
  with check (
    auth.uid() = owner_id
    and exists (
      select 1
      from public.vehicles v
      where v.id = vehicle_id
        and v.owner_id = auth.uid()
    )
  );

-- Allows policyholders to update policies only for vehicles they own.
drop policy if exists "policies_update_own_vehicle" on public.policies;
create policy "policies_update_own_vehicle"
  on public.policies
  for update
  to authenticated
  using (auth.uid() = owner_id)
  with check (
    auth.uid() = owner_id
    and exists (
      select 1
      from public.vehicles v
      where v.id = vehicle_id
        and v.owner_id = auth.uid()
    )
  );

-- Allows policyholders to delete only their own policies.
drop policy if exists "policies_delete_own" on public.policies;
create policy "policies_delete_own"
  on public.policies
  for delete
  to authenticated
  using (auth.uid() = owner_id);

-- Allows policyholders to read their own documents and staff to read all documents.
drop policy if exists "policy_documents_select_own_or_staff" on public.policy_documents;
create policy "policy_documents_select_own_or_staff"
  on public.policy_documents
  for select
  to authenticated
  using (
    auth.uid() = owner_id
    or public.current_user_role() in ('gestionnaire', 'admin')
  );

-- Allows policyholders to insert documents only for their own vehicle and policy.
drop policy if exists "policy_documents_insert_own_refs" on public.policy_documents;
create policy "policy_documents_insert_own_refs"
  on public.policy_documents
  for insert
  to authenticated
  with check (
    auth.uid() = owner_id
    and (
      vehicle_id is null
      or exists (
        select 1
        from public.vehicles v
        where v.id = vehicle_id
          and v.owner_id = auth.uid()
      )
    )
    and (
      policy_id is null
      or exists (
        select 1
        from public.policies p
        where p.id = policy_id
          and p.owner_id = auth.uid()
      )
    )
  );

-- Allows policyholders to update documents only for their own vehicle and policy.
drop policy if exists "policy_documents_update_own_refs" on public.policy_documents;
create policy "policy_documents_update_own_refs"
  on public.policy_documents
  for update
  to authenticated
  using (auth.uid() = owner_id)
  with check (
    auth.uid() = owner_id
    and (
      vehicle_id is null
      or exists (
        select 1
        from public.vehicles v
        where v.id = vehicle_id
          and v.owner_id = auth.uid()
      )
    )
    and (
      policy_id is null
      or exists (
        select 1
        from public.policies p
        where p.id = policy_id
          and p.owner_id = auth.uid()
      )
    )
  );

-- Allows policyholders to delete only their own documents.
drop policy if exists "policy_documents_delete_own" on public.policy_documents;
create policy "policy_documents_delete_own"
  on public.policy_documents
  for delete
  to authenticated
  using (auth.uid() = owner_id);
