-- Creates the staff-only claim expertises table for internal assessment reports.
create table if not exists public.claim_expertises (
  id uuid primary key default gen_random_uuid(),
  claim_id uuid not null references public.claims(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete restrict,
  expert_name text not null,
  assessment_date date not null,
  findings text not null,
  estimated_amount numeric(12, 2) null check (estimated_amount is null or estimated_amount >= 0),
  report_attachment_id uuid null references public.claim_attachments(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creates a targeted index for loading claim expertises chronologically.
create index if not exists idx_claim_expertises_claim_created
  on public.claim_expertises (claim_id, created_at desc);

-- Attaches automatic timestamp updates to claim expertises.
drop trigger if exists trg_claim_expertises_updated_at on public.claim_expertises;
create trigger trg_claim_expertises_updated_at
  before update on public.claim_expertises
  for each row
  execute function public.set_updated_at();

-- Grants table privileges without delete for audit traceability.
grant select, insert, update on table public.claim_expertises to authenticated;
grant all on table public.claim_expertises to service_role;

-- Enables row-level security on claim expertises.
alter table public.claim_expertises enable row level security;

-- Restricts expertise access strictly to admins and assigned handlers.
drop policy if exists "claim_expertises_staff_scope" on public.claim_expertises;
create policy "claim_expertises_staff_scope"
  on public.claim_expertises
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

-- Allows assigned handlers and admins to update attachment verification status.
drop policy if exists "claim_attachments_staff_update" on public.claim_attachments;
create policy "claim_attachments_staff_update"
  on public.claim_attachments
  for update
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

-- Allows assigned handlers and admins to insert expertise report attachments.
drop policy if exists "claim_attachments_staff_insert_expertise" on public.claim_attachments;
create policy "claim_attachments_staff_insert_expertise"
  on public.claim_attachments
  for insert
  to authenticated
  with check (
    attachment_type = 'rapport_expertise'
    and (
      public.current_user_role() = 'admin'
      or exists (
        select 1
        from public.claims c
        where c.id = claim_id
          and public.current_user_role() = 'gestionnaire'
          and c.assigned_handler_id = auth.uid()
      )
    )
  );

-- Allows assigned handlers and admins to insert document requests.
drop policy if exists "claim_doc_requests_staff_insert" on public.claim_document_requests;
create policy "claim_doc_requests_staff_insert"
  on public.claim_document_requests
  for insert
  to authenticated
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

-- Allows assigned handlers and admins to update policy document verification.
drop policy if exists "policy_documents_staff_update" on public.policy_documents;
create policy "policy_documents_staff_update"
  on public.policy_documents
  for update
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.policy_id = policy_documents.policy_id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  )
  with check (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.policy_id = policy_documents.policy_id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

-- Allows assigned handlers and admins to upload expertise reports to private storage.
drop policy if exists "storage_insert_staff_expertise" on storage.objects;
create policy "storage_insert_staff_expertise"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'claim-attachments'
    and (storage.foldername(name))[2] = 'expertise'
    and (
      public.current_user_role() = 'admin'
      or exists (
        select 1
        from public.claims c
        where c.id::text = (storage.foldername(name))[3]
          and public.current_user_role() = 'gestionnaire'
          and c.assigned_handler_id = auth.uid()
      )
    )
  );

-- Prevents non-service-role callers from modifying assigned_handler_id directly.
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

  if (
    new.status is distinct from old.status
    or new.version is distinct from old.version
    or new.assigned_handler_id is distinct from old.assigned_handler_id
  ) and current_user not in ('postgres', 'supabase_admin', 'service_role') then
    raise exception 'Claim status and assignment must use server edge functions';
  end if;

  return new;
end;
$$;
