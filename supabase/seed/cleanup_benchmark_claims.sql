-- Removes only the synthetic benchmark claims created for phase nine testing.
delete from public.claims
where location_label like '[BENCHMARK-P9]%'
   or reference between 'SIN-2026-9001' and 'SIN-2026-9100';
