-- Frysta förvillkor före fel/planeringssvep. Alla rader ligger i provets transaktion.
create function pg_temp.krav(ok boolean, vad text) returns void language plpgsql as $$
begin
  if ok is distinct from true then raise exception '1334: %', vad; end if;
end $$;

create function pg_temp.projekt(etikett text) returns uuid language plpgsql as $$
declare
  p uuid; ide uuid; ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, slug, thesis, status, phase, next_action)
    values ('Vattenprov 1334 ' || etikett, 'v1334-' || left(gen_random_uuid()::text, 8),
            'Läs tre badplatsers mätningar', 'aktiv', 'Bygge', 'Planera källadaptern')
    returning id into p;
  update board_projects set created_at = now() - interval '2 hours' where id = p;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Vattenprov 1334', '{"problem":"Mätning per badplats"}', 'tobias', 'godkand', p) returning id into ide;
  return p;
end $$;
