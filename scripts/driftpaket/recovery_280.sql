-- #699 forward recovery. No history, reservations or task rows are deleted.

-- before sha256 bcaa39e4ffe972a1d549c08f98d5438ea420df2859881949ee207f231c9c33d9

-- after sha256 43de6fdff422e35290b6891fc968b82700bfae5a60d0b85590ccddb2d3d2130f

do $guard699$ declare actual jsonb; begin
select x into actual from (select jsonb_build_object('database',x->'database','scope',x->'scope',
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',f->'name','args',f->'args','owner',f->'owner',
 'acl',f->'acl','definition',md5(f->>'definition')) order by (f->>'name') collate "C",f->>'args') from jsonb_array_elements(x->'functions') f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(jsonb_build_object('name',i->'name','owner',i->'owner',
 'definition',md5(i->>'definition')) order by (i->>'name') collate "C") from jsonb_array_elements(x->'indexes') i),'[]'::jsonb)) from (with f as (
 select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) args,
  pg_get_functiondef(p.oid) definition, pg_get_userbyid(p.proowner) owner,
  p.proacl::text acl,
  coalesce((select jsonb_agg(jsonb_build_object('grantee',case when a.grantee=0 then 'PUBLIC' else pg_get_userbyid(a.grantee) end,
    'grantor',pg_get_userbyid(a.grantor),'grantable',a.is_grantable) order by a.grantee,a.grantor,a.is_grantable)
    from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a), '[]'::jsonb) grants
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f' and p.proname in ('claim_next_task_ws','claim_specific_task_ws','zeus_byggorder_egen_modell','zeus_byggorder_forbedomning_spara','zeus_byggorder_forbedomning_underlag','zeus_byggorder_formaga_vanta_279','zeus_byggorder_fri_modell','zeus_byggorder_krav_niva_280','zeus_byggorder_niva_ok_280','zeus_byggorder_omval','zeus_byggorder_resurshinder_280','zeus_byggorder_scope_revision_279','zeus_byggorder_valj_auto','zeus_byggorder_vantar','zeus_edge_read_secret_bunden','zeus_fore261_selftest_nasta_atgard_251','zeus_granskare_kandidater','zeus_granskare_valbar','zeus_modell_forslag','zeus_modell_ranking','zeus_modell_valbar','zeus_modellanslutning_gate_intern_279','zeus_modellanslutning_opgate_intern_279','zeus_modellanslutning_reserv','zeus_moln_begar_intern','zeus_moln_bygge_start','zeus_moln_nasta_bygge','zeus_selftest_byggorder_budget_229','zeus_selftest_incidenter_261','zeus_selftest_modellval_anropbar','zeus_selftest_modellval_uppgift','zeus_selftest_openai_aistudio_244','zeus_selftest_personuppgifter_228','zeus_selftest_trappan_227','zeus_selftest_utan_sparr_241','zeus_selftest_utforska_226','zeus_testhjalp_modellbevis_279','zeus_testhjalp_projekt_nycklar','zeus_utredning_valj_modell')
), i as (
 select c.relname name, pg_get_indexdef(c.oid) definition, pg_get_userbyid(c.relowner) owner
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='i' and c.relname in ('zeus_vaxel_aktiv_modell_279','zeus_vaxel_rollbevis_279')
)
select jsonb_build_object('database',current_database(), 'scope','{"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}'::jsonb,
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',proname,'args',args,'definition',definition,
   'owner',owner,'acl',acl,'grants',grants) order by proname,args) from f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(to_jsonb(i) order by name) from i),'[]'::jsonb))) q(x)) q(x);
if actual is distinct from '{"database": "postgres", "functions": [{"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[]", "definition": "f011422d7a89994caf2e5611537896f3", "name": "claim_next_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[], p_task_id uuid", "definition": "d4a00a328538a227f491b4ac9423f114", "name": "claim_specific_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "14d0def66ee6bdd3c0b2be99ae8e53c9", "name": "zeus_byggorder_egen_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_bedomning jsonb", "definition": "32159b707ec936f55a725a90da027eef", "name": "zeus_byggorder_forbedomning_spara", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid", "definition": "565e07283d716388600657531bcf5885", "name": "zeus_byggorder_forbedomning_underlag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_task uuid, p_checkpoint jsonb", "definition": "cfb0106c9cdd77e3beda8c0123fc1803", "name": "zeus_byggorder_formaga_vanta_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "ccc32abd7d49bbd3a68d9d09e0502a4a", "name": "zeus_byggorder_fri_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "9f767ec88156c5697aaec15132322394", "name": "zeus_byggorder_krav_niva_280", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_provider text, p_model text", "definition": "879f51453ae6b1755b4ae43035289446", "name": "zeus_byggorder_niva_ok_280", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fd78a7e26664bb01c8906e1ceefb9899", "name": "zeus_byggorder_omval", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_egen uuid", "definition": "1380e0e3928fd5909d8c46d0cd839a91", "name": "zeus_byggorder_resurshinder_280", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "o zeus_byggorder", "definition": "03d4307305622f5f65b4346dcc86eccb", "name": "zeus_byggorder_scope_revision_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "c0ee64816eb6c2f2f19f1afea5315ee9", "name": "zeus_byggorder_valj_auto", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "6a8f539de1c65d9c7e633fe045ddf2e5", "name": "zeus_byggorder_vantar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_workspace text, p_kind text, p_secret uuid, p_set_at timestamp with time zone", "definition": "428cfe3e9c2d44bf181930d7120b33ac", "name": "zeus_edge_read_secret_bunden", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "c8d0021bde23356893cc85650bafed68", "name": "zeus_fore261_selftest_nasta_atgard_251", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3db4f97dff964ea6b8c8292000ac2578", "name": "zeus_granskare_kandidater", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_provider text, p_model text", "definition": "0d6c8a3a2e357557f065bd43517fcc6b", "name": "zeus_granskare_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}", "args": "p_klass text", "definition": "be7069192ecefc04a96d3218286f2fb3", "name": "zeus_modell_forslag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text, p_klass text, p_tools boolean", "definition": "70bccef08723660809fa065b1875c662", "name": "zeus_modell_ranking", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_klass text, p_provider text, p_model text", "definition": "5d0d0c7ff07ed3c14985f3c369b40178", "name": "zeus_modell_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_provider text, p_model text, p_probe uuid", "definition": "7f18d3a41795c8a44e8201756331bbe7", "name": "zeus_modellanslutning_gate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_task uuid, p_idempotency_key text", "definition": "31c07ca3f99d736ea3c121bb840856b4", "name": "zeus_modellanslutning_opgate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_klass text, p_failed_anrop uuid", "definition": "3b32825e09652570ba4f1ca666ccc193", "name": "zeus_modellanslutning_reserv", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "47b51725cfbcdd691691429d29e88f6f", "name": "zeus_moln_begar_intern", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_korning uuid, p_github_run_id bigint", "definition": "d0ac55676134deb05a7a6b7f552ec208", "name": "zeus_moln_bygge_start", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "2e14cdecb8b72a5f4826d9910d10dc9f", "name": "zeus_moln_nasta_bygge", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "b9e73b80e6aa639f4939584dbf97e440", "name": "zeus_selftest_byggorder_budget_229", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "95b5c0d303755ac63e788e3207b3be18", "name": "zeus_selftest_incidenter_261", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "d8ae163f0c09510342bf53db348868b6", "name": "zeus_selftest_modellval_anropbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "d75fe8b07c1b88820078f99e6728724d", "name": "zeus_selftest_modellval_uppgift", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "8d0cea0b8d0fa5d673aaeb3fc6545b94", "name": "zeus_selftest_openai_aistudio_244", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "9d3f7c6c55edda77144cf04cdfde0c3b", "name": "zeus_selftest_personuppgifter_228", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "5f27e7fd1421b60383794d77371558c6", "name": "zeus_selftest_trappan_227", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3901606676b8c8d1a8ef20a5cc3e3efd", "name": "zeus_selftest_utan_sparr_241", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "a477975cdc7a4814e885131d85143d8d", "name": "zeus_selftest_utforska_226", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text", "definition": "21c14b1919d73a9657164f2cea29607d", "name": "zeus_testhjalp_modellbevis_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "ad798fbccecd6735da38a6a1e261cdfc", "name": "zeus_testhjalp_projekt_nycklar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_inblandade jsonb", "definition": "2002c322a7577c6372dd71b0d6f410a5", "name": "zeus_utredning_valj_modell", "owner": "postgres"}], "indexes": [{"definition": "50eef6d0f767827fc51bcf293236d683", "name": "zeus_vaxel_aktiv_modell_279", "owner": "postgres"}, {"definition": "16cf0f399c0b80dfb0f7973d55afe3d9", "name": "zeus_vaxel_rollbevis_279", "owner": "postgres"}], "scope": {"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}}'::jsonb then raise exception '699 recovery source state changed; stop'; end if;
end $guard699$;

CREATE OR REPLACE FUNCTION public.zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
  v_samma boolean;  -- 251: samma fel två gånger i rad på olika nivåer (inaktuella bevis räknas inte)
  v_utr text;  -- 251: utredningen som gäller (samma_fel, trappan eller order), annars null
  v_utr_niva int;  -- 251: den högsta nivån bland delens misslyckade försök
  v_misslyckade text[] := '{}';  -- 251: leverantörer med misslyckade försök på delen
  v_utr_order uuid;  -- 251: utredningsordern som tar över delen
  v_uppdrag agent_tasks;  -- 251: uppdraget som ersätts, låst
  v_utr_hinder text;  -- 251: varför utredningsordern inte kunde läggas
  v_vanta_niva int;  -- 251: nivån som utredningens väntan sparar (den bästa upptagna andra leverantörens)
  v_vanta_pa boolean := coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false);  -- 251: som 227
  v_261 jsonb;  -- 261: utredningen före ett nytt försök
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  if b ? '_checkpoint_binding' then
    perform 1 from agent_tasks t where t.id=p_task and t.status='running'
      and t.claimed_by is not null and t.claimed_at is not null and t.started_at is not null for update;
    if not found then
      raise exception 'zeus_spärr: förbedömningens checkpoint saknar aktivt claimat uppdrag';end if;
    if b->'_checkpoint_binding' is distinct from jsonb_build_object('order_id',o.id,'task_id',p_task,
        'order_revision',zeus_byggorder_scope_revision_279(o))
      or not exists(select 1 from zeus_byggorder_forbedomning f where f.order_id=o.id and f.task_id=p_task
        and f.val->>'reason'='no_verified_capable_model'
        and f.val->'checkpoint'->>'order_revision'=zeus_byggorder_scope_revision_279(o)
        and f.val->'checkpoint'->'bedomning'=b-'_checkpoint_binding'
        and f.id=(select max(z.id) from zeus_byggorder_forbedomning z where z.order_id=o.id and z.task_id=p_task)) then
      raise exception 'zeus_spärr: förbedömningens checkpoint gäller inte aktuellt uppdrag och scope';end if;
    b:=b-'_checkpoint_binding';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  -- 261: samma fel två gånger eller trappan slut ger en utredning (regel 2), inte 251:s utredningsorder med en ny byggare.
  v_261 := zeus_utredning_forbedomning(o, p_task, b, v_agar);
  if v_261 is not null then
    return v_261;
  end if;
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg_aktuell(o.id, v_niva);  -- 251: stopp vid kostnadstaket före 245 räknas inte
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251
          order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;
  -- 251: nästa åtgärd i stället för stopp. Samma fel två gånger i rad (miljöfel undantagna, 249/250) eller slut på
  -- trappan ger en utredningsorder, högst en per plandel (zeus_nasta_atgard_tillaten). En utredningsorder som ännu inte
  -- har misslyckats (zeus_nasta_atgard_ar_utredning) byggs med en annan leverantör än kedjans.
  v_samma := coalesce(array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
                      and v_senaste[1].niva is distinct from v_senaste[2].niva, false);
  if v_agar ->> 'modell' is null and not (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    if (v_samma and v_senaste[1].felsignatur is distinct from 'miljo') or (not v_samma and v_steg > 3) then
      if zeus_nasta_atgard_tillaten(o.id) then
        v_utr := case when v_samma then 'samma_fel' else 'trappan' end;
      end if;
    elsif not v_samma and zeus_nasta_atgard_ar_utredning(o.id) then
      v_utr := 'order';
    end if;
  end if;
  -- 251: samma fel eller slut på trappan. Ordern avslutas som underkänd och en utredningsorder tar över med ett eget
  -- uppdrag (egna försök enligt governance.v1.json, inte det här uppdragets), samma budgetram och 245:s tak per
  -- körning (tid och steg). Uppdraget avslutas här (cancelled) och molnet loggar inget försök (vanta).
  if v_utr in ('samma_fel', 'trappan') and not exists (
       select 1 from zeus_modell_formaga f
        where f.vag = 'api' and f.niva >= v_niva and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
          and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                        and r.klass in ('koda-liten', 'koda-stor'))
          and not f.provider = any(coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]))) then
    v_utr_hinder := 'nyckel';  -- ingen annan leverantör kan anropas: gaffeln nyckel nedan, ingen utredningsorder
    v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]);
    v_utr := null;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    -- Granskningen av #587 (Qodo): uppdraget låses och måste köras av den här körningen (running); det avslutas nedan
    -- bara om status, claimed_by och started_at är desamma som när det låstes. Körs det inte skapas ingen
    -- utredningsorder och förbedömningen stoppar som före 251 (203:s regel; stänger i osäkra fall, och 252:s självtest
    -- prövar loop-skyddet så med ett väntande uppdrag).
    select * into v_uppdrag from agent_tasks where id = p_task for update;
    if v_uppdrag.id is null or v_uppdrag.status <> 'running' then
      v_utr := null;
    end if;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,
      case when v_utr = 'samma_fel'
           then 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer (försök ' || v_senaste[2].id
                || ' och ' || v_senaste[1].id || ')'
           else 'Trappan är slut: nivå 3 har underkänts två gånger' end);
    if v_utr_order is not null then
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', 'Utredning (251): utredningsorder ' || v_utr_order, 'utredning', v_utr, 'utredningsorder', v_utr_order));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled', completed_at = now(), i_felko = false,
             error = left('Ersatt av utredningsorder ' || v_utr_order || ' (251).', 2000)
       where id = p_task and status = 'running'
         and claimed_by is not distinct from v_uppdrag.claimed_by and started_at is not distinct from v_uppdrag.started_at;
      if not found then
        raise exception 'zeus_spärr: uppdraget ändrades under förbedömningen (251)';
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return jsonb_build_object('bygg', false, 'vanta', true, 'utredning', v_utr, 'utredningsorder', v_utr_order,
                                'orsak', 'Förbedömningen (251): ' || v_utr || ', utredningsorder ' || v_utr_order || ' tar över delen.',
                                'delningsforslag', v_forslag);
    end if;
    v_utr := null;  -- ingen utredningsorder: förbedömningen stoppar som före 251
  end if;
  if v_utr is not null then
    v_steg := least(v_steg, 3);
  end if;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva and v_utr is null then  -- 251
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251: utredningen är gjord; det som återstår är en gaffel för ägaren
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer, också efter Zeus utredning '
                 || 'med en annan leverantör (251); Zeus slutar försöka. Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  elsif v_agar ->> 'modell' is null and v_steg > 3 and v_utr is null then  -- 251
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger, också efter Zeus utredning med en annan leverantör (251). '
                 || 'Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model));
    else
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
    if v_utr is not null then
      -- 251: utredningsordern. Billigast per godkänt resultat bland modeller från leverantörer som inte misslyckades
      -- före den (den föregående orderns kedja, zeus_nasta_atgard_leverantorer) och inte har ett syskon som bygger; helst
      -- på minst den högsta nivån som misslyckades, annars på lägsta nivån eller högre. Ingen utforskning: utredningen
      -- är redan ett byte. Budget, tak och granskare prövas som för trappans val nedan.
      v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.foregaende), '{}');  -- felen före utredningsordern
      v_utr_niva := greatest(v_niva, coalesce(zeus_nasta_atgard_niva(o.foregaende), v_niva));
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
         and not f.provider = any(v_misslyckade)
         and (not f.provider = any(coalesce(v_upptagna, '{}'::text[])) or zeus_byggorder_vantetak(o.id)
              or not v_vanta_pa)  -- 251: väntan är av (bygge.vanta_pa): den upptagna väljs, som trappans val i 227
       order by (f.niva >= v_utr_niva) desc, per_godkand, p.prognos, f.provider, f.model
       limit 1;
      -- Granskningen av #587 (Qodo): finns en anropbar annan leverantör som bara är upptagen av ett syskon väntar
      -- utredningen som 227 (tills taket för väntan är nått, då väljs den ändå); gaffeln nyckel gäller bara när ingen
      -- annan leverantör kan anropas alls. Väntan sparar nivån för den andra leverantör som valet ovan skulle ta om den
      -- vore ledig (samma villkor och ordning), inte valets tomma nivå: annars letar molnets urval
      -- (zeus_byggorder_vantar) efter en ledig modell på nivån null och släpper inte ordern förrän taket för väntan.
      if k.model is null then
        select f.niva into v_vanta_niva
          from zeus_modell_formaga f
          cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
         where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
           and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                         and r.klass in ('koda-liten', 'koda-stor'))
           and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
           and not f.provider = any(v_misslyckade)
         order by (f.niva >= v_utr_niva) desc,
                  round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                  p.prognos, f.provider, f.model
         limit 1;
        if v_vanta_niva is not null then
          v_vanta := 'Utredningen (251): alla anropbara leverantörer utom ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-')
                     || ' har ett syskon som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || ').';
        end if;
      end if;
    else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
       order by per_godkand, (select count(*) from zeus_vaxel_log l where l.provider=f.provider and l.model=f.model and l.status='reserverad'),md5(o.id::text||f.provider||'/'||f.model)
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 279: exploration cannot override verified capability, expected cost or
    -- load. Untried models establish capability through the bounded existing
    -- probe path; they never replace an objectively better paid builder here.
    v_utf := false;
    end if;  -- retained251 investigation-versus-level branch
    end if;  -- retained owner-versus-automatic branch
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva,
              coalesce(v_vanta_niva, k.niva),  -- 251: utredningens väntan har ingen vald modell (k.niva är null)
              v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
    end if;
    if k.model is null then
      return zeus_byggorder_formaga_vanta_279(o.id,p_task,p_bedomning);
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider
         and zeus_granskare_valbar(o.granskare_leverantor,o.granskare_modell) then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass,k.provider,k.model) then
        return zeus_byggorder_formaga_vanta_279(o.id,p_task,p_bedomning);
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  -- 251: utredningsorderns val (loggad i zeus_sjalvandring när ordern lades).
  if v_utr is not null then
    v_val := v_val || jsonb_build_object('utredning', v_utr, 'misslyckade', to_jsonb(v_misslyckade));
  end if;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','forbedomning','order_id',o.id,'project_id',o.project_id,'klass',v_klass,
    'selected',v_val,'required_min_level',v_niva,'selected_level',k.niva,'task_tokens_in',v_tin,'task_tokens_out',v_tout,
    'budget_remaining_sek',v_kvar,'occupied_providers',to_jsonb(v_upptagna),'owner_constraint',v_agar,
    'previous_failed_models',(select coalesce(jsonb_agg(jsonb_build_object('provider',mf.leverantor,'model',mf.modell)),'[]'::jsonb)
      from zeus_byggorder_modellfel mf where mf.order_id=o.id),
    'assessments',(select jsonb_agg(to_jsonb(r)||jsonb_build_object('capability_level',mf.niva,
      'expected_task_cost_sek',cp.per_accepted,'task_cost_sek',cp.prognos,
      'eligible',r.eligible and mf.niva>=v_niva and (not r.provider=any(v_upptagna) or (r.provider=k.provider and r.model=k.model))
        and cp.prognos<=v_kvar and zeus_modell_inom_tak(r.provider,r.model,cp.prognos),
      'reason',case when r.provider=k.provider and r.model=k.model then 'selected_by_current_task_requirements'
        when not r.eligible then r.reason when mf.niva is null or mf.niva<v_niva then 'below_required_capability'
        when cp.prognos>v_kvar or not zeus_modell_inom_tak(r.provider,r.model,cp.prognos) then 'task_budget_or_model_cap'
        when r.provider=any(v_upptagna) then 'sibling_provider_occupied'
        when mf.niva<>k.niva then 'outside_selected_capability_level' else 'higher_expected_task_cost_or_load' end))
      from zeus_modell_ranking('projekt',v_klass,true) r
      left join zeus_modell_formaga mf on mf.vag='api' and mf.provider=r.provider and mf.model=r.model
      cross join lateral(select zeus_modell_prognos_tokens_sek(r.provider,r.model,v_tin,v_tout) as prognos,
        round(zeus_modell_prognos_tokens_sek(r.provider,r.model,v_tin,v_tout)/
          greatest(coalesce(zeus_modell_andel_godkanda(r.provider,r.model,'bygg'),1),0.2),2) as per_accepted) cp)));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(coalesce('Utredning (251, ' || v_utr || '): en annan leverantör än '
                                       || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-') || '. ', '')
                              || case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true,
                                     'tidigare', case when v_utr is not null then zeus_nasta_atgard_bevis(o.id) else v_tidigare end);  -- 251
end $function$;

alter function public."zeus_byggorder_forbedomning_spara"(p_task uuid, p_bedomning jsonb) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_byggorder_valj_auto(p_order uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o zeus_byggorder;
  bed jsonb;
  v_klass text;
  v_skal text;
  f jsonb;
  g jsonb := zeus_granskare_kandidater();
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_tal int;
  v_fel int;
  v_maxpris numeric := nullif(current_setting('zeus.modellval_maxpris', true), '')::numeric;
  v_kvar numeric;
  v_prognos jsonb;
  r jsonb;
  v_hoj text;  -- 229
  v_min_prognos numeric;  -- 229
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  bed := zeus_byggorder_bedom_klass(o.id);
  v_klass := bed ->> 'klass';
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  select count(*) into v_fel from zeus_byggorder_modellfel where order_id = o.id;
  -- Kandidaterna i klassen, utan modeller som redan misslyckats med ordern, efter budgetstopp inte dyrare
  -- (200), och bara de vars prognos ryms i orderns återstående budget och i modellens månadstak (201).
  -- Finns ingen kvar bland de små går Zeus upp till de stora.
  for i in 1..2 loop
    select coalesce(jsonb_agg(k order by n), '[]'::jsonb) into f
      from jsonb_array_elements(zeus_modell_forslag(v_klass) -> 'kandidater') with ordinality e(k, n)
     where not exists (select 1 from zeus_byggorder_modellfel m
                        where m.order_id = o.id and m.leverantor = k ->> 'leverantor' and m.modell = k ->> 'modell')
       and not exists(select 1 from zeus_byggorder busy left join zeus_moln_korningar km
         on km.byggorder_id=busy.id and km.status in ('begard','startad')
         where busy.project_id=o.project_id and busy.id<>o.id and busy.bygg_leverantor=k->>'leverantor'
           and (busy.status in ('byggs','granskas') or km.id is not null))
       and (v_maxpris is null or exists (select 1 from zeus_model_prices_idag p
                                          where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell'
                                            and p.sek_per_mtok_out <= v_maxpris))
       and zeus_modell_ryms(k ->> 'leverantor', k ->> 'modell', v_klass, v_kvar);
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar som ryms');
  end loop;
  if jsonb_array_length(f) = 0 then
    -- A stale assignment must not survive a failed re-selection and later be
    -- dispatched again merely because its metadata/key still looks callable.
    perform set_config('zeus.byggorder_fn','1',true);
    update zeus_byggorder set bygg_leverantor=null,bygg_modell=null,
      granskare_leverantor=null,granskare_modell=null,vald_at=null,
      valmotivering='Ingen verifierad behörig modell kvar för det aktuella försöket.',uppdaterad_at=clock_timestamp()
      where id=o.id and status='planerad';
    perform set_config('zeus.byggorder_fn','',true);
    -- Missing capability/availability is not a budget shortage. Preserve the
    -- order/checkpoint and explain why no paid assignment was made; never
    -- raise its budget or ask the owner to fund an unverified model.
    if not exists(select 1 from jsonb_array_elements(zeus_modell_forslag(v_klass)->'kandidater') k
      where not exists(select 1 from zeus_byggorder_modellfel failed where failed.order_id=o.id
        and failed.leverantor=k->>'leverantor' and failed.modell=k->>'modell')
      and not exists(select 1 from zeus_byggorder busy left join zeus_moln_korningar km
        on km.byggorder_id=busy.id and km.status in ('begard','startad')
        where busy.project_id=o.project_id and busy.id<>o.id and busy.bygg_leverantor=k->>'leverantor'
          and (busy.status in ('byggs','granskas') or km.id is not null))) then
      insert into agent_events(task_id,event_type,data) values(o.task_id,'modellval',jsonb_build_object(
        'version','objective-db-routing-1','source','byggorder','order_id',o.id,'project_id',o.project_id,
        'klass',v_klass,'selected',null,'candidates','[]'::jsonb,
        'excluded',zeus_modell_forslag(v_klass)->'uteslutna','reason','no_verified_capable_model'));
      return null;
    end if;
    v_prognos := zeus_byggorder_prognos(o.id);
    perform zeus_byggorder_modellval_saknas_logga(  -- 229: ingen ny likadan händelse sedan senaste försöket
      jsonb_build_object('order', o.id, 'prognos', v_prognos, 'orsak', case when v_fel > 0
        then 'ingen modell som inte redan misslyckats ryms i budgeten'
        else 'ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr) eller i sitt månadstak' end));
    -- 229: Zeus höjer budgeten själv så att den billigaste modellen som inte redan misslyckats och ryms i sitt
    -- månadstak får plats (bristen gånger 1,2), inom planens återstående byggbudget, månadstaken och 500 kr, och väljer
    -- igen. Höjningen loggas i zeus_sjalvandring och kan ångras; ingen fråga ställs. Ryms höjningen inte, eller ryms
    -- ingen modell ändå, frågar Zeus ägaren som förut. En höjning per order och val; inte i äldre självtester (201).
    if coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
       and coalesce(current_setting('zeus.budget_sjalv_order', true), '') <> o.id::text then
      select min((m ->> 'prognos_sek')::numeric) into v_min_prognos
        from jsonb_array_elements(v_prognos -> 'modeller') m
       where (m ->> 'prognos_sek') is not null
         and (m ->> 'tak_sek_manad' is null
              or coalesce((m ->> 'forbrukat_manad')::numeric, 0) + (m ->> 'prognos_sek')::numeric <= (m ->> 'tak_sek_manad')::numeric)
         and not exists (select 1 from zeus_byggorder_modellfel mf where mf.order_id = o.id
                          and mf.leverantor = m ->> 'leverantor' and mf.modell = m ->> 'modell');
      if v_min_prognos > v_kvar then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((v_min_prognos - v_kvar) * 1.2),
          'Modellvalet (229): ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr); billigaste prognos '
          || v_min_prognos || ' kr. Zeus höjer med bristen gånger 1,2.',
          'modellval', jsonb_build_object('prognos_sek', v_min_prognos, 'kvar_sek', v_kvar));
        if v_hoj is null then
          perform set_config('zeus.budget_sjalv_order', o.id::text, true);
          r := zeus_byggorder_valj_auto(o.id);
          perform set_config('zeus.budget_sjalv_order', '', true);
          return r;
        end if;
      end if;
    end if;
    -- 201: fråga ägaren, en gång per order och dag.
    if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'modellbudget' and a.status = 'vantar'
                     and a.forklaring like '%' || o.id || '%' and a.skapad_at > now() - interval '1 day') then
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
      values ('ovrigt',
              left('Budgeten räcker inte för Del ' || o.del_nr || ': ' || o.titel, 200),
              left('Order ' || o.id || '. Kvar av orderns budget: ' || v_kvar || ' kr av ' || o.budget_sek || ' kr.'
                   || chr(10) || 'Prognos per modell (' || (v_prognos ->> 'klass') || ', underlag: '
                   || (v_prognos -> 'underlag' ->> 'kalla') || '): '
                   || coalesce((select string_agg((m ->> 'leverantor') || '/' || (m ->> 'modell') || ' ≈ ' || (m ->> 'prognos_sek') || ' kr'
                                                  || case when m ->> 'tak_sek_manad' is not null
                                                          then ' (tak ' || (m ->> 'tak_sek_manad') || ' kr/mån, förbrukat ' || (m ->> 'forbrukat_manad') || ' kr)'
                                                          else '' end, '; ')
                                 from jsonb_array_elements(v_prognos -> 'modeller') m), 'ingen modell kan anropas'), 4000),
              'Claude höjer orderns budget så att den billigaste lämpliga modellen ryms och kör ordern igen.',
              'Ordern väntar; inget körs och inget kostar.',
              'modellbudget', o.project_id, 'hog',
              greatest(0, coalesce((select min((m ->> 'prognos_sek')::numeric) from jsonb_array_elements(v_prognos -> 'modeller') m), 0) - v_kvar));
    end if;
    return null;
  end if;
  b := f -> 0;
  v_skal := 'förmåga och godkänd kvalitet; förväntad kostnad per godkänt resultat '
    || coalesce(b->>'expected_cost_sek','okänd') || ' kr, belastning ' || coalesce(b->>'active','okänd')
    || '; listordning och leverantör är inte poäng';
  insert into agent_events(task_id,event_type,data) values(o.task_id,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','byggorder','order_id',o.id,'project_id',o.project_id,
    'klass',v_klass,'selected',b,'candidates',f,'excluded',zeus_modell_forslag(v_klass)->'uteslutna',
    'budget_excluded',coalesce((select jsonb_agg(k||jsonb_build_object('reason','budget_or_price_ceiling'))
      from jsonb_array_elements(zeus_modell_forslag(v_klass)->'kandidater') k
      where not zeus_modell_ryms(k->>'leverantor',k->>'modell',v_klass,v_kvar)
         or v_maxpris is not null and exists(select 1 from zeus_model_prices_idag mp where mp.provider=k->>'leverantor'
           and mp.model=k->>'modell' and mp.sek_per_mtok_out>v_maxpris)),'[]'::jsonb),
    'failed_models',coalesce((select jsonb_agg(jsonb_build_object('provider',m.leverantor,'model',m.modell,'reason','previous_attempt_failed'))
      from zeus_byggorder_modellfel m where m.order_id=o.id),'[]'::jsonb)));
  v_skal := v_skal || '; prognos ' || zeus_modell_prognos_sek(b ->> 'leverantor', b ->> 'modell', v_klass)
            || ' kr av ' || v_kvar || ' kr kvar';
  if v_fel > 0 then
    v_skal := v_skal || '; ' || v_fel || ' försök med andra modeller har misslyckats och de väljs inte igen';
  end if;
  if v_maxpris is not null then
    v_skal := v_skal || '; efter budgetstoppet bara modeller som inte är dyrare (högst ' || v_maxpris || ' kr per miljon utdatatoken)';
  end if;
  select k into gr from jsonb_array_elements(g) with ordinality e(k, n)
   where not v_annan or k ->> 'leverantor' <> b ->> 'leverantor' order by n limit 1;
  -- 276: separat granskare är en frivillig preferens. Saknad kandidat lämnas NULL/NULL.
  perform set_config('zeus.modellval_auto', '1', true);
  r := zeus_byggorder_valj_modell(o.id, v_klass, b ->> 'leverantor', b ->> 'modell',
                                  gr ->> 'leverantor', gr ->> 'modell',
                                  left('Zeus automatiska val (190): ' || (bed ->> 'skal') || '; ' || v_skal || case when gr is null
                                         then '. Ingen AI-granskare vald; riskbaserad verifiering krävs före leverans.'
                                         else '. Frivillig AI-granskare '||(gr->>'leverantor')||'/'||(gr->>'modell')||' ur '||(gr->>'kalla')||'.' end, 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $function$;

alter function public."zeus_byggorder_valj_auto"(p_order uuid) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_byggorder_vantar(p_order uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb := zeus_byggorder_vantan(p_order);
  u text[];
  w jsonb;  -- 229
begin
  if zeus_byggorder_kallhinder(p_order) is not null then  -- 250
    return true;
  end if;
  -- Väntan är av (bygge.vanta_pa), ägarens modellval gäller före Zeus eget (210), eller taket är nått: ingen väntan.
  if not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
    return false;
  end if;
  if zeus_byggorder_agarval(p_order) ->> 'modell' is not null then
    return false;
  end if;
  if v is null or zeus_byggorder_vantetak(p_order) then
    return false;
  end if;
  if now() < (v ->> 'senaste_at')::timestamptz + zeus_byggorder_vantetid((v ->> 'antal')::int) then
    return true;
  end if;
  u := zeus_byggorder_upptagna(p_order);
  -- 251: en utredningsorder väntar på en annan leverantör än de som misslyckades före den (förbedömningens val). De
  -- räknas här som upptagna; annars släpper urvalet ordern så snart den misslyckade leverantören är ledig på nivån,
  -- förbedömningen väntar igen och väntorna räknas av mot taket utan att någon annan leverantör har blivit ledig.
  if zeus_nasta_atgard_ar_utredning(p_order) then
    u := u || coalesce(zeus_nasta_atgard_leverantorer((select b.foregaende from zeus_byggorder b where b.id = p_order)), '{}'::text[]);
  end if;
  -- 229: en ledig modell finns men ryms inte i budgeten. Kan Zeus höja inom ramarna (planens återstod, månadstaken,
  -- 500 kr och taket en gång per dygn) väntar ordern inte: förbedömningen höjer och bygger med den modellen.
  w := zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u, null);
  if w is not null and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and zeus_modell_inom_tak(w ->> 'provider', w ->> 'model', (w ->> 'prognos')::numeric)
     and zeus_byggorder_budget_sjalv_tak(p_order, false, 'forbedomning_vantan') is null
     and zeus_byggorder_budget_hinder(p_order, (select o.budget_sek from zeus_byggorder o where o.id = p_order)
           + ceil(greatest((w ->> 'prognos')::numeric - zeus_byggorder_kvar_sek(p_order), 0) * 1.2)) is null then
    return false;
  end if;
  -- 229: orderns eget val prövas mot budgeten som de lediga modellerna (227:s granskning, P3); annars startar urvalet
  -- en körning för ett eget val som ligger över budget.
  return zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                   zeus_byggorder_kvar_sek(p_order)) is null
     and zeus_byggorder_egen_modell(p_order, (v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                    zeus_byggorder_kvar_sek(p_order)) is null;
end $function$;

alter function public."zeus_byggorder_vantar"(p_order uuid) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_fore261_selftest_nasta_atgard_251()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ru uuid; tku uuid; r1 uuid; r2 uuid; r3 uuid; pl uuid;
  la text; ma1 text; na1 int; ma2 text; na2 int; xr record; ob zeus_byggorder;
  msg text; msg2 text; n int; n2 int; v_fall_txt text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 251: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  gammal timestamptz := zeus_korningstak_245_fran() - interval '4 hours';
  samma text := 'Samma fel (kostnadstak) två gånger i rad på olika nivåer; Zeus slutar försöka.';
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 251 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Nästa åtgärd självtest 251', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/251')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 251: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 30, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    -- Byggarna ur de anropbara modellerna: en leverantör med två nivåer (la) och resten.
    select f.provider into la
      from zeus_modell_formaga f
     where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     group by f.provider having count(distinct f.niva) >= 2 order by f.provider limit 1;
    select f.model, f.niva into ma1, na1 from zeus_modell_formaga f
     where f.provider = la and f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     order by f.niva, f.model limit 1;
    select f.model, f.niva into ma2, na2 from zeus_modell_formaga f
     where f.provider = la and f.vag = 'api' and f.niva > na1 and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     order by f.niva desc, f.model limit 1;
    if la is null or ma2 is null or not exists (
         select 1 from zeus_modell_formaga f where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
            and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))) then
      raise exception 'selftest 251: saknar två anropbara leverantörer för bygg (en med två nivåer)';
    end if;

    -- 1. Inaktuella bevis: två stopp vid kostnadstaket före 245 på olika nivåer och förbedömningens eget stopp gav förut
    --    "Samma fel (kostnadstak)"; nu byggs ordern som vanligt, utan utredning. Trappan räknar dem inte heller.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 0.03, 1, 'stoppad', 'forbedomning', gammal - interval '1 hour'),
             (p, o, tk, 'bygg', na1, la, ma1, 0.4, 3, 'fel', 'kostnadstak', gammal),
             (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '1 hour');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if not coalesce((v ->> 'bygg')::boolean, false) or v ? 'utredning' then
        msg := 'ordern byggdes inte som vanligt: ' || v::text;
      elsif exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'en utredning loggades';
      elsif zeus_nasta_atgard_samma_fel(o) is not null or not zeus_forsok_gammalt_bevis('kostnadstak', gammal)
            or zeus_forsok_gammalt_bevis('kostnadstak', zeus_korningstak_245_fran()) or zeus_forsok_gammalt_bevis('ci_rod', gammal)
            or not zeus_forsok_gammalt_bevis('forbedomning', now()) then
        msg := 'zeus_forsok_gammalt_bevis eller regeln räknar fel';
      else
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '2 hours');
        if zeus_byggorder_trappsteg(o, 1) <> na2 + 1 or zeus_byggorder_trappsteg_aktuell(o, 1) <> 1 then
          msg := 'trappan: 203 ger ' || zeus_byggorder_trappsteg(o, 1) || ', 251 ger ' || zeus_byggorder_trappsteg_aktuell(o, 1);
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'inaktuella bevis: stopp vid kostnadstaket före 245 och förbedömningens egna stopp räknas inte som samma fel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2–4. Samma fel två gånger (röda prov på två nivåer): en utredningsorder med eget uppdrag, ingen fråga; den väljer
    --      en annan leverantör med eget tak; misslyckas den med samma fel frågas ägaren och ingen ny utredning läggs.
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      -- Ett uppdrag som inte körs (här väntande) ersätts inte: ingen utredningsorder (granskningen av #587).
      -- Förbedömningen stoppar då som före 251 (återrullas här).
      msg2 := null;
      begin
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if v ? 'utredningsorder' or coalesce((v ->> 'bygg')::boolean, true)
           or coalesce(v ->> 'orsak', '') not like 'Samma fel (ci_rod) två gånger i rad på olika nivåer; Zeus slutar försöka.%' then
          msg2 := 'ett uppdrag som inte körs ersattes: ' || v::text;
        elsif (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1 then
          msg2 := 'en utredningsorder lades för ett uppdrag som inte körs';
        end if;
        raise exception 'zeus_selftest_251_inre2';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre2' then msg2 := coalesce(msg2, 'uppdraget som inte körs: ' || sqlerrm); end if;
      end;
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      -- Inga småtak (252): ett avslutat uppdrag har förbrukat allt utom 20 kr av projektets byggbudget, och
      -- utredningsordern (30 kr) läggs ändå utan budgetfråga.
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, cost_sek)
      values ('Selftest 251: förbrukad budget', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, p, 'bygg',
              'completed', greatest(coalesce(zeus_projekt_bygg_budget(p), 0) - 20, 0));
      perform set_config('zeus.projekt_fn', '', true);
      msg := null;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      ru := (v ->> 'utredningsorder')::uuid;
      select * into ob from zeus_byggorder where id = ru;
      if coalesce((v ->> 'bygg')::boolean, true) or not coalesce((v ->> 'vanta')::boolean, false) or ru is null then
        msg := 'ingen utredningsorder: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'underkand' or ob.status <> 'planerad' or ob.foregaende <> o
            or ob.forsok <> (select forsok from zeus_byggorder where id = o) + 1 or ob.budget_sek <> 30 then
        msg := 'ordrarna står fel: ' || (select status from zeus_byggorder where id = o) || ', ' || ob.status || ', ' || ob.forsok;
      elsif (select status from agent_tasks where id = tk) <> 'cancelled' then
        msg := 'det misslyckade uppdraget avslutades inte: ' || (select status from agent_tasks where id = tk);
      elsif exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar'
                      and (a.forklaring like '%' || o || '%' or a.forklaring like '%' || ru || '%')) then
        msg := 'ägaren frågades: ' || (select string_agg(a.rubrik, '; ') from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar');
      elsif (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'utredning:' || ru
               and s.bevis ->> 'typ' = 'samma_fel' and s.bevis ->> 'klass' = 'A') <> 1
            or zeus_nasta_atgard_antal(o) <> 1 or zeus_nasta_atgard_tillaten(ru)
            or not exists (select 1 from agent_events e where e.event_type = 'nasta_atgard_utredning' and e.data ->> 'order' = ru::text) then
        msg := 'utredningen loggades inte exakt en gång i zeus_sjalvandring';
      elsif ob.mal not like '%Utredningsorder (251): Samma fel (ci_rod)%' or ob.mal not like '%UTREDNING (251)%' then
        msg := 'utredningsorderns mål saknar underlaget: ' || right(ob.mal, 300);
      end if;
      msg := coalesce(msg2, msg);
      test := 'samma fel två gånger: en utredningsorder med eget uppdrag, ingen fråga och ingen eskalering';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      tku := zeus_byggorder_uppdrag(ru);
      v := zeus_byggorder_forbedomning_spara(tku, bed);
      if not coalesce((v ->> 'bygg')::boolean, false) then
        msg := 'utredningsordern byggdes inte: ' || v::text;
      elsif v ->> 'leverantor' = la or v ->> 'utredning' is distinct from 'order' then
        msg := 'utredningen valde samma leverantör eller ingen utredning: ' || (v ->> 'leverantor') || ', ' || coalesce(v ->> 'utredning', '-');
      elsif (v #>> '{tak,sek}')::numeric > (v ->> 'kvar_sek')::numeric or (v #>> '{tak,min}') is null or (v #>> '{tak,steg}') is null
            or v ? 'utredning_tak_sek' then
        msg := 'utredningen har inte 245:s tak per körning (tid, steg, orderns budget) eller ett eget kostnadstak: ' || (v ->> 'tak');
      elsif v ->> 'tidigare' not like 'UTREDNING (251)%' or v ->> 'tidigare' not like '%ci_rod%' or length(v ->> 'tidigare') > 1500 then
        msg := 'byggaren fick inte felen som underlag';
      elsif zeus_nasta_atgard_antal(ru) <> 1 then
        msg := 'utredningen räknades två gånger';
      elsif not coalesce(v -> 'misslyckade' ? la, false) then
        msg := 'utredningen visste inte vilken leverantör som misslyckades: ' || coalesce(v ->> 'misslyckade', '-');
      end if;
      test := 'utredningsordern: en annan leverantör än den som misslyckades, 245:s tak per körning och felen som underlag';
      ok := msg is null; detalj := coalesce(msg, (v ->> 'leverantor') || ', ' || (v #>> '{tak,sek}') || ' kr'); return next;

      msg := null;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning)
      values (p, ru, tku, 'bygg', 1, v ->> 'leverantor', v ->> 'modell', 5, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure'),
             (p, ru, tku, 'bygg', 2, v ->> 'leverantor', v ->> 'modell', 5, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure');
      v := zeus_byggorder_forbedomning_spara(tku, bed);
      perform zeus_byggorder_forbedomning_spara(tku, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or coalesce((v ->> 'vanta')::boolean, false) then
        msg := 'utredningen fortsatte: ' || v::text;
      elsif v ->> 'orsak' not like 'Samma fel (ci_rod)%också efter Zeus utredning%Gaffel: riktning.' then
        msg := 'frågan säger inte gaffeln: ' || (v ->> 'orsak');
      elsif (select count(*) from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning'
               and a.forklaring like '%' || ru || '%') <> 1 then
        msg := 'ägaren frågades inte exakt en gång';
      elsif (select count(*) from zeus_byggorder b where b.plan_id = pl and b.del_nr = 1) <> 2 or zeus_nasta_atgard_antal(o) <> 1 then
        msg := 'en ny utredning lades';
      end if;
      test := 'utredningen misslyckas med samma fel: ägaren frågas (gaffeln riktning), ingen ny utredning';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then
        test := 'samma fel, utredningsordern och frågan kördes klart'; ok := false; detalj := sqlerrm; return next;
      end if;
    end;

    -- 5. Miljöfel två gånger: ingen utredning (249/250 tar dem); stoppet som förut.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 1, 5, 'fel', 'miljo', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 1, 5, 'fel', 'miljo', now() - interval '9 minutes');
      -- Uppdraget körs: annars stoppar förbedömningen redan för att uppdraget inte körs (provet måste se undantaget).
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' <> 'Samma fel (miljo) två gånger i rad på olika nivåer; Zeus slutar försöka.'
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'ett miljöfel utreddes: ' || v::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'miljöfel två gånger utreds inte (249 och 250 tar miljö och åtkomst)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Alla anropbara leverantörer har misslyckats: ingen utredningsorder, gaffeln nyckel.
    msg := null;
    begin
      for xr in select distinct on (f.provider) f.provider, f.model, f.niva from zeus_modell_formaga f
                where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
                  and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
                order by f.provider, f.niva loop
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, o, tk, 'bygg', xr.niva, xr.provider, xr.model, 3, 5, 'underkand', 'ci_rod', now() - interval '20 minutes');
      end loop;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '9 minutes');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or v ->> 'orsak' not like '%Gaffel: nyckel.'
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'utan annan leverantör: ' || v::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'ingen annan leverantör kan anropas: ingen utredningsorder, ägaren frågas med gaffeln nyckel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Gränsen är antalet: bygge.utredning_max 0 ger 203:s stopp, inställningen kan inte vara mer än 1, inget eget
    --    kostnadstak finns, och när plandelen redan har en utredning nekas en andra (ägaren frågas, ingen ny order).
    msg := null;
    begin
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '9 minutes');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' <> 'Samma fel (ci_rod) två gånger i rad på olika nivåer; Zeus slutar försöka.' then
        msg := 'utredningen var inte av: ' || v::text;
      elsif (select max from zeus_installningar where nyckel = 'bygge.utredning_max') <> 1
            or exists (select 1 from zeus_installningar where nyckel = 'bygge.utredning_tak_sek') then
        msg := 'inställningen kan bli mer än 1, eller ett eget kostnadstak finns';
      else
        update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
        perform zeus_nasta_atgard_logga(o, tk, 'order', 'prov', 'Selftest 251: plandelen har redan en utredning.', '{}'::jsonb);
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or v ->> 'orsak' not like '%också efter Zeus utredning%Gaffel: riktning.'
           or zeus_nasta_atgard_tillaten(o) or zeus_nasta_atgard_antal(o) <> 1
           or (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1 then
          msg := 'en andra utredning för plandelen nekades inte: ' || v::text;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'gränsen är antalet: exakt en utredning per plandel (bygge.utredning_max högst 1, 0 stänger av), inget eget kostnadstak';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8–10. Granskningen: röda prov ger CI-bevisen i rättningen; när rättningarna är slut en utredningsorder; en
    --       underkänd utredningsorder ger frågan; ett annat underkännande efter sista rättningen frågar som förut.
    begin
      msg := null;
      if zeus_nasta_atgard_ci_roda(ci) is distinct from array['test']
         or zeus_nasta_atgard_ci_roda('CI är röd: forhandsvisning: failure') is not null
         or zeus_nasta_atgard_ci_roda('CI är röd: test: failure; forhandsvisning: failure') is distinct from array['test']
         or zeus_nasta_atgard_ci_roda('CI är röd: bygg: startup_failure; lint: success') is not null
         or zeus_nasta_atgard_ci_roda('Kriterium 2 saknar prov.') is not null
         or zeus_nasta_atgard_ci_roda('CI är röd: CI blev inte klar på 20 minuter') is not null then
        msg := 'zeus_nasta_atgard_ci_roda läser CI-raden fel: ' || coalesce(zeus_nasta_atgard_ci_roda(ci)::text, 'null');
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      -- Ett mål med största tillåtna längd: CI-bevisen ska ändå finnas i rättningen (granskningen av #587).
      update zeus_byggorder set status = 'granskas', mal = rpad(mal || ' ', 4000, 'x') where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(o, false, ci);
      r1 := (r ->> 'rattning')::uuid;
      if msg is null and (r1 is null or position('CI-bevis (251): projektets egna tester föll i test. ' in (select mal from zeus_byggorder where id = r1)) = 0
                          or (select mal from zeus_byggorder where id = r1) like '%föll i test, %') then
        msg := 'rättningen saknar CI-bevisen: ' || coalesce((select mal from zeus_byggorder where id = r1), r::text);
      end if;
      test := 'röda prov i projektets CI: rättningen får CI-bevisen (jobben och uppmaningen att köra proven)';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = r1;
      perform set_config('zeus.byggorder_fn', '', true);
      r2 := (zeus_byggorder_granskad(r1, false, ci) ->> 'rattning')::uuid;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = r2;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(r2, false, ci);
      r3 := (r ->> 'rattning')::uuid;
      if r3 is null or not coalesce((r ->> 'utredning')::boolean, false) then
        msg := 'ingen utredningsorder när rättningarna var slut: ' || r::text;
      elsif (select forsok from zeus_byggorder where id = r3) <> 3 or (select status from zeus_byggorder where id = r2) <> 'underkand'
            or (select mal from zeus_byggorder where id = r3) not like '%CI-bevis (251)%' then
        msg := 'utredningsordern står fel';
      elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                      and a.forklaring like 'Del 1 underkändes%' and a.skapad_at >= now()) then
        msg := 'ägaren frågades när rättningarna var slut';
      elsif (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'utredning:' || r3 and s.bevis ->> 'typ' = 'order') <> 1 then
        msg := 'utredningsordern loggades inte';
      else
        tku := zeus_byggorder_uppdrag(r3);
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, r2, null, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '5 minutes');
        v := zeus_byggorder_forbedomning_spara(tku, bed);
        if not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'leverantor' = la or v ->> 'utredning' is distinct from 'order' then
          msg := 'utredningsordern efter rättningarna valde inte en annan leverantör: ' || v::text;
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas' where id = r3;
          perform set_config('zeus.byggorder_fn', '', true);
          r := zeus_byggorder_granskad(r3, false, ci);
          if r ->> 'status' <> 'stoppad' or r ? 'rattning'
             or (select count(*) from zeus_byggorder b where b.plan_id = pl and b.del_nr = 1) <> 4
             or not exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                              and a.forklaring like 'Del 1 underkändes 4 gånger%') then
            msg := 'en underkänd utredningsorder gav inte frågan: ' || r::text;
          end if;
        end if;
      end if;
      test := 'rättningarna slut med röda prov: en utredningsorder; underkänns den frågas ägaren och ingen ny order läggs';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.projekt_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then
        test := 'granskningen kördes klart'; ok := false; detalj := sqlerrm; return next;
      end if;
    end;

    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas', forsok = 2 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(o, false, 'Kriterium 2 saknar prov som visar ändringen.');
      if r ->> 'status' <> 'stoppad' or (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'ett annat underkännande gav en utredning: ' || r::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'ett annat underkännande efter sista rättningen frågar som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11–12. Bakåt: ett dött stopp på inaktuella bevis (som a69c8518) öppnas igen en gång; under nödstoppet och när
    --        projektet pausar görs inget.
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 0.4, 3, 'fel', 'kostnadstak', gammal),
             (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '1 hour');
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val, skapad_at)
      values (o, tk, 'kod', 'medel', zeus_byggorder_risk(o), 1, 2, 20000, 2000, 6, 'lag', false, '[]'::jsonb,
              'Selftest 251: stoppet före 245.', '{}'::jsonb, false, jsonb_build_object('orsak', samma), now() - interval '1 hour');
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na2, la, ma2, 0.03, 1, 'stoppad', 'forbedomning', now() - interval '59 minutes');
      perform zeus_byggorder_paus((select b from zeus_byggorder b where b.id = o), tk, 'forbedomning', 'pausad', samma,
                                  'Låt Claude utreda felet och föreslå en ändrad order.',
                                  jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen'), 0);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), completed_at = now(),
                             error = 'Bygget stoppades: Förbedömningen stoppade bygget: ' || samma where id = tk;
      msg := null;
      foreach v_fall_txt in array array['nodstopp', 'paus'] loop
        begin
          if v_fall_txt = 'nodstopp' then
            update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
          else
            perform set_config('zeus.paus_fn', '1', true);
            insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Bygge', now())
            on conflict (project_id) do update set lage = 'pausar';
            perform set_config('zeus.paus_fn', '', true);
          end if;
          perform zeus_nasta_atgard_backfill_251();
          if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
             or not exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning') then
            msg := coalesce(msg || '; ', '') || v_fall_txt || ': ordern öppnades ändå';
          end if;
          raise exception 'zeus_selftest_251_inre';
        exception when others then
          perform set_config('zeus.paus_fn', '', true);
          if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || v_fall_txt || ': ' || sqlerrm; end if;
        end;
      end loop;

      -- Ett nej på en fråga som är äldre än det senaste stoppet blockerar också (granskningen av #587, P1): 203 ställer
      -- ingen ny fråga medan en väntar, så ett senare stopp ligger efter frågan (provet rullas tillbaka).
      begin
        update zeus_agarbeslut set skapad_at = now() - interval '2 hours'
         where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        if (select max(f.skapad_at) from zeus_byggorder_forbedomning f where f.order_id = o)
           <= (select max(a.skapad_at) from zeus_agarbeslut a where a.project_id = p and a.fragat_av = 'forbedomning') then
          msg := coalesce(msg || '; ', '') || 'uppställningen: frågan är inte äldre än stoppet';
        end if;
        perform zeus_nasta_atgard_backfill_251();
        if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
          msg := coalesce(msg || '; ', '') || 'nej på en äldre fråga: ordern öppnades ändå';
        end if;
        raise exception 'zeus_selftest_251_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || 'nej på en äldre fråga: ' || sqlerrm; end if;
      end;

      -- Ett nej på stoppet blockerar (provet rullas tillbaka); därefter blir frågan misslyckad som d464110b, som inte blockerar.
      begin
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        perform zeus_nasta_atgard_backfill_251();
        if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
          msg := coalesce(msg || '; ', '') || 'nej: ordern öppnades ändå';
        end if;
        raise exception 'zeus_selftest_251_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || 'nej: ' || sqlerrm; end if;
      end;
      test := 'bakåt stänger i osäkra fall: under nödstoppet, när projektet pausar och efter ägarens nej (också på en fråga äldre än stoppet) öppnas inget';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      update zeus_agarbeslut set status = 'misslyckad', besvarad_at = now(), verkstalld_at = now(),
             resultat = 'Selftest 251: Claude utredde; bevisen var inaktuella.'
       where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
      r := zeus_nasta_atgard_backfill_251();
      n := (select count(*) from agent_events e where e.event_type = 'nasta_atgard_backfill_251');
      n2 := (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'aterupptagen:' || o);
      perform zeus_nasta_atgard_backfill_251();
      if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
        msg := 'ordern öppnades inte: ' || r::text;
      elsif not exists (select 1 from jsonb_array_elements(r -> 'startade') s where s ->> 'order' = o::text and s ->> 'skal' = 'inaktuellt_bevis') then
        msg := 'backfillen gav fel skäl: ' || r::text;
      elsif exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning')
            or not exists (select 1 from jsonb_array_elements(r -> 'startade') s where s ->> 'order' = o::text) then
        msg := 'förbedömningens fråga står kvar, eller den misslyckade frågan blockerade';
      elsif not exists (select 1 from jsonb_array_elements(zeus_nasta_atgard_backfill_251() -> 'ej') s
                          where s ->> 'order' = o::text and s ->> 'hinder' = 'ordern har redan öppnats igen av 251') then
        msg := 'en tredje körning såg inte att ordern redan öppnats igen';
      elsif n2 <> 1 or (select count(*) from agent_events e where e.event_type = 'nasta_atgard_backfill_251') <> n
            or (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'aterupptagen:' || o) <> 1
            or not exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk and e.data ->> 'via' = 'nasta_atgard_251') then
        msg := 'backfillen var inte idempotent eller loggade inte';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if not coalesce((v ->> 'bygg')::boolean, false) then
          msg := 'den öppnade ordern stoppades igen: ' || v::text;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.paus_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'bakåt: ett dött stopp på inaktuella bevis öppnas igen en gång trots en misslyckad fråga, en andra körning gör inget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Utredningen väntar på en upptagen annan leverantör (granskningen av #587, Qodo): väntans rad sparar en nivå,
    --     inte valets tomma nivå, och molnets urval släpper ordern när en annan leverantör blir ledig, inte när bara den
    --     som misslyckades är ledig. Med väntan av (bygge.vanta_pa) väljs den upptagna direkt, som trappans val i 227.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      ru := (v ->> 'utredningsorder')::uuid;
      if ru is null then
        msg := 'ingen utredningsorder: ' || v::text;
      else
        tku := zeus_byggorder_uppdrag(ru);
        -- Varje annan anropbar leverantör får ett syskon som bygger.
        perform set_config('zeus.byggorder_fn', '1', true);
        n2 := 100;
        for xr in select distinct f.provider from zeus_modell_formaga f
                   where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
                     and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor')) loop
          n2 := n2 + 1;
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
          select b.plan_id, b.project_id, b.del_nr, n2, b.titel, 'Selftest 251: syskon hos ' || xr.provider, b.klart_nar,
                 array['syskon/' || xr.provider], 1
            from zeus_byggorder b where b.id = o
          returning id into r1;
          perform set_config('zeus.byggorder_fn', '1', true);  -- triggern vid ny order nollställer den
          update zeus_byggorder set status = 'byggs', bygg_leverantor = xr.provider where id = r1;
          perform set_config('zeus.byggorder_fn', '1', true);
        end loop;
        perform set_config('zeus.byggorder_fn', '', true);
        -- Väntan av: den upptagna andra leverantören väljs direkt (återrullas).
        begin
          update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
          v := zeus_byggorder_forbedomning_spara(tku, bed);
          if not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'leverantor' = la then
            msg := 'med väntan av valdes inte en upptagen annan leverantör: ' || v::text;
          end if;
          raise exception 'zeus_selftest_251_inre2';
        exception when others then
          if sqlerrm <> 'zeus_selftest_251_inre2' then msg := coalesce(msg, 'väntan av: ' || sqlerrm); end if;
        end;
        if msg is null then
          -- Väntan på: utredningen väntar.
          update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
          v := zeus_byggorder_forbedomning_spara(tku, bed);
          n := (zeus_byggorder_vantan(ru) ->> 'niva')::int;
          if coalesce((v ->> 'bygg')::boolean, true) or not coalesce((v ->> 'vanta')::boolean, false) or v ? 'utredningsorder' then
            msg := 'utredningen väntade inte på den upptagna leverantören: ' || v::text;
          elsif n is null then
            msg := 'väntans rad saknar nivå';
          elsif not exists (select 1 from zeus_modell_formaga f where f.provider = la and f.niva = n and f.vag = 'api') then
            msg := 'uppställningen: ' || la || ' saknar en modell på väntans nivå ' || n;
          else
            -- Väntetiden har gått. Bara den misslyckade leverantören är ledig: ordern väntar kvar.
            update zeus_byggorder_forbedomning set skapad_at = now() - interval '1 hour' where order_id = ru and val ->> 'vanta' = 'true';
            if not zeus_byggorder_vantar(ru) then
              msg := 'urvalet släppte utredningen när bara ' || la || ' (som misslyckades) var ledig på nivå ' || n;
            else
              -- Syskonen är klara: en annan leverantör är ledig och urvalet släpper ordern.
              perform set_config('zeus.byggorder_fn', '1', true);
              update zeus_byggorder set status = 'underkand' where project_id = p and mal like 'Selftest 251: syskon hos %';
              perform set_config('zeus.byggorder_fn', '', true);
              if zeus_byggorder_vantar(ru) then
                msg := 'urvalet släppte inte utredningen när en annan leverantör blev ledig (nivå ' || n || ')';
              end if;
            end if;
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'utredningen väntar på en upptagen annan leverantör: väntan sparar en nivå och släpps när en annan blir ledig';
    ok := msg is null; detalj := coalesce(msg, 'ok, nivå ' || n); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 14. Rättigheter: inget nytt för API-rollerna; molnbygget når förbedömningen och granskningen som förut.
  test := 'rättigheter: API-rollerna når inte utredningen, bevisen eller backfillen';
  ok := not has_function_privilege('service_role', 'zeus_nasta_atgard_utredningsorder(uuid,uuid,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_atgard_logga(uuid,uuid,text,text,text,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nasta_atgard_backfill_251()', 'execute')
    and not has_function_privilege('anon', 'zeus_nasta_atgard_bevis(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_atgard_tillaten(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_gammalt_bevis(text,timestamptz)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute');
  detalj := null; return next;
end $function$;

alter function public."zeus_fore261_selftest_nasta_atgard_251"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_moln_bygge_start(p_korning uuid, p_github_run_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k zeus_moln_korningar;
  o zeus_byggorder;
  i zeus_projekt_infra;
  v_task uuid;
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar ett projektbygge';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning;
  if k.id is null or k.byggorder_id is null then
    raise exception 'zeus_spärr: körningen är inget projektbygge';
  end if;
  select * into o from zeus_byggorder where id = k.byggorder_id for update;
  -- Ordern har stoppats eller ersatts sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and (o.status <> 'planerad' or o.task_id is distinct from k.task_id) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:order_' || o.status
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'order_' || o.status));
    return null;
  end if;
  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
  -- använda avbryts körningen innan något byggs; molnet bygger aldrig med en modell som urvalet inte godkänt.
  if k.status = 'begard' and o.status = 'planerad' and zeus_byggorder_byggare(o.id) is null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:byggare'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'byggare'));
    return null;
  end if;
  -- 226: 211:s leverantörsspärr prövas igen vid starten, eftersom ägaren kan ha bytt val sedan urvalet. Har ett
  -- syskon som bygger, granskas eller körs samma leverantör (bygg_leverantor eller ägarval) avbryts körningen.
  if k.status = 'begard' and o.status = 'planerad' and exists (
       select 1 from zeus_byggorder a
         left join zeus_moln_korningar ak on ak.byggorder_id = a.id and ak.status in ('begard', 'startad') and ak.id <> k.id
         left join lateral (select g ->> 'leverantor' as leverantor
                              from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
        where a.project_id = o.project_id and a.id <> o.id
          and (a.status in ('byggs', 'granskas') or ak.id is not null)
          and zeus_byggorder_byggare(o.id) ->> 'leverantor' in (a.bygg_leverantor, ga.leverantor)) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:leverantor'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'leverantor'));
    return null;
  end if;
  -- 240: ett importerat repo prövas igen vid starten (importen verifierad, Proceed, delen spårar till gapet). Har något
  -- ändrats sedan urvalet avbryts körningen innan något byggs.
  if k.status = 'begard' and o.status = 'planerad'
     and exists (select 1 from zeus_projekt_infra x where x.project_id = o.project_id and x.importerad)
     and zeus_import_bygg_hinder(o.id) is not null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:import'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'import',
                                                                     'hinder', zeus_import_bygg_hinder(o.id)));
    return null;
  end if;
  v_task := zeus_moln_start(p_korning, p_github_run_id);
  if v_task is null then
    return null;
  end if;
  if o.status = 'planerad' then
    perform zeus_byggorder_starta(o.id, v_task);  -- 226: skriver in ägarens val som byggare och granskare
    update agent_tasks set status = 'running', claimed_by = v_moln, claimed_at = now(), started_at = now()
     where id = v_task and status = 'pending';
    if not found then
      raise exception 'zeus_spärr: orderns uppdrag väntar inte';
    end if;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v_task, v_moln, 'byggorder_startad', jsonb_build_object('order', o.id, 'korning_id', k.id));
    select * into o from zeus_byggorder where id = o.id;
  elsif o.status <> 'byggs' or o.task_id is distinct from v_task then
    raise exception 'zeus_spärr: ordern är %', o.status;
  end if;
  select * into i from zeus_projekt_infra where project_id = o.project_id;
  return jsonb_build_object(
    'korning_id', k.id, 'task_id', v_task, 'order_id', o.id, 'project_id', o.project_id,
    'slug', i.slug, 'repo', i.repo, 'del_nr', o.del_nr, 'forsok', o.forsok, 'titel', o.titel,
    'mal', zeus_byggorder_mal(o.id), 'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', to_jsonb(o.sokvagar),
    'budget_sek', o.budget_sek, 'klass', o.klass,
    'bygg', jsonb_build_object('leverantor', o.bygg_leverantor, 'modell', o.bygg_modell),
    'granskare', jsonb_build_object(
      'leverantor',case when zeus_granskare_valbar(o.granskare_leverantor,o.granskare_modell) then o.granskare_leverantor end,
      'modell',case when zeus_granskare_valbar(o.granskare_leverantor,o.granskare_modell) then o.granskare_modell end))
    -- 240: ett importerat repo får sitt sammanhang (cloud/projektpr.py bygger då på importens väg)
    || case when coalesce(i.importerad, false)
            then jsonb_build_object('importerad', true, 'import', zeus_import_byggkontext(o.id))
            else '{}'::jsonb end;
end $function$;

alter function public."zeus_moln_bygge_start"(p_korning uuid, p_github_run_id bigint) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_moln_nasta_bygge()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and not i.importerad  -- 237: ett importerat repo byggs först med 240
         and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        -- 240: ett importerat repo byggs när importen är verifierad, ägaren har svarat Proceed och delen spårar till gapet
        or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  -- 226: den effektiva byggaren (zeus_byggorder_byggare, en gång per order): ägarens val när det finns, annars
  -- orderns modellval, eller null när valet inte går att använda.
  left join lateral zeus_byggorder_byggare(o.id) as hb(b) on true
  cross join lateral (select hb.b ->> 'leverantor' as leverantor, hb.b ->> 'modell' as modell) eb
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- 237: en order byggs när baslinjen är godkänd eller när den hör till planen som var godkänd vid inskrivningen.
    and (zeus_projekt_baslinje_godkand(o.project_id) or o.plan_id = zeus_projekt_fore_plan(o.project_id))
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    -- 226: en byggare och en granskare som går att använda, ägarens val eller orderns (samma krav som starten)
    and hb.b is not null
    and zeus_modell_valbar(coalesce(hb.b->>'klass',o.klass),eb.leverantor,eb.modell)
    -- 227: en order som väntar på en ledig leverantör startas inte (ingen körning, ingen förbedömning)
    and not zeus_byggorder_vantar(o.id)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
      -- 226: syskonets ägarval, en gång per syskon
      left join lateral (select g ->> 'leverantor' as leverantor
                           from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
       where a.project_id = o.project_id and a.id <> o.id
         -- 226: 211:s leverantörsspärr med orderns effektiva byggare. Ett syskon som bygger, granskas eller körs
         -- spärrar med den leverantör som faktiskt kör (bygg_leverantor) och med sitt ägarval för nästa försök;
         -- ägarvalet frigör aldrig ett syskon som kör.
         and (a.bygg_leverantor = eb.leverantor or ga.leverantor = eb.leverantor)
         and (a.status in ('byggs', 'granskas') or k.id is not null))
    -- 224: en order startar inte medan en annan order i projektet byggs, granskas eller har en aktiv körning och
    -- sökvägarna krockar, eller någon av de två är större än bygge.order_max_sek (212: en stor order kör ensam).
    -- Det fångar en vilande order som ägaren kör igen efter att ett syskon har startat.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and (a.status in ('byggs', 'granskas') or k.id is not null)
         and (zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)
              or greatest(a.budget_sek, o.budget_sek) > coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100)))
    -- 224: 212:s gränser för samtidiga byggkörningar per projekt och globalt prövas redan i urvalet. En vilande
    -- order räknas inte som öppen i zeus_byggorder_nasta, så projektet kan ha fler öppna ordrar än gränsen; utan
    -- villkoret skulle insert-triggern zeus_moln_z_parallel_guard kasta och stoppa hela svepet (zeus_parallelbygge_fyll).
    and (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
          where k.status in ('begard', 'startad') and b.project_id = o.project_id)
        < coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2)
    and (select count(*) from zeus_moln_korningar k where k.status in ('begard', 'startad') and k.byggorder_id is not null)
        < coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and zeus_byggplan_kvar(o.project_id) >= 0  -- 224: ett omförsök startar inte när cellens budget är överbokad
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.orsak is distinct from 'vantar_leverantor'  -- 227: förbedömningen väntade
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$function$;

alter function public."zeus_moln_nasta_bygge"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_byggorder_budget_229()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  anon_claims text := '{"role":"anon"}';
  srv_claims text := '{"role":"service_role"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; t1 uuid; t2 uuid; t3 uuid; q1 uuid; q2 uuid; q3 uuid;
  sa bigint; sa2 bigint; v_lev text; v1 jsonb; vy jsonb; fel9 text; fel7 text; fel8 text; n0 int; v_b numeric; fel4 text; fel5 text; fel6 text; fel text; fel2 text; fel3 text; msg text; kvar numeric; v_tak text;
  bp text; bm text; gr jsonb;
  res jsonb := '{}'::jsonb;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  bud text := 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: selftest 229.';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 229: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Liten del', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a'), 'sokvagar', jsonb_build_array('src/a.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Stor del', 'mal', 'En större del som planen bedömer som stor.',
                       'klart_nar', jsonb_build_array('b'), 'sokvagar', jsonb_build_array('src/b.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-stor'),
    jsonb_build_object('nr', 3, 'titel', 'Tredje del', 'mal', 'En tredje liten del i planen.',
                       'klart_nar', jsonb_build_array('c'), 'sokvagar', jsonb_build_array('src/c.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190: modellnycklar i provet
    perform set_config('zeus.modellbudget_prov', '', true);  -- 229 prövas med budgetkontrollen på
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto');
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    update zeus_installningar set varde = '50' where nyckel = 'bygge.order_budget_min_stor_sek';
    update zeus_installningar set varde = '2000' where nyckel = 'vaxel.manadstak_sek';
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Byggorderbudget självtest 229', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/229')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- Cellens byggbudget 300 kr.
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          300, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 229: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o1 is null or (select del_nr from zeus_byggorder where id = o1) <> 1 then
      raise exception 'provet fick ingen order för del 1';
    end if;
    update zeus_installningar set varde = '40' where nyckel = 'bygge.order_max_sek';  -- golvet 50 kr begränsas av order_max
    o2 := zeus_byggorder_nasta(p);
    -- Golvet begränsas av planens återstående byggbudget: ett golv på 500 kr ger det som är kvar.
    update zeus_installningar set varde = '1000' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '500' where nyckel = 'bygge.order_budget_min_liten_sek';
    kvar := zeus_byggplan_kvar(p);
    o3 := zeus_byggorder_nasta(p);
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';

    -- (l) golvet vid skapandet
    res := res || jsonb_build_object('l', case
      when o2 is null or o3 is null then 'del 2 eller 3 skapades inte'
      when (select budget_sek from zeus_byggorder where id = o1) <> 15
        then 'liten del: ' || (select budget_sek from zeus_byggorder where id = o1) || ' kr, inte 15'
      when (select budget_sek from zeus_byggorder where id = o2) <> 40
        then 'stor del med bygge.order_max_sek 40: ' || (select budget_sek from zeus_byggorder where id = o2) || ' kr, inte 40'
      when (select budget_sek from zeus_byggorder where id = o3) <> floor(kvar * 100) / 100 or kvar >= 500
        then 'golvet begränsades inte av planens kvar (' || (select budget_sek from zeus_byggorder where id = o3) || ' mot ' || kvar || ')'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_golv' and data ->> 'order' = o2::text
                         and data ->> 'klass' = 'koda-stor')
        then 'händelsen byggorder_budget_golv saknas'
      when zeus_byggdel_budget_golv(delar -> 0) <> 15 or zeus_byggdel_budget_golv(delar -> 1) <> 50
        or exists (select 1 from agent_events where event_type = 'byggorder_budget_golv' and data ->> 'order' = o2::text
                     and (data ->> 'golv_sek')::numeric <> 40)
        then 'golvet per del stämmer inte'
      when not zeus_byggdel_stor(jsonb_build_object('mal', repeat('x', 1600), 'klart_nar', jsonb_build_array(1, 2, 3, 4, 5)))
        or zeus_byggdel_stor(jsonb_build_object('mal', repeat('x', 1600)))
        then '199:s två tecken på storlek gäller inte'
      when zeus_byggplan_planeringsmal(p) not like '%"uppskattad_sek": 50,%' then 'planeringens exempel är inte 50 kr'
      else 'ok' end);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.order_budget_min_liten_sek';
    if zeus_byggdel_budget_golv(delar -> 0) <> 0 then res := res || jsonb_build_object('l', 'golv 0 är inte av'); end if;
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('zeus.modellbudget_prov', '1', true);
    if zeus_byggdel_budget_golv(delar -> 1) <> 0 then res := res || jsonb_build_object('l', 'äldre provers flagga slår inte av golvet'); end if;
    perform set_config('zeus.modellbudget_prov', '', true);

    -- (a) bara ägaren
    fel := null; fel2 := null; fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', other_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', anon_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    perform set_config('request.jwt.claims', srv_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then msg := sqlerrm; end;
    res := res || jsonb_build_object('a', case
      when coalesce(fel, '') not like 'zeus_spärr: bara ägaren höjer%' then 'utan anspråk: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: bara ägaren höjer%' then 'annan användare: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: bara ägaren höjer%' then 'anon: ' || coalesce(fel3, 'lyckades')
      when coalesce(msg, '') not like 'zeus_spärr: bara ägaren höjer%' then 'service_role: ' || coalesce(msg, 'lyckades')
      when (select budget_sek from zeus_byggorder where id = o1) <> 15 then 'budgeten ändrades'
      else 'ok' end);
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);

    -- (b) budgeten sänks aldrig
    fel := null; fel2 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 10, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 15, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    res := res || jsonb_build_object('b', case
      when coalesce(fel, '') not like 'zeus_spärr: budgeten höjs bara%' then 'sänkning: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: budgeten höjs bara%' then 'samma belopp: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (e) motiveringen
    fel := null; fel2 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'ab'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 30, repeat('x', 301)); exception when others then fel2 := sqlerrm; end;
    res := res || jsonb_build_object('e', case
      when coalesce(fel, '') not like 'zeus_spärr: motivera höjningen%' then '2 tecken: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: motivera höjningen%' then '301 tecken: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (d) taket på 500 kr, planens kvar och månadstaken
    fel := null; fel2 := null; fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 501, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 400, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    select varde::text into v_tak from zeus_installningar where nyckel = 'vaxel.manadstak_sek';
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    begin perform zeus_byggorder_hoj_budget(o1, 20, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    update zeus_installningar set varde = '0' where nyckel = 'budget.manadstak_totalt_sek';
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 20, 'Selftest 229'); exception when others then fel4 := sqlerrm; end;
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    res := res || jsonb_build_object('d', case
      when coalesce(fel4, '') not like 'zeus_spärr: höjningen ryms inte i Zeus gemensamma månadstak%' then 'gemensamma taket: ' || coalesce(fel4, 'lyckades')
      when coalesce(fel, '') not like 'zeus_spärr: högst 500 kr per körning%' then '501 kr: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: % ryms inte i planens återstående byggbudget%' then '400 kr: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: höjningen ryms inte i växelns månadstak%' then 'månadstaket: ' || coalesce(fel3, 'lyckades')
      else 'ok' end);

    -- (f) en giltig höjning: budgeten, händelsen, och frågorna om budgeten blir inaktuella
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 modellbudget', 'Order ' || o1 || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog')
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 förbedömning', 'Budgeten räcker inte: x. Order ' || o1 || '.', 'Höj', 'Vänta', 'forbedomning', p, 'hog')
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 delning', 'Förbedömningen: delen bör delas. Order ' || o1 || '.', 'Dela', 'Vänta', 'forbedomning', p, 'hog')
    returning id into q3;
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o1, 30, 'Prognosen ryms inte i 15 kr.'); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('f', case
      when fel is not null then 'höjningen nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 30 then 'budgeten blev inte 30 kr'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_hojd' and data ->> 'order' = o1::text
                         and (data ->> 'fran')::numeric = 15 and (data ->> 'till')::numeric = 30
                         and data ->> 'motivering' = 'Prognosen ryms inte i 15 kr.' and data ->> 'via' = 'agaren_229')
        then 'händelsen byggorder_budget_hojd saknas eller är fel'
      when (select status from zeus_agarbeslut where id = q1) <> 'inaktuell' or (select status from zeus_agarbeslut where id = q2) <> 'inaktuell'
        then 'frågorna om budgeten stängdes inte'
      when (select status from zeus_agarbeslut where id = q3) <> 'vantar' then 'en fråga om delning stängdes'
      when (select resultat from zeus_agarbeslut where id = q1) not like 'Ägaren höjde budgeten%' then 'orsaken saknas'
      else 'ok' end);

    -- (c) fel status och en order som byggs
    fel := null; fel2 := null; fel3 := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Selftest 229', ws, 'projekt', 30, p, 'bygg', 'pending') returning id into t1;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t1 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (t1, 0, o1);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), orsak = 'selftest' where byggorder_id = o1;
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('c', case
      when coalesce(fel, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'godkänd: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'byggs: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: ordern byggs%' then 'uppdraget körs: ' || coalesce(fel3, 'lyckades')
      when coalesce(fel4, '') not like 'zeus_spärr: ordern byggs%' then 'begärd körning: ' || coalesce(fel4, 'lyckades')
      else 'ok' end);

    -- Modeller för molnets urval: en byggare och en granskare från en annan leverantör som kan anropas.
    select x.provider, x.model into bp, bm from zeus_routing x
     where x.klass = 'koda-liten' and zeus_modell_anropbar(x.provider, x.model) order by x.ordning limit 1;
    select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> bp limit 1;
    if bm is null or gr is null then
      raise exception 'provet hittar ingen byggare eller granskare som kan anropas';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bp, bygg_modell = bm, klass = 'koda-liten',
           granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell', created_at = '2000-01-01'
     where id in (o1, o2);
    update zeus_byggorder set created_at = '2001-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188

    -- (g) felkön: budgetstoppet går till felkön; ägarens höjning kör det igen och molnets urval hämtar ordern
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now(), error = bud where id = t1;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    fel2 := case when not (select i_felko from agent_tasks where id = t1) then 'uppdraget hamnade inte i felkön'
                 when zeus_moln_nasta_bygge() is not distinct from o1 then 'en order i felkön valdes' end;
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o1, 40, 'Kör igen med mer budget.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    res := res || jsonb_build_object('g', case
      when fel2 is not null then fel2
      when fel is not null then 'höjningen nekades: ' || fel
      when r ->> 'aterstart' <> 'kor_igen' then 'ingen återstart: ' || r::text
      when not (select status = 'pending' and not i_felko and forsok = 0 and budget_sek = 40 from agent_tasks where id = t1)
        then 'uppdraget är inte pending med 40 kr'
      when not exists (select 1 from agent_events where task_id = t1 and event_type = 'felko_kor_igen'
                         and data ->> 'via' = 'byggorder_budget_229') then 'felko_kor_igen saknas'
      when (select budget_sek from zeus_byggorder where id = o1) <> 40 then 'orderns budget är inte 40 kr'
      when zeus_moln_nasta_bygge() is distinct from o1
        then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')'
      else 'ok' end);
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';

    -- (h) en order som stoppades på budget hämtas igen; en order som stoppades av en annan orsak gör det inte
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Selftest 229', ws, 'projekt', 15, p, 'bygg', 'pending') returning id into t2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Selftest 229', ws, 'projekt', 15, p, 'bygg', 'pending') returning id into t3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t2 where id = o2;
    update zeus_byggorder set task_id = t3 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'cancelled', error = bud where id = t2;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set created_at = '1999-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt' where id = (select plan_id from zeus_byggorder where id = o2);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o2, 60, 'Stoppades på budget; hämtas igen.'); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'godkand' where id = (select plan_id from zeus_byggorder where id = o2);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o2, 60, 'Stoppades på budget; hämtas igen.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    fel2 := case when zeus_moln_nasta_bygge() is distinct from o2 then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')' end;
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    update agent_tasks set status = 'cancelled', error = 'Ägaren avfärdade uppdraget.' where id = t3;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o3, 499, 'Stoppades av annan orsak.'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('h', case
      when fel is not null then 'höjningen nekades: ' || fel
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern är inte planerad'
      when not (select status = 'pending' and budget_sek = 60 from agent_tasks where id = t2) then 'uppdraget är inte pending med 60 kr'
      when not exists (select 1 from agent_events where task_id = t2 and event_type = 'felko_kor_igen') then 'felko_kor_igen saknas'
      when fel2 is not null then fel2
      when (select status from zeus_byggorder where id = o3) <> 'stoppad' then 'provets andra order stoppades inte'
      when (select budget_sek from agent_tasks where id = t3) is distinct from 15 then 'ett annat uppdrags budget ändrades'
      when coalesce(fel4, '') not like 'zeus_spärr: bara en order som stoppades på budget i en godkänd plan%' then 'ersatt plan: ' || coalesce(fel4, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: bara en order som stoppades på budget%' then 'annan orsak: ' || coalesce(fel3, 'lyckades')
      else 'ok' end);

    -- (i) Zeus höjer som service_role; ägaren ångrar med zeus_sjalvandring_angra
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin r := zeus_byggorder_budget_zeus(o1, 45, 'Selftest 229: Zeus höjer själv.'); exception when others then fel := sqlerrm; end;
    sa := (r ->> 'sjalvandring')::bigint;
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 46, 'kort'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 46, 'Selftest 229: ägaren via Zeus väg.'); exception when others then fel3 := sqlerrm; end;
    msg := case
      when fel is not null then 'Zeus höjning nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 45 or (select budget_sek from agent_tasks where id = t1) <> 45
        then 'budgeten blev inte 45 kr'
      when not exists (select 1 from zeus_sjalvandring where id = sa and vad = 'budget' and nyckel = 'byggorder:' || o1
                         and fran::numeric = 40 and till::numeric = 45) then 'självändringen loggades inte'
      when coalesce(fel2, '') not like 'zeus_spärr: motivera%' then 'kort motivering: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: bara Zeus själv%' then 'ägaren på Zeus väg: ' || coalesce(fel3, 'lyckades')
    end;
    -- ångra nekas medan uppdraget körs
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_sjalvandring_angra(sa); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', started_at = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin perform zeus_sjalvandring_angra(sa); exception when others then fel := sqlerrm; end;
    if fel is null and ((select budget_sek from zeus_byggorder where id = o1) <> 40 or (select budget_sek from agent_tasks where id = t1) <> 40) then
      fel := 'budgeten blev inte 40 kr igen';
    end if;
    -- taket: samma dygn som ägaren ångrade en höjning av ordern höjer Zeus inte igen
    perform set_config('request.jwt.claims', srv_claims, true);
    fel7 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 42, 'Selftest 229: samma dygn som ångra.'); exception when others then fel7 := sqlerrm; end;
    if fel is null and coalesce(fel7, '') not like 'zeus_spärr: ägaren ångrade Zeus höjning av ordern %samma dygn' then
      fel := 'samma dygn efter ångra: ' || coalesce(fel7, 'lyckades');
    end if;
    -- samma tak för förbedömningen, modellvalet och svepet
    if fel is null and (coalesce(zeus_byggorder_budget_sjalv_tak(o1, false, 'forbedomning'), '') not like 'ägaren ångrade%'
                        or coalesce(zeus_byggorder_budget_sjalv_tak(o1, false, 'modellval'), '') not like 'ägaren ångrade%'
                        or coalesce(zeus_byggorder_budget_sjalv_tak(o1, true, 'stoppvakt'), '') not like 'ägaren ångrade%') then
      fel := 'taket efter ångra gäller inte förbedömningen, modellvalet och svepet';
    end if;
    -- ett dygn efter ångra (provet flyttar ångra-tiden; det är dygnet som prövas)
    update zeus_sjalvandring set angrad_at = angrad_at - interval '2 days' where nyckel = 'byggorder:' || o1 and angrad_at is not null;
    -- ångra nekas när budgeten har ändrats sedan Zeus höjde
    perform set_config('request.jwt.claims', srv_claims, true);
    r := null; fel5 := null;
    begin r := zeus_byggorder_budget_zeus(o1, 42, 'Selftest 229: Zeus höjer en gång till.'); exception when others then fel5 := sqlerrm; end;
    sa2 := (r ->> 'sjalvandring')::bigint;
    -- statusspärren: en godkänd order höjs inte av Zeus
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel6 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 44, 'Selftest 229: en godkänd order.'); exception when others then fel6 := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 43, 'Ägaren höjer efter Zeus.'); exception when others then fel5 := coalesce(fel5, sqlerrm); end;
    if fel5 is null then
      begin perform zeus_sjalvandring_angra(sa2); exception when others then fel5 := sqlerrm; end;
    else
      fel5 := 'förberedelsen: ' || fel5;
    end if;
    res := res || jsonb_build_object('i', case
      when coalesce(fel4, '') not like 'zeus_spärr: budgeten kan inte ångras nu%' then 'ångra medan uppdraget körs: ' || coalesce(fel4, 'lyckades')
      when coalesce(fel5, '') not like 'zeus_spärr: budgeten kan inte ångras nu%' then 'ångra efter ägarens höjning: ' || coalesce(fel5, 'lyckades')
      when coalesce(fel6, '') not like 'zeus_spärr: ordern är godkand%' then 'godkänd order: ' || coalesce(fel6, 'lyckades')
      when msg is not null then msg
      when fel is not null then 'ångra nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 43 then 'ägarens höjning efter ångra gav inte 43 kr'
      when (select angrad_at from zeus_sjalvandring where id = sa) is null then 'självändringen är inte ångrad'
      else 'ok' end);
    msg := null;

    -- (j) förbedömningen: modellen ryms inte; Zeus höjer själv och bygger, utan fråga. Ryms inte höjningen stoppar den.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('j', case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when (select budget_sek from agent_tasks where id = t1) <> (select budget_sek from zeus_byggorder where id = o1)
        then 'uppdragets budget följde inte med'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning' and angrad_at is null) then 'självändringen loggades inte'
      when exists (select 1 from zeus_agarbeslut where fragat_av = 'forbedomning' and status = 'vantar'
                     and forklaring like '%Budgeten räcker inte%' and forklaring like '%' || o1 || '%') then 'en fråga om budgeten ställdes'
      else 'ok' end);

    -- (z) ett omförsök (042) kör förbedömningen igen utan att ett försök har loggats: Zeus höjer inte en gång till.
    -- Efter ett försök får förbedömningen höja igen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'bygg')::boolean, false) then 'omförsöket byggdes över budget'
      when (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1) <> n0 then 'omförsöket höjde igen'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text
                         and data ->> 'hinder' like 'Zeus har redan höjt ordern i förbedömningen sedan senaste försöket%')
        then 'hindret för omförsöket loggades inte' end;
    -- ett försök som förbedömningen själv stoppade (resultat stoppad) släpper inte taket
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'stoppad', 'forbedomning', 0);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'förbedömningen kastade efter ett stoppat försök: ' || fel
      when coalesce((v ->> 'bygg')::boolean, false) then 'ett stoppat försök släppte taket' end);
    -- modellvalet: en höjning, men inte en till före nästa försök
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case when fel is not null then 'modellvalet kastade: ' || fel
                                when v is null then 'modellvalets första höjning gjordes inte' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'modellvalet kastade andra gången: ' || fel
      when v is not null then 'modellvalet höjde två gånger utan försök emellan'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text
                         and data ->> 'hinder' like 'Zeus har redan höjt ordern i modellvalet sedan senaste försöket%')
        then 'hindret för modellvalet loggades inte' end);
    -- efter ett försök får förbedömningen höja igen
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bp, bygg_modell = bm where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'förbedömningen kastade efter ett försök: ' || fel
      when not coalesce((v ->> 'bygg')::boolean, false) then 'efter ett försök höjde förbedömningen inte: ' || coalesce(v ->> 'orsak', v::text) end);
    res := res || jsonb_build_object('z', coalesce(fel2, 'ok'));
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'j' = 'ok' then
      res := res || jsonb_build_object('j', case
        when fel is not null then 'förbedömningen kastade: ' || fel
        when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes fast höjningen inte ryms'
        when v ->> 'orsak' not like 'Budgeten räcker inte%' then 'fel orsak: ' || (v ->> 'orsak')
        when (select budget_sek from zeus_byggorder where id = o1) <> 0.01 then 'budgeten höjdes över taket'
        when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text)
          then 'händelsen byggorder_budget_sjalv_nekad saknas'
        else 'ok' end);
    end if;

    -- (j) äldre provers flagga (201) slår av Zeus höjning
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    perform set_config('zeus.modellbudget_prov', '', true);
    if res ->> 'j' = 'ok' and (fel is not null or (select budget_sek from zeus_byggorder where id = o1) <> 0.01) then
      res := res || jsonb_build_object('j', 'Zeus höjde trots äldre provers flagga: ' || coalesce(fel, 'budget ' || (select budget_sek from zeus_byggorder where id = o1)));
    end if;

    -- (k) modellvalet: ingen modell ryms; Zeus höjer själv och väljer, utan fråga. Ryms inte höjningen frågar Zeus.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('k', case
      when fel is not null then 'modellvalet kastade: ' || fel
      when v is null or (select bygg_modell from zeus_byggorder where id = o1) is null then 'ingen modell valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'modellval') then 'självändringen loggades inte'
      when exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                     and forklaring like '%' || o1 || '%') then 'en fråga om modellbudget ställdes'
      else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'k' = 'ok' then
      res := res || jsonb_build_object('k', case
        when fel is not null then 'modellvalet kastade: ' || fel
        when v is not null then 'en modell valdes fast höjningen inte ryms'
        when not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                           and forklaring like '%' || o1 || '%') then 'ägaren fick ingen fråga'
        else 'ok' end);
    end if;

    -- (n) stoppvakten: en order i felkön som stoppades på budget höjs och körs igen av Zeus, utan fråga
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 10, bygg_leverantor = bp, bygg_modell = bm where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 10 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.'
     where id = t1;
    -- ett försök efter Zeus förra höjning (kedjan i (k)), så att svepets omstart är tillåten
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    -- negativt: växelns månadstak rymmer inte höjningen; uppdraget ligger kvar i felkön
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    perform zeus_byggorder_budget_svep();
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel2 := case when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'uppdraget lämnade felkön fast höjningen inte ryms'
                 when (select budget_sek from zeus_byggorder where id = o1) <> 10 then 'budgeten höjdes över taket' end;
    -- nödstoppet: svepet gör ingenting
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    n0 := zeus_byggorder_budget_svep();
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    fel2 := coalesce(fel2, case when n0 <> 0 or not (select status = 'failed' and i_felko from agent_tasks where id = t1)
                                then 'svepet körde under nödstoppet' end);
    fel := null;
    begin perform zeus_stoppvakt(); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('n', case
      when fel2 is not null then fel2
      when fel is not null then 'stoppvakten kastade: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 23 then 'budgeten blev ' || (select budget_sek from zeus_byggorder where id = o1) || ', inte 23 kr'
      when not (select status = 'pending' and not i_felko and budget_sek = 23 from agent_tasks where id = t1) then 'uppdraget kördes inte igen med 23 kr'
      when not exists (select 1 from agent_events where task_id = t1 and event_type = 'felko_kor_igen'
                         and data ->> 'aktor' = 'zeus' and data ->> 'via' = 'stoppvakt') then 'felko_kor_igen med aktor zeus saknas'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'stoppvakt' and (bevis ->> 'kor_igen')::boolean) then 'självändringen loggades inte'
      when exists (select 1 from zeus_stoppvakt sv join zeus_agarbeslut a on a.id = sv.agarbeslut_id
                    where sv.task_id = t1 and sv.typ = 'felko' and a.status = 'vantar') then 'ägaren fick en fråga om felkön'
      else 'ok' end);
    -- negativt: ett annat fel i felkön rör Zeus inte
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: CI är röd.' where id = t1;
    perform zeus_byggorder_budget_svep();
    if res ->> 'n' = 'ok' and not (select status = 'failed' and i_felko from agent_tasks where id = t1) then
      res := res || jsonb_build_object('n', 'ett fel som inte gäller budgeten kördes igen');
    end if;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 30, 'Selftest 229: ett fel som inte gäller budgeten.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    if res ->> 'n' = 'ok' and coalesce(fel, '') not like 'zeus_spärr: ordern stoppades inte på budget%' then
      res := res || jsonb_build_object('n', 'service_role körde igen ett fel som inte gäller budgeten: ' || coalesce(fel, 'lyckades'));
    end if;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false, error = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);

    -- (o) svepet: en planerad order där ingen modell rymdes får ett nytt modellval som höjer själv
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas', jsonb_build_object('order', o1, 'orsak', 'selftest 229'));
    fel := null;
    begin perform zeus_byggorder_budget_svep(); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('o', case
      when fel is not null then 'svepet kastade: ' || fel
      when (select bygg_modell from zeus_byggorder where id = o1) is null then 'ingen modell valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      else 'ok' end);

    -- (p) service_role: en order i felkön efter ett budgetstopp höjs och körs igen; ett avfärdat uppdrag nekas
    update agent_tasks set status = 'running', started_at = now() where id = t2;
    update agent_tasks set status = 'failed', completed_at = now(), error = bud where id = t2;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin r := zeus_byggorder_budget_zeus(o2, 80, 'Selftest 229: Zeus kör igen ur felkön.'); exception when others then fel := sqlerrm; end;
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o3, 499, 'Selftest 229: ett avfärdat uppdrag.'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    res := res || jsonb_build_object('p', case
      when fel is not null then 'höjningen nekades: ' || fel
      when not (select status = 'pending' and not i_felko and budget_sek = 80 from agent_tasks where id = t2) then 'uppdraget kördes inte igen med 80 kr'
      when not coalesce((r ->> 'kor_igen')::boolean, false) then 'svaret säger inte kor_igen'
      when not exists (select 1 from agent_events where task_id = t2 and event_type = 'felko_kor_igen'
                         and data ->> 'aktor' = 'zeus' and data ->> 'via' = 'service_role') then 'felko_kor_igen med aktor zeus saknas'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o2 and fran::numeric = 60 and till::numeric = 80)
        then 'självändringen loggades inte'
      when coalesce(fel2, '') not like 'zeus_spärr: uppdraget ligger inte i felkön%' then 'avfärdat uppdrag: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (r) taket. Kedjan modellval → förbedömning höjer två gånger samma dygn, utan att tiden flyttas (som order
    -- 15c3c0e1: modellvalet höjer, förbedömningen räknar med mer). Svepets omstart ur felkön: högst en per dygn och bara
    -- efter ett nytt försök. Svepets modellval en gång per händelse, och ingen ny likadan händelse.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t2;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o2); exception when others then fel := sqlerrm; end;
    v_b := (select budget_sek from zeus_byggorder where id = o2);
    fel2 := null; v1 := null;
    begin v1 := zeus_byggorder_forbedomning_spara(t2, bed || jsonb_build_object('tokens_in', 4000000, 'tokens_out', 60000));
    exception when others then fel2 := sqlerrm; end;
    fel9 := case
      when fel is not null then 'modellvalet kastade: ' || fel
      when v is null or v_b <= 0.01 then 'modellvalet höjde inte'
      when fel2 is not null then 'förbedömningen kastade: ' || fel2
      when not coalesce((v1 ->> 'bygg')::boolean, false) then 'förbedömningen byggde inte efter modellvalets höjning: ' || coalesce(v1 ->> 'orsak', v1::text)
      when (select budget_sek from zeus_byggorder where id = o2) <= v_b then 'förbedömningen höjde inte efter modellvalet (' || v_b || ' kr)'
      when (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o2
              and bevis ->> 'via' in ('modellval', 'forbedomning') and skapad_at = now()) <> 2 then 'kedjans två höjningar loggades inte'
    end;
    -- svepets omstart: samma dygn som (p):s omstart av o2 nekas
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null,
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 600.5 kr; 3 kr kvar.'
     where id = t2;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: samma dygn som en omstart.');
    exception when others then fel3 := sqlerrm; end;
    -- ett dygn senare (provet flyttar omstartens tid; det är dygnet som prövas): inget försök efter kedjans höjning
    update zeus_sjalvandring set skapad_at = skapad_at - interval '2 days'
     where nyckel = 'byggorder:' || o2 and coalesce((bevis ->> 'kor_igen')::boolean, false);
    fel4 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: inget försök efter höjningen.');
    exception when others then fel4 := sqlerrm; end;
    -- med ett försök efter höjningen startar Zeus om
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o2, t2, 'bygg', 'fel', 'budget', 0);
    fel5 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: försök efter höjningen.');
    exception when others then fel5 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    fel9 := coalesce(fel9, case
      when coalesce(fel3, '') not like 'zeus_spärr: Zeus startade om ordern %högst en omstart per dygn' then 'samma dygn: ' || coalesce(fel3, 'lyckades')
      when coalesce(fel4, '') not like 'zeus_spärr: den förra höjningen ledde inte%' then 'utan nytt försök: ' || coalesce(fel4, 'lyckades')
      when fel5 is not null then 'med ett nytt försök nekades: ' || fel5
      when not (select status = 'pending' and not i_felko from agent_tasks where id = t2) then 'omstarten gjordes inte' end);
    -- svepets modellval: en gång per händelse, och modellvalet loggar inte samma läge två gånger
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t2;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    n0 := (select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text);
    perform zeus_byggorder_valj_auto(o2);
    perform zeus_byggorder_valj_auto(o2);
    fel := case when (select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text) > n0 + 1
                then 'modellvalet loggade samma läge två gånger' end;
    perform zeus_byggorder_budget_svep();
    perform zeus_byggorder_budget_svep();
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel := coalesce(fel, case when (select count(*) from agent_events where event_type = 'byggorder_budget_svep_modellval'
                                     and data ->> 'order' = o2::text) <> 1
                              then 'svepet prövade händelsen ' || (select count(*) from agent_events where event_type = 'byggorder_budget_svep_modellval'
                                     and data ->> 'order' = o2::text) || ' gånger, inte en (händelser ' || ((select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text) - n0) || ', modell ' || coalesce((select bygg_modell from zeus_byggorder where id = o2), 'ingen') || ', status ' || (select status from zeus_byggorder where id = o2) || ')' end);
    res := res || jsonb_build_object('r', coalesce(fel9, fel, 'ok'));

    -- o1 i felkön efter ett budgetstopp för proven nedan
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 30.5 kr; 1 kr kvar.'
     where id = t1;

    -- (s) pausen: svepet, Zeus och ägaren startar inget i ett projekt som pausar
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_pausa_checkpoint(p, 'Selftest 229: paus för provet av budgethöjningen.');
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text);
    perform zeus_byggorder_budget_svep();
    fel2 := case when not zeus_projekt_pausar(p) then 'projektet pausar inte i provet'
                 when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'svepet körde igen i ett pausat projekt'
                 when (select count(*) from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text) <> n0
                   then 'svepet tog med en order i ett pausat projekt' end;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 60, 'Selftest 229: projektet pausar.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := null; fel3 := null;
    begin r := zeus_byggorder_hoj_budget(o1, 60, 'Ägaren höjer i pausen.'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('s', case
      when fel2 is not null then fel2
      when coalesce(fel, '') not like 'zeus_spärr: projektet pausar%' then 'Zeus i pausen: ' || coalesce(fel, 'lyckades')
      when fel3 is not null then 'ägarens höjning nekades: ' || fel3
      when r ->> 'aterstart' <> 'projektet_pausar' then 'ägarens höjning startade om i pausen: ' || r::text
      when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'uppdraget lämnade felkön i pausen'
      else 'ok' end);
    perform zeus_projekt_ateruppta(p, 'Selftest 229: provet återupptar.');
    perform set_config('request.jwt.claims', '', true);

    -- (t) kraven för Zeus i felkön: godkänd plan, ingen körning, nödstoppet i svepet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt' where id = (select plan_id from zeus_byggorder where id = o1);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 70, 'Selftest 229: ersatt plan.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'godkand' where id = (select plan_id from zeus_byggorder where id = o1);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (t1, 9, o1);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 70, 'Selftest 229: en körning är begärd.'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), orsak = 'selftest' where byggorder_id = o1 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || jsonb_build_object('t', case
      when coalesce(fel, '') not like 'zeus_spärr: planen är inte godkänd%' then 'ersatt plan: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: ordern har en begärd eller startad körning%' then 'begärd körning: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (u) beloppet ur stoppets text (båda grenarna) och 208:s vakter i återstarten
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 10 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v_b := zeus_byggorder_kvar_sek(o1);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'budget_spärr: uppdraget har förbrukat 9.5 av 10 kr; anropet skulle kosta upp till 2 kr', felko_orsak = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := case when zeus_byggorder_budget_behov(o1) is distinct from 12 then 'växelns spärr: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') || ', inte 12' end;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'budget_spärr: arbetsytan projekt har förbrukat 99 av 100 kr; anropet skulle kosta upp till 2 kr' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is not null or zeus_byggorder_budgetstopp(o1)
                              then 'arbetsytans månadstak räknades som orderns budgetstopp' end);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'Bygget stoppades: Stoppad vid kostnadstak (6 kr).' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is distinct from 15 then 'kostnadstaket: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') || ', inte 15' end);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is distinct from 10 + greatest(1, ceil(greatest(20.5 - v_b, 0) * 1.2))
                              then 'förbedömningen: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') end);
    -- 208:s vakter: ett uppdrag som inte ligger i felkön, eller ett avfärdat utan ägarens väg, startas inte
    n0 := (select count(*) from agent_events where task_id = t2 and event_type = 'felko_kor_igen');
    fel2 := case when zeus_byggorder_kor_igen(t2, o2, false, 'zeus', 'selftest') then 'ett väntande uppdrag startades om'
                 when zeus_byggorder_kor_igen(t3, o3, false, 'zeus', 'selftest') then 'ett avfärdat uppdrag startades utan ägarens väg'
                 when (select status from agent_tasks where id = t3) <> 'cancelled' then 'det avfärdade uppdraget ändrades'
                 when (select count(*) from agent_events where task_id = t2 and event_type = 'felko_kor_igen') <> n0 then 'händelsen loggades utan återstart' end;
    res := res || jsonb_build_object('u', coalesce(fel, fel2, 'ok'));

    -- (v) 227:s väntan för budgetens skull: trappans val är upptaget av ett syskon och ingen ledig modell ryms i
    -- budgeten. Zeus höjer själv och bygger med den lediga modellen i stället för att vänta. Väntan på (bygge.vanta_pa).
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 300 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 300 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    v1 := zeus_byggorder_forbedomning_spara(t1, bed);
    v_lev := v1 ->> 'leverantor';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = v_lev where id = o2;
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('v', case
      when v_lev is null then 'provets första förbedömning valde ingen leverantör: ' || coalesce(v1::text, 'null')
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade i stället för att höja: ' || (v ->> 'orsak')
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when v ->> 'leverantor' = v_lev then 'den upptagna leverantören valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning_vantan') then 'självändringen loggades inte'
      else 'ok' end);
    -- (x) väntan av (bygge.vanta_pa, 227:s standard): trappans val är upptaget och ingen ledig modell ryms i budgeten.
    -- Zeus höjer för den lediga modellen och väljer den i stället för den upptagna (211:s spärr). Ryms höjningen inte
    -- gäller trappans val som i 226 (och förbedömningen stoppar på budgeten som förut).
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('x', case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade fast väntan är av'
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when (v ->> 'vanta_av') is not distinct from 'true' then 'den upptagna leverantören gällde fast en ledig ryms efter höjning'
      when v ->> 'leverantor' = v_lev then 'den upptagna leverantören valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte med väntan av'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning_vantan' and bevis ->> 'leverantor' = v ->> 'leverantor')
        then 'självändringen loggades inte'
      else 'ok' end);
    -- höjningen ryms inte (växelns månadstak 0): trappans val som i 226, och förbedömningen stoppar på budgeten
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'x' = 'ok' then
      res := res || jsonb_build_object('x', case
        when fel is not null then 'förbedömningen kastade (utan höjning): ' || fel
        when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade fast väntan är av (utan höjning)'
        when coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes över budget'
        when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: ' || v_lev || '/%' then 'trappans val gällde inte: ' || coalesce(v ->> 'orsak', v::text)
        else 'ok' end);
    end if;
    -- (y) urvalets väntan (227:s zeus_byggorder_vantar): en ledig modell och orderns eget val prövas mot budgeten;
    -- kan Zeus höja inom ramarna väntar ordern inte, annars väntar den.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';  -- höjningen ryms inte: 227 väntar
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; vy := null;
    begin vy := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    -- väntetiden har gått; orderns eget val är en ledig modell som ligger över budget
    update zeus_byggorder_forbedomning set skapad_at = skapad_at - interval '2 hours' where order_id = o1 and val ->> 'vanta' = 'true';
    v1 := zeus_byggorder_fri_modell((zeus_byggorder_vantan(o1) ->> 'niva')::int, (zeus_byggorder_vantan(o1) ->> 'tokens_in')::bigint,
                                    (zeus_byggorder_vantan(o1) ->> 'tokens_out')::bigint, zeus_byggorder_upptagna(o1), null);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = v1 ->> 'provider', bygg_modell = v1 ->> 'model' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel9 := case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when not coalesce((vy ->> 'vanta')::boolean, false) then 'provet fick ingen väntan: ' || coalesce(vy::text, 'null')
      when v1 is null then 'provet hittade ingen ledig modell'
      when not zeus_byggorder_vantar(o1) then 'urvalet väntade inte fast orderns eget val ligger över budget och höjningen inte ryms' end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel9 := coalesce(fel9, case when zeus_byggorder_vantar(o1) then 'urvalet väntade fast Zeus kan höja inom ramarna' end);
    -- den lediga modellens månadstak nås: Zeus höjning hjälper inte, ordern väntar
    if fel9 is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin perform zeus_modell_budget_satt(v1 ->> 'provider', v1 ->> 'model', 1); exception when others then fel9 := 'månadstaket: ' || sqlerrm; end;
      perform set_config('request.jwt.claims', '', true);
      fel9 := coalesce(fel9, case when not zeus_byggorder_vantar(o1) then 'urvalet väntade inte fast den lediga modellens månadstak nås' end);
    end if;
    delete from zeus_modell_budget;
    res := res || jsonb_build_object('y', coalesce(fel9, 'ok'));
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';

    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (w) som order 4a1f3fbb i drift: 15 kr, förbedömningen stoppade (18.83 kr väntat). Stoppvakten höjer och startar
    -- om, och molnets urval hämtar ordern.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 15, bygg_leverantor = bp, bygg_modell = bm,
           granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 15 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null,
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 2) väntas kosta 18.83 kr; 7.69 kr kvar.'
     where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    -- ett dygn efter svepets förra omstart av ordern i (n) (provet flyttar omstartens tid; dygnet prövas i (r)),
    -- och ett försök efter den
    update zeus_sjalvandring set skapad_at = skapad_at - interval '2 days'
     where nyckel = 'byggorder:' || o1 and coalesce((bevis ->> 'kor_igen')::boolean, false);
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    -- provets tredje order (stoppad av en annan orsak i (h)) spärrar planen; den räknas som avslutad här. Del 2 är
    -- yngre än del 1 i urvalet.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand' where id = o3;
    update zeus_byggorder set created_at = '2002-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    v_b := zeus_byggorder_kvar_sek(o1);
    fel := null;
    begin perform zeus_stoppvakt(); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    res := res || jsonb_build_object('w', case
      when fel is not null then 'stoppvakten kastade: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 15 + greatest(1, ceil(greatest(18.83 - v_b, 0) * 1.2))
        then 'budgeten blev ' || (select budget_sek from zeus_byggorder where id = o1) || ' kr'
      when (select budget_sek from zeus_byggorder where id = o1) < 18.83 then 'budgeten rymmer inte prognosen'
      when not (select status = 'pending' and not i_felko from agent_tasks where id = t1) then 'uppdraget startades inte om'
      when zeus_byggorder_vantar(o1) then 'ordern väntar (227)'
      when zeus_moln_nasta_bygge() is distinct from o1
        then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')'
      else 'ok' end);
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) bara ägaren höjer (utan anspråk, annan användare, anon och service_role nekas)'; detalj := res ->> 'a'; ok := detalj = 'ok'; return next;
  test := '(b) budgeten sänks aldrig'; detalj := res ->> 'b'; ok := detalj = 'ok'; return next;
  test := '(c) fel status och en order som byggs nekas'; detalj := res ->> 'c'; ok := detalj = 'ok'; return next;
  test := '(d) högst 500 kr, inom planens kvar och månadstaken'; detalj := res ->> 'd'; ok := detalj = 'ok'; return next;
  test := '(e) motiveringen är 3–300 tecken'; detalj := res ->> 'e'; ok := detalj = 'ok'; return next;
  test := '(f) höjningen loggas och frågorna om budgeten blir inaktuella'; detalj := res ->> 'f'; ok := detalj = 'ok'; return next;
  test := '(g) ett budgetstopp i felkön körs igen och hämtas av molnets urval'; detalj := res ->> 'g'; ok := detalj = 'ok'; return next;
  test := '(h) en order som stoppades på budget hämtas igen, annan orsak nekas'; detalj := res ->> 'h'; ok := detalj = 'ok'; return next;
  test := '(i) Zeus höjer som service_role, loggas i zeus_sjalvandring och ångras'; detalj := res ->> 'i'; ok := detalj = 'ok'; return next;
  test := '(j) förbedömningen höjer själv utan fråga, stoppar när höjningen inte ryms'; detalj := res ->> 'j'; ok := detalj = 'ok'; return next;
  test := '(k) modellvalet höjer själv utan fråga, frågar när höjningen inte ryms'; detalj := res ->> 'k'; ok := detalj = 'ok'; return next;
  test := '(l) golvet vid skapande: 15 kr liten, 50 kr stor, högst planens kvar'; detalj := res ->> 'l'; ok := detalj = 'ok'; return next;
  test := '(n) stoppvakten höjer och kör igen en order i felkön som stoppades på budget, utan fråga; svepet vilar vid nödstopp'; detalj := res ->> 'n'; ok := detalj = 'ok'; return next;
  test := '(o) svepet ger en order där ingen modell rymdes ett nytt val som höjer själv'; detalj := res ->> 'o'; ok := detalj = 'ok'; return next;
  test := '(p) service_role höjer och kör igen en order i felkön; ett avfärdat uppdrag nekas'; detalj := res ->> 'p'; ok := detalj = 'ok'; return next;
  test := '(r) taket: Zeus höjer samma order högst en gång per dygn och bara efter ett nytt försök'; detalj := res ->> 'r'; ok := detalj = 'ok'; return next;
  test := '(s) pausen: svepet, Zeus och ägaren startar inget i ett projekt som pausar'; detalj := res ->> 's'; ok := detalj = 'ok'; return next;
  test := '(t) Zeus i felkön kräver godkänd plan och ingen begärd eller startad körning'; detalj := res ->> 't'; ok := detalj = 'ok'; return next;
  test := '(u) beloppet ur stoppets text och 208:s vakter i återstarten'; detalj := res ->> 'u'; ok := detalj = 'ok'; return next;
  test := '(v) 227:s väntan för budgetens skull: Zeus höjer och bygger med den lediga modellen'; detalj := res ->> 'v'; ok := detalj = 'ok'; return next;
  test := '(x) väntan av (bygge.vanta_pa): trappans val som i 226, och Zeus höjer för den'; detalj := res ->> 'x'; ok := detalj = 'ok'; return next;
  test := '(z) ett omförsök utan nytt försök höjer inte igen; efter ett försök får förbedömningen höja'; detalj := res ->> 'z'; ok := detalj = 'ok'; return next;
  test := '(y) urvalets väntan prövar orderns eget val mot budgeten och släpps när Zeus kan höja'; detalj := res ->> 'y'; ok := detalj = 'ok'; return next;
  test := '(w) som order 4a1f3fbb: 15 kr och 18,83 kr väntat; stoppvakten höjer, startar om och urvalet hämtar ordern'; detalj := res ->> 'w'; ok := detalj = 'ok'; return next;
  test := '(q) låset: ett lås per projekt före orderns rad i höjningarna, först i förbedömningen, och före planens eller orderns rad i nästa order, godkännandet, granskningen och självbyggets merge och svar';
  ok := pg_get_functiondef('zeus_byggorder_budget_las_projekt(uuid)'::regprocedure) ~ 'pg_advisory_xact_lock\(hashtext\(''zeus_byggorder_budget''\), hashtext\(coalesce\(p_projekt::text'
    and pg_get_functiondef('zeus_byggorder_budget_las(uuid)'::regprocedure) like '%perform zeus_byggorder_budget_las_projekt((select o.project_id from zeus_byggorder o where o.id = p_order))%'
    and position('perform zeus_byggorder_budget_las_projekt(p_projekt);' in pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure))
        between 1 and position('from zeus_byggplaner where project_id = p_projekt and status = ''godkand'' for update' in pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure))
    and position('perform zeus_byggorder_budget_las_projekt((select x.project_id from zeus_byggplaner x where x.id = p_plan));' in pg_get_functiondef('zeus_byggplan_godkann_intern(uuid,text)'::regprocedure))
        between 1 and position('select * into pl from zeus_byggplaner where id = p_plan for update' in pg_get_functiondef('zeus_byggplan_godkann_intern(uuid,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(p_order);' in pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = p_order for update' in pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(p_order);' in pg_get_functiondef('zeus_sjalv_mergad(uuid,text)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = p_order for update' in pg_get_functiondef('zeus_sjalv_mergad(uuid,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(s.order_id);' in pg_get_functiondef('zeus_sjalv_svar()'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = s.order_id for update' in pg_get_functiondef('zeus_sjalv_svar()'::regprocedure))
    and position('perform zeus_byggorder_budget_las(' in pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where task_id = p_task' in pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure))
    and not exists (select 1 from unnest(array['zeus_byggorder_hoj_budget(uuid,numeric,text)', 'zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)',
                                               'zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)', 'zeus_byggorder_budget_zeus(uuid,numeric,text)']) f
                     cross join lateral (select pg_get_functiondef(f::regprocedure) d) x
                    where position('perform zeus_byggorder_budget_las(p_order);' in x.d) = 0
                       or position('perform zeus_byggorder_budget_las(p_order);' in x.d)
                          > coalesce(nullif(position('where id = p_order for update' in x.d), 0), nullif(position('for update of o' in x.d), 0), 0));
  detalj := null; return next;
  test := '(m) rättigheterna: ägarens funktion för authenticated, Zeus väg för service_role, ingen för anon';
  ok := has_function_privilege('authenticated', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not exists (select 1 from unnest(array['zeus_byggorder_budget_sjalv(uuid, numeric, text, text, jsonb)',
                                               'zeus_byggorder_budget_skriv(uuid, numeric, text, text, text, text)',
                                               'zeus_byggorder_budget_hinder(uuid, numeric)',
                                               'zeus_byggorder_budgetstopp(uuid)',
                                               'zeus_byggorder_budget_las(uuid)',
                                               'zeus_byggorder_kor_igen(uuid, uuid, boolean, text, text)',
                                               'zeus_byggorder_budget_sjalv_felko(uuid, numeric, text, text, jsonb)',
                                               'zeus_byggorder_budget_behov(uuid)',
                                               'zeus_byggorder_budget_svep()',
                                               'zeus_byggdel_budget_golv(jsonb)',
                                               'zeus_uppdrag_byggorder_budget()']) f
                     cross join unnest(array['anon', 'authenticated', 'service_role']) roll
                    where has_function_privilege(roll, f, 'execute'));
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;

alter function public."zeus_selftest_byggorder_budget_229"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_trappan_227()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; p2 uuid; o1 uuid; o2 uuid; o3 uuid; ox uuid; tk1 uuid; tk2 uuid; tk3 uuid;
  msg text; i int; fel text; n int; n_k int; n_s int; n_f int; g_a int; a_a int;
  x record;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  fla text := 'gemini-3.5-flash-lite';
  res text[] := array[]::text[];
  w text[] := array[]::text[];
  o4 uuid; f_id bigint; av_fel text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 227: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 4, 'titel', 'Vy D', 'mal', 'Vy D i appen.', 'klart_nar', jsonb_build_array('d'),
                       'sokvagar', jsonb_build_array('web/d.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
  idedata jsonb := jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/227')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet');
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    -- Fixed comparison universe, confined to this test's rollback block.
    -- Existing live credentials must not add unrelated cheaper candidates.
    update zeus_workspaces set tillatna_leverantorer =
      array['anthropic','moonshot','gemini_vertex_eu'] where slug = 'projekt';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    update zeus_installningar set varde = '4' where nyckel = 'bygge.vanta_max_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    -- Två projekt: p med tre delar och p2 med en del.
    for i in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Trappan självtest 227 ' || i, idedata, null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                            1000, 0, 0, array[]::text[], null, 0);
      if i = 1 then p := (r ->> 'project_id')::uuid; else p2 := (r ->> 'project_id')::uuid; end if;
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla((r ->> 'project_id')::uuid, case when i = 1 then delar else jsonb_build_array(delar -> 0) end,
                                 'Selftest 227: plan ' || i || '.');
      perform set_config('request.jwt.claims', owner_claims, true);
      if i = 1 then
        o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      else
        ox := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      end if;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id in (p, p2);
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null or ox is null then
      raise exception 'provet fick inte fyra ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100, bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);

    -- Sonnet har tre avslutade byggförsök fler än kimi, så kimi är minst prövad när utforskningen är på (i en tom
    -- databas: sonnet tre, kimi inga). Räkningen i förbedömningen är global per modell, så provet läser befintliga
    -- byggförsök och fyller bara på där premisserna annars inte håller: sonnet och opus har andel godkända minst
    -- 0,75 (eller okänd), så att sonnet är billigast på nivå 2 och opus på nivå 3.
    for x in select * from (values ('anthropic', son), ('anthropic', 'claude-opus-5-5')) z(prov, modell) loop
      select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
        into g_a, a_a from zeus_forsok where provider = x.prov and model = x.modell and uppgiftstyp = 'bygg';
      if a_a >= 3 and g_a < 0.75 * a_a then
        insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
        select p, 'bygg', case when x.modell = son then 2 else 3 end, x.prov, x.modell, 'godkand' from generate_series(1, 3 * a_a - 4 * g_a);
      end if;
    end loop;
    select count(*) filter (where provider = 'moonshot' and model = kim), count(*) filter (where provider = 'anthropic' and model = son)
      into n_k, n_s from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, greatest(n_k + 3 - n_s, 0));

    -- 1. Inga syskon som kör: samma val som i 226 (nivå 2: sonnet; lägsta nivå 3: opus), ingen upptagen leverantör.
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk1, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'niva')::int is distinct from 2
                        then 'nivå 2 gav inte sonnet: ' || v::text
                        when r ->> 'modell' is distinct from 'claude-opus-5-5' or (r ->> 'niva')::int is distinct from 3
                        then 'lägsta nivå 3 gav inte opus: ' || r::text
                        when v ? 'upptagna' or v ? 'upptagen_billigast' or r ? 'upptagna'
                        then 'upptagna leverantörer loggades utan syskon: ' || v::text else 'ok' end);

    -- 2. Del 3 bygger med anthropic: trappan väljer den billigaste lediga på samma nivå (kimi), inte en högre nivå.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'niva')::int is distinct from 2
                        then 'trappan valde inte kimi på nivå 2: ' || v::text
                        when v ->> 'upptagen_billigast' is distinct from 'anthropic/' || son
                          or (v ->> 'egen_modell') is distinct from 'false' or v -> 'upptagna' is distinct from '["anthropic"]'::jsonb
                        then 'valet loggade inte den upptagna leverantören: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Upptagen leverantör (227)%'
                        then 'valmotiveringen nämner inte den upptagna leverantören'
                        when (v ->> 'utforskning') is distinct from 'false' then 'trappans byte loggades som utforskning' else 'ok' end);

    -- 3. Del 2 bygger med moonshot också: ingen ledig modell på nivå 2. Ordern går inte till nivå 3 och stoppas inte;
    -- den väntar. Uppdraget är pending med nasta_forsok_at, ordern planerad, och orsaken loggas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                        then 'ordern väntade inte: ' || v::text
                        when (select status from agent_tasks where id = tk1) is distinct from 'pending'
                          or coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                             not between now() + interval '1 minute' and now() + interval '3 minutes'
                          or (select claimed_by from agent_tasks where id = tk1) is not null
                        then 'uppdraget lämnades inte tillbaka som väntande'
                        when (select status from zeus_byggorder where id = o1) is distinct from 'planerad'
                          or coalesce((select utfall from zeus_byggorder where id = o1), '') not like 'Väntar på en ledig leverantör (227)%'
                        then 'ordern är inte planerad med orsaken'
                        when not exists (select 1 from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_vantar'
                                          and data -> 'upptagna' ? 'moonshot' and data -> 'upptagna' ? 'anthropic')
                        then 'händelsen byggorder_forbedomning_vantar saknas'
                        when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                          or coalesce(v ->> 'orsak', '') like '%Ingen modell%'
                        then 'ordern stoppades i stället för att vänta'
                        when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true'
                          or (select f.steg from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1) is distinct from 2
                        then 'förbedömningens rad saknar väntan eller lämnade nivå 2' else 'ok' end);

    -- Med väntan av (bygge.vanta_pa) byggs ordern som i 226 med trappans val, och urvalet väntar inte.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    begin
      perform zeus_testhjalp_modellbevis_279('projekt');
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      av_fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                       or (v ->> 'vanta_av') is distinct from 'true'
                     then 'väntan av gav inte trappans val: ' || v::text
                     when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                          is not distinct from 'true' then 'väntan av gav en väntan' end;
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_delrollback' then av_fel := coalesce(av_fel, 'undantag: ' || sqlerrm); end if;
    end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    -- Väntetiden växer: 2, 4, 8 … minuter, högst 60. Den andra väntan ger 4 minuter.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'den andra förbedömningen väntade inte: ' || v::text
                    when (select f.val ->> 'vanta_nr' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                         is distinct from '2' then 'väntans nummer är inte 2'
                    when coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                         not between now() + interval '3 minutes' and now() + interval '5 minutes'
                    then 'den andra väntetiden är inte 4 minuter'
                    when zeus_byggorder_vantetid(1) <> interval '2 minutes' or zeus_byggorder_vantetid(3) <> interval '8 minutes'
                      or zeus_byggorder_vantetid(6) <> interval '60 minutes' or zeus_byggorder_vantetid(20) <> interval '60 minutes'
                    then 'väntetiden växer inte som 2, 4, 8 … högst 60 minuter' else 'ok' end);
    -- Taket, antal: med bygge.vanta_max_antal 2 byggs ordern vid den tredje förbedömningen som i 226, med trappans
    -- billigaste val fast dess leverantör är upptagen.
    update zeus_installningar set varde = '2' where nyckel = 'bygge.vanta_max_antal';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                      or (v ->> 'vantetak') is distinct from 'true'
                    then 'taket för antal väntor gav inte trappans val: ' || v::text
                    when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%taket för väntan är nått%'
                    then 'valmotiveringen nämner inte taket' else 'ok' end);
    -- Taket, tid: den första väntan i följden ligger 5 timmar bakåt (bygge.vanta_max_timmar 4): ordern byggs.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: en ny följd började inte med en väntan: ' || v::text end;
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '5 hours'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o1);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when not coalesce((v ->> 'bygg')::boolean, false) or (v ->> 'vantetak') is distinct from 'true'
                                 then 'taket för väntetid gav inte trappans val: ' || v::text else 'ok' end);
    -- Budget och tak (P2): den lediga modellen (kimi) ryms inte i orderns budget eller i sitt månadstak. Ordern väntar
    -- i stället för att fråga ägaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över budget gav inte väntan: ' || v::text end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över månadstaket gav inte väntan: ' || v::text end);
    delete from zeus_modell_budget;
    fel := coalesce(fel, case when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                              then 'ordern stoppades med en fråga i stället för att vänta' end);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when v ->> 'modell' is distinct from kim then 'kontroll: kimi valdes inte inom budget: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån (flash-lite på nivå 3,
    -- routad för koda-liten). På nivå 1 behålls det inte, och ordern väntar.
    update zeus_modell_formaga set niva = 3 where provider = 'gemini_vertex_eu' and model = fla;
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'gemini_vertex_eu', fla);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from fla
                  or (v ->> 'egen_modell') is distinct from 'true'
                then 'orderns eget lediga val behölls inte: ' || v::text end;
    -- Orderns eget val ryms inte i budgeten (0,40 kr): ordern väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.4, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'orderns eget val över budget gav inte väntan: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En utforskning på det egna valets nivå (3) byter bort det egna valet: egen_modell blir false. Kimi ligger på
    -- nivå 3 och är minst prövad: flash-lite får tre försök, och fler om det behövs för att ha fler än kimi
    -- (befintliga försök räknas, se ovan). Anthropic är upptagen, moonshot är ledig.
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    select count(*) filter (where provider = 'gemini_vertex_eu' and model = fla) into n_f from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 3, 'gemini_vertex_eu', fla, 'godkand' from generate_series(1, greatest(3, n_k - n_f + 1));
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    w := w || (case when v ->> 'modell' is distinct from fla or (v ->> 'utforskning') is distinct from 'false'
                      or (v ->> 'egen_modell') is distinct from 'true'
                    then 'procent åsidosatte det billigare verifierade egna valet: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_modell_formaga set niva = 1 where provider = 'gemini_vertex_eu' and model = fla;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true'
                              then 'orderns eget val under nivån behölls: ' || v::text end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'gemini_vertex_eu' and model = fla;
    res := res || coalesce(fel, 'ok');
    -- Ägarens val styr som förut, även när leverantören har ett syskon som kör (urvalet har redan prövat det).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 227: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or v ? 'upptagen_billigast' or (v ->> 'vanta') = 'true'
                        then 'ägarens val följdes inte: ' || v::text else 'ok' end);

    -- 5–7 med del 1 utan ägarval: del 4, som inte är ett syskon, och ordern själv. Del 1 (ny order i p) är ox:s motsvarighet.
    -- Från och med här förbedöms del 2 (o2), som inte har något ägarval.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o1, o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'pending', nasta_forsok_at = null where id in (tk1, tk2, tk3) and status <> 'pending';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    -- Kontroll: inget syskon kör, del 2 utforskar kimi.
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'kontroll: del 2 utforskade inte kimi: ' || v::text end;
    -- 5. Ett syskon med en aktiv körning men status planerad (del 3, moonshot): moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk3, (select forsok from agent_tasks where id = tk3), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || coalesce(fel, case when v ->> 'leverantor' = 'moonshot' or (v ->> 'utforskning') is distinct from 'false'
                                     then 'ett syskon med en aktiv körning räknades inte: ' || v::text else 'ok' end);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where byggorder_id = o3 and status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    -- 6. En order i ett annat projekt som bygger med moonshot är inget syskon: del 2 utforskar kimi.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'upptagna'
                        then 'en order i ett annat projekt räknades som syskon: ' || v::text else 'ok' end);
    -- 7. Ordern själv (del 2 bygger med moonshot) är inget syskon: kimi utforskas, och trappan väljer sonnet fast
    -- del 2:s egen bygg_leverantor är anthropic.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'ordern räknades som sitt eget syskon i utforskningen: ' || v::text
                        when r ->> 'modell' is distinct from son or r ? 'upptagen_billigast'
                        then 'ordern räknades som sitt eget syskon i trappan: ' || r::text else 'ok' end);

    -- Inget dödläge mellan två ordrar: del 2 (anthropic) och del 3 (moonshot) byggs samtidigt och förbedöms efter
    -- varandra. Båda bygger, med olika leverantörer, och ingen väntar på den andra.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk3, bed);
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or not coalesce((r ->> 'bygg')::boolean, false)
                    then 'en av två samtidiga ordrar väntade: ' || v::text || ' / ' || r::text
                    when v ->> 'leverantor' = r ->> 'leverantor' then 'två samtidiga ordrar fick samma leverantör'
                    else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 8. Låset: förbedömningen håller ett transaktionslås på projektet.
    res := res || (case when exists (select 1 from pg_locks l
                                      where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                        and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                        and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                        then 'ok' else 'förbedömningen tog inget lås på projektet' end);

    -- 9. Urvalet startar ett uppdrag igen efter en körning som väntade, men inte efter ett annat avbrott.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = fla where id = o2;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'vantar_leverantor'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startades inte igen efter en väntan' end;
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'runtime_fel'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                     then 'kontroll: del 2 startades igen efter ett fel'
                                     when zeus_moln_omforsokbar('vantar_leverantor')
                                     then 'väntan räknas som en utebliven start' else 'ok' end);

    -- Urvalet avgör väntan innan någon körning startas. Del 2 väntar (del 1 bygger med anthropic, del 3 med moonshot,
    -- del 2:s eget val är på nivå 1). Urvalet hoppar över del 2 så länge ingen leverantör på nivån är ledig och
    -- väntetiden inte har gått, och en väntande order tar ingen av projektets platser.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set forsok = forsok + 1 where id = tk2;  -- provets tidigare körningar gäller ett tidigare försök
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: del 2 väntade inte: ' || v::text
                when not zeus_byggorder_vantar(o2) then 'zeus_byggorder_vantar säger att del 2 inte väntar'
                when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end;
    -- Uppdragets egen nasta_forsok_at läggs bakåt, så att bara urvalets väntan (zeus_byggorder_vantar) prövas nedan.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = now() - interval '1 minute' where id = tk2;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end);
    -- En väntande order tar ingen plats: del 4 skapas fast tre delar är öppna (gränsen är tre).
    o4 := zeus_byggorder_nasta(p);
    w := w || (case when o4 is null or (select del_nr from zeus_byggorder where id = o4) <> 4
                    then 'del 4 skapades inte bredvid en väntande order' else 'ok' end);
    -- Moonshot blir ledig, men väntetiden (2 min) har inte gått: del 2 startas inte än.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o3, o4);
    update zeus_byggorder set klass='koda-stor',bygg_leverantor='moonshot',bygg_modell=kim where id=o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startades före väntetiden' end);
    -- Taket i urvalet: med bygge.vanta_max_antal 1 väntar del 2 inte längre, och urvalet startar den direkt.
    update zeus_installningar set varde = '1' where nyckel = 'bygge.vanta_max_antal';
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2 then 'urvalet startade inte del 2 när taket var nått' end);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    -- Väntetiden har gått (väntan för 10 minuter sedan): del 2 startas.
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '10 minutes'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o2);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                              then 'del 2 startades inte när moonshot blev ledig och väntetiden hade gått' end);
    -- Den lediga modellen ryms inte i del 2:s budget (3 kr): del 2 väntar kvar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                              then 'del 2 startades fast den lediga modellen inte ryms i budgeten' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Och omvänt: väntetiden har gått men ingen leverantör på nivån är ledig: del 2 startas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    w := w || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'del 2 startades fast ingen leverantör på nivån är ledig' else 'ok' end);
    -- Ägarens modellval gäller före väntan (210), och med väntan av väntar urvalet inte. Prövas i en återrullad
    -- deltransaktion, så att ägarvalet inte påverkar proven efter.
    fel := case when not zeus_byggorder_vantar(o2) then 'kontroll: del 2 väntar inte' end;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                   'Selftest 227: ägaren vill ha sonnet för del 2.');
      perform set_config('request.jwt.claims', '', true);
      fel := coalesce(fel, case when zeus_byggorder_vantar(o2) then 'del 2 väntar fast ägaren har valt modell' end);
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_delrollback' then fel := coalesce(fel, 'undantag: ' || sqlerrm); end if;
    end;
    w := w || coalesce(fel, 'ok');
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    av_fel := coalesce(av_fel, case when zeus_byggorder_vantar(o2) then 'urvalet väntar fast väntan är av' end);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';

    -- 10. Utan syskon och utan anropbar modell på nivån stoppar Zeus som förut med "Ingen modell".
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-fable-5-1');
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                          or coalesce(v ->> 'orsak', '') not like 'Teknisk väntan:%'
                          or not (v ? 'checkpoint')
                        then 'stoppet Ingen modell ändrades: ' || v::text else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'utan syskon som kör: samma nivå och val som i 226'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'upptagen leverantör: trappan väljer den billigaste lediga på samma nivå och loggar det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'ingen ledig modell på nivån: ordern väntar (pending, planerad, orsak), stoppas inte och går inte till en högre nivå'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån, annars väntar ordern'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'ägarens val styr som förut'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'ett syskon med en aktiv körning men status planerad räknas som upptaget (226:202)'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'en order i ett annat projekt är inget syskon'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'ordern själv är inget syskon, varken i utforskningen eller i trappan'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'urvalet startar uppdraget igen efter en väntan men inte efter ett annat avbrott'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := '279: utan verifierad kapabel modell väntar tekniskt med checkpoint, utan affärsfråga'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'väntetiden växer (2, 4, 8 … högst 60 min) och väntans nummer sparas'; ok := w[1] = 'ok'; detalj := w[1]; return next;
  test := 'taket: efter bygge.vanta_max_antal väntor byggs ordern med trappans val (som i 226)'; ok := w[2] = 'ok'; detalj := w[2]; return next;
  test := 'taket: efter bygge.vanta_max_timmar sedan första väntan byggs ordern med trappans val'; ok := w[3] = 'ok'; detalj := w[3]; return next;
  test := 'budget: en ledig modell över budget eller månadstak ger väntan, ingen fråga'; ok := w[4] = 'ok'; detalj := w[4]; return next;
  test := 'budget: orderns eget val över budget ger väntan'; ok := w[5] = 'ok'; detalj := w[5]; return next;
  test := '279: gammal utforskningsprocent får inte byta bort ett billigare verifierat eget val'; ok := w[6] = 'ok'; detalj := w[6]; return next;
  test := 'inget dödläge: två samtidiga ordrar bygger med olika leverantörer'; ok := w[7] = 'ok'; detalj := w[7]; return next;
  test := 'platser: en väntande order tar ingen av projektets platser'; ok := w[8] = 'ok'; detalj := w[8]; return next;
  test := 'urvalet avgör väntan: ingen körning under väntan, start först när en leverantör är ledig och väntetiden gått'; ok := w[9] = 'ok'; detalj := w[9]; return next;
  test := 'ägarens modellval gäller före väntan i urvalet (210)'; ok := w[10] = 'ok'; detalj := w[10]; return next;
  test := 'bygge.vanta_pa av: trappans val som i 226 och ingen väntan i urvalet'; ok := av_fel is null; detalj := av_fel; return next;
  test := 'rättigheter: förbedömningen bara för service_role, självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_nasta_bygge()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_upptagna(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_trappan_227()', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;

alter function public."zeus_selftest_trappan_227"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_utforska_226()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; tk3 uuid; msg text; i int; fel text;
  v_tal int; n_s int; g_s int; n_k int; a_n int; n_o0 int; n_h0 int; n_k0 int; n_s0 int;
  x record;
  byggs_fel text;
  start_fel text;
  stopp_fel text;
  kid uuid;
  lock_fel text;
  kapp_fel text;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  res text[] := array[]::text[];
  m text[] := array[]::text[];
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 226: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    -- Isolate nonterminal Zeus control tasks, including resumable approved
    -- waiting_approval tasks. This is inside the existing exception rollback:
    -- no real task is cancelled after the selftest returns.
    -- Fail closed outside a quiescent maintenance window. The SHARE lock
    -- fences worker registration/activation; setting row locks fence cloud-on.
    if not pg_try_advisory_xact_lock(hashtext('zeus_selftest_226_maintenance')) then
      raise exception 'selftest226_maintenance_busy';
    end if;
    lock table agent_workers in share mode nowait;
    perform 1 from zeus_installningar where nyckel = 'exekverare.molnet' for share nowait;
    if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, true)
       or exists(select 1 from agent_workers where enabled and name <> 'zeus-cloud')
       or exists(select 1 from zeus_moln_korningar where status in ('begard','startad'))
       or exists(select 1 from agent_tasks where status in ('claimed','running') and claimed_by is not null) then
      raise exception 'selftest226_requires_quiescent_maintenance';
    end if;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    -- Only Zeus control work competes in zeus_moln_nasta_uppdrag. Do not lock
    -- unrelated workspace tasks. NOWAIT refuses an already locked task row.
    perform 1 from agent_tasks where workspace_id = (select id from zeus_workspaces where slug = 'zeus')
      and status in ('pending', 'claimed', 'running', 'waiting_approval') for update nowait;
    update agent_tasks set status = 'cancelled'
      where status in ('pending', 'claimed', 'running', 'waiting_approval')
        and workspace_id = (select id from zeus_workspaces where slug = 'zeus');
    -- The 36 cases below deliberately compare the original Sonnet/Kimi
    -- fixtures. Live credentials for additional providers must not silently
    -- add cheaper candidates to that controlled comparison. This assignment
    -- is INSIDE the existing rollback block; real workspace policy and all
    -- provider-neutral runtime selectors remain unchanged after the test.
    update zeus_workspaces set tillatna_leverantorer =
      array['anthropic','moonshot','gemini_vertex_eu'] where slug = 'projekt';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Utforskning självtest 226', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/226')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 226: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null then
      raise exception 'provet fick inte tre ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100 where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Underlaget: sonnet 5 avslutade byggförsök, kimi 2 (ett godkänt, ett som slog i tidsgränsen). Kimi har också
    -- 10 granskningar, som inte är byggförsök och inte räknas.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'godkand', null from generate_series(1, 5)
    union all select p, 'bygg', 2, 'moonshot', kim, 'godkand', null
    union all select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans'
    union all select p, 'granska', 2, 'moonshot', kim, 'godkand', null from generate_series(1, 10);
    if (select count(*) from zeus_forsok where order_id in (o1, o2, o3)) <> 0 then
      raise exception 'ordrarna har redan försök';
    end if;
    -- Befintliga byggförsök (i drift finns redan avslutade försök). Räkningen i förbedömningen är global per modell,
    -- så provet läser antalen och jämför relativt. Det fyller bara på där provets premisser annars inte håller; i en
    -- tom databas läggs inget till. Premisserna: kimi och sonnet har andel godkända minst 0,75 (eller okänd), så att
    -- sonnet är billigast per godkänt och kimi kan bli det i provet med lika många försök; kimi har fler försök än
    -- opus och haiku; sonnet har minst 3 fler än kimi.
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) filter (where model = kim), count(*) filter (where model = 'claude-opus-5-5'),
           count(*) filter (where model = 'claude-haiku-5-5')
      into n_k0, n_o0, n_h0 from zeus_forsok
     where uppgiftstyp = 'bygg' and ((provider = 'moonshot' and model = kim) or (provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-haiku-5-5')));
    if n_k0 <= greatest(n_o0, n_h0) then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans' from generate_series(1, greatest(n_o0, n_h0) - n_k0 + 1);
      n_k0 := greatest(n_o0, n_h0) + 1;
    end if;
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) into n_s0 from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if n_s0 < n_k0 + 3 then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, n_k0 + 3 - n_s0);
      n_s0 := n_k0 + 3;
    end if;

    -- (a) 0 %: alltid billigast
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son then '0 % valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades inte som false'
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'false' then 'förbedömningens rad saknar utforskning false'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Billigast per godkänt resultat: anthropic/' || son || '%'
                        then 'valmotiveringen säger inte billigast' else 'ok' end);

    -- Gränsen: talet ur orderns id (189/190) avgör. Procent = talet utforskar inte, talet + 1 gör det. Prövas för alla
    -- tre ordrarna, så att ett annat tal (en annan hash) inte råkar ge samma utfall.
    fel := null;
    for x in select * from unnest(array[o1, o2, o3], array[tk1, tk2, tk3]) as z(o, t) loop
      v_tal := abs(('x' || substr(md5(x.o::text), 1, 7))::bit(28)::int) % 100;
      update zeus_installningar set varde = to_jsonb(v_tal) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || v_tal || ' (= orderns tal) utforskade: ' || coalesce(v ->> 'modell', v::text) end);
      update zeus_installningar set varde = to_jsonb(v_tal + 1) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || (v_tal + 1) || ' (orderns tal + 1) utforskade inte: ' || coalesce(v ->> 'modell', v::text) end);
    end loop;
    res := res || coalesce(fel, 'ok');

    -- (b) 100 %: den minst prövade modellen på steget, loggat. Orderns granskare är från Moonshot före valet, så
    -- granskaren måste bytas till en annan leverantör än den utforskade byggaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'moonshot', granskare_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' is distinct from 'anthropic' or v ->> 'modell' is distinct from son then '100 % valde ' || coalesce((v ->> 'leverantor') || '/' || coalesce(v ->> 'modell', v::text), v::text)
                        when (v ->> 'niva')::int is distinct from 2 then 'utforskningen lämnade steget'
                        else 'ok' end);
    res := res || (case when (v->>'utforskning') is distinct from 'false'
                          or v ? 'utforskning_provade' or v ? 'utforskning_billigast'
                        then 'listordning/procent gav ett icke-objektivt modellval: '||v::text
                        when not exists(select 1 from agent_events e where e.task_id=tk1 and e.event_type='modellval'
                          and e.data->>'source'='forbedomning' and e.data->'selected'->>'modell'=son)
                        then 'det faktiska objektiva modellvalet saknar sparad motivering'
                        when (select bygg_leverantor||'/'||bygg_modell from zeus_byggorder where id=o1)
                          is distinct from 'anthropic/'||son then 'sparad byggare skiljer sig från objektivt val'
                        when coalesce(v->>'granskare','anthropic/') like 'anthropic/%'
                        then 'frivillig granskare följer inte den bevarade andra-leverantörspreferensen'
                        when v->>'granskare_leverantor' is distinct from (select granskare_leverantor from zeus_byggorder where id=o1)
                          or v->>'granskare_modell' is distinct from (select granskare_modell from zeus_byggorder where id=o1)
                        then 'svaret anger inte orderns granskare' else 'ok' end);
    -- Förbedömningen håller ett transaktionslås på projektet (samtidiga förbedömningar av syskon körs en i taget).
    lock_fel := case when not exists (select 1 from pg_locks l
                                       where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                         and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                         and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                     then 'förbedömningen tog inget lås på projektet' end;

    -- (e) utforskningsmodellen ryms inte i budgeten (3 kr kvar): billigast, inget stopp
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över budget valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when (v->>'prognos_sek')::numeric>(v->>'kvar_sek')::numeric
                          or not zeus_modell_inom_tak(v->>'leverantor',v->>'modell',(v->>'prognos_sek')::numeric)
                        then 'objektivt val överskrider orderbudget eller månadstak' else 'ok' end);
    -- (e) gränsen: kvar är exakt utforskningsmodellens prognos: den ryms och väljs
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = zeus_modell_prognos_tokens_sek('anthropic', son, 200000, 3000) where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (v ->> 'kvar_sek')::numeric is distinct from (v ->> 'prognos_sek')::numeric
                        then 'kontroll: kvar är inte lika med prognosen: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'prognos lika med kvar utforskade inte: ' || v::text else 'ok' end);
    -- (e) negativt: inget ryms (2 kr kvar): Zeus stoppar som förut med det billigaste valet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      fel := case when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes över budget: ' || v::text
                  when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: anthropic/' || son || '%'
                  then 'stoppet gäller inte det billigaste valet: ' || coalesce(v ->> 'orsak', v::text) end;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    res := res || coalesce(fel, 'ok');
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (e) utforskningsmodellens månadstak nås: billigast, inget stopp
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över månadstaket valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when (v->>'prognos_sek')::numeric>(v->>'kvar_sek')::numeric
                          or not zeus_modell_inom_tak(v->>'leverantor',v->>'modell',(v->>'prognos_sek')::numeric)
                        then 'objektivt val överskrider orderbudget eller månadstak' else 'ok' end);
    delete from zeus_modell_budget;

    -- (f) bara en kandidat på steget (kimi flyttad till nivå 3): billigast, ingen utforskning
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'en kandidat gav ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'en kandidat loggades som utforskning: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;

    -- Alla avslutade byggförsök räknas, även fel och tidsgräns: kimi med så många till som slog i tidsgränsen att den
    -- har 7 fler än sonnet (10 i en tom databas) är mer prövad än sonnet. Då är den minst prövade det billigaste
    -- valet, och det är ingen utforskning.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans226' from generate_series(1, n_s0 - n_k0 + 7);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'fel och tidsgräns räknades inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod' or v ? 'utforskning_billigast'
                        then 'samma modell som det billigaste loggades som utforskning: ' || v::text else 'ok' end);
    delete from zeus_forsok where provider = 'moonshot' and model = kim and felsignatur = 'tidsgrans226';

    -- Försöken räknas per modell, inte per leverantör: opus (anthropic, färre försök än kimi; inga i en tom databas)
    -- på steget är minst prövad fast anthropic har fler försök än moonshot.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-opus-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                          or v ? 'utforskning_provade'
                        then 'försöken räknades inte per modell: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 3 where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Samma villkor som vanliga valet: en anropbar modell utan kodroutning, eller som inte går via api, prövas inte.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-haiku-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son then 'modell utan kodroutning: ' || coalesce(v ->> 'modell', v::text) end;
    update zeus_modell_formaga set vag = 'agent' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'anthropic', 'claude-haiku-5-5');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when v ->> 'modell' is distinct from son then 'modell utan api: ' || coalesce(v ->> 'modell', v::text) end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_modell_formaga set niva = 1, vag = 'api' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    res := res || coalesce(fel, 'ok');

    -- (c) negativt: ett godkänt försök på ordern gör den inte till ett omförsök: utforskar
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'godkand');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'ett godkänt försök stoppade utforskningen: ' || coalesce(v ->> 'modell', v::text) else 'ok' end);
    -- (c) omförsök efter ett försök som slog i tidsgränsen (fel, inte underkänt): utforskar inte heller
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'fel', 'tidsgrans');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'omförsöket efter tidsgränsen utforskade: ' || v::text else 'ok' end);
    -- (c) omförsök efter ett underkänt försök: trappan styr (samma val som med 0 %)
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'omförsöket utforskade: ' || v::text
                        when (v ->> 'modell', v ->> 'niva') is distinct from (r ->> 'modell', r ->> 'niva')
                        then 'omförsöket följde inte trappan: ' || v::text || ' mot ' || r::text else 'ok' end);

    -- (c) en rättningsorder vars föregående order har ett underkänt försök utforskar inte (del 1 pekar på del 2)
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = o2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (r ->> 'utforskning') is distinct from 'false' then 'kontroll: del 1 utan kedja utforskade inte: ' || r::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'rättningsordern utforskade: ' || v::text else 'ok' end);

    -- (d) ägarens modellval gäller före utforskningen
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_beslut_overstyr('forbedomning', (select max(id) from zeus_byggorder_forbedomning where order_id = o3)::text,
                              jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                              'Selftest 226: ägaren vill ha opus för delen.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from 'claude-opus-5-5' then 'ägarens val gällde inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or not v ? 'agarval'
                        then 'ägarens val loggades som utforskning: ' || v::text else 'ok' end);

    -- Utforskningen väljer aldrig en leverantör som har ett syskon som bygger, granskas eller körs. Del 3 bygger med
    -- moonshot: del 1 (100 %) får trappans val i stället för kimi, och byggs inte bredvid ett moonshot-bygge.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 227: del 3 bygger med moonshot, så dess ägarval för nästa försök sätts också till moonshot. Ägarvalet från
    -- prov (d) (opus) skulle annars göra anthropic upptaget, och sedan 227 väntar del 1 när båda leverantörerna på
    -- nivån är upptagna.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: del 3 bygger med kimi.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' = 'moonshot' then 'utforskningen valde moonshot bredvid ett moonshot-bygge: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'trappans val gällde inte: ' || v::text else 'ok' end);
    -- Del 3 granskas med en annan leverantör men ägaren har valt moonshot för dess nästa försök: moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = 'gemini-3.5-flash-lite' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 3.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'syskonets ägarval räknades inte som upptaget: ' || v::text end;
    -- Kontroll: del 3 kör inte (planerad): kimi utforskas som förut.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                     then 'kontroll: ett syskon som inte kör hindrade utforskningen: ' || v::text else 'ok' end);

    -- Lika många försök: billigast per godkänt resultat. Sonnet får så många underkända att kimi blir billigast per
    -- godkänt, och kimi lika många avslutade försök som sonnet. Den minst prövade är då trappans val, alltså ingen
    -- utforskning; med en annan ordning vid lika (t.ex. prognosen) hade sonnet valts.
    select count(*), count(*) filter (where resultat = 'godkand') into n_s, g_s from zeus_forsok
     where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod' from generate_series(1, 2 * g_s);
    n_s := n_s + 2 * g_s;
    select count(*) into n_k from zeus_forsok
     where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, n_s - n_k);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when r ->> 'modell' is distinct from kim then 'kontroll: kimi är inte billigast per godkänt: ' || r::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'false'
                        then 'lika många försök gav inte den billigaste (som då inte är utforskning): ' || v::text else 'ok' end);

    -- Molnets urval (zeus_moln_nasta_bygge) med ägarens modellval. Del 1 granskas med anthropic; del 2 är äldst och
    -- väntar på att starta; del 3 har ingen byggare (utanför provet, som i 224). Sökvägarna krockar inte.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son, created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = 'gemini-3.5-flash-lite' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval och utan lagrad modell startar ordern inte (kravet på en användbar modell gäller som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 utan modell och utan ägarval valdes' end;
    -- Utan ägarval och med en lagrad modell som inte kan anropas startar ordern inte heller (som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'deepinfra', bygg_modell = 'moonshotai/Kimi-K3' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                          then 'del 2 med en lagrad modell som inte kan anropas valdes' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval oförändrat: samma leverantör som syskonet väntar, en annan startar.
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid samma leverantör utan ägarval'
                    when not zeus_modell_anropbar('gemini_vertex_eu', 'gemini-3.5-flash-lite') then 'provets granskare kan inte anropas'
                    else 'ok' end);
    -- Samma med ett syskon som bygger (status byggs) i stället för granskas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    byggs_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid ett syskon som bygger med samma leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 med en annan leverantör startade inte (kontroll)' else 'ok' end);
    -- Ägarval till syskonets leverantör (del 2 har kvar moonshot i bygg_leverantor): del 2 väntar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till syskonets leverantör startade del 2' else 'ok' end);
    -- Ägarval till en annan leverantör (del 2 har anthropic i bygg_leverantor, som syskonet): del 2 startar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'ägarval till en annan leverantör startade inte del 2' else 'ok' end);
    -- Ägarval till en modell som inte kan anropas (ingen nyckel för deepinfra): del 2 startar inte.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'deepinfra', 'modell', 'moonshotai/Kimi-K3'),
                                 'Selftest 226: ägaren vill ha deepinfra för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') then 'provets modell kan anropas'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till en modell som inte kan anropas startade del 2'
                    else 'ok' end);
    -- Ett syskon som granskas spärrar med den leverantör som faktiskt kör. Del 1 granskas med anthropic och ägaren
    -- har valt moonshot för dess nästa försök; del 2 (ägarval anthropic) väntar ändå.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 2.');
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'del 2 startade bredvid en anthropic-körning som ägaren överstyrt för nästa försök' else 'ok' end);
    -- Del 1 granskas med moonshot men ägaren har valt anthropic för nästa försök: del 2 (anthropic) väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'syskonets ägarval till samma leverantör räknades inte' else 'ok' end);
    -- Kontroll: del 1 granskas med moonshot och ägarvalet är moonshot: del 2 startar. Ett syskon som inte kör
    -- (planerad, anthropic) spärrar inte, oavsett ägarval.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1 igen.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startade inte bredvid ett syskon med en annan leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                 then 'ett syskon som inte kör spärrade del 2' else 'ok' end);
    -- Modelldelen av den effektiva byggaren: ägarens val är en modell hos samma leverantör (opus) som inte kan
    -- anropas, medan orderns egen modell (sonnet) kan det. Del 1 granskas med moonshot.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'kontroll: del 2 med opus startade inte' end;
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model = 'claude-opus-5-5';
    m := m || coalesce(fel, case when zeus_modell_anropbar('anthropic', 'claude-opus-5-5') then 'kontroll: opus kan fortfarande anropas'
                                 when not zeus_modell_anropbar('anthropic', son) then 'kontroll: sonnet kan inte anropas'
                                 when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'ägarens modell som inte kan anropas startade del 2' else 'ok' end);
    update zeus_model_prices set aktiv = true where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Starten använder den effektiva byggaren. Del 2 har ingen lagrad modell och en granskare från moonshot; ägaren
    -- har valt kimi. Del 1 kör inte. Urvalet väljer del 2, och molnets start ger kimi med en granskare från en
    -- annan leverantör, skrivet i ordern.
    -- Utgångsläge som i 188:s självtest: bara zeus-cloud påslagen, växeln och molnet på, inget anrop till GitHub.
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null
      and workspace_id = (select id from zeus_workspaces where slug = 'zeus');
    update agent_workers set enabled = false where enabled;
    if exists (select 1 from agent_workers where name = 'zeus-cloud') then
      update agent_workers set enabled = true where name = 'zeus-cloud';
    else
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null, vald_at = '2000-01-01',
           valmotivering = 'Selftest 226: tidigare val.',
           granskare_leverantor = 'moonshot', granskare_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                          then 'del 2 utan lagrad modell men med ägarval valdes inte' end);
    -- Säkert stopp: ägarens val går inte längre att använda när körningen startar. Körningen avbryts före start.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov226'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    kid := zeus_moln_begar_intern();
    if start_fel is null and (select byggorder_id from zeus_moln_korningar where id = kid) is distinct from o2 then
      start_fel := 'ingen körning begärdes för del 2: ' || coalesce(zeus_moln_bygghinder(), 'inget hinder');
    end if;
    update zeus_model_prices set aktiv = false where provider = 'moonshot' and model = kim;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4226);
    exception when others then
      stopp_fel := 'starten kastade i stället för att avbryta: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    -- Starten av ordern (zeus_byggorder_starta) nekar också ett ägarval som inte kan användas.
    begin
      perform zeus_byggorder_starta(o2);
      stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta startade ordern med ett ägarval som inte kan anropas');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägarens modellval%' then
        stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta nekade av fel orsak: ' || sqlerrm);
      end if;
    end;
    stopp_fel := coalesce(stopp_fel, case when v is not null then 'starten gav en order fast ägarens val inte kan anropas: ' || v::text
                      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
                           is distinct from 'avbruten:stoppad_fore_start:byggare'
                      then 'körningen avbröts inte före start: '
                           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
                      when (select status from zeus_byggorder where id = o2) <> 'planerad'
                        or (select status from agent_tasks where id = tk2) <> 'pending'
                      then 'ordern eller uppdraget startade' end);
    update zeus_model_prices set aktiv = true where provider = 'moonshot' and model = kim;
    -- Ägaren byter val efter urvalet till en leverantör som ett syskon bygger med: starten avbryts (211:s spärr).
    kid := zeus_moln_begar_intern();
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren byter till sonnet för del 2.');
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4228);
    exception when others then
      kapp_fel := 'starten kastade: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    kapp_fel := coalesce(kapp_fel, case
      when v is not null then 'starten gav en order bredvid ett syskon med samma leverantör: ' || v::text
      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
           is distinct from 'avbruten:stoppad_fore_start:leverantor'
      then 'körningen avbröts inte för leverantören: '
           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern startade' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Kontroll: syskonet kör inte, samma val startar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2 igen.');
    perform set_config('request.jwt.claims', '', true);
    -- Nu går valet att använda: starten ger den effektiva byggaren och granskaren.
    kid := zeus_moln_begar_intern();
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4227);
    exception when others then
      start_fel := coalesce(start_fel, 'starten kastade: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case
      when v is null then 'starten gav ingen order'
      when v #>> '{bygg,leverantor}' is distinct from 'moonshot' or v #>> '{bygg,modell}' is distinct from kim
      then 'starten gav inte ägarens modell: ' || v::text
      when coalesce(v #>> '{granskare,leverantor}', 'moonshot') = 'moonshot' or v #>> '{granskare,modell}' is null
      then 'granskaren är inte från en annan leverantör: ' || v::text
      when (select bygg_leverantor || '/' || bygg_modell || ':' || status from zeus_byggorder where id = o2)
           is distinct from 'moonshot/' || kim || ':byggs'
      then 'ordern fick inte den effektiva byggaren'
      when (select granskare_leverantor from zeus_byggorder where id = o2) is distinct from v #>> '{granskare,leverantor}'
      then 'orderns granskare stämmer inte med starten'
      when not exists (select 1 from agent_events where event_type = 'byggorder_agarval_startad' and data ->> 'order' = o2::text)
      then 'händelsen byggorder_agarval_startad saknas'
      when coalesce((select valmotivering from zeus_byggorder where id = o2), '') not like 'Ägarens val (226, överstyrning %): moonshot/' || kim || '%'
        or (select vald_at from zeus_byggorder where id = o2) is distinct from now()
      then 'orderns valmotivering och vald_at anger inte ägarens val: '
           || coalesce((select valmotivering from zeus_byggorder where id = o2), 'tom') end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) 0 %: alltid billigast, utforskning false loggas'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := '279: ändrad procent/hash får inte ersätta billigare verifierad modell'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := '279: 100 procent äldre utforskning väljer fortfarande objektivt billigast'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := '279: faktisk objektiv tilldelning sparas med motivering och frivillig granskare'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := '(e) utforskningsmodellen över budget: billigast i stället, inget stopp'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := '(e) gränsen: prognos lika med kvar ryms'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := '(e) negativt: ryms inte heller det billigaste stoppar Zeus som förut'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := '(e) utforskningsmodellens månadstak nås: billigast i stället, inget stopp'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := '(f) bara en kandidat på steget: billigast, ingen utforskning'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'fel och tidsgräns räknas som prövade; samma modell som billigast är ingen utforskning'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := '279: färre försök ger ingen förtur före förväntad kostnad'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'samma villkor: utan kodroutning eller utan api prövas modellen inte'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := '279: tidigare godkänt försök åsidosätter inte objektiv urvalsregel'; ok := res[13] = 'ok'; detalj := res[13]; return next;
  test := '(c) omförsök efter ett försök som slog i tidsgränsen: ingen utforskning'; ok := res[14] = 'ok'; detalj := res[14]; return next;
  test := '(c) omförsök efter ett underkänt försök: trappan styr, ingen utforskning'; ok := res[15] = 'ok'; detalj := res[15]; return next;
  test := '(c) rättningsorder: ett underkänt försök på föregående order hindrar utforskningen'; ok := res[16] = 'ok'; detalj := res[16]; return next;
  test := '(d) ägarens modellval gäller före utforskningen'; ok := res[17] = 'ok'; detalj := res[17]; return next;
  test := 'upptagen leverantör: ett syskon som bygger med leverantören utforskas inte'; ok := res[18] = 'ok'; detalj := res[18]; return next;
  test := 'upptagen leverantör: syskonets ägarval räknas, ett syskon som inte kör hindrar inte'; ok := res[19] = 'ok'; detalj := res[19]; return next;
  test := 'lika många försök: billigast per godkänt resultat'; ok := res[20] = 'ok'; detalj := res[20]; return next;
  test := 'molnet: utan ägarval oförändrat, samma leverantör som ett syskon som granskas väntar'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: samma leverantör som ett syskon som bygger väntar'; ok := byggs_fel is null; detalj := byggs_fel; return next;
  test := 'molnet: utan ägarval oförändrat, en annan leverantör startar'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: ägarval till syskonets leverantör väntar'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: ägarval till en annan leverantör startar bredvid syskonet med den ursprungliga'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: ägarval till en modell som inte kan anropas startar inte'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'molnet: ett syskon som kör spärrar med sin faktiska leverantör, även när ägaren valt en annan för nästa försök'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: ett syskon som kör spärrar också med sitt ägarval för nästa försök'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'molnet: kontroll, annan leverantör startar och ett syskon som inte kör spärrar inte'; ok := m[8] = 'ok'; detalj := m[8]; return next;
  test := 'molnet: modelldelen av ägarvalet, en modell hos samma leverantör som inte kan anropas startar inte'; ok := m[9] = 'ok'; detalj := m[9]; return next;
  test := 'molnet: modellkravet med den effektiva byggaren (utan modell och ägarval väljs ordern inte, med ägarval väljs den); starten ger ägarens modell och en granskare från en annan leverantör'; ok := start_fel is null; detalj := start_fel; return next;
  test := 'molnet: går ägarens val inte att använda vid starten avbryts körningen före start'; ok := stopp_fel is null; detalj := stopp_fel; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := lock_fel is null; detalj := lock_fel; return next;
  test := 'molnet: ett ägarval som byts efter urvalet till ett syskons leverantör avbryter starten'; ok := kapp_fel is null; detalj := kapp_fel; return next;
  test := '(g) rättigheter: förbedömningen och molnets start bara för service_role, byggaren och självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_starta(uuid,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_bygge_start(uuid,bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_bygge_start(uuid,bigint)', 'execute');
  detalj := null; return next;
  test := 'inställningen: bygge.modell_utforska_procent finns med standard 10 och max 50';
  ok := exists (select 1 from zeus_installningar where nyckel = 'bygge.modell_utforska_procent' and standard = '10'::jsonb and max = 50);
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;

alter function public."zeus_selftest_utforska_226"() owner to "postgres";

do $drop699$
declare pending text[] := array['public."zeus_byggorder_krav_niva_280"(p_order uuid)','public."zeus_byggorder_niva_ok_280"(p_order uuid, p_provider text, p_model text)','public."zeus_byggorder_resurshinder_280"(p_order uuid, p_egen uuid)']; signature text; remaining text[]; progressed boolean;
begin
 loop
  remaining := array[]::text[]; progressed := false;
  foreach signature in array pending loop
   begin execute 'drop function ' || signature || ' restrict'; progressed := true;
   exception when dependent_objects_still_exist then remaining := array_append(remaining,signature);
   end;
  end loop;
  exit when cardinality(remaining)=0;
  if not progressed then raise exception '699 recovery has external dependencies; stop'; end if;
  pending := remaining;
 end loop;
end $drop699$;

do $guard699$ declare actual jsonb; begin
select x into actual from (select jsonb_build_object('database',x->'database','scope',x->'scope',
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',f->'name','args',f->'args','owner',f->'owner',
 'acl',f->'acl','definition',md5(f->>'definition')) order by (f->>'name') collate "C",f->>'args') from jsonb_array_elements(x->'functions') f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(jsonb_build_object('name',i->'name','owner',i->'owner',
 'definition',md5(i->>'definition')) order by (i->>'name') collate "C") from jsonb_array_elements(x->'indexes') i),'[]'::jsonb)) from (with f as (
 select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) args,
  pg_get_functiondef(p.oid) definition, pg_get_userbyid(p.proowner) owner,
  p.proacl::text acl,
  coalesce((select jsonb_agg(jsonb_build_object('grantee',case when a.grantee=0 then 'PUBLIC' else pg_get_userbyid(a.grantee) end,
    'grantor',pg_get_userbyid(a.grantor),'grantable',a.is_grantable) order by a.grantee,a.grantor,a.is_grantable)
    from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a), '[]'::jsonb) grants
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f' and p.proname in ('claim_next_task_ws','claim_specific_task_ws','zeus_byggorder_egen_modell','zeus_byggorder_forbedomning_spara','zeus_byggorder_forbedomning_underlag','zeus_byggorder_formaga_vanta_279','zeus_byggorder_fri_modell','zeus_byggorder_krav_niva_280','zeus_byggorder_niva_ok_280','zeus_byggorder_omval','zeus_byggorder_resurshinder_280','zeus_byggorder_scope_revision_279','zeus_byggorder_valj_auto','zeus_byggorder_vantar','zeus_edge_read_secret_bunden','zeus_fore261_selftest_nasta_atgard_251','zeus_granskare_kandidater','zeus_granskare_valbar','zeus_modell_forslag','zeus_modell_ranking','zeus_modell_valbar','zeus_modellanslutning_gate_intern_279','zeus_modellanslutning_opgate_intern_279','zeus_modellanslutning_reserv','zeus_moln_begar_intern','zeus_moln_bygge_start','zeus_moln_nasta_bygge','zeus_selftest_byggorder_budget_229','zeus_selftest_incidenter_261','zeus_selftest_modellval_anropbar','zeus_selftest_modellval_uppgift','zeus_selftest_openai_aistudio_244','zeus_selftest_personuppgifter_228','zeus_selftest_trappan_227','zeus_selftest_utan_sparr_241','zeus_selftest_utforska_226','zeus_testhjalp_modellbevis_279','zeus_testhjalp_projekt_nycklar','zeus_utredning_valj_modell')
), i as (
 select c.relname name, pg_get_indexdef(c.oid) definition, pg_get_userbyid(c.relowner) owner
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='i' and c.relname in ('zeus_vaxel_aktiv_modell_279','zeus_vaxel_rollbevis_279')
)
select jsonb_build_object('database',current_database(), 'scope','{"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}'::jsonb,
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',proname,'args',args,'definition',definition,
   'owner',owner,'acl',acl,'grants',grants) order by proname,args) from f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(to_jsonb(i) order by name) from i),'[]'::jsonb))) q(x)) q(x);
if actual is distinct from '{"database": "postgres", "functions": [{"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[]", "definition": "f011422d7a89994caf2e5611537896f3", "name": "claim_next_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[], p_task_id uuid", "definition": "d4a00a328538a227f491b4ac9423f114", "name": "claim_specific_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "14d0def66ee6bdd3c0b2be99ae8e53c9", "name": "zeus_byggorder_egen_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_bedomning jsonb", "definition": "03a1b171fbecf2d011d0788e1bc6e848", "name": "zeus_byggorder_forbedomning_spara", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid", "definition": "565e07283d716388600657531bcf5885", "name": "zeus_byggorder_forbedomning_underlag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_task uuid, p_checkpoint jsonb", "definition": "cfb0106c9cdd77e3beda8c0123fc1803", "name": "zeus_byggorder_formaga_vanta_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "ccc32abd7d49bbd3a68d9d09e0502a4a", "name": "zeus_byggorder_fri_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fd78a7e26664bb01c8906e1ceefb9899", "name": "zeus_byggorder_omval", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "o zeus_byggorder", "definition": "03d4307305622f5f65b4346dcc86eccb", "name": "zeus_byggorder_scope_revision_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "c1cb177c37d7b3b107180876ddcca73a", "name": "zeus_byggorder_valj_auto", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "6017c658804a73b3c7f01f995895e4a8", "name": "zeus_byggorder_vantar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_workspace text, p_kind text, p_secret uuid, p_set_at timestamp with time zone", "definition": "428cfe3e9c2d44bf181930d7120b33ac", "name": "zeus_edge_read_secret_bunden", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fca083bb40c3529bdb14e0c572c9ddeb", "name": "zeus_fore261_selftest_nasta_atgard_251", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3db4f97dff964ea6b8c8292000ac2578", "name": "zeus_granskare_kandidater", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_provider text, p_model text", "definition": "0d6c8a3a2e357557f065bd43517fcc6b", "name": "zeus_granskare_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}", "args": "p_klass text", "definition": "be7069192ecefc04a96d3218286f2fb3", "name": "zeus_modell_forslag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text, p_klass text, p_tools boolean", "definition": "70bccef08723660809fa065b1875c662", "name": "zeus_modell_ranking", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_klass text, p_provider text, p_model text", "definition": "5d0d0c7ff07ed3c14985f3c369b40178", "name": "zeus_modell_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_provider text, p_model text, p_probe uuid", "definition": "7f18d3a41795c8a44e8201756331bbe7", "name": "zeus_modellanslutning_gate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_task uuid, p_idempotency_key text", "definition": "31c07ca3f99d736ea3c121bb840856b4", "name": "zeus_modellanslutning_opgate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_klass text, p_failed_anrop uuid", "definition": "3b32825e09652570ba4f1ca666ccc193", "name": "zeus_modellanslutning_reserv", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "47b51725cfbcdd691691429d29e88f6f", "name": "zeus_moln_begar_intern", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_korning uuid, p_github_run_id bigint", "definition": "220a4c0f062f0efa431b314da3ba7f74", "name": "zeus_moln_bygge_start", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "44504f1533ad64571fd281438c9832ad", "name": "zeus_moln_nasta_bygge", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "22c468f3c6a9a851d9e7fbeccc5846b4", "name": "zeus_selftest_byggorder_budget_229", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "95b5c0d303755ac63e788e3207b3be18", "name": "zeus_selftest_incidenter_261", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "d8ae163f0c09510342bf53db348868b6", "name": "zeus_selftest_modellval_anropbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "d75fe8b07c1b88820078f99e6728724d", "name": "zeus_selftest_modellval_uppgift", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "8d0cea0b8d0fa5d673aaeb3fc6545b94", "name": "zeus_selftest_openai_aistudio_244", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "9d3f7c6c55edda77144cf04cdfde0c3b", "name": "zeus_selftest_personuppgifter_228", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "91fdd0f956226294388c2f865a68a77d", "name": "zeus_selftest_trappan_227", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3901606676b8c8d1a8ef20a5cc3e3efd", "name": "zeus_selftest_utan_sparr_241", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "02cb52f3570f0f84f7369038d2ec88c8", "name": "zeus_selftest_utforska_226", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text", "definition": "21c14b1919d73a9657164f2cea29607d", "name": "zeus_testhjalp_modellbevis_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "ad798fbccecd6735da38a6a1e261cdfc", "name": "zeus_testhjalp_projekt_nycklar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_inblandade jsonb", "definition": "2002c322a7577c6372dd71b0d6f410a5", "name": "zeus_utredning_valj_modell", "owner": "postgres"}], "indexes": [{"definition": "50eef6d0f767827fc51bcf293236d683", "name": "zeus_vaxel_aktiv_modell_279", "owner": "postgres"}, {"definition": "16cf0f399c0b80dfb0f7973d55afe3d9", "name": "zeus_vaxel_rollbevis_279", "owner": "postgres"}], "scope": {"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}}'::jsonb then raise exception '699 recovery did not reproduce original definitions/owner/ACL/indexes'; end if;
end $guard699$;
