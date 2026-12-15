-- Ensures assigned handlers and admins can read and verify contract documents.
drop policy if exists "policy_documents_staff_select" on public.policy_documents;
create policy "policy_documents_staff_select"
  on public.policy_documents
  for select
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where (c.policy_id = policy_documents.policy_id or c.vehicle_id = policy_documents.vehicle_id)
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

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
      where (c.policy_id = policy_documents.policy_id or c.vehicle_id = policy_documents.vehicle_id)
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  )
  with check (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where (c.policy_id = policy_documents.policy_id or c.vehicle_id = policy_documents.vehicle_id)
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

-- Ensures assigned handlers and admins can read and update policy verification flags.
drop policy if exists "policies_staff_select" on public.policies;
create policy "policies_staff_select"
  on public.policies
  for select
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.policy_id = policies.id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

drop policy if exists "policies_staff_update" on public.policies;
create policy "policies_staff_update"
  on public.policies
  for update
  to authenticated
  using (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.policy_id = policies.id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  )
  with check (
    public.current_user_role() = 'admin'
    or exists (
      select 1
      from public.claims c
      where c.policy_id = policies.id
        and public.current_user_role() = 'gestionnaire'
        and c.assigned_handler_id = auth.uid()
    )
  );

-- Allows staff roles to generate signed urls from the private policy-documents bucket.
drop policy if exists "storage_select_staff_policy_documents" on storage.objects;
create policy "storage_select_staff_policy_documents"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'policy-documents'
    and public.current_user_role() in ('gestionnaire', 'admin')
  );
