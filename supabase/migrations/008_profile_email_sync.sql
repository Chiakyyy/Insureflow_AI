-- Adds an email column to public profiles for authorized staff display.
alter table public.profiles
  add column if not exists email text null;

-- Backfills existing profile rows with emails from auth users.
update public.profiles p
set email = u.email
from auth.users u
where p.id = u.id
  and (p.email is distinct from u.email);

-- Updates the signup trigger to store the user email on profile creation.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, role, display_name, email, preferred_language)
  values (
    new.id,
    'assure',
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''), split_part(new.email, '@', 1)),
    new.email,
    'fr'
  )
  on conflict (id) do update
    set email = excluded.email;
  return new;
end;
$$;

-- Keeps profile email synchronized when an auth user updates their email.
create or replace function public.sync_profile_email()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.profiles
  set email = new.email
  where id = new.id
    and email is distinct from new.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_email_updated on auth.users;
create trigger on_auth_user_email_updated
  after update of email on auth.users
  for each row
  execute function public.sync_profile_email();
