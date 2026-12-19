-- Operational owner-authorized metadata correction, not a schema migration or delivery approval.
-- Evidence: Sites deployment appgdep_6b263520c9f881918ea2b852a837a747 succeeded,
-- version87/source19cf3c1476adeaddbe74ab5643838d359832951a, published2026-12-19T07:41:30.564355Z.
-- Tobias: 'Rätta produktkopplingen i Zeus' (2026-12-19).
-- No guard flags, no phase/mandate/budget/order/waiting-flag changes, no fake completed delivery.
begin;
do $facts$
declare p board_projects; b zeus_projektbyggen;
 old_next constant text:='Zeus läser repot och lämnar en baslinje (⚡ Zeus Project Baseline Report). Inget byggs förrän ägaren svarat Proceed.';
 new_next constant text:='Befintlig Kommunradar finns i ChatGPT Sites. Budgetkoppling och företagsflödesprov inom beslutad engångsram högst 25 kr pågår. Full verifiering och kostnadsavstämning återstår. Separat produktförslagsfråga hanteras i beslutskön; inga nya kommersiella krav eller intäkter påstås.';
begin
 if zeus_is_owner_or_sql() is not true then raise exception 'Owner authorization required';end if;
 select * into strict p from board_projects where slug='kommunradar' for update;
 if p.status<>'aktiv' or p.phase<>'Validering' or zeus_projekt_baslinje_godkand(p.id) is not true
 or not exists(select from zeus_projekt_import where project_id=p.id and repo='Carneteg/kommunradar')
 or not exists(select from zeus_projekt_infra where project_id=p.id and importerad and status='klar' and repo='Carneteg/kommunradar')
 or exists(select from zeus_agarbeslut where project_id=p.id and status='vantar')

 then raise exception 'Product state changed; do not overwrite';end if;
 if p.next_action is distinct from old_next and p.next_action is distinct from new_next then raise exception 'Next action changed';end if;
 insert into zeus_projektbyggen(project_id,slug,status,url,senaste_commit,sammanfattning,publicerad_at)
 values(p.id,p.slug,'vantar','https://kommunradar-upphandling.tobias-carneteg.chatgpt.site',
 '19cf3c1476adeaddbe74ab5643838d359832951a',
 'Befintlig extern Sites-produkt, publicerad v87. Registrerad från lyckad Sites-publicering; inte ett kvitto på Zeus-bygge, verifierad leverans eller intäkt. Budgetkoppling och fullständigt företagsprov återstår.',
 '2026-12-19T07:41:30.564355Z') on conflict(project_id) do nothing;
 select * into strict b from zeus_projektbyggen where project_id=p.id;
 if b.url is distinct from 'https://kommunradar-upphandling.tobias-carneteg.chatgpt.site'
 or b.senaste_commit is distinct from '19cf3c1476adeaddbe74ab5643838d359832951a'
 or b.status<>'vantar' or b.klar_at is not null or b.levererad_kravbindning is not null or b.vercel_projekt is not null
 then raise exception 'Conflicting product record; do not overwrite';end if;
 update board_projects set next_action=new_next where id=p.id;
end $facts$;
select p.id,p.next_action,p.waiting_on_owner,b.url,b.status,b.senaste_commit,b.publicerad_at,b.klar_at,b.levererad_kravbindning
 from board_projects p join zeus_projektbyggen b on b.project_id=p.id where p.slug='kommunradar';
commit;
