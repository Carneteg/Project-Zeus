-- Återställning av 454: förslaget 735e4991 får status godkand och svar godkann igen. 433:s trigger lägger då ett
-- planeringsuppdrag, som vid ett vanligt godkännande. Stoppar om ett nyare förslag finns (det är då gällande).
do $rattning454r$
begin
  if not exists (select 1 from public.zeus_produktforslag where id = '735e4991-f757-47aa-abe0-252e93132aa4'
                  and status = 'andring' and agarens_svar = 'andra') then
    raise notice '454: inget att återställa.';
    return;
  end if;
  if exists (select 1 from public.zeus_produktforslag where project_id = '34892b56-244f-4bb0-b2f0-b39827af8644' and version > 1) then
    raise exception '454: ett nyare förslag finns; återställ inte (det nyare förslaget gäller).';
  end if;
  perform set_config('zeus.produktforslag_fn', '1', true);
  update public.zeus_produktforslag set status = 'godkand', agarens_svar = 'godkann'
   where id = '735e4991-f757-47aa-abe0-252e93132aa4';
  perform set_config('zeus.produktforslag_fn', '', true);
  insert into public.agent_events (event_type, data)
  values ('produktforslag_rattat_454_aterstallt', jsonb_build_object('forslag_id', '735e4991-f757-47aa-abe0-252e93132aa4'));
end $rattning454r$;
