-- 348: driftens läge 2026-11-21 02:15 UTC (DIAGNOS-NATT-2026-11-21) i provets kopia. Körs av tests/db/nattprov_348.sh.
-- Kör i en kastbar kopia; filen ändrar data i kopian och rullas inte tillbaka.
-- a) Varje skrivväg i zeus har trafik i skriva det senaste dygnet utan kvitto: ingen väg är tyst, ingen kan provas.
-- b) Ett verkligt aktivt projekt utan nästa steg vars fråga från stoppvakten blev inaktuell (339).
do $fixtur348$
declare gv record; l uuid; r record; wz uuid := (select id from zeus_workspaces where slug = 'zeus'); p uuid;
begin
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
         tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                   || array(select r2.provider from zeus_routing r2 where r2.klass = 'skriva')) x)
   where id = wz;
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  for r in select provider, model from zeus_routing where klass = 'skriva' loop
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values (wz, 'skriva', r.provider, r.model, 'reserverad', 0.0001, gen_random_uuid()::text, 'nattprov348', gv.version, gv.sha256)
    returning id into l;
    update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'HTTP 500 (nattprov 348)' where id = l;
  end loop;
  perform set_config('zeus.modellbudget_prov', '', true);
  insert into board_projects (name, thesis, status, slug, created_at)
  values ('Polymorphic prov 348', 'Verkligt projekt utan nästa steg (prov 348).', 'aktiv', 'polymorphic-prov-348', now() - interval '3 days')
  returning id into p;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation,
                               status, skapad_at, verkstalld_at, resultat)
  values ('ovrigt', 'Projektet har inget nästa steg: Polymorphic prov 348', 'Rekommendation: Ja – låt Zeus föreslå nästa del.',
          'Zeus lägger ett planeringsuppdrag.', 'Inget görs nu.', 'stoppvakt', p, 'hog', 'Ja – låt Zeus föreslå nästa del',
          'inaktuell', now() - interval '2 days', now() - interval '2 days',
          'Zeus tar den stoppade del 1 (339: ett försök, en fråga eller ett ärende); frågan om att projektet saknar nästa steg gäller inte längre.');
end $fixtur348$;
