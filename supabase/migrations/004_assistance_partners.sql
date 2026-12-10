-- Creates the assistance partners directory table for garages, agencies, and towing.
create table if not exists public.assistance_partners (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  partner_type text not null check (partner_type in ('garage', 'agence', 'depannage')),
  city text not null,
  address text not null,
  latitude double precision not null,
  longitude double precision not null,
  phone text null,
  is_phone_verified boolean not null default false,
  opening_hours text null,
  is_active boolean not null default true,
  is_demo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creates a targeted index for filtering active partners by type.
create index if not exists idx_assistance_partners_active_type
  on public.assistance_partners (is_active, partner_type);

-- Attaches automatic timestamp updates to assistance partners.
drop trigger if exists trg_assistance_partners_updated_at on public.assistance_partners;
create trigger trg_assistance_partners_updated_at
  before update on public.assistance_partners
  for each row
  execute function public.set_updated_at();

-- Grants table privileges to authenticated users.
grant select, insert, update, delete on table public.assistance_partners to authenticated;

-- Enables row-level security on assistance partners.
alter table public.assistance_partners enable row level security;

-- Allows authenticated users to read active partners and admins to read all.
drop policy if exists "assistance_partners_select_active_or_admin" on public.assistance_partners;
create policy "assistance_partners_select_active_or_admin"
  on public.assistance_partners
  for select
  to authenticated
  using (
    is_active = true
    or public.current_user_role() = 'admin'
  );

-- Restricts partner creation strictly to administrators.
drop policy if exists "assistance_partners_insert_admin" on public.assistance_partners;
create policy "assistance_partners_insert_admin"
  on public.assistance_partners
  for insert
  to authenticated
  with check (public.current_user_role() = 'admin');

-- Restricts partner updates strictly to administrators.
drop policy if exists "assistance_partners_update_admin" on public.assistance_partners;
create policy "assistance_partners_update_admin"
  on public.assistance_partners
  for update
  to authenticated
  using (public.current_user_role() = 'admin')
  with check (public.current_user_role() = 'admin');

-- Restricts partner deletion strictly to administrators.
drop policy if exists "assistance_partners_delete_admin" on public.assistance_partners;
create policy "assistance_partners_delete_admin"
  on public.assistance_partners
  for delete
  to authenticated
  using (public.current_user_role() = 'admin');

-- Seeds fifteen fictional demo partners across major moroccan cities.
insert into public.assistance_partners (
  name,
  partner_type,
  city,
  address,
  latitude,
  longitude,
  phone,
  is_phone_verified,
  opening_hours,
  is_active,
  is_demo
)
values
  ('Garage Atlas Carrosserie (Démo - Service fictif)', 'garage', 'Casablanca', 'Boulevard Zerktouni, Maarif', 33.5869, -7.6328, null, false, 'Lun-Sam 08:30-18:30', true, true),
  ('Agence Anfa Assurance (Démo - Service fictif)', 'agence', 'Casablanca', 'Avenue d''Anfa, Quartier Gautier', 33.5912, -7.6256, null, false, 'Lun-Ven 08:30-17:30', true, true),
  ('Dépannage Casa Express (Démo - Service fictif)', 'depannage', 'Casablanca', 'Rocade Sud, Ain Sebaa', 33.6061, -7.5342, null, false, '24h/24 - 7j/7', true, true),
  ('Garage Bouregreg Auto (Démo - Service fictif)', 'garage', 'Rabat', 'Avenue Hassan II, Agdal', 33.9981, -6.8498, null, false, 'Lun-Sam 08:30-18:00', true, true),
  ('Agence Hay Riad (Démo - Service fictif)', 'agence', 'Rabat', 'Avenue Annakhil, Hay Riad', 33.9567, -6.8712, null, false, 'Lun-Ven 09:00-17:30', true, true),
  ('Dépannage Capitale (Démo - Service fictif)', 'depannage', 'Rabat', 'Sortie Autoroute Temara', 33.9285, -6.9124, null, false, '24h/24 - 7j/7', true, true),
  ('Garage Menara Mécanique (Démo - Service fictif)', 'garage', 'Marrakech', 'Zone Industrielle Sidi Ghanem', 31.6642, -8.0419, null, false, 'Lun-Sam 08:30-18:30', true, true),
  ('Agence Gueliz Sinistres (Démo - Service fictif)', 'agence', 'Marrakech', 'Avenue Mohammed V, Gueliz', 31.6349, -8.0102, null, false, 'Lun-Ven 08:30-17:30', true, true),
  ('Dépannage Palmeraie (Démo - Service fictif)', 'depannage', 'Tanger', 'Route de Tétouan, Tanger', 35.7595, -5.8340, null, false, '24h/24 - 7j/7', true, true),
  ('Garage Détroit Auto (Démo - Service fictif)', 'garage', 'Tanger', 'Zone Franche Gzenaya', 35.7183, -5.8911, null, false, 'Lun-Sam 08:30-18:00', true, true),
  ('Agence Saiss Assurance (Démo - Service fictif)', 'agence', 'Fès', 'Avenue des FAR, Ville Nouvelle', 34.0331, -5.0003, null, false, 'Lun-Ven 08:30-17:30', true, true),
  ('Dépannage Moyen Atlas (Démo - Service fictif)', 'depannage', 'Fès', 'Route de Sefrou, Fès', 34.0118, -4.9821, null, false, '24h/24 - 7j/7', true, true),
  ('Garage Souss Carrosserie (Démo - Service fictif)', 'garage', 'Agadir', 'Quartier Industriel Tassila', 30.3912, -9.5387, null, false, 'Lun-Sam 08:30-18:30', true, true),
  ('Agence Baie d''Agadir (Démo - Service fictif)', 'agence', 'Agadir', 'Boulevard Hassan II, Agadir', 30.4215, -9.5981, null, false, 'Lun-Ven 08:30-17:30', true, true),
  ('Dépannage Tadla (Démo - Service fictif)', 'depannage', 'Beni Mellal', 'Avenue Mohammed V, Beni Mellal', 32.3373, -6.3498, null, false, '24h/24 - 7j/7', true, true);
