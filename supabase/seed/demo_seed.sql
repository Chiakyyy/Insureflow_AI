-- Ensures demo profile rows exist when matching auth users are present.
insert into public.profiles (id, role, display_name, email, preferred_language)
select
  u.id,
  case u.email
    when 'admin1@demo.local' then 'admin'
    when 'gestionnaire1@demo.local' then 'gestionnaire'
    when 'gestionnaire2@demo.local' then 'gestionnaire'
    else 'assure'
  end,
  case u.email
    when 'assure1@demo.local' then 'Assuré Démo 1'
    when 'assure2@demo.local' then 'Assuré Démo 2'
    when 'gestionnaire1@demo.local' then 'Gestionnaire Démo 1'
    when 'gestionnaire2@demo.local' then 'Gestionnaire Démo 2'
    when 'admin1@demo.local' then 'Administrateur Démo'
    else split_part(u.email, '@', 1)
  end,
  u.email,
  'fr'
from auth.users u
where u.email in (
  'assure1@demo.local',
  'assure2@demo.local',
  'gestionnaire1@demo.local',
  'gestionnaire2@demo.local',
  'admin1@demo.local'
)
on conflict (id) do update
set
  role = excluded.role,
  display_name = excluded.display_name,
  email = excluded.email;

-- Inserts a hundred synthetic claims for pagination and kpi benchmarking.
do $$
declare
  v_owner_id uuid;
  v_vehicle_id uuid;
  v_policy_id uuid;
  v_statuses text[] := array[
    'declare',
    'en_verification',
    'pieces_complementaires',
    'expertise',
    'accepte_simulation',
    'refuse_simulation'
  ];
  i integer;
begin
  select id into v_owner_id
  from auth.users
  where email = 'assure1@demo.local'
  limit 1;

  if v_owner_id is null then
    raise notice 'assure1@demo.local not found; skipping benchmark claims seed.';
    return;
  end if;

  select id into v_vehicle_id
  from public.vehicles
  where owner_id = v_owner_id
  limit 1;

  if v_vehicle_id is null then
    insert into public.vehicles (owner_id, plate_number, brand, model, year)
    values (v_owner_id, '45821-A-26', 'Dacia', 'Sandero', 2023)
    returning id into v_vehicle_id;
  end if;

  select id into v_policy_id
  from public.policies
  where owner_id = v_owner_id
  limit 1;

  if v_policy_id is null then
    insert into public.policies (
      owner_id,
      vehicle_id,
      insurer_name,
      policy_number,
      start_date,
      end_date,
      coverages
    )
    values (
      v_owner_id,
      v_vehicle_id,
      'Wafa Assurance (Démo)',
      'POL-DEMO-BENCHMARK',
      current_date - interval '90 days',
      current_date + interval '275 days',
      array['RC', 'Dommages', 'Bris de glace']
    )
    returning id into v_policy_id;
  end if;

  for i in 1..100 loop
    insert into public.claims (
      reference,
      owner_id,
      vehicle_id,
      policy_id,
      idempotency_key,
      claim_type,
      status,
      incident_at,
      location_label,
      driver_type,
      initial_narrative
    )
    values (
      'SIN-2026-' || (9000 + i)::text,
      v_owner_id,
      v_vehicle_id,
      v_policy_id,
      'bench_p9_' || i::text,
      case when i % 3 = 0 then 'bris_de_glace' else 'materiel' end,
      v_statuses[((i - 1) % array_length(v_statuses, 1)) + 1],
      now() - (i || ' hours')::interval,
      '[BENCHMARK-P9] Casablanca Secteur ' || i::text,
      'assure',
      'Sinistre synthétique de démonstration pour test de pagination.'
    )
    on conflict (owner_id, idempotency_key) do nothing;
  end loop;
end;
$$;
