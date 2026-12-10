-- Creates the claims table with idempotency, state machine, and version control.
create table if not exists public.claims (
  id uuid primary key default gen_random_uuid(),
  reference text unique not null,
  owner_id uuid not null references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id) on delete restrict,
  policy_id uuid not null references public.policies(id) on delete restrict,
  assigned_handler_id uuid null references auth.users(id) on delete set null,
  idempotency_key text not null,
  claim_type text not null check (claim_type in ('materiel', 'bris_de_glace')),
  status text not null default 'declare' check (
    status in (
      'brouillon',
      'declare',
      'en_verification',
      'pieces_complementaires',
      'expertise',
      'decision_en_cours',
      'accepte_simulation',
      'refuse_simulation',
      'cloture'
    )
  ),
  incident_at timestamptz not null,
  location_label text not null,
  latitude double precision null,
  longitude double precision null,
  driver_type text not null check (driver_type in ('assure', 'autre')),
  driver_name text null,
  vehicle_drivable boolean not null default true,
  initial_narrative text not null,
  third_party_identified boolean not null default false,
  third_party_info jsonb null,
  witnesses_info text null,
  report_type text not null default 'aucun' check (
    report_type in ('constat_amiable', 'pv_police', 'aucun')
  ),
  is_out_of_policy_dates boolean not null default false,
  missing_documents text[] not null default '{}',
  decision_reason text null,
  version integer not null default 1,
  submitted_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_id, idempotency_key)
);

-- Creates the claim attachments table for initial and complementary evidence.
create table if not exists public.claim_attachments (
  id uuid primary key default gen_random_uuid(),
  claim_id uuid not null references public.claims(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  uploaded_by uuid not null references auth.users(id) on delete cascade,
  document_request_id uuid null,
  attachment_type text not null check (
    attachment_type in (
      'constat',
      'pv',
      'carte_grise',
      'attestation',
      'permis',
      'photo_dommage',
      'complement',
      'rapport_expertise'
    )
  ),
  file_path text not null,
  file_name text not null,
  mime_type text not null,
  file_size_bytes integer not null check (file_size_bytes > 0 and file_size_bytes <= 5242880),
  verification_status text not null default 'a_verifier' check (
    verification_status in ('a_verifier', 'conforme', 'a_remplacer')
  ),
  is_complement boolean not null default false,
  created_at timestamptz not null default now()
);

-- Creates the document requests table for handler follow-up requests.
create table if not exists public.claim_document_requests (
  id uuid primary key default gen_random_uuid(),
  claim_id uuid not null references public.claims(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete restrict,
  document_type text not null,
  comment text not null,
  status text not null default 'non_traite' check (status in ('non_traite', 'traite')),
  fulfilled_attachment_id uuid null references public.claim_attachments(id) on delete set null,
  created_at timestamptz not null default now(),
  resolved_at timestamptz null
);

-- Creates the immutable status history table for claim audit trails.
create table if not exists public.claim_status_history (
  id uuid primary key default gen_random_uuid(),
  claim_id uuid not null references public.claims(id) on delete cascade,
  actor_id uuid not null references auth.users(id) on delete restrict,
  actor_role text not null check (actor_role in ('assure', 'gestionnaire', 'admin')),
  from_status text null,
  to_status text not null,
  reason text null,
  created_at timestamptz not null default now()
);

-- Creates the internal handler notes table strictly hidden from policyholders.
create table if not exists public.claim_internal_notes (
  id uuid primary key default gen_random_uuid(),
  claim_id uuid not null references public.claims(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete restrict,
  note text not null,
  created_at timestamptz not null default now()
);

-- Creates targeted indexes for claim lists, handler queues, and timelines.
create index if not exists idx_claims_owner_created
  on public.claims (owner_id, created_at desc);

create index if not exists idx_claims_handler_status_created
  on public.claims (assigned_handler_id, status, created_at desc);

create index if not exists idx_claims_reference
  on public.claims (reference);

create index if not exists idx_claim_attachments_claim_created
  on public.claim_attachments (claim_id, created_at asc);

create index if not exists idx_claim_doc_requests_claim_status
  on public.claim_document_requests (claim_id, status);

create index if not exists idx_claim_status_history_claim_created
  on public.claim_status_history (claim_id, created_at asc);

-- Attaches automatic timestamp updates to claims.
drop trigger if exists trg_claims_updated_at on public.claims;
create trigger trg_claims_updated_at
  before update on public.claims
  for each row
  execute function public.set_updated_at();

-- Locks immutable claim fields and restricts direct status or version edits.
create or replace function public.guard_claim_immutability()
returns trigger
language plpgsql
as $$
begin
  if new.initial_narrative is distinct from old.initial_narrative
     or new.reference is distinct from old.reference
     or new.owner_id is distinct from old.owner_id
     or new.idempotency_key is distinct from old.idempotency_key then
    raise exception 'Immutable claim fields cannot be modified';
  end if;

  if (new.status is distinct from old.status or new.version is distinct from old.version)
     and current_user not in ('postgres', 'supabase_admin', 'service_role') then
    raise exception 'Claim status transitions must use server edge functions';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_guard_claim_immutability on public.claims;
create trigger trg_guard_claim_immutability
  before update on public.claims
  for each row
  execute function public.guard_claim_immutability();

-- Prevents silent deletion of submitted claim attachments or status history.
create or replace function public.prevent_evidence_deletion()
returns trigger
language plpgsql
as $$
begin
  if current_user not in ('postgres', 'supabase_admin', 'service_role') then
    raise exception 'Submitted claim evidence and history cannot be deleted';
  end if;
  return old;
end;
$$;

drop trigger if exists trg_prevent_attachment_delete on public.claim_attachments;
create trigger trg_prevent_attachment_delete
  before delete on public.claim_attachments
  for each row
  execute function public.prevent_evidence_deletion();

drop trigger if exists trg_prevent_history_delete on public.claim_status_history;
create trigger trg_prevent_history_delete
  before delete on public.claim_status_history
  for each row
  execute function public.prevent_evidence_deletion();

-- Grants table privileges to authenticated users without delete on audit tables.
grant select, insert, update on table public.claims to authenticated;
grant select, insert, update on table public.claim_attachments to authenticated;
grant select, insert, update on table public.claim_document_requests to authenticated;
grant select, insert on table public.claim_status_history to authenticated;
grant select, insert, update, delete on table public.claim_internal_notes to authenticated;

-- Enables row-level security on all claim lifecycle tables.
alter table public.claims enable row level security;
alter table public.claim_attachments enable row level security;
alter table public.claim_document_requests enable row level security;
alter table public.claim_status_history enable row level security;
alter table public.claim_internal_notes enable row level security;

-- Allows policyholders to read own claims and staff to read claims in scope.
drop policy if exists "claims_select_own_or_staff" on public.claims;
create policy "claims_select_own_or_staff"
  on public.claims
  for select
  to authenticated
  using (
    auth.uid() = owner_id
    or public.current_user_role() = 'admin'
    or (public.current_user_role() = 'gestionnaire' and assigned_handler_id = auth.uid())
  );

-- Allows policyholders to read own attachments and staff to read assigned attachments.
drop policy if exists "claim_attachments_select_own_or_staff" on public.claim_attachments;
create policy "claim_attachments_select_own_or_staff"
  on public.claim_attachments
  for select
  to authenticated
  using (
    auth.uid() = owner_id
    or public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.id = claim_id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

-- Allows policyholders to read own document requests and staff to manage requests.
drop policy if exists "claim_doc_requests_select_own_or_staff" on public.claim_document_requests;
create policy "claim_doc_requests_select_own_or_staff"
  on public.claim_document_requests
  for select
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.id = claim_id
        and (
          c.owner_id = auth.uid()
          or (public.current_user_role() = 'gestionnaire' and c.assigned_handler_id = auth.uid())
        )
    )
  );

-- Allows policyholders and assigned staff to read claim status history.
drop policy if exists "claim_status_history_select_own_or_staff" on public.claim_status_history;
create policy "claim_status_history_select_own_or_staff"
  on public.claim_status_history
  for select
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.id = claim_id
        and (
          c.owner_id = auth.uid()
          or (public.current_user_role() = 'gestionnaire' and c.assigned_handler_id = auth.uid())
        )
    )
  );

-- Restricts internal notes strictly to assigned handlers and administrators.
drop policy if exists "claim_internal_notes_staff_only" on public.claim_internal_notes;
create policy "claim_internal_notes_staff_only"
  on public.claim_internal_notes
  for all
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.id = claim_id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  )
  with check (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.id = claim_id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );
