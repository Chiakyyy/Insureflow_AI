-- Creates the user profiles table with minimal personal data and role constraints.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'assure' check (role in ('assure', 'gestionnaire', 'admin')),
  display_name text,
  phone text,
  preferred_language text not null default 'fr' check (preferred_language in ('fr', 'ar')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Automatically updates the modification timestamp before each row update.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Attaches the timestamp trigger to the profiles table.
drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row
  execute function public.set_updated_at();

-- Inserts a default policyholder profile whenever a new auth user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, role, display_name, preferred_language)
  values (
    new.id,
    'assure',
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''), split_part(new.email, '@', 1)),
    'fr'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Attaches the auto-provisioning trigger to the auth users table.
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();

-- Returns the authenticated caller role without triggering recursive row-level checks.
create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

-- Blocks non-admin callers from changing the role column on profiles.
create or replace function public.prevent_role_escalation()
returns trigger
language plpgsql
as $$
begin
  if new.role is distinct from old.role then
    if current_user not in ('postgres', 'supabase_admin', 'service_role') then
      raise exception 'Role modification is restricted to database administrators';
    end if;
  end if;
  return new;
end;
$$;

-- Attaches the privilege-escalation guard before updates on profiles.
drop trigger if exists trg_prevent_role_escalation on public.profiles;
create trigger trg_prevent_role_escalation
  before update on public.profiles
  for each row
  execute function public.prevent_role_escalation();

-- Grants explicit schema and table privileges to service_role and authenticated users.
grant usage on schema public to service_role, authenticated;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant select, insert, update, delete on table public.profiles to authenticated;

-- Enables row-level security on the profiles table.
alter table public.profiles enable row level security;

-- Allows users to read their own profile and staff to read profiles for claim review.
drop policy if exists "profiles_select_own_or_staff" on public.profiles;
create policy "profiles_select_own_or_staff"
  on public.profiles
  for select
  to authenticated
  using (
    auth.uid() = id
    or public.current_user_role() in ('gestionnaire', 'admin')
  );

-- Allows authenticated users to insert only their own policyholder profile.
drop policy if exists "profiles_insert_own_assure" on public.profiles;
create policy "profiles_insert_own_assure"
  on public.profiles
  for insert
  to authenticated
  with check (
    auth.uid() = id
    and role = 'assure'
  );

-- Allows users to update their own profile while preserving their current role.
drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (
    auth.uid() = id
    and role = public.current_user_role()
  );

-- Allows users to delete their own profile row.
drop policy if exists "profiles_delete_own" on public.profiles;
create policy "profiles_delete_own"
  on public.profiles
  for delete
  to authenticated
  using (auth.uid() = id);

-- Creates private storage buckets for policy documents and claim attachments.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  (
    'policy-documents',
    'policy-documents',
    false,
    5242880,
    array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
  ),
  (
    'claim-attachments',
    'claim-attachments',
    false,
    5242880,
    array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
  )
on conflict (id) do update
set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Allows policyholders to read their own files and staff to read files for verification.
drop policy if exists "storage_select_own_or_staff" on storage.objects;
create policy "storage_select_own_or_staff"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id in ('policy-documents', 'claim-attachments')
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or public.current_user_role() in ('gestionnaire', 'admin')
    )
  );

-- Allows policyholders to upload files only inside their own user folder.
drop policy if exists "storage_insert_own_folder" on storage.objects;
create policy "storage_insert_own_folder"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id in ('policy-documents', 'claim-attachments')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Allows policyholders to update files only inside their own user folder.
drop policy if exists "storage_update_own_folder" on storage.objects;
create policy "storage_update_own_folder"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id in ('policy-documents', 'claim-attachments')
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id in ('policy-documents', 'claim-attachments')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Allows policyholders to delete files only inside their own user folder.
drop policy if exists "storage_delete_own_folder" on storage.objects;
create policy "storage_delete_own_folder"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id in ('policy-documents', 'claim-attachments')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
