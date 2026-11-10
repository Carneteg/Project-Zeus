-- #699 forward recovery. No history, reservations or task rows are deleted.

-- before sha256 f791d2369aecad4f5152b29ae00729f622c36adf72fd82facb4e92795cb83a40

-- after sha256 c3dbfe4e93e938ece8cea3e7ebcc961931632baf0cea63248037e0937c862d96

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
if actual is distinct from '{"database": "zeus_recovery279", "functions": [{"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[]", "definition": "f011422d7a89994caf2e5611537896f3", "name": "claim_next_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[], p_task_id uuid", "definition": "d4a00a328538a227f491b4ac9423f114", "name": "claim_specific_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "14d0def66ee6bdd3c0b2be99ae8e53c9", "name": "zeus_byggorder_egen_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_bedomning jsonb", "definition": "03a1b171fbecf2d011d0788e1bc6e848", "name": "zeus_byggorder_forbedomning_spara", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid", "definition": "565e07283d716388600657531bcf5885", "name": "zeus_byggorder_forbedomning_underlag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_task uuid, p_checkpoint jsonb", "definition": "cfb0106c9cdd77e3beda8c0123fc1803", "name": "zeus_byggorder_formaga_vanta_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "ccc32abd7d49bbd3a68d9d09e0502a4a", "name": "zeus_byggorder_fri_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fd78a7e26664bb01c8906e1ceefb9899", "name": "zeus_byggorder_omval", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "o zeus_byggorder", "definition": "03d4307305622f5f65b4346dcc86eccb", "name": "zeus_byggorder_scope_revision_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "c1cb177c37d7b3b107180876ddcca73a", "name": "zeus_byggorder_valj_auto", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "6017c658804a73b3c7f01f995895e4a8", "name": "zeus_byggorder_vantar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_workspace text, p_kind text, p_secret uuid, p_set_at timestamp with time zone", "definition": "428cfe3e9c2d44bf181930d7120b33ac", "name": "zeus_edge_read_secret_bunden", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fca083bb40c3529bdb14e0c572c9ddeb", "name": "zeus_fore261_selftest_nasta_atgard_251", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3db4f97dff964ea6b8c8292000ac2578", "name": "zeus_granskare_kandidater", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_provider text, p_model text", "definition": "0d6c8a3a2e357557f065bd43517fcc6b", "name": "zeus_granskare_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}", "args": "p_klass text", "definition": "be7069192ecefc04a96d3218286f2fb3", "name": "zeus_modell_forslag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text, p_klass text, p_tools boolean", "definition": "70bccef08723660809fa065b1875c662", "name": "zeus_modell_ranking", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_klass text, p_provider text, p_model text", "definition": "5d0d0c7ff07ed3c14985f3c369b40178", "name": "zeus_modell_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_provider text, p_model text, p_probe uuid", "definition": "7f18d3a41795c8a44e8201756331bbe7", "name": "zeus_modellanslutning_gate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace uuid, p_task uuid, p_idempotency_key text", "definition": "31c07ca3f99d736ea3c121bb840856b4", "name": "zeus_modellanslutning_opgate_intern_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_klass text, p_failed_anrop uuid", "definition": "3b32825e09652570ba4f1ca666ccc193", "name": "zeus_modellanslutning_reserv", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "47b51725cfbcdd691691429d29e88f6f", "name": "zeus_moln_begar_intern", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_korning uuid, p_github_run_id bigint", "definition": "220a4c0f062f0efa431b314da3ba7f74", "name": "zeus_moln_bygge_start", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "44504f1533ad64571fd281438c9832ad", "name": "zeus_moln_nasta_bygge", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "22c468f3c6a9a851d9e7fbeccc5846b4", "name": "zeus_selftest_byggorder_budget_229", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "95b5c0d303755ac63e788e3207b3be18", "name": "zeus_selftest_incidenter_261", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "d8ae163f0c09510342bf53db348868b6", "name": "zeus_selftest_modellval_anropbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "d75fe8b07c1b88820078f99e6728724d", "name": "zeus_selftest_modellval_uppgift", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "8d0cea0b8d0fa5d673aaeb3fc6545b94", "name": "zeus_selftest_openai_aistudio_244", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "9d3f7c6c55edda77144cf04cdfde0c3b", "name": "zeus_selftest_personuppgifter_228", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "91fdd0f956226294388c2f865a68a77d", "name": "zeus_selftest_trappan_227", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "3901606676b8c8d1a8ef20a5cc3e3efd", "name": "zeus_selftest_utan_sparr_241", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "7dea418cd9a8c13b1df33b63b8050ee1", "name": "zeus_selftest_utforska_226", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_workspace text", "definition": "21c14b1919d73a9657164f2cea29607d", "name": "zeus_testhjalp_modellbevis_279", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "ad798fbccecd6735da38a6a1e261cdfc", "name": "zeus_testhjalp_projekt_nycklar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_inblandade jsonb", "definition": "2002c322a7577c6372dd71b0d6f410a5", "name": "zeus_utredning_valj_modell", "owner": "postgres"}], "indexes": [{"definition": "50eef6d0f767827fc51bcf293236d683", "name": "zeus_vaxel_aktiv_modell_279", "owner": "postgres"}, {"definition": "16cf0f399c0b80dfb0f7973d55afe3d9", "name": "zeus_vaxel_rollbevis_279", "owner": "postgres"}], "scope": {"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}}'::jsonb then raise exception '699 recovery source state changed; stop'; end if;
end $guard699$;

CREATE OR REPLACE FUNCTION public.zeus_byggorder_egen_modell(p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('provider', f.provider, 'model', f.model, 'niva', f.niva, 'prognos', p.prognos,
                            'per_godkand', round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                            'egen', true)
    from zeus_byggorder o
    join zeus_modell_formaga f on f.provider = o.bygg_leverantor and f.model = o.bygg_modell
    cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
   where o.id = p_order and f.vag = 'api'
     and f.niva >= p_niva and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model)
     and not f.provider = any(coalesce(p_upptagna, '{}'))
     and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))
$function$;

alter function public."zeus_byggorder_egen_modell"(p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric) owner to "postgres";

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
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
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
        where f.vag = 'api' and f.niva >= v_niva and zeus_modell_anropbar(f.provider, f.model)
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
         and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model);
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
         and zeus_modell_anropbar(f.provider, f.model)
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
           and zeus_modell_anropbar(f.provider, f.model)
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
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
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
    -- 226: utforskning. I ungefär bygge.modell_utforska_procent % av ordrarna (samma tal ur orderns id som 189/190)
    -- väljs på steget den minst prövade modellen, med samma villkor som valet ovan. Minst prövad = färst avslutade
    -- byggförsök i zeus_forsok, oavsett resultat (även fel, tidstak och miljöfel); lika många: billigast per godkänt
    -- resultat. Det är utforskning bara när modellen skiljer sig från trappans billigaste val (alltså minst två
    -- kandidater). Inte vid ett omförsök efter ett försök som inte godkändes, på ordern eller på den föregående order
    -- som en rättningsorder pekar på (foregaende). Ryms modellen inte i budget eller månadstak gäller trappans val.
    -- En leverantör som har ett syskon i projektet som bygger, granskas eller har en aktiv körning (med sin
    -- bygg_leverantor eller sitt ägarval, samma villkor som 211:s spärr i zeus_moln_nasta_bygge) utforskas inte;
    -- utforskningen får inte ge två samtidiga byggen hos samma leverantör.
    v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
    if v_tal < v_utforska
       and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> 'godkand') then
      select c.* into u
        from (select f.provider, f.model, f.niva, p.prognos,
                     round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand,
                     (select count(*) from zeus_forsok x
                       where x.provider = f.provider and x.model = f.model and x.uppgiftstyp = 'bygg') as provade
                from zeus_modell_formaga f
                cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
               where f.vag = 'api' and f.niva = k.niva and p.prognos is not null
                 and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                               and r.klass in ('koda-liten', 'koda-stor'))
                 and zeus_modell_anropbar(f.provider, f.model)
                 and not f.provider = any(v_upptagna)) c
       order by c.provade, c.per_godkand, c.prognos, c.provider, c.model
       limit 1;
      if u.model is null then
        v_utf_avstod := 'Alla leverantörer på steget har ett syskon som bygger, granskas eller körs. Trappans billigaste val gäller.';
      elsif (u.provider, u.model) is distinct from (k.provider, k.model) then
        if u.prognos <= v_kvar and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then
          v_billigast := k.provider || '/' || k.model;
          v_provade := u.provade;
          k := u;
          v_utf := true;
          v_egen := false;  -- 227
        else
          v_utf_avstod := u.provider || '/' || u.model || ' (' || u.provade || ' avslutade byggförsök) väntas kosta ' || u.prognos
                          || ' kr; ' || v_kvar || ' kr kvar' ||
                          case when not zeus_modell_inom_tak(u.provider, u.model, u.prognos) then ', och modellens månadstak nås' else '' end
                          || '. Trappans billigaste val gäller.';
        end if;
      end if;
    end if;
    end if;  -- 251: utredningens val ovan, annars trappan
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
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
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
                      when v_utr is not null  -- 251: gaffel nyckel
                      then 'Utredningen (251) behöver en annan leverantör än ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                           || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.'
                      else 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.' end;
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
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
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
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

CREATE OR REPLACE FUNCTION public.zeus_byggorder_forbedomning_underlag(p_task uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o zeus_byggorder;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget läser förbedömningens underlag';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs');
  if o.id is null then
    return null;
  end if;
  return jsonb_build_object(
    'kvar_sek', zeus_byggorder_kvar_sek(o.id),
    'risk', to_jsonb(zeus_byggorder_risk(o.id)),
    'forsok', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                           'resultat', f.resultat, 'felsignatur', f.felsignatur,
                                                           'sammanfattning', f.sammanfattning) order by f.id)
                          from zeus_forsok f where f.order_id = o.id), '[]'::jsonb),
    'modeller', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                             'vag', f.vag, 'anteckning', f.anteckning,
                                                             'kan_valjas', f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model))
                                           order by f.niva, f.provider, f.model)
                            from zeus_modell_formaga f), '[]'::jsonb));
end $function$;

alter function public."zeus_byggorder_forbedomning_underlag"(p_task uuid) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_byggorder_fri_modell(p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('provider', c.provider, 'model', c.model, 'niva', c.niva, 'prognos', c.prognos,
                            'per_godkand', c.per_godkand, 'egen', false)
    from (select f.provider, f.model, f.niva, p.prognos,
                 round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
            from zeus_modell_formaga f
            cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
           where f.vag = 'api' and f.niva = p_niva and p.prognos is not null
             and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                           and r.klass in ('koda-liten', 'koda-stor'))
             and zeus_modell_anropbar(f.provider, f.model)
             and not f.provider = any(coalesce(p_upptagna, '{}'))
             and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))) c
   order by c.per_godkand, c.prognos, c.provider, c.model
   limit 1
$function$;

alter function public."zeus_byggorder_fri_modell"(p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_byggorder_omval()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o record;
  n int := 0;
begin
  if not coalesce((zeus_installning('bygge.modellval_auto') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for o in
    select x.id from zeus_byggorder x
     where x.status = 'planerad'
       and (x.bygg_modell is null
            or not zeus_modell_anropbar(x.bygg_leverantor, x.bygg_modell))
     order by x.created_at
     limit 20
  loop
    begin
      if zeus_byggorder_valj_auto(o.id) is not null then
        n := n + 1;
      end if;
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
        jsonb_build_object('order', o.id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $function$;

alter function public."zeus_byggorder_omval"() owner to "postgres";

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
       and (v_maxpris is null or exists (select 1 from zeus_model_prices_idag p
                                          where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell'
                                            and p.sek_per_mtok_out <= v_maxpris))
       and zeus_modell_ryms(k ->> 'leverantor', k ->> 'modell', v_klass, v_kvar);
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar som ryms');
  end loop;
  if jsonb_array_length(f) = 0 then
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
  v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
  if v_fel = 0 and jsonb_array_length(f) > 1 and v_tal < v_utforska then
    select k into b from jsonb_array_elements(f) with ordinality e(k, n)
     where n > 1 order by (k ->> 'ordrar')::int, n limit 1;
    v_skal := 'utforskning (' || v_utforska || ' % av ordrarna prövar den minst prövade modellen)';
  else
    b := f -> 0;
    v_skal := case when (b ->> 'kvalificerad')::boolean
                   then 'billigast per godkänd order bland kvalificerade modeller ('
                        || coalesce(b ->> 'kostnad_per_godkand_sek', '?') || ' kr, '
                        || coalesce(b ->> 'andel_godkanda', '?') || ' % godkända)'
                   else 'växelns routningsordning (starkast först för stora delar); ingen modell har ännu tillräckligt underlag' end;
  end if;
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

CREATE OR REPLACE FUNCTION public.zeus_granskare_kandidater()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('leverantor', x.provider, 'modell', x.model, 'kalla', x.kalla)
                            order by x.prio, x.pris, x.ordning), '[]'::jsonb)
  from (select distinct on (r.provider, r.model) r.provider, r.model, r.ordning,
               case when r.klass = 'granska' then 0 else 1 end prio,
               case when r.klass = 'granska' then 'granska' else 'annan klass (' || r.klass || ')' end kalla,
               coalesce((select m.sek_per_mtok_out from zeus_model_prices_idag m
                          where m.provider = r.provider and m.model = r.model limit 1), 1e9) pris
          from zeus_routing r
         where zeus_modell_anropbar(r.provider, r.model)
         order by r.provider, r.model, case when r.klass = 'granska' then 0 else 1 end, r.ordning) x
$function$;

alter function public."zeus_granskare_kandidater"() owner to "postgres";

revoke all on function public."zeus_granskare_kandidater"() from PUBLIC;

revoke all on function public."zeus_granskare_kandidater"() from "postgres";

revoke all on function public."zeus_granskare_kandidater"() from "service_role";

set local role "postgres";

grant execute on function public."zeus_granskare_kandidater"() to "postgres";

reset role;

set local role "postgres";

grant execute on function public."zeus_granskare_kandidater"() to "service_role";

reset role;

CREATE OR REPLACE FUNCTION public.zeus_granskare_valbar(p_provider text, p_model text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from zeus_routing r where r.provider = p_provider and r.model = p_model)
     and zeus_modell_anropbar(p_provider, p_model)
$function$;

alter function public."zeus_granskare_valbar"(p_provider text, p_model text) owner to "postgres";

revoke all on function public."zeus_granskare_valbar"(p_provider text, p_model text) from PUBLIC;

revoke all on function public."zeus_granskare_valbar"(p_provider text, p_model text) from "postgres";

revoke all on function public."zeus_granskare_valbar"(p_provider text, p_model text) from "service_role";

set local role "postgres";

grant execute on function public."zeus_granskare_valbar"(p_provider text, p_model text) to "postgres";

reset role;

set local role "postgres";

grant execute on function public."zeus_granskare_valbar"(p_provider text, p_model text) to "service_role";

reset role;

CREATE OR REPLACE FUNCTION public.zeus_modell_forslag(p_klass text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  min_ordrar int := coalesce((zeus_installning('bygge.modell_min_ordrar') #>> '{}')::int, 3);
  min_andel numeric := coalesce((zeus_installning('bygge.modell_min_andel') #>> '{}')::numeric, 70);
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren ser modellförslagen';
  end if;
  return jsonb_build_object(
    'klass', p_klass,
    'utforska_procent', coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10),
    'kandidater', coalesce((
      select jsonb_agg(jsonb_build_object(
               'leverantor', r.provider, 'modell', r.model, 'routning', r.ordning,
               'ordrar', coalesce(e.ordrar, 0), 'andel_godkanda', e.andel_godkanda,
               'kostnad_per_godkand_sek', e.kostnad_per_godkand_sek,
               'kvalificerad', coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel)
             order by (coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel) desc,
                      case when coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel
                           then e.kostnad_per_godkand_sek end asc nulls last,
                      r.ordning)
      from zeus_routing r
      join zeus_workspaces w on w.slug = 'projekt' and r.provider = any(w.tillatna_leverantorer)
      left join zeus_modell_effektivitet e on e.klass = r.klass and e.leverantor = r.provider and e.modell = r.model
      where r.klass = p_klass and zeus_modell_anropbar(r.provider, r.model)), '[]'::jsonb));
end $function$;

alter function public."zeus_modell_forslag"(p_klass text) owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_modell_valbar(p_klass text, p_provider text, p_model text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from zeus_routing r where r.klass = p_klass and r.provider = p_provider and r.model = p_model)
     and exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p_provider = any(w.tillatna_leverantorer))
     and zeus_modell_anropbar(p_provider, p_model)
$function$;

alter function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) owner to "postgres";

revoke all on function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) from PUBLIC;

revoke all on function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) from "postgres";

revoke all on function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) from "service_role";

set local role "postgres";

grant execute on function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) to "postgres";

reset role;

set local role "postgres";

grant execute on function public."zeus_modell_valbar"(p_klass text, p_provider text, p_model text) to "service_role";

reset role;

CREATE OR REPLACE FUNCTION public.zeus_modellanslutning_reserv(p_task uuid, p_klass text, p_failed_anrop uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l zeus_vaxel_log;o zeus_byggorder;u zeus_utredning;c zeus_modellanslutningar;r record;
  b zeus_modellanslutning_byten;t agent_tasks; v_head text; v_old_flag text;v_cause text;
begin
  perform zeus_modellanslutning_service();
  if p_task is null or p_klass not in ('koda-liten','koda-stor','granska','skriva','sammanfatta','klassa') then return null;end if;
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return null;end if;
  select * into t from agent_tasks where id=p_task for update;
  if t.id is null or t.status not in ('claimed','running') then return null;end if;
  select * into l from zeus_vaxel_log where id=p_failed_anrop;
  if l.id is null or l.workspace_id is distinct from t.workspace_id or not (
      l.status='fel' and l.kostnad_sek=0 and coalesce(l.fel,'') ~ 'HTTP (400|401|402|403|404|422|429)( |$)'
      or (l.status in ('reserverad','osaker') or l.status='fel' and l.kostnad_sek is null)
        and l.task_id is distinct from p_task and (l.task_id is not null or nullif(l.idempotency_key,'') is not null)) then
    raise exception 'zeus_spärr: reservövertagande kräver ett säkert avvisat, avstämt anrop';end if;
  if not (zeus_modellanslutning_opgate(t.workspace_id,p_task)->>'allowed')::boolean then return null;end if;
  -- The outage belongs to a connection, not the task that happened to discover it.
  -- An unrelated operation may switch routes while the original reservation remains unresolved.
  select * into c from zeus_modellanslutningar where last_anrop_id=l.id and access_path='vaxel'
    and workspace_id=t.workspace_id and provider=l.provider and model=l.model for update;
  if c.id is null or c.status='available' or not zeus_modellanslutning_nyckel_gallande(c.id) then return null;end if;
  select * into o from zeus_byggorder where task_id=p_task and status in ('byggs','granskas') for update;
  select * into u from zeus_utredning where task_id=p_task and status='pagar' for update;
  if o.id is null and u.id is null then return null;end if;
  if u.id is null and p_klass<>'granska' and p_klass is distinct from o.klass then return null;end if;
  if p_klass='granska' then
    if o.id is null or o.status<>'granskas' or o.head_sha is null or o.bygg_leverantor is null then return null;end if;
    v_head:=o.head_sha;
  end if;
  select * into b from zeus_modellanslutning_byten where failed_anrop_id=l.id and task_id=p_task;
  if found then
    if (u.id is not null and (u.leverantor,u.modell) is distinct from(b.provider,b.model)) or
      (u.id is null and p_klass='granska' and (o.granskare_leverantor,o.granskare_modell,o.head_sha) is distinct from(b.provider,b.model,b.head_sha)) or
      (u.id is null and p_klass<>'granska' and (o.bygg_leverantor,o.bygg_modell) is distinct from(b.provider,b.model)) then
      raise exception 'zeus_spärr: äldre reservbeslut gäller inte nuvarande uppdragsläge';end if;
    return jsonb_build_object('provider',b.provider,'model',b.model,'ordning',1,'head_sha',b.head_sha);
  end if;
  if u.id is not null and (u.leverantor,u.modell) is distinct from(l.provider,l.model) then return null;end if;
  if u.id is null and ((p_klass='granska' and (o.granskare_leverantor,o.granskare_modell) is distinct from(l.provider,l.model)) or
    (p_klass<>'granska' and (o.status<>'byggs' or (o.bygg_leverantor,o.bygg_modell) is distinct from(l.provider,l.model)))) then return null;end if;
  select q.provider,q.model,q.ordning into r from zeus_routing q
    join zeus_providers pr on pr.id=q.provider and pr.aktiv
    join zeus_model_prices_idag mp on mp.provider=q.provider and mp.model=q.model and mp.aktiv
    join zeus_modell_godkannande g on g.klass=q.klass and g.provider=q.provider and g.model=q.model and g.godkand
    join zeus_workspaces w on w.id=l.workspace_id and w.status='aktiv' and w.vaxel_pa and q.provider=any(w.tillatna_leverantorer)
    where q.klass=p_klass and (q.provider,q.model) is distinct from(l.provider,l.model)
    and q.provider=any(zeus_vaxel_implementerade())
    and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
    and (coalesce(c.capability,'text')<>'tools' or zeus_utredning_verktygskompatibel(q.provider,q.model))
    and (p_klass<>'granska' or zeus_modellanslutning_familj(q.provider)<>zeus_modellanslutning_familj(o.bygg_leverantor))
    and (u.id is null or not exists(select 1 from unnest(u.uteslutna) ex where zeus_modellanslutning_familj(ex)=zeus_modellanslutning_familj(q.provider)))
    and not exists(select 1 from zeus_model_locks k where k.workspace_id=l.workspace_id and k.giltig_till>now()
      and (k.klass is null or k.klass=p_klass) and (k.provider,k.model) is distinct from(q.provider,q.model))
    and not exists(select 1 from zeus_modellanslutningar x where x.workspace_id=l.workspace_id and x.provider=q.provider
      and x.model=q.model and x.access_path='vaxel' and x.status<>'available')
    and coalesce((zeus_modellanslutning_gate(l.workspace_id,q.provider,q.model)->>'allowed')::boolean,false)
    and exists(select 1 from (select s.status from zeus_secrets s where s.workspace_id=l.workspace_id
      and s.kind=q.provider and s.aktiv order by s.nyckel_satt_den desc,s.id limit 1) key_now
      where key_now.status not in ('fel_nyckel','saldo_slut') or exists(select 1 from zeus_modellanslutningar x
        where x.workspace_id=l.workspace_id and x.provider=q.provider and x.model=q.model and x.status='available'
          and zeus_modellanslutning_nyckel_gallande(x.id)))
    and exists(select 1 from zeus_vaxel_log v where v.provider=q.provider and v.model=q.model
      and v.klass=p_klass and v.status='klar' and v.kostnad_sek is not null and v.tokens_out>0)
    order by q.ordning,q.provider,q.model limit 1;
  if r.provider is null then
    if c.id is not null then update zeus_modellanslutningar set blocked_step='Ingen verifierad behörig reserv för arbetsrollen',active_fallback=null where id=c.id;end if;
    return null;
  end if;
  if u.id is not null then update zeus_utredning set leverantor=r.provider,modell=r.model where id=u.id;
  else
    v_old_flag:=coalesce(current_setting('zeus.byggorder_fn',true),'');perform set_config('zeus.byggorder_fn','1',true);
    if p_klass='granska' then update zeus_byggorder set granskare_leverantor=r.provider,granskare_modell=r.model,uppdaterad_at=now() where id=o.id;
    else update zeus_byggorder set bygg_leverantor=r.provider,bygg_modell=r.model,uppdaterad_at=now() where id=o.id;end if;
    perform set_config('zeus.byggorder_fn',v_old_flag,true);
  end if;
  insert into zeus_modellanslutning_byten(failed_anrop_id,task_id,provider,model,klass,head_sha,previous_provider,previous_model)
    values(l.id,p_task,r.provider,r.model,p_klass,v_head,l.provider,l.model);
  update zeus_modellanslutningar set affected_tasks=case when p_task=any(affected_tasks) then affected_tasks else array_append(affected_tasks,p_task) end where id=c.id;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellanslutning_reserv',
    jsonb_build_object('failed_anrop_id',l.id,'provider',r.provider,'model',r.model,'klass',p_klass,'head_sha',v_head));
  return jsonb_build_object('provider',r.provider,'model',r.model,'ordning',r.ordning,'head_sha',v_head);
end $function$;

alter function public."zeus_modellanslutning_reserv"(p_task uuid, p_klass text, p_failed_anrop uuid) owner to "postgres";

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

CREATE OR REPLACE FUNCTION public.zeus_selftest_incidenter_261()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; pl uuid; wsz uuid; wsp uuid;
  a uuid; a2 uuid; a3 uuid; a4 uuid; x1 uuid; x2 uuid; o2 uuid; tk2 uuid; t1 uuid; t2 uuid;
  u zeus_utredning; u2 zeus_utredning;
  n0 int; n int; v_nya int := 0; ma text; sj bigint; msg text; v_andel numeric; v_sig text;
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 261: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Stil', 'mal', 'En stilmall för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('stil.css'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Skript', 'mal', 'Ett skript för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('app.js'), 'uppskattad_sek', 5));
begin
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 261 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = standard
     where nyckel in ('utredning.tak_sek', 'utredning.max_forsok', 'utredning.system_ci_antal', 'utredning.system_ci_timmar',
                      'utredning.sammanfattning_timmar', 'utredning.tillfalligt_max');
    wsz := (select id from zeus_workspaces where slug = 'zeus');
    wsp := (select id from zeus_workspaces where slug = 'projekt');
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['anthropic', 'openai', 'moonshot']) x)
     where id = wsz;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), wsz, k, 'selftest 261', gen_random_uuid(), 'xxxx', 'fungerar'
      from unnest(array['anthropic', 'openai']) k
     where not exists (select 1 from zeus_secrets s where s.workspace_id = wsz and s.kind = k and s.aktiv and s.status not in ('fel_nyckel', 'saldo_slut'));
    perform set_config('zeus.secret_fn', '', true);
    -- Den inblandade modellen ur routningen (inga modellnamn i koden).
    ma := (select q.model from zeus_routing q where q.klass = 'skriva' and q.provider = 'anthropic' order by q.ordning limit 1);
    if ma is null or not zeus_utredning_anropbar('anthropic', ma)
       or not exists (select 1 from zeus_routing q where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and q.provider <> 'anthropic' and zeus_utredning_anropbar(q.provider, q.model)) then
      raise exception 'selftest 261: saknar två anropbara leverantörer i arbetsytan zeus';
    end if;
    -- Projektet med en godkänd plan i tre delar (som 251:s prov).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Incidenter självtest 261', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/261')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 261: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 261: andra uppdraget', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Ärenden som redan står öppna (i drift, eller från uppställningen) prövas inte här; de stängs i den återrullade transaktionen.
    update zeus_arende set status = 'stangd', stangd_at = now() where status in ('oppen', 'pagar');
    n0 := (select count(*) from zeus_agarbeslut where status = 'vantar');

    -- 1. Ett ärende ger exakt ett utredningsuppdrag, en annan leverantör och taket. Ett andra svep lägger inget nytt.
    msg := null;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:a',
           'rubrik', 'Självtest 261: en incident', 'beskrivning', 'Självtest 261: anthropic var inblandad.',
           'underlag', jsonb_build_object('leverantorer', jsonb_build_array('anthropic'))));
    r := zeus_utredning_svep();
    perform zeus_utredning_svep();
    select * into u from zeus_utredning where arende_id = a;
    if (select count(*) from zeus_utredning where arende_id = a) <> 1 then
      msg := 'ärendet fick ' || (select count(*) from zeus_utredning where arende_id = a) || ' utredningar';
    elsif u.leverantor = 'anthropic' or u.avslappad or not ('anthropic' = any (u.uteslutna)) then
      msg := 'utredningen valde den inblandade leverantören: ' || u.leverantor;
    elsif u.tak_sek <> 20 or u.status <> 'pagar' then
      msg := 'taket eller statusen är fel: ' || u.tak_sek || ', ' || u.status;
    elsif not exists (select 1 from agent_tasks t where t.id = u.task_id and t.workspace_id = wsz and t.status = 'pending'
                        and t.goal like '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a || ']%') then
      msg := 'uppdraget går inte den befintliga vägen (textläge i arbetsytan zeus)';
    elsif (select count(*) from agent_tasks t where t.goal like '%[UTREDNING ' || a || ']%') <> 1 then
      msg := 'mer än ett uppdrag för ärendet';
    elsif (select status from zeus_arende where id = a) <> 'pagar' or (select forsok from zeus_arende where id = a) <> 1 then
      msg := 'ärendet står inte som pågående med ett försök';
    end if;
    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;

    -- 2. Växeln: en annan modell nekas, en reservation över taket nekas, en inom taket går igenom.
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 0.5, 'selftest');
      msg := 'en annan modell än utredningens reserverades';
    exception when others then
      if sqlerrm not like '%utredningen (261) är låst%' then msg := 'fel nej för en annan modell: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 25, 'selftest');
      msg := coalesce(msg, 'en reservation över utredningens tak gick igenom');
    exception when others then
      if sqlerrm not like 'budget_spärr: utredningens tak (261)%' then msg := coalesce(msg, 'fel nej över taket: ' || sqlerrm); end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, 'en reservation inom taket nekades: ' || sqlerrm); end if;
    end;
    -- Arbetsytans lås till en annan modell: utredningens egen modell går igenom, låsets modell nekas för utredningen,
    -- och låset gäller som förut för ett annat uppdrag.
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
      values (wsz, 'skriva', 'anthropic', ma, 'selftest 261', now() + interval '1 hour');
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      exception when others then
        msg := coalesce(msg, 'arbetsytans lås nekade utredningens modell: ' || sqlerrm);
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'låsets modell reserverades för utredningen');
      exception when others then
        if sqlerrm not like '%utredningen (261) är låst%' then msg := coalesce(msg, 'fel nej för låsets modell: ' || sqlerrm); end if;
      end;
      insert into agent_tasks (goal, workspace_id) values ('Självtest 261: ett vanligt uppdrag', wsz) returning id into t1;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, t1, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'arbetsytans lås gällde inte för ett vanligt uppdrag');
      exception when others then
        if sqlerrm not like '%är låst till%' then msg := coalesce(msg, 'fel nej för ett vanligt uppdrag: ' || sqlerrm); end if;
      end;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök körs en gång till; efter två försök inget tredje, och ärendet står kvar loggat.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', error = 'Självtest 261: modellen svarade inte', i_felko = true, felko_at = now() where id = u.task_id;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_utredning_svep();
      select * into u2 from zeus_utredning where arende_id = a and forsok = 2;
      if (select status from zeus_utredning where id = u.id) <> 'misslyckad' or u2.id is null or u2.status <> 'pagar' then
        msg := 'inget andra försök efter ett misslyckat';
      else
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', error = 'Självtest 261: igen', i_felko = true, felko_at = now() where id = u2.task_id;
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        perform zeus_utredning_svep();
        if (select count(*) from zeus_utredning where arende_id = a) <> 2 then
          msg := 'ett tredje försök lades';
        elsif (select status from zeus_arende where id = a) <> 'oppen' or (select ansvarig from zeus_arende where id = a) = 'agaren'
              or (select nasta_atgard from zeus_arende where id = a) not like 'Utredd 2 gånger utan resultat%' then
          msg := 'ärendet står inte kvar som loggat: ' || (select status || ', ' || ansvarig || ', ' || nasta_atgard from zeus_arende where id = a);
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '3. regel 1: högst två försök per ärende; därefter loggat med utfallet, inte hos ägaren';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Utfallen: nyckel ger "Behöver ägaren", ÄGAREN med en teknisk orsak gör det inte, KÖR_IGEN löser ärendet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:nyckel',
              'rubrik', 'Självtest 261: nyckel', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:teknisk',
              'rubrik', 'Självtest 261: teknisk', 'beskrivning', 'Självtest 261.'));
      a4 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest:261:kor',
              'rubrik', 'Självtest 261: kör igen', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      update agent_tasks set status = 'completed', result = E'Nyckeln saknas.\nÅTGÄRD: ÄGAREN\nORSAK: NYCKEL'
       where id = (select task_id from zeus_utredning where arende_id = a2);
      update agent_tasks set status = 'completed', result = E'Ett fel i Zeus.\nÅTGÄRD: ÄGAREN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a3);
      update agent_tasks set status = 'completed', result = E'Tillfälligt.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a4);
      perform zeus_utredning_svep();
      if (select ansvarig from zeus_arende where id = a2) <> 'agaren'
         or (select nasta_atgard from zeus_arende where id = a2) not like 'Behöver ägaren (261, nyckel)%' then
        msg := 'nyckeln gav inte "Behöver ägaren"';
      elsif (select ansvarig from zeus_arende where id = a3) = 'agaren' or (select status from zeus_arende where id = a3) <> 'oppen' then
        msg := 'en teknisk orsak gick till ägaren';
      elsif (select status from zeus_arende where id = a4) <> 'lost' then
        msg := 'KÖR_IGEN löste inte ärendet';
      elsif exists (select 1 from zeus_utredning where arende_id = a3 and status = 'pagar') then
        msg := 'en klar utredning startades om';
      end if;
      perform zeus_utredning_svep();
      if msg is null and (select count(*) from zeus_utredning where arende_id in (a2, a3, a4)) <> 3 then
        msg := 'en klar utredning startades om';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Samma röda jobb två gånger i kedjan: ingen tredje rättning, en utredning; KÖR_IGEN ger rättningen.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = o;
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
      select plan_id, project_id, del_nr, forsok + 1, id, titel, mal, klart_nar, sokvagar, budget_sek from zeus_byggorder where id = o
      returning id into o2;
      perform set_config('zeus.byggorder_fn', '1', true);  -- triggrarna vid insert återställer flaggan
      update zeus_byggorder set status = 'granskas', task_id = tk2, bygg_leverantor = 'anthropic' where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o2, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'status' is distinct from 'stoppad' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
        msg := 'ordern stoppades inte: ' || v::text;
      elsif exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
        msg := 'en tredje rättning lades';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'samma_fel' and x.signatur like 'ci:%' and x.klass = 'incident')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.typ = 'granskning' and h.slappt_at is null) then
        msg := 'ärende, utredning eller väntan saknas';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := 'två underkännanden hos en byggare gav system_ci';
      else
        update agent_tasks set status = 'completed', result = E'Rättat i kedjan.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if not exists (select 1 from zeus_byggorder b where b.foregaende = o2 and b.status = 'planerad' and b.mal like '%Utredning (261)%') then
          msg := 'KÖR_IGEN gav ingen rättning';
        elsif exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.slappt_at is null) then
          msg := 'väntan släpptes inte';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Samma fel två gånger i förbedömningen: en utredning, inte 251:s utredningsorder med en ny byggare.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', 1, 'anthropic', ma, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', 2, 'anthropic', ma, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      n := (select count(*) from zeus_byggorder where plan_id = pl);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      a := (v ->> 'utredning_arende')::uuid;
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or a is null then
        msg := 'ingen utredning: ' || v::text;
      elsif (select count(*) from zeus_byggorder where plan_id = pl) <> n then
        msg := 'en utredningsorder (ny byggare) lades';
      elsif not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar' and x.leverantor <> 'anthropic')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning') then
        msg := 'utredningen eller väntan saknas, eller samma leverantör';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' not like '%väntar på utredningen%' then
          msg := 'en order som väntar på en utredning byggdes: ' || v::text;
        else
          -- STÄNG medan molnets körning fortfarande pågår (granskningen av #625): väntan står kvar och släpps av ett
          -- senare svep, när uppdraget hamnat i felkön (det körs igen) eller blivit klart (inget att starta om).
          for n in 1..2 loop
            begin
              update agent_tasks set status = 'completed', result = E'Inget att göra.\nÅTGÄRD: STÄNG\nORSAK: TEKNISK'
               where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
              perform zeus_utredning_svep();
              if (select status from zeus_arende where id = a) <> 'stangd'
                 or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null and h.slapp_begard_at is not null)
                 or (select status from agent_tasks where id = tk) <> 'running' then
                msg := coalesce(msg, 'STÄNG medan uppdraget körs: väntan släpptes för tidigt eller begärdes inte');
              else
                perform set_config('zeus.uppdrag_fn', '1', true);
                if n = 1 then
                  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                         error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
                else
                  update agent_tasks set status = 'completed', completed_at = now(), result = 'Klart.' where id = tk;
                end if;
                perform set_config('zeus.uppdrag_fn', '', true);
                perform zeus_utredning_svep();
                if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null) then
                  msg := coalesce(msg, 'STÄNG: väntan släpptes inte efter att uppdraget ' || case when n = 1 then 'hamnat i felkön' else 'blivit klart' end);
                elsif (select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1) is distinct from 'utredningen: stäng' then
                  msg := coalesce(msg, 'STÄNG: släppningen loggade fel orsak: '
                                  || coalesce((select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1), '-'));
                elsif n = 1 and (select status from agent_tasks where id = tk) <> 'pending' then
                  msg := coalesce(msg, 'STÄNG: uppdraget i felkön startades inte om');
                end if;
              end if;
              raise exception 'zeus_selftest_261_inre6';
            exception when others then
              perform set_config('zeus.uppdrag_fn', '', true);
              if sqlerrm <> 'zeus_selftest_261_inre6' then msg := coalesce(msg, sqlerrm); end if;
            end;
          end loop;
          -- KÖR_IGEN medan molnets körning fortfarande pågår: väntan står kvar, och släpps när uppdraget hamnat i felkön.
          update agent_tasks set status = 'completed', result = E'Orsaken är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
           where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
          perform zeus_utredning_svep();
          if not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
             or (select status from agent_tasks where id = tk) <> 'running' then
            msg := 'väntan släpptes medan uppdraget fortfarande kördes';
          else
            perform set_config('zeus.uppdrag_fn', '1', true);
            update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                   error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
            perform set_config('zeus.uppdrag_fn', '', true);
            perform zeus_utredning_svep();
            if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
               or (select status from agent_tasks where id = tk) <> 'pending' then
              msg := 'väntan släpptes inte och uppdraget startades inte om när det hamnat i felkön';
            end if;
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tre underkännanden med samma jobb hos två byggare: system_ci, väntan, betygen oförändrade; ångra återställer.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 1, 'moonshot', 'selftest-261', 'godkand', null from generate_series(1, 3);
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, x1, 'bygg', 1, 'anthropic', ma, 'underkand', 'ci_rod', ci),
             (p, x2, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      -- Molnet loggar försöket efter granskningen; det märks vid insert.
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci),
             (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v_andel := zeus_modell_andel_godkanda('moonshot', 'selftest-261', 'bygg');
      v_sig := (select signatur from zeus_arende where id = a);
      if v ->> 'regel' is distinct from '261:system_ci'
         or not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'system_ci' and x.klass = 'incident' and x.signatur ~ '^system_ci:[0-9a-f]{12}$') then
        msg := 'ingen flagga system_ci: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'stoppad' or exists (select 1 from zeus_byggorder b where b.foregaende = o) then
        msg := 'granskningen lade en rättning för ett systematiskt fel';
      elsif v_andel is distinct from 1 then
        msg := 'byggarens betyg ändrades: andel ' || coalesce(v_andel::text, 'null');
      elsif exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur <> 'system_ci')
            or exists (select 1 from zeus_forsok f where f.order_id in (x1, x2) and f.felsignatur_fore is distinct from 'ci_rod') then
        msg := 'försöken fick inte signaturen system_ci';
      elsif not exists (select 1 from zeus_utredning x join agent_tasks t on t.id = x.task_id
                         where x.arende_id = a and x.status = 'pagar' and t.goal like '%byggkedja%') then
        msg := 'ingen utredning riktad mot byggkedjan';
      elsif zeus_forsok_underkant('underkand', 'system_ci') or not zeus_forsok_underkant('underkand', 'ci_rod') then
        msg := 'zeus_forsok_underkant räknar fel';
      elsif zeus_byggorder_trappsteg_aktuell(o, 1) <> 2 then
        msg := 'trappan räknar inte systemfelen (skyddet mot loopar): steg ' || zeus_byggorder_trappsteg_aktuell(o, 1);
      else
        sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = v_sig);
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur = 'system_ci')
           or (select status from zeus_arende where id = a) <> 'stangd'
           or not exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'ångra återställde inte försöken, ärendet eller rättningen';
        else
          -- Efter ångra får ett nytt rött försök sin egen signatur.
          insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
          values (p, o, 'bygg', 2, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci) returning id into sj;
          if (select felsignatur from zeus_forsok where id = sj) <> 'ci_rod' then
            msg := 'ett nytt försök märktes system_ci efter ångra';
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Två underkännanden ger ingen flagga, och inte heller tre hos en enda byggare (i två delar).
    msg := null;
    begin
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
        values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
        update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o;
        perform set_config('zeus.byggorder_fn', '', true);
        v := zeus_byggorder_granskad(o, false, ci);
        if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
          msg := 'två underkännanden gav system_ci';
        elsif v ->> 'rattning' is null then
          msg := 'granskningen lade inte rättningen som förut: ' || v::text;
        end if;
        raise exception 'zeus_selftest_261_inre8';
      exception when others then
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_261_inre8' then msg := coalesce(msg, sqlerrm); end if;
      end;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id in (x1, x2);
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := coalesce(msg, 'tre underkännanden hos en enda byggare gav system_ci');
      elsif v ->> 'rattning' is null then
        msg := coalesce(msg, 'granskningen lade inte rättningen som förut: ' || v::text);
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Stoppvakten: felköfrågan blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus, högst två gånger.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett uppdrag med fel i uppdraget', wsz, 'failed', 'Uppdraget saknar en fil som det behöver.', true, now())
      returning id into t1;
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett tillfälligt fel', wsz, 'failed', 'växeln HTTP 502 leverantor_fel: Kimi svarade inte', true, now())
      returning id into t2;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      a := (select s.arende_id from zeus_stoppvakt s where s.task_id = t1);
      if a is null or exists (select 1 from zeus_agarbeslut b join zeus_stoppvakt s on s.agarbeslut_id = b.id where s.task_id = t1) then
        msg := 'felköfrågan blev en fråga, inte ett ärende';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.klass = 'incident' and x.kalla = 'stoppvakt')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
        msg := 'ärendet eller utredningen saknas';
      elsif (select status from agent_tasks where id = t2) <> 'pending'
            or exists (select 1 from zeus_stoppvakt s where s.task_id = t2)
            or not exists (select 1 from zeus_sjalvandring s where s.vad = 'omforsok' and s.nyckel = 'uppdrag:' || t2) then
        msg := 'det tillfälliga felet kördes inte igen av Zeus, eller loggades inte';
      else
        update agent_tasks set status = 'completed', result = E'Filen finns nu.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        for n in 1..2 loop
          perform set_config('zeus.uppdrag_fn', '1', true);
          update agent_tasks set status = 'failed', i_felko = true, felko_at = now() + make_interval(secs => n) where id = t2;
          perform set_config('zeus.uppdrag_fn', '', true);
          perform zeus_stoppvakt();
        end loop;
        if (select status from agent_tasks where id = t1) <> 'pending' then
          msg := 'KÖR_IGEN körde inte uppdraget i felkön igen';
        elsif (select count(*) from agent_events e where e.task_id = t2 and e.event_type = 'tillfalligt_omforsok_261') <> 2
              or not exists (select 1 from zeus_stoppvakt s where s.task_id = t2 and s.arende_id is not null) then
          msg := 'det tillfälliga felet kördes igen mer än två gånger eller gick inte till ett ärende';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 10. Billig stängning: grön CI, squash och tom C-lista stängs utan modellanrop; rött CI står kvar.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999261',
             'rubrik', 'Självtest 261: merge', 'beskrivning', 'Självtest 261.'));
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999262',
             'rubrik', 'Självtest 261: merge röd', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999263',
             'rubrik', 'Självtest 261: merge utan ACK', 'beskrivning', 'Självtest 261.'));
      insert into zeus_merge_rapport (sha, pr_nummer, merged_by, auto_godkand, auto_bevis, arende_id)
      values (repeat('a', 40), 999261, 'selftest', true, jsonb_build_object('sha', repeat('a', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a),
             (repeat('b', 40), 999262, 'selftest', true, jsonb_build_object('sha', repeat('b', 40), 'ci', 'rod', 'squash', true, 'c_lista', '[]'::jsonb), a2),
             -- 246:s bedömning underkände mergen (till exempel ingen ACK) fast CI, squash och C-listan ser rätt ut.
             (repeat('c', 40), 999263, 'selftest', false, jsonb_build_object('sha', repeat('c', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a3);
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a) <> 'stangd' or (select utfall from zeus_arende where id = a) not like 'verifierad: grön CI, ej C-listad%'
         or exists (select 1 from zeus_utredning x where x.arende_id = a) then
        msg := 'mergeärendet stängdes inte utan modellanrop';
      elsif (select status from zeus_arende where id = a2) = 'stangd' then
        msg := 'ett mergeärende med rött CI stängdes';
      elsif (select status from zeus_arende where id = a3) = 'stangd' then
        msg := 'ett mergeärende som 246:s bedömning underkände stängdes som verifierat';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11. En sammanfattning om dagen; gårdagens stängs också när inget står öppet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:2000-01-01',
              'rubrik', 'Självtest 261: gårdagens sammanfattning', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a2) <> 'stangd' then
        msg := 'gårdagens sammanfattning stängdes inte när inget stod öppet';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.status in ('oppen', 'pagar')) then
        msg := 'en sammanfattning lades fast inget stod öppet';
      end if;
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:gammal',
             'rubrik', 'Självtest 261: gammalt ärende', 'beskrivning', 'Självtest 261.'));
      update zeus_arende set skapad_at = now() - interval '2 days' where id = a;
      perform zeus_utredning_svep();
      perform zeus_utredning_svep();
      if (select count(*) from zeus_arende x where x.kalla = 'arende_sammanfattning'
            and x.signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) <> 1
         or not exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.klass = 'info' and x.status = 'oppen'
                          and x.beskrivning like '%gammalt ärende%') then
        msg := coalesce(msg, 'ingen eller mer än en sammanfattning');
      elsif exists (select 1 from zeus_utredning x join zeus_arende y on y.id = x.arende_id where y.kalla = 'arende_sammanfattning') then
        msg := coalesce(msg, 'sammanfattningen utreddes');
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 12. Loggning och ångra en utredning.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:angra',
             'rubrik', 'Självtest 261: ångra', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      select * into u from zeus_utredning where arende_id = a;
      sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = 'utredning:' || u.id);
      if sj is null or (select bevis ->> 'klass' from zeus_sjalvandring where id = sj) <> 'A' then
        msg := 'utredningen loggades inte i zeus_sjalvandring';
      else
        begin
          perform zeus_sjalvandring_angra(sj);
          msg := 'ångra gick utan ägaren';
        exception when others then null;
        end;
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select status from zeus_utredning where id = u.id) <> 'avbruten' or (select status from agent_tasks where id = u.task_id) <> 'cancelled'
           or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := coalesce(msg, 'ångra avbröt inte utredningen');
        else
          perform zeus_utredning_svep();
          if exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
            msg := coalesce(msg, 'en ångrad utredning startades om');
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '12. punkt 5: besluten loggas i zeus_sjalvandring och ägaren kan ångra en utredning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Ingen teknisk fråga i beslutskön under provet.
    test := '13. ingen teknisk fråga i zeus_agarbeslut';
    n := (select count(*) from zeus_agarbeslut where status = 'vantar');
    ok := n = n0 and v_nya = 0;
    detalj := case when ok then 'ok' else (v_nya + n - n0) || ' nya frågor i proven' end;
    return next;

    -- 14. Gränserna: KÖR_IGEN lägger ingen rättning över bygge.max_rattningar (riktningsfrågan i stället), och samma
    --     systemfel igen inom fönstret efter ett löst ärende ger ingen ny utredning, bara en riktningsfråga.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic',
             forsok = coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2) where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'regel' is distinct from '261:system_ci' then
        msg := 'ingen flagga system_ci: ' || v::text;
      else
        update agent_tasks set status = 'completed', result = E'Kedjan är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'en rättning över bygge.max_rattningar lades';
        elsif (select status from zeus_byggorder where id = o) <> 'stoppad'
              or (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                    and b.forklaring like '%' || a || '%') <> 1 then
          msg := 'ordern stannade inte med en riktningsfråga';
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
          values (pl, p, 2, 1, x1, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into o2;
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o2;
          perform set_config('zeus.byggorder_fn', '', true);
          v := zeus_byggorder_granskad(o2, false, ci);
          perform zeus_utredning_svep();
          if v ->> 'regel' is distinct from '261:riktning' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
            msg := 'samma systemfel efter det lösta ärendet stoppades inte: ' || v::text;
          elsif (select count(*) from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) <> 1
                or (select count(*) from zeus_utredning x where x.arende_id = a) <> 1
                or exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
            msg := 'ett löst ärende inom fönstret gav en ny utredning, ett nytt ärende eller en rättning';
          elsif (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                   and b.forklaring like '%' || a || '%') <> 1 then
            msg := 'mer än en riktningsfråga för ärendet';
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '14. gränserna: ingen rättning över bygge.max_rattningar, och ett löst systemfel inom fönstret ger ingen ny utredning, bara en riktningsfråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 15. Ägarens frågor: ett stopp vid det gemensamma månadstaket går till ägaren, och en utredning som taket stoppar
    --     får "Behöver ägaren" direkt.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: totaltaket', wsz, 'failed',
              'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr, ny kostnad upp till 1 kr',
              true, now())
      returning id into t1;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut b on b.id = s.agarbeslut_id
                      where s.task_id = t1 and b.status = 'vantar' and b.beslutsklass = 'affar')
         or exists (select 1 from zeus_stoppvakt s where s.task_id = t1 and s.arende_id is not null)
         or (select status from agent_tasks where id = t1) <> 'failed' then
        msg := 'stoppet vid totaltaket gick inte till ägaren';
      else
        a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:tak',
               'rubrik', 'Självtest 261: taket', 'beskrivning', 'Självtest 261.'));
        perform zeus_utredning_svep();
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
               error = 'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        if (select ansvarig from zeus_arende where id = a) <> 'agaren'
           or (select nasta_atgard from zeus_arende where id = a) not like 'Behöver ägaren (261, budget)%'
           or (select count(*) from zeus_utredning where arende_id = a) <> 1 then
          msg := 'en utredning som totaltaket stoppade gick inte till ägaren direkt';
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '15. ägarens frågor: totaltaket, en nyckel eller riktningen går till ägaren, och en utredning som taket stoppar får "Behöver ägaren"';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    raise exception 'zeus_selftest_261_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    if sqlerrm <> 'zeus_selftest_261_rollback' then
      test := 'uppställning'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  test := '16. rättigheter: svepet, starten och avslutet bara för service_role, ångra bara för ägaren, tabellerna läses av ägaren';
  ok := has_function_privilege('service_role', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_utredning_svep()', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_avsluta(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_zz_utredning_guard()', 'execute')
    and (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_utredning'::regclass, 'zeus_utredning_hall'::regclass))
    and has_table_privilege('authenticated', 'zeus_utredning', 'select')
    and not has_table_privilege('authenticated', 'zeus_utredning', 'insert')
    and not has_table_privilege('service_role', 'zeus_utredning', 'insert')
    and not has_table_privilege('anon', 'zeus_utredning_hall', 'select')
    and not exists (select 1 from pg_policies where tablename in ('zeus_utredning', 'zeus_utredning_hall') and cmd <> 'SELECT');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$;

alter function public."zeus_selftest_incidenter_261"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_anropbar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  o uuid;
  pl uuid;
  p uuid;
  ide uuid;
  r jsonb;
  nekad text;
  old_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('zeus.modellbudget_prov', '1', true);  -- 201: provet gäller modellval, inte budget
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    -- Utgångsläge: inga modellnycklar i projekt.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws;
    perform set_config('zeus.secret_fn', '', true);

    -- 1. Utan nyckel, kod eller pris går ingen modell att anropa.
    test := 'utan nyckel i projekt, kod eller aktivt pris är modellen inte anropbar';
    ok := not zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5')
          and not zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3')  -- 244
          and not zeus_modell_anropbar('anthropic', 'claude-code')
          and jsonb_array_length(zeus_modell_forslag('koda-liten') -> 'kandidater') = 0;
    detalj := null; return next;

    -- 2. Med nycklar för anthropic och moonshot blir de anropbara; deepinfra aldrig (ingen kod i växeln). 244: växeln
    --    har kod för OpenAI, så provets leverantör utan anropsväg är deepinfra, och OpenAI får ingen nyckel här.
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values (gen_random_uuid(), ws, 'anthropic', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar'),
           (gen_random_uuid(), ws, 'moonshot', 'selftest 190', gen_random_uuid(), 'xxxx', 'okontrollerad'),
           (gen_random_uuid(), ws, 'deepinfra', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');  -- 244
    perform set_config('zeus.secret_fn', '', true);
    test := 'med nyckel blir anthropic och moonshot anropbara, deepinfra (ingen kod) och abonnemang aldrig';
    ok := zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5') and zeus_modell_anropbar('moonshot', 'kimi-k3')
          and not zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') and not zeus_modell_anropbar('anthropic', 'claude-code')
          and not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := (zeus_modell_forslag('koda-liten') -> 'kandidater')::text; return next;

    -- 3. Granskaren tas från en annan leverantör även när routningen för granska bara har byggarens.
    test := 'granskarkandidater är anropbara och finns från en annan leverantör än anthropic';
    ok := exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k where k ->> 'leverantor' <> 'anthropic')
          and not exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := zeus_granskare_kandidater()::text; return next;

    -- Ett godkänt projekt med en godkänd plan; första ordern får ett ogiltigt val (244: deepinfra som granskare i
    -- stället för 189:s openai, som växeln kan anropa sedan 244).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 190', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/190')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update board_projects set created_at = '1990-01-01' where id = p;
    r := zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Skelett',
           'mal', 'Minsta sida med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI grön'),
           'sokvagar', jsonb_build_array('site/*'), 'uppskattad_sek', 5, 'klass', 'koda-liten')),
           'Selftest 190: skelett först.');
    pl := (r ->> 'plan_id')::uuid;
    r := zeus_byggplan_godkann_intern(pl, (select sha256 from zeus_byggplaner where id = pl));
    o := (r ->> 'forsta_order')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'deepinfra', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 276: byggaren får användas trots en otillgänglig frivillig granskare.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'anropbar byggare kan användas utan anropbar AI-granskare';
    ok := zeus_byggorder_byggare(o) is not null
      and zeus_byggorder_byggare(o)->>'granskare_leverantor' is null
      and zeus_byggorder_byggare(o)->>'granskare_modell' is null; detalj := null; return next;

    -- 276: ett bortfall för granskaren orsakar inget nytt byggarmodellval.
    perform zeus_byggorder_omval();
    test := 'omvalet ändrar inte en giltig byggare på grund av otillgänglig frivillig granskare';
    ok := (select granskare_leverantor='deepinfra' and granskare_modell='moonshotai/Kimi-K3'
                  and zeus_modell_anropbar(bygg_leverantor,bygg_modell) and status='planerad'
             from zeus_byggorder where id=o);
    detalj := (select bygg_leverantor || '/' || bygg_modell || ' + ' || granskare_leverantor || '/' || granskare_modell
                 from zeus_byggorder where id = o); return next;

    -- 6. Valet nekar en granskare som inte går att anropa.
    nekad := null;
    begin
      perform set_config('zeus.modellval_auto', '1', true);
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'anthropic', 'claude-sonnet-5-5', 'deepinfra', 'moonshotai/Kimi-K3',
                                         'Selftest 190: ogiltig granskare.');
    exception when others then
      nekad := sqlerrm;
    end;
    perform set_config('zeus.modellval_auto', '', true);
    test := 'valet nekar en granskare som växeln inte kan anropa';
    ok := nekad like '%kan inte anropas av växeln%'; detalj := nekad; return next;

    -- 276: ingen annan reviewers nyckel krävs för ett giltigt byggarmodellval.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws and kind = 'moonshot';
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'deepinfra', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_omval();
    test := 'utan separat granskare kvarstår byggval utan granskarväntan eller leveransgodkännande';
    ok := zeus_byggorder_byggare(o) is not null
          and exists(select 1 from zeus_byggorder where id=o and status='planerad')
          and not exists (select 1 from agent_events where event_type='byggorder_modellval_saknas'
                        and data->>'order'=o::text and data->>'orsak' like '%ingen granskare%');
    detalj := null; return next;

    -- 8. Rättigheter.
    test := 'rättigheter: interna funktioner nås inte av API-rollerna';
    ok := not has_function_privilege('authenticated', 'zeus_modell_anropbar(text,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggorder_omval()', 'execute')
          and not has_function_privilege('anon', 'zeus_granskare_kandidater()', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    perform set_config('zeus.secret_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;

alter function public."zeus_selftest_modellval_anropbar"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_uppgift()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  msg text;
  v text;
  v2 text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Modellerna: Fable 5.1 har ett pris, och koda-stor har Claude-modellerna före Kimi K3.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'anthropic' and model = 'claude-fable-5-1'
                   and aktiv and sek_per_mtok_in = 110 and sek_per_mtok_out = 550) then
    msg := 'Fable 5.1 saknar pris';
  elsif (select string_agg(model, ',' order by ordning) from zeus_routing
          where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%')
        <> 'claude-opus-5-5,claude-fable-5-1,claude-sonnet-5-5' then
    msg := 'koda-stor saknar Opus 5.5, Fable 5.1 och Sonnet 5.5 i den ordningen';
  elsif (select min(ordning) from zeus_routing where klass = 'koda-stor' and model ilike '%kimi%')
        < (select max(ordning) from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%') then
    msg := 'Kimi K3 står före Claude-modellerna i koda-stor';
  elsif not zeus_modell_fel('Bygget stoppades: växeln HTTP 402 budget_sparr: slut')
     or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar')
     or zeus_modell_fel('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: motsägelse')
     or zeus_modell_fel('Bygget stoppades: repot är inte projektets eget repo') then
    msg := 'fel klassning av vilka fel som byter modell';
  end if;
  test := 'modellerna: Fable 5.1 har pris; Opus, Fable och Sonnet före Kimi i koda-stor; rätt fel byter modell';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 199', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/199')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 199: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Storleken: en liten del är liten; samma del med fem krav och många mappar är stor, och då väljs
    --    en stor modell före Kimi.
    if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-liten' then
      msg := 'en liten del bedömdes som stor: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder
         set klart_nar = array['a', 'b', 'c', 'd', 'e'],
             sokvagar = array['src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts']
       where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-stor' then
        msg := 'en stor del bedömdes som liten: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
      else
        perform zeus_byggorder_valj_auto(o);
        select klass || ' ' || bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
        select 'koda-stor ' || (k ->> 'leverantor') || '/' || (k ->> 'modell') into v2
          from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k limit 1;
        if v is distinct from v2 then
          msg := 'den stora delen fick ' || coalesce(v, 'ingen modell') || ', inte ' || coalesce(v2, '?');
        elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k where (k ->> 'kvalificerad')::boolean) and v not like '%claude-opus-5-5' then
          msg := 'utan underlag ska Opus 5.5 väljas först för en stor del, inte ' || v;
        elsif (select valmotivering from zeus_byggorder where id = o) not like '%Zeus bedömer delen som stor%' then
          msg := 'motiveringen säger inte varför delen är stor';
        end if;
      end if;
    end if;
    test := 'Zeus bedömer storleken själv: liten del liten, stor del stor och då den starkaste stora modellen (utan underlag Opus 5.5)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök byter modell; en modell som misslyckats väljs inte igen för ordern.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klart_nar = array['CI grön'], sokvagar = array['index.html'] where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 199: modellval.');
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren blev inte klar på 40 varv' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if not exists (select 1 from zeus_byggorder_modellfel where order_id = o and leverantor = bl and modell = bm) then
      msg := 'den misslyckade modellen sparades inte';
    elsif v = bl || '/' || bm then
      msg := 'samma modell valdes igen efter ett misslyckat försök';
    elsif (select klass from zeus_byggorder where id = o) <> 'koda-stor' then
      msg := 'efter ett misslyckat försök gick Zeus inte upp till de starkare modellerna';
    elsif not exists (select 1 from agent_events where task_id = tk and event_type = 'byggorder_modellbyte'
                        and data ->> 'till' like v || '%') then
      msg := 'modellbytet loggades inte';
    end if;
    if msg is null then
      -- 200: ett budgetstopp med den nya modellen. Både en dyrare och en billigare oprövad modell finns
      -- kvar; Zeus väljer aldrig den dyrare.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr' where id = tk;
      select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
      if v2 in (v, bl || '/' || bm) then
        msg := 'en modell som redan misslyckats valdes igen: ' || v2;
      elsif (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v2)
          > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v) then
        msg := 'efter budgetstoppet valdes en dyrare modell: ' || v2 || ' i stället för ' || v;
      elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k
                          where (k ->> 'leverantor') || '/' || (k ->> 'modell') not in (v, v2, bl || '/' || bm)
                            and (select p.sek_per_mtok_out from zeus_model_prices_idag p
                                  where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell')
                                > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v)) then
        msg := 'provet saknar en dyrare oprövad modell och prövar därför inte prisgränsen';
      elsif (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
        msg := 'fel antal sparade misslyckanden';
      end if;
    end if;
    test := 'ett misslyckat försök byter till en starkare modell; efter budgetstopp aldrig en dyrare (200); en misslyckad modell väljs inte igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    v := v2;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
    if v2 = v or exists (select 1 from zeus_byggorder_modellfel f where f.order_id = o
                           and f.leverantor || '/' || f.modell = v2) then
      msg := 'en modell som redan misslyckats valdes igen: ' || v2;
    end if;
    test := 'ett nytt modellfel byter igen till en oprövad modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ordern går inte att bygga: ingen modell byts, inget sparas.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna'
     where id = tk;
    if (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o) <> v2
       or (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 3 then
      msg := 'ett fel i ordern bytte modell';
    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser misslyckandena, ingen skriver direkt, funktionerna är inte öppna för webben';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_byggorder_modellfel'::regclass)
    and has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'insert')
    and not has_table_privilege('anon', 'zeus_byggorder_modellfel', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_bedom_klass(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_modell_fel(text)', 'execute')
    and exists (select 1 from pg_trigger where tgname = 'zeus_modellbyte_vid_fel' and tgrelid = 'agent_tasks'::regclass);
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$;

alter function public."zeus_selftest_modellval_uppgift"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_openai_aistudio_244()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  n int;
  r record;
  pws uuid;
  k text;
  val jsonb;
  ovriga text[];
begin
  begin
    -- 1. Växelns kod: listan är exakt kodens, med de två nya.
    test := 'zeus_vaxel_implementerade har openai och gemini_aistudio, i kodens ordning';
    ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'];  -- 247
    detalj := case when ok then 'ok' else zeus_vaxel_implementerade()::text end; return next;

    -- 2. Priserna: aktiva, med cachepriser och faktor för långt underlag; gpt-6.1-sol exakt; AI Studio med cacheträff.
    msg := null;
    for r in select v.model, p.aktiv, p.sek_per_mtok_in, p.sek_per_mtok_out, p.sek_per_mtok_cache_las, p.sek_per_mtok_cache_skriv,
                    p.lang_kontext_troskel, p.lang_kontext_faktor
               from (values ('gpt-6-luna'), ('gpt-6.1-sol'), ('gpt-6-astra')) v(model)
               left join zeus_model_prices_idag p on p.provider = 'openai' and p.model = v.model loop
      if r.aktiv is not true or r.sek_per_mtok_in is null or r.sek_per_mtok_out is null or r.sek_per_mtok_cache_las is null
         or r.sek_per_mtok_cache_skriv is null then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar aktivt pris eller cachepris';
      end if;
      if r.lang_kontext_troskel is distinct from 272000 or r.lang_kontext_faktor is distinct from 2.00 then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar faktorn för långt underlag';
      end if;
    end loop;
    if not exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'gpt-6.1-sol'
                    and (sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv) = (22.00, 110.00, 1.10, 27.50)) then
      msg := coalesce(msg || '; ', '') || 'gpt-6.1-sol har inte 22/110/1,10/27,50 kr';
    end if;
    if not exists (select 1 from zeus_model_prices_idag where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash'
                    and aktiv and sek_per_mtok_in is not null and sek_per_mtok_cache_las is not null) then
      msg := coalesce(msg || '; ', '') || 'gemini-3.8-flash (AI Studio) saknar aktivt pris med cacheträff';
    end if;
    if exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'codex' and tier <> 'abonnemang') then
      msg := coalesce(msg || '; ', '') || 'codex är inte längre abonnemang';
    end if;
    test := 'priserna för gpt-6-luna, gpt-6.1-sol och gpt-6-astra är aktiva med cache och långt underlag; AI Studio med cacheträff';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen: byggarklasserna har de nya modellerna, ingen av dem först, och DeepSeek och MiMo står kvar sist.
    msg := null;
    for r in select * from (values ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'), ('koda-liten', 'openai', 'gpt-6.1-sol'),
                                   ('koda-stor', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                   ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
      select count(*) into n from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model;
      if n <> 1 then msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' i ' || r.klass || ': ' || n || ' rader'; end if;
      if exists (select 1 from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model
                  and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = r.klass)) then
        msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' står först i ' || r.klass;
      end if;
    end loop;
    for r in select x.klass, x.provider from zeus_routing x
              where x.provider in ('deepseek', 'xiaomi_mimo')
                and x.ordning < (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) loop
      msg := coalesce(msg || '; ', '') || r.provider || ' står inte sist i ' || r.klass;
    end loop;
    test := 'routningen: de nya i koda-liten och koda-stor, aldrig först; deepseek och xiaomi_mimo kvar sist';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: bara Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['openai', 'gemini_aistudio'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'openai' then 'gpt-6.1-sol' else 'gemini-3.8-flash' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar openai och gemini_aistudio';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Förmågan: api-väg och rätt nivå för trappan.
    select count(*) into n from zeus_modell_formaga f
     where f.vag = 'api' and ((f.provider, f.model, f.niva) in (('openai', 'gpt-6.1-sol', 2), ('openai', 'gpt-6-astra', 3),
                                                                 ('gemini_aistudio', 'gemini-3.8-flash', 2)));
    test := 'förmågan: gpt-6.1-sol nivå 2, gpt-6-astra nivå 3, gemini-3.8-flash (AI Studio) nivå 2, alla api';
    ok := n = 3; detalj := case when ok then 'ok' else n || ' av 3' end; return next;

    -- 6. Anropbarhetskontrollen: utan nyckel i projekt är ingen av dem valbar som byggare.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('openai', 'gemini_aistudio');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                     ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_anropbar(r.provider, r.model) or zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' valbar utan nyckel';
        end if;
      end loop;
    end if;
    test := 'utan nyckel i projekt är openai och gemini_aistudio inte valbara som byggare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Med en fungerande nyckel i projekt: valbara i båda byggarklasserna och i trappan; abonnemangen fortfarande inte.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      update zeus_providers set aktiv = true where id in ('openai', 'gemini_aistudio') and not aktiv;
      foreach k in array array['openai', 'gemini_aistudio'] loop
        update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array[k]
         where id = pws and not (k = any(tillatna_leverantorer));
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 244', gen_random_uuid(), 'zzzz', 'fungerar');
      end loop;
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6.1-sol'),
                                     ('koda-stor', 'openai', 'gpt-6-astra'), ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
                                     ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if not zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' inte valbar i ' || r.klass;
        end if;
      end loop;
      if zeus_modell_anropbar('openai', 'codex') or zeus_modell_anropbar('gemini_aistudio', 'jules') then
        msg := coalesce(msg || '; ', '') || 'en abonnemangsagent blev anropbar';
      end if;
      -- Trappan (227): med alla andra leverantörer upptagna väljer nivå 2 en av de nya, och nivå 3 gpt-6-astra.
      if to_regprocedure('zeus_byggorder_fri_modell(integer,bigint,bigint,text[],numeric)') is not null then
        select array_agg(p.id) into ovriga from zeus_providers p where p.id not in ('openai', 'gemini_aistudio');
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 2, 20000::bigint, 4000::bigint, ovriga;
        if val is null or not (val ->> 'provider') in ('openai', 'gemini_aistudio') then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 2 valde ' || coalesce(val::text, 'ingen');
        end if;
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 3, 20000::bigint, 4000::bigint, ovriga;
        if val is null or val ->> 'model' <> 'gpt-6-astra' then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 3 valde ' || coalesce(val::text, 'ingen');
        end if;
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är de valbara som byggare i koda-liten och koda-stor och i trappan';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;

alter function public."zeus_selftest_openai_aistudio_244"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_selftest_personuppgifter_228()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record; x uuid; y uuid; egen uuid; poly uuid; v_order uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Ingen leverantör har kvar personuppgifter_ok = false (241: inte heller DeepSeek och MiMo), och varje anteckning
    --    har beslutsraden. Bara det: en anteckning är information som ägaren får redigera, och en redigering ska inte ge rött.
    msg := null;
    ok := not exists (select 1 from zeus_providers where not personuppgifter_ok);
    if not ok then
      msg := 'personuppgifter_ok är false för: ' || (select string_agg(id, ', ' order by id) from zeus_providers
                                                      where not personuppgifter_ok);
    end if;
    for v in select id, anteckning from zeus_providers order by id loop
      if coalesce(v.anteckning, '') not like '%Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).%' then
        msg := coalesce(msg || '; ', '') || v.id || ': anteckningen saknar beslutsraden';
      end if;
    end loop;
    if (select column_default from information_schema.columns where table_schema = 'public' and table_name = 'zeus_providers'
         and column_name = 'personuppgifter_ok') is distinct from 'true' then
      msg := coalesce(msg || '; ', '') || 'standardvärdet för personuppgifter_ok är inte true';
    end if;
    test := 'alla leverantörer: personuppgifter_ok = true (228, och 241 för deepseek och xiaomi_mimo); beslutsraden i varje anteckning (Tobias 2026-11-05)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;


    -- 2. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. En testorder med aktiva nycklar, även för deepseek och xiaomi_mimo i projekt: valet är anropbart, byggaren och
    --    granskaren är olika leverantörer och ordern väntar inte på ett modellval. 241: de två får väljas som övriga.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 228', gen_random_uuid(), 'zzzz', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Personuppgifter självtest 228', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/228')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 228: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if (select bygg_modell from zeus_byggorder where id = o) is null then perform zeus_byggorder_valj_auto(o); end if;
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.bygg_leverantor = v.granskare_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart: molnets urval (zeus_moln_nasta_bygge) skulle aldrig ta den';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'testorder med aktiva nycklar (även deepseek och mimo i projekt): valet är anropbart, olika leverantörer, och ordern väntar inte (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma order med DeepSeek först i klassen (som efter Sätt först): ordern får ett anropbart val (241: DeepSeek
    --    får väljas; zeus_selftest_utan_sparr_241 prövar att den väljs).
    msg := null;
    update zeus_routing set ordning = ordning + 100
     where klass = 'koda-liten' and not (provider = 'deepseek' and model = 'deepseek-flash');
    update zeus_routing set ordning = 1 where klass = 'koda-liten' and provider = 'deepseek' and model = 'deepseek-flash';
    perform zeus_byggorder_valj_auto(o);
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.granskare_leverantor = v.bygg_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'med DeepSeek först i koda-liten får ordern ett anropbart val med olika leverantörer (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Anteckningsfunktionen, prövad på fasta texter (inte på driftens anteckningar, som ägaren får redigera).
    msg := null;
    -- Redigerade anteckningar: bara de exakta ursprungliga meningarna byts; allt annat står kvar oförändrat och
    -- beslutsraden läggs till sist. Moonshots krav läggs till om det saknas, aldrig två gånger.
    for v in select * from (values
        ('moonshot', '0.6: inga personuppgifter och inget opublicerat material utan Tobias uttryckliga tillstånd. Ägarens rad.', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Ägarens rad.'),
        ('moonshot', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', 'OpenAI-format. Ägaren skrev om allt.', 'OpenAI-format. Ägaren skrev om allt. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', '', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', null, '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('nebius', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Ägarens rad. Aldrig kunddata.', 'Ägarens rad. Aldrig kunddata. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'Skicka aldrig personuppgifter hit. Aldrig las-stor.', 'Skicka aldrig personuppgifter hit. Aldrig las-stor. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05) men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.',
         'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05). Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('gemini_aistudio', 'AI Studio-nyckel. Inte för personuppgifter (0.8).', 'AI Studio-nyckel. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('mistral', 'Mistral. personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.', 'Mistral. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('anthropic', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).')) x(id, fore, vantat) loop
      k := zeus_personuppgifter_anteckning_228(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'anteckningsfunktionen: bara exakta spärrmeningar byts; moonshot behåller kravet på tillstånd, deepseek och xiaomi_mimo kravet att aldrig skicka kunddata';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Datakategorin (standardnej). Ett nytt uppdrag är kund. Bara självbyggets väg i Zeus egen cell ger intern kod:
    --    zeus_byggorder_uppdrag kopplar uppdraget till en cellorder och triggern märker det. Varje avvikelse från det
    --    ursprunget nekas, och ingen roll utom service_role och SQL kan märka.
    msg := null;
    if has_function_privilege('authenticated', 'zeus_uppdrag_intern_kod(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_uppdrag_intern_kod(uuid)', 'execute') then
      msg := 'authenticated eller anon får anropa zeus_uppdrag_intern_kod';
    end if;
    if exists (select 1 from pg_proc where proname = 'zeus_uppdrag_intern_kod' and pronargs <> 1) then
      msg := coalesce(msg || '; ', '') || 'zeus_uppdrag_intern_kod tar fortfarande ett repo från anroparen';
    end if;
    egen := (select project_id from zeus_projekt_infra where sjalv);
    if egen is null or not zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'Zeus egen cell saknas eller känns inte igen'; end if;
    if zeus_ar_egen_cell(p) or zeus_ar_egen_cell(null) or zeus_ar_egen_cell(gen_random_uuid()) then
      msg := coalesce(msg || '; ', '') || 'ett annat projekt räknades som Zeus egen cell';
    end if;
    -- Självbyggets väg: ägaren godkänner en plan i cellen, och zeus_byggorder_uppdrag skapar och kopplar uppdraget.
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'aktiv' where id = egen;
    r := zeus_byggplan_foresla(egen, delar, 'Selftest 228: en del i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = egen;
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'självbyggets uppdrag märktes inte: '
             || coalesce((select data ->> 'orsak' from agent_events where task_id = x and event_type = 'datakategori_ej_markerad' limit 1), 'ingen orsak');
    end if;
    -- Varje villkor: samma giltiga uppdrag med ett fält ändrat ger ett hinder.
    if zeus_datakategori_hinder((select t from agent_tasks t where t.id = x)) is not null then
      msg := coalesce(msg || '; ', '') || 'det giltiga uppdraget har ett hinder';
    end if;
    for k in select unnest(array['projekt_id:annat', 'projekt_id:null', 'id:utan_order', 'workspace:mingle', 'workspace:aurefold',
                                 'projekt_typ:marknad', 'board_project_id', 'schedule_id', 'rad_id', 'source:board',
                                 'source:ide_underlag', 'source:stripe', 'goal:[UTSKICK]', 'goal:[IDÉBEVAKNING]', 'goal:[STYRELSE]']) loop
      if zeus_datakategori_hinder(jsonb_populate_record((select t from agent_tasks t where t.id = x),
           case k when 'projekt_id:annat' then jsonb_build_object('projekt_id', p)
                  when 'projekt_id:null' then jsonb_build_object('projekt_id', null)
                  when 'id:utan_order' then jsonb_build_object('id', gen_random_uuid())
                  when 'workspace:mingle' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'mingle'))
                  when 'workspace:aurefold' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'aurefold'))
                  when 'projekt_typ:marknad' then jsonb_build_object('projekt_typ', 'marknad')
                  else case when k like 'source:%' then jsonb_build_object('source', split_part(k, ':', 2))
                            when k like 'goal:%' then jsonb_build_object('goal', split_part(k, ':', 2) || ' självtest')
                            else jsonb_build_object(k, gen_random_uuid()) end end)) is null then
        msg := coalesce(msg || '; ', '') || 'intern kod godtogs med ' || k;
      end if;
    end loop;
    -- Ett intern-kod-uppdrag kan inte senare flyttas till ett annat projekt.
    begin
      perform set_config('zeus.projekt_fn', '1', true);
      update agent_tasks set projekt_id = p where id = x;
      msg := coalesce(msg || '; ', '') || 'ett intern-kod-uppdrag fick ett annat projekt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.projekt_fn', '', true);
    -- Direkt skrivning och fel roll nekas.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, source)
    values ('självtest 228 direkt', (select id from zeus_workspaces where slug = 'projekt'), egen, 'bygg', 'projekt')
    returning id into y;
    perform set_config('zeus.projekt_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then msg := coalesce(msg || '; ', '') || 'standardvärdet är inte kund'; end if;
    begin
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'intern_kod sattes direkt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara zeus_uppdrag_intern_kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_uppdrag_intern_kod(x);
      msg := coalesce(msg || '; ', '') || 'ägarens inloggning (authenticated) anropade märkningen';
    exception when others then null;
    end;
    begin
      perform set_config('zeus.datakategori_fn', '1', true);
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'authenticated satte intern_kod med flaggan';
    exception when others then null;
    end;
    perform set_config('zeus.datakategori_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    -- 241 (Tobias 2026-11-06): DeepSeek och MiMo är tillåtna i projekt som övriga leverantörer; datakategorin styr inte
    -- leverantörsvalet.
    if not exists (select 1 from zeus_workspaces where slug = 'projekt' and tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
      msg := coalesce(msg || '; ', '') || 'deepseek och xiaomi_mimo är inte tillåtna i projekt (241)';
    end if;
    test := 'datakategori: bara självbyggets väg i Zeus egen cell ger intern kod; varje avvikande fält, direkt skrivning och fel roll nekas; deepseek och mimo tillåtna i projekt (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Utanför självbyggets väg blir inget intern kod: ett uppdrag i cellen utan cellorder, ett uppdrag utan markörer
    --    vars mål bär kundtext, och Polymorphic-, Mingle- och Aurefold-byggen (även med en byggorder) förblir kund.
    msg := null;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('Sammanfatta kundens mejl: anna.andersson@example.com, 070-123 45 67, Exempelföretaget AB 556677-8899.',
            (select id from zeus_workspaces where slug = 'zeus'), 'cancelled')
    returning id into y;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := 'ett uppdrag med kundtext utan markörer märktes';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget har inget självbyggets ursprung%' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: utan cellorder', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, egen, 'bygg', 'pending')  -- pending: bara cellordern saknas (kravet på pending, #546 P3)
    returning id into y;
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder märktes';
    end if;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder godtogs av märkningen';
    exception when others then null;
    end;
    -- En infrarad med Zeus repo men utan sjalv är inte Zeus egen cell.
    insert into board_projects (name, slug) values ('Kopia självtest 228', 'kopia-sjalvtest-228') returning id into y;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (y, 'kopia-sjalvtest-228', 'Carneteg/Project-Zeus', '', 'klar', false);
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'en infrarad utan sjalv räknades som Zeus egen cell'; end if;
    -- Även projektet project-zeus är ingen cell när sjalv är av (slugen räcker inte ensam).
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      if zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'project-zeus utan sjalv räknades som Zeus egen cell'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'utan sjalv: ' || sqlerrm; end if;
    end;
    -- Kundprojekt med egna infrarader och ett bygguppdrag kopplat till en byggorder (som självbyggets väg gör det).
    foreach k in array array['Polymorphic', 'Mingle', 'Aurefold'] loop
      insert into board_projects (name, slug) values (k || ' självtest 228', lower(k) || '-sjalvtest-228') returning id into y;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      values (y, lower(k) || '-sjalvtest-228', 'Carneteg/' || lower(k), '', 'klar', false);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: ' || k, (select id from zeus_workspaces where slug = 'projekt'),
              'projekt', 5, y, 'bygg', 'cancelled')
      returning id into x;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, task_id)
      select o2.plan_id, y, length(k) % 7 + 2, k, 'Självtest 228: ' || k, array['a'], array['a'], 5, x from zeus_byggorder o2 where o2.id = o
      returning id into v_order;
      if k = 'Polymorphic' then poly := v_order; end if;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select datakategori from agent_tasks where id = x) <> 'kund' then
        msg := coalesce(msg || '; ', '') || k || ' märktes som intern kod';
      end if;
      begin
        perform zeus_uppdrag_intern_kod(x);
        msg := coalesce(msg || '; ', '') || k || ': märkningen godtog bygget';
      exception when others then
        if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget hör till ett annat projekt%' then
          msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
        end if;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || k || ' kunde bli Zeus egen cell';
      exception when others then null;
      end;
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    test := 'utanför självbyggets väg: kundtext utan markörer, celluppdrag utan cellorder och Polymorphic, Mingle och Aurefold blir aldrig intern kod';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Ägarens val för Zeus egen cell: ägaren kan välja DeepSeek för cellens order; den effektiva byggaren och dispatch
    --    godtar valet. 241 (Tobias 2026-11-06): Polymorphic och en cellorder vars uppdrag är kund får DeepSeek på samma
    --    sätt (ingen cellbegränsning), med nyckeln i projekt som för övriga leverantörer.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), k, 'självtest 228 cell', gen_random_uuid(), 'cell', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek är inte anropbar för vanliga byggordrar (241)'; end if;
    if not zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') then msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar för cellen'; end if;
    if not (zeus_modell_anropbar_cell(poly, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(poly, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för Polymorphic (241)';
    end if;
    -- Även en Polymorphic-order utan uppdrag (som cellens order innan självbyggets väg skapat uppdraget).
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select b.plan_id, b.project_id, 15, 'Polymorphic utan uppdrag', 'Självtest 228: Polymorphic utan uppdrag', array['a'], array['a'], 5
      from zeus_byggorder b where b.id = poly
    returning id into v_order;
    perform set_config('zeus.byggorder_fn', '', true);
    if not (zeus_modell_anropbar_cell(v_order, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(v_order, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för en Polymorphic-order utan uppdrag (241)';
    end if;
    -- Ägarens överstyrning av cellens order (o, från prov 6).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'deepseek', 'modell', 'deepseek-flash'),
                                 'Självtest 228: ägaren väljer DeepSeek för Zeus egen cell.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Dispatch: med molnet och självbygget på väljer urvalet cellens order.
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde ' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen order') || ', inte cellens';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if (select datakategori from agent_tasks where id = (select task_id from zeus_byggorder where id = o)) <> 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'cellens uppdrag är inte intern kod';
    end if;
    -- 241 (Tobias 2026-11-06): datakategorin styr inte leverantörsvalet. En cellorder vars uppdrag är kund behåller
    -- DeepSeek i ägarvalet, den effektiva byggaren och dispatch.
    y := (select task_id from zeus_byggorder where id = o);
    update agent_tasks set datakategori = 'kund' where id = y;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'en cellorder med ett kunduppdrag nekade DeepSeek (241)';
    end if;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren för ett kunduppdrag blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen') || ' (241)';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde inte cellordern med DeepSeek för ett kunduppdrag (241)';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    -- Granskningen av #546 (P3): bara ett uppdrag som väntar (pending) märks; ett avbrutet eller pågående nekas.
    -- Statusbytet görs i ett eget block som rullas tillbaka (det rör även orderns status).
    foreach k in array array['cancelled', 'running'] loop
      begin
        execute format('update agent_tasks set status = %L where id = %L', k, y);
        begin
          perform zeus_markera_intern_kod(y);
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' märktes som intern kod';
        exception when others then
          if sqlerrm not like 'zeus_spärr: bara ett uppdrag med status pending%' then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm; end if;
        end;
        if (select datakategori from agent_tasks where id = y) <> 'kund' then
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' blev intern kod';
        end if;
        raise exception 'zeus_selftest_rollback';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || k || ' (status): ' || sqlerrm; end if;
      end;
    end loop;
    perform zeus_markera_intern_kod(y);
    -- Zeus val av modell (zeus_byggorder_valj_modell): cellen och Polymorphic godtar DeepSeek (241).
    begin
      perform zeus_byggorder_valj_modell(poly, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                         'Självtest 241: Polymorphic får DeepSeek som övriga leverantörer.');
      if (select bygg_leverantor from zeus_byggorder where id = poly) is distinct from 'deepseek' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick inte DeepSeek (241)';
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'Polymorphic (241): ' || sqlerrm;
    end;
    perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                       'Självtest 228: Zeus väljer DeepSeek för cellen.');
    if (select bygg_leverantor from zeus_byggorder where id = o) <> 'deepseek' then msg := coalesce(msg || '; ', '') || 'cellen fick inte DeepSeek'; end if;
    -- Arbetaren får aldrig cellens intern-kod-uppdrag (bara zeus-sjalvbygge.yml).
    if position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_next_task_ws(uuid,text[])'::regprocedure)) = 0
       or position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_specific_task_ws(uuid,text[],uuid)'::regprocedure)) = 0 then
      msg := coalesce(msg || '; ', '') || 'arbetarens hämtning saknar spärren för intern kod';
    end if;
    -- Raden för Zeus egen cell ändras aldrig, och sjalv kan inte sättas på ett annat projekt.
    begin
      update zeus_projekt_infra set repo = 'Carneteg/annat' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens repo kunde ändras';
    exception when others then null;
    end;
    begin
      update zeus_projekt_infra set slug = 'x' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde ändras';
    exception when others then null;
    end;
    begin
      -- Ett annat projekt kan inte bli Zeus egen cell, inte ens när cellen tillfälligt stängts av.
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus'
       where project_id = (select project_id from zeus_projekt_infra where slug = 'kopia-sjalvtest-228');
      msg := coalesce(msg || '; ', '') || 'ett annat projekt blev Zeus egen cell';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Flytt självtest 228', 'flytt-sjalvtest-228') returning id into y;
      update zeus_projekt_infra set project_id = y where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens rad kunde flyttas till ett annat projekt';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: Zeus egen cell flyttas aldrig%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    -- En cellorder som pekas om lämnar sitt uppdrag som kund.
    y := (select task_id from zeus_byggorder where id = o);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett uppdrag som cellordern släppte förblev intern kod';
    end if;
    test := 'Zeus egen cell: ägarens val av DeepSeek godtas och når dispatch; Polymorphic och ett kunduppdrag får DeepSeek (241); arbetaren hämtar aldrig intern kod; cellens rad låst; omkopplad order ger kund';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Cellen är bunden till slugen project-zeus (granskningen av #546, P2-1). Omdöpning, en ny slug och att
    --    Polymorphic tar slugen nekas, även när cellen tillfälligt är avstängd; cellens projekt tas aldrig bort; och
    --    zeus_ar_egen_cell kräver slugen själv (med triggern avstängd ger en omdöpning ingen cell).
    msg := null;
    if not zeus_ar_egen_cell(egen) then msg := 'Zeus egen cell känns inte igen'; end if;
    y := (select project_id from zeus_byggorder where id = poly);
    begin
      update board_projects set slug = 'kundprojekt' where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde döpas om';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'omdöpning: ' || sqlerrm;
      end if;
    end;
    begin
      alter table board_projects disable trigger zeus_board_projects_cell_slug_guard;
      update board_projects set slug = 'kundprojekt' where id = egen;
      if zeus_ar_egen_cell(egen) then
        msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog cellen med slugen kundprojekt';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'slugkravet: ' || sqlerrm; end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Ny slug självtest 228', 'project-zeus');
      msg := coalesce(msg || '; ', '') || 'ett nytt projekt fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'ny slug: ' || sqlerrm;
      end if;
    end;
    begin
      update board_projects set slug = 'project-zeus' where id = y;
      msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic: ' || sqlerrm;
      end if;
    end;
    begin
      delete from board_projects where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens projekt kunde tas bort';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'borttagning: ' || sqlerrm;
      end if;
    end;
    -- Med cellen avstängd (sjalv = false) kan slugen fortfarande inte döpas om, och Polymorphic blir aldrig cellen.
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      begin
        update board_projects set slug = 'kundprojekt' where id = egen;
        msg := coalesce(msg || '; ', '') || 'den avstängda cellens slug kunde döpas om';
      exception when others then
        if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' then msg := coalesce(msg || '; ', '') || 'avstängd: ' || sqlerrm; end if;
      end;
      begin
        update board_projects set slug = 'project-zeus' where id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen när cellen var avstängd';
      exception when others then null;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic blev Zeus egen cell när cellen var avstängd';
      exception when others then null;
      end;
      if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog Polymorphic'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'avstängd cell: ' || sqlerrm; end if;
    end;
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'Polymorphic räknas som Zeus egen cell'; end if;
    test := 'Zeus egen cell bunden till slugen project-zeus: omdöpning, ny slug, Polymorphic och borttagning nekas; zeus_ar_egen_cell kräver slugen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;

alter function public."zeus_selftest_personuppgifter_228"() owner to "postgres";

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
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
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
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                      or (v ->> 'vantetak') is distinct from 'true'
                    then 'taket för antal väntor gav inte trappans val: ' || v::text
                    when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%taket för väntan är nått%'
                    then 'valmotiveringen nämner inte taket' else 'ok' end);
    -- Taket, tid: den första väntan i följden ligger 5 timmar bakåt (bygge.vanta_max_timmar 4): ordern byggs.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: en ny följd började inte med en väntan: ' || v::text end;
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '5 hours'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o1);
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
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över budget gav inte väntan: ' || v::text end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över månadstaket gav inte väntan: ' || v::text end);
    delete from zeus_modell_budget;
    fel := coalesce(fel, case when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                              then 'ordern stoppades med en fråga i stället för att vänta' end);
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
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from fla
                  or (v ->> 'egen_modell') is distinct from 'true'
                then 'orderns eget lediga val behölls inte: ' || v::text end;
    -- Orderns eget val ryms inte i budgeten (0,40 kr): ordern väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.4, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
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
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    w := w || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                      or (v ->> 'egen_modell') is distinct from 'false'
                    then 'utforskningen bytte inte bort det egna valet: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_modell_formaga set niva = 1 where provider = 'gemini_vertex_eu' and model = fla;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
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
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                then 'kontroll: del 2 utforskade inte kimi: ' || v::text end;
    -- 5. Ett syskon med en aktiv körning men status planerad (del 3, moonshot): moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk3, (select forsok from agent_tasks where id = tk3), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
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
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true' or v ? 'upptagna'
                        then 'en order i ett annat projekt räknades som syskon: ' || v::text else 'ok' end);
    -- 7. Ordern själv (del 2 bygger med moonshot) är inget syskon: kimi utforskas, och trappan väljer sonnet fast
    -- del 2:s egen bygg_leverantor är anthropic.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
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
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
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
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') = 'true'
                          or coalesce(v ->> 'orsak', '') not like '%Ingen modell på nivå 3%'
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
  test := 'utan syskon: stoppet Ingen modell är oförändrat'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'väntetiden växer (2, 4, 8 … högst 60 min) och väntans nummer sparas'; ok := w[1] = 'ok'; detalj := w[1]; return next;
  test := 'taket: efter bygge.vanta_max_antal väntor byggs ordern med trappans val (som i 226)'; ok := w[2] = 'ok'; detalj := w[2]; return next;
  test := 'taket: efter bygge.vanta_max_timmar sedan första väntan byggs ordern med trappans val'; ok := w[3] = 'ok'; detalj := w[3]; return next;
  test := 'budget: en ledig modell över budget eller månadstak ger väntan, ingen fråga'; ok := w[4] = 'ok'; detalj := w[4]; return next;
  test := 'budget: orderns eget val över budget ger väntan'; ok := w[5] = 'ok'; detalj := w[5]; return next;
  test := 'utforskning på det egna valets nivå byter bort det (egen_modell false)'; ok := w[6] = 'ok'; detalj := w[6]; return next;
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

CREATE OR REPLACE FUNCTION public.zeus_selftest_utan_sparr_241()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  beslut constant text := 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).';
  r jsonb; ide uuid; p uuid; o uuid; x uuid; pws uuid; msg text; k text; v record; n int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Flaggan och anteckningen: personuppgifter_ok = true för de två och beslutsraden i deras anteckningar (bara det,
    --    så att en ägaredit inte ger rött). Anteckningsfunktionen prövas på fasta texter.
    msg := null;
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok) then
      msg := 'personuppgifter_ok är false för deepseek eller xiaomi_mimo';
    end if;
    if (select count(*) from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and position(beslut in coalesce(anteckning, '')) > 0) <> 2 then
      msg := coalesce(msg || '; ', '') || 'beslutsraden (241) saknas i en anteckning';
    end if;
    for v in select * from (values
        ('deepseek', 'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.',
         'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('xiaomi_mimo', 'Aldrig kunddata eller nycklar och aldrig las-stor. Ägarens rad.', beslut || ' Aldrig nycklar och aldrig las-stor. Ägarens rad.'),
        ('deepseek', 'Ägarens rad. Aldrig nycklar.', 'Ägarens rad. Aldrig nycklar. ' || beslut),
        ('xiaomi_mimo', 'Ägarens rad.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', null, beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.'),
        ('moonshot', 'Aldrig kunddata eller nycklar och aldrig las-stor.', 'Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('anthropic', null, null)) t(id, fore, vantat) loop
      k := zeus_kunddata_anteckning_241(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'deepseek och xiaomi_mimo: personuppgifter_ok true, beslutsraden (Tobias 2026-11-06) i anteckningen; funktionen byter bara 228:s exakta mening och behåller kravet om nycklar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Arbetsytorna: båda tillåtna i varje arbetsyta med leverantörslista, däribland projekt, mingle och aurefold;
    --    228:s check finns inte, och ingen check på zeus_workspaces nämner dem.
    msg := null;
    for v in select w.slug from zeus_workspaces w
              where cardinality(w.tillatna_leverantorer) > 0 and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) loop
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i ' || v.slug;
    end loop;
    foreach k in array array['zeus', 'projekt', 'mingle', 'aurefold'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = k and w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
        msg := coalesce(msg || '; ', '') || k || ' saknar dem';
      end if;
    end loop;
    if exists (select 1 from pg_constraint c where c.conrelid = 'zeus_workspaces'::regclass
                and (c.conname = 'zeus_workspaces_kunddata_check' or pg_get_constraintdef(c.oid) ~ 'deepseek|xiaomi_mimo')) then
      msg := coalesce(msg || '; ', '') || 'en check på zeus_workspaces spärrar dem';
    end if;
    test := 'deepseek och xiaomi_mimo tillåtna i alla arbetsytor med leverantörslista (zeus, projekt, mingle, aurefold ...), ingen kunddatacheck';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen är oförändrad: sex rader, sist i sina klasser och aldrig först (ingen ordning flyttas fram).
    msg := null;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := n || ' av 6 routningsrader'; end if;
    for v in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) as ovriga
               from zeus_routing x where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if v.ordning = v.forst then msg := coalesce(msg || '; ', '') || v.provider || ' är först i ' || v.klass; end if;
      if v.ovriga is not null and v.ordning < v.ovriga then msg := coalesce(msg || '; ', '') || v.provider || ' står före en annan leverantör i ' || v.klass; end if;
    end loop;
    test := 'routningen oförändrad: deepseek och xiaomi_mimo sist i sina klasser, aldrig först';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 52, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. En kunduppdrag i projekt (ett vanligt projekt, inte Zeus egen cell; uppdraget är kund) med nycklar i projekt:
    --    DeepSeek och MiMo är anropbara och valbara, Zeus modellval och ägarens val godtar dem, och den effektiva
    --    byggaren (som dispatch och starten använder) blir den valda.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 241', gen_random_uuid(), 'u241', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kunddata självtest 241', jsonb_build_object(
      'problem', 'Kunder väntar länge på svar.', 'malgrupp', 'Små företag',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/241')),
      'konkurrenter', 'Zendesk', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 241: en del med kunddata.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if zeus_ar_egen_cell(p) then msg := 'provets projekt räknas som Zeus egen cell'; end if;
    -- Uppdraget skapas som i byggets väg och är kund (datakategorin styr inte valet).
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'kund' then
      msg := coalesce(msg || '; ', '') || 'kunduppdraget är inte kund';
    end if;
    if not (zeus_modell_anropbar('deepseek', 'deepseek-flash') and zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara med nyckel i projekt';
    end if;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')
            and zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') and zeus_modell_valbar_cell(o, 'granska', 'xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara och valbara för kundens order';
    end if;
    -- Zeus modellval: DeepSeek bygger, MiMo granskar.
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: DeepSeek bygger och MiMo granskar ett kunduppdrag.');
      select * into v from zeus_byggorder where id = o;
      if v.bygg_leverantor is distinct from 'deepseek' or v.granskare_leverantor is distinct from 'xiaomi_mimo' then
        msg := coalesce(msg || '; ', '') || 'modellvalet gav ' || coalesce(v.bygg_leverantor, 'ingen') || ' och ' || coalesce(v.granskare_leverantor, 'ingen');
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'modellvalet: ' || sqlerrm;
    end;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Ägarens val: MiMo som byggare för samma kunduppdrag.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'xiaomi_mimo', 'modell', 'mimo-v2.6-pro'),
                                 'Självtest 241: ägaren väljer MiMo för ett kunduppdrag.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'xiaomi_mimo' then
      msg := coalesce(msg || '; ', '') || 'ägarens val gav ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    test := 'ett kunduppdrag i projekt (inte cellen) med nycklar: DeepSeek och MiMo anropbara och valbara; modellvalet, ägarens val och den effektiva byggaren godtar dem';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Utan nyckel i projekt gäller samma prov som för alla leverantörer: inte anropbara, och modellvalet nekar.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
    perform set_config('zeus.secret_fn', '', true);
    if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') then
      msg := 'anropbar utan nyckel';
    end if;
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: utan nyckel.');
      msg := coalesce(msg || '; ', '') || 'modellvalet godtog DeepSeek utan nyckel';
    exception when others then
      if sqlerrm not like 'zeus_spärr: byggaren deepseek/deepseek-flash%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'utan nyckel i projekt: inte anropbara och modellvalet nekar, som för övriga leverantörer';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt har varje leverantör som
    --    växeln kan anropa eller som är tillåten i en annan arbetsyta, även Mistral; las-stor är oförändrad (prov 4).
    msg := null;
    for v in select p.id from zeus_providers p
              where (p.id = any(zeus_vaxel_implementerade())
                     or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
                and not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p.id = any(w.tillatna_leverantorer))
              order by p.id loop
      msg := coalesce(msg || ', ', 'saknas i projekt: ') || v.id;
    end loop;
    foreach k in array array['mistral', 'anthropic', 'gemini_vertex_eu', 'moonshot', 'deepseek', 'xiaomi_mimo'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and k = any(w.tillatna_leverantorer)) then
        msg := coalesce(msg || '; ', '') || k || ' inte tillåten i projekt';
      end if;
    end loop;
    if exists (select 1 from zeus_workspaces w where w.slug = 'projekt'
                and cardinality(w.tillatna_leverantorer) <> (select count(distinct lev) from unnest(w.tillatna_leverantorer) lev)) then
      msg := coalesce(msg || '; ', '') || 'en leverantör står två gånger i projekt';
    end if;
    test := 'arbetsytan projekt (Polymorphic): alla leverantörer som växeln kan anropa eller som är tillåtna någon annanstans, även Mistral';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;

alter function public."zeus_selftest_utan_sparr_241"() owner to "postgres";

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
      fel := coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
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
                        when v ->> 'leverantor' is distinct from 'moonshot' or v ->> 'modell' is distinct from kim then '100 % valde ' || coalesce((v ->> 'leverantor') || '/' || coalesce(v ->> 'modell', v::text), v::text)
                        when (v ->> 'niva')::int is distinct from 2 then 'utforskningen lämnade steget'
                        else 'ok' end);
    res := res || (case when (v ->> 'utforskning') is distinct from 'true' then 'utforskning true saknas i valet'
                        when v ->> 'utforskning_billigast' is distinct from 'anthropic/' || son then 'billigaste valet saknas: ' || v::text
                        when (v ->> 'utforskning_provade')::int is distinct from n_k0 then 'antalet försök är inte ' || n_k0 || ': ' || v::text
                        when (v ->> 'utforskning_procent')::int is distinct from 100 then 'procenten loggades inte som 100: ' || v::text
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true' then 'förbedömningens rad saknar utforskning true'
                        when not exists (select 1 from agent_events e where e.task_id = tk1 and e.event_type = 'byggorder_forbedomning'
                                          and e.data ->> 'utforskning' = 'true' and e.data ->> 'modell' = kim)
                        then 'händelsen byggorder_forbedomning saknar utforskningen'
                        when (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o1) is distinct from 'moonshot/' || kim
                        then 'ordern fick inte den utforskade modellen'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226, 100 %%moonshot/' || kim
                                                                                      || ' med ' || n_k0 || ' avslutade byggförsök i stället för anthropic/' || son || '%'
                        then 'valmotiveringen nämner inte utforskningen: ' || coalesce((select valmotivering from zeus_byggorder where id = o1), 'tom')
                        when coalesce((select granskare_leverantor from zeus_byggorder where id = o1), 'moonshot') = 'moonshot'
                          or coalesce(v ->> 'granskare', 'moonshot/') like 'moonshot/%'
                        then 'granskaren är från samma leverantör som den utforskade byggaren'
                        when v ->> 'granskare_leverantor' is distinct from (select granskare_leverantor from zeus_byggorder where id = o1)
                          or v ->> 'granskare_modell' is distinct from (select granskare_modell from zeus_byggorder where id = o1)
                        then 'svaret anger inte orderns granskare (leverantör och modell): ' || v::text else 'ok' end);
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
                        when coalesce(v ->> 'utforskning_avstod', '') not like 'moonshot/' || kim || '%3 kr kvar%'
                        then 'återfallet loggades inte: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226) avstod%'
                        then 'valmotiveringen nämner inte återfallet' else 'ok' end);
    -- (e) gränsen: kvar är exakt utforskningsmodellens prognos: den ryms och väljs
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = zeus_modell_prognos_tokens_sek('moonshot', kim, 200000, 3000) where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (v ->> 'kvar_sek')::numeric is distinct from (v ->> 'prognos_sek')::numeric
                        then 'kontroll: kvar är inte lika med prognosen: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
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
                        when coalesce(v ->> 'utforskning_avstod', '') not like '%månadstak%' then 'återfallet loggades inte: ' || v::text
                        else 'ok' end);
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
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or (v ->> 'utforskning') is distinct from 'true'
                          or (v ->> 'utforskning_provade')::int is distinct from n_o0
                        then 'försöken räknades inte per modell: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 3 where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Samma villkor som vanliga valet: en anropbar modell utan kodroutning, eller som inte går via api, prövas inte.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-haiku-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from kim then 'modell utan kodroutning: ' || coalesce(v ->> 'modell', v::text) end;
    update zeus_modell_formaga set vag = 'agent' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'anthropic', 'claude-haiku-5-5');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when v ->> 'modell' is distinct from kim then 'modell utan api: ' || coalesce(v ->> 'modell', v::text) end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_modell_formaga set niva = 1, vag = 'api' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    res := res || coalesce(fel, 'ok');

    -- (c) negativt: ett godkänt försök på ordern gör den inte till ett omförsök: utforskar
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'godkand');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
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
    res := res || (case when (r ->> 'utforskning') is distinct from 'true' then 'kontroll: del 1 utan kedja utforskade inte: ' || r::text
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
    res := res || coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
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
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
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
  test := 'gränsen: orderns tal ur md5 (189/190) avgör, procent = talet utforskar inte, talet + 1 gör det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := '(b) 100 %: minst prövade modellen på steget (andra uppgiftstyper räknas inte)'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := '(b) utforskningen loggas i valet, förbedömningens rad, händelsen och valmotiveringen; granskaren från en annan leverantör'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := '(e) utforskningsmodellen över budget: billigast i stället, inget stopp'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := '(e) gränsen: prognos lika med kvar ryms'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := '(e) negativt: ryms inte heller det billigaste stoppar Zeus som förut'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := '(e) utforskningsmodellens månadstak nås: billigast i stället, inget stopp'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := '(f) bara en kandidat på steget: billigast, ingen utforskning'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'fel och tidsgräns räknas som prövade; samma modell som billigast är ingen utforskning'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'försöken räknas per modell, inte per leverantör'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'samma villkor: utan kodroutning eller utan api prövas modellen inte'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := '(c) negativt: ett godkänt försök på ordern hindrar inte utforskningen'; ok := res[13] = 'ok'; detalj := res[13]; return next;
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

CREATE OR REPLACE FUNCTION public.zeus_testhjalp_projekt_nycklar()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  k text;
begin
  perform set_config('zeus.secret_fn', '1', true);
  foreach k in array array['anthropic', 'moonshot', 'gemini_vertex_eu'] loop
    if not exists (select 1 from zeus_secrets where workspace_id = ws and kind = k and aktiv
                     and status not in ('fel_nyckel', 'saldo_slut')) then
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), ws, k, 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');
    end if;
  end loop;
  perform set_config('zeus.secret_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
end $function$;

alter function public."zeus_testhjalp_projekt_nycklar"() owner to "postgres";

CREATE OR REPLACE FUNCTION public.zeus_utredning_valj_modell(p_inblandade jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lev text[] := array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'leverantorer', '[]'::jsonb)));
  v_mod text[] := array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb)));
  r record;
begin
  select q.provider, q.model into r
    from zeus_routing q
   where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and zeus_utredning_anropbar(q.provider, q.model)
     and not q.provider = any(v_lev)
   order by (q.klass = 'skriva') desc, q.ordning, q.provider, q.model limit 1;
  if r.provider is not null then
    return jsonb_build_object('leverantor', r.provider, 'modell', r.model, 'avslappad', false);
  end if;
  select q.provider, q.model into r
    from zeus_routing q
   where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and zeus_utredning_anropbar(q.provider, q.model)
     and not (q.provider || '/' || q.model) = any(v_mod)
   order by (q.klass = 'skriva') desc, q.ordning, q.provider, q.model limit 1;
  if r.provider is not null then
    return jsonb_build_object('leverantor', r.provider, 'modell', r.model, 'avslappad', true);
  end if;
  return null;
end $function$;

alter function public."zeus_utredning_valj_modell"(p_inblandade jsonb) owner to "postgres";

drop index public."zeus_vaxel_aktiv_modell_279" restrict;

drop index public."zeus_vaxel_rollbevis_279" restrict;

do $drop699$
declare pending text[] := array['public."zeus_byggorder_formaga_vanta_279"(p_order uuid, p_task uuid, p_checkpoint jsonb)','public."zeus_byggorder_scope_revision_279"(o zeus_byggorder)','public."zeus_edge_read_secret_bunden"(p_workspace text, p_kind text, p_secret uuid, p_set_at timestamp with time zone)','public."zeus_modell_ranking"(p_workspace text, p_klass text, p_tools boolean)','public."zeus_modellanslutning_gate_intern_279"(p_workspace uuid, p_provider text, p_model text, p_probe uuid)','public."zeus_modellanslutning_opgate_intern_279"(p_workspace uuid, p_task uuid, p_idempotency_key text)','public."zeus_testhjalp_modellbevis_279"(p_workspace text)']; signature text; remaining text[]; progressed boolean;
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
if actual is distinct from '{"database": "zeus_recovery279", "functions": [{"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[]", "definition": "f011422d7a89994caf2e5611537896f3", "name": "claim_next_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_worker_id uuid, p_workspaces text[], p_task_id uuid", "definition": "d4a00a328538a227f491b4ac9423f114", "name": "claim_specific_task_ws", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid, p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "8dc01f3d9952c760ca26d9f784df655b", "name": "zeus_byggorder_egen_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_bedomning jsonb", "definition": "4d0b15d65cc33a65c4e1fc5e4a695510", "name": "zeus_byggorder_forbedomning_spara", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid", "definition": "88fc5a0775285ef96114c90c1328341d", "name": "zeus_byggorder_forbedomning_underlag", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_niva integer, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric", "definition": "5ab743635d660e2c65ac4c8d8a6f5fb8", "name": "zeus_byggorder_fri_modell", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "938483a41efd0e78698a1bf57a591de4", "name": "zeus_byggorder_omval", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "66fb428b01e42b1180d345ca4f0d5afb", "name": "zeus_byggorder_valj_auto", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_order uuid", "definition": "6017c658804a73b3c7f01f995895e4a8", "name": "zeus_byggorder_vantar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "fca083bb40c3529bdb14e0c572c9ddeb", "name": "zeus_fore261_selftest_nasta_atgard_251", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "cc5fec8977589f3b8305a7b674b59ad3", "name": "zeus_granskare_kandidater", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_provider text, p_model text", "definition": "30e4603df8109ed18e779283d9fbbae0", "name": "zeus_granskare_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}", "args": "p_klass text", "definition": "02aca48ed67999057fb6b009ae9eec88", "name": "zeus_modell_forslag", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_klass text, p_provider text, p_model text", "definition": "91fb7e7f9bdbd3fd85a35045c3e2bdb1", "name": "zeus_modell_valbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_task uuid, p_klass text, p_failed_anrop uuid", "definition": "02c45ffe4a98e4e1313a53a607aa9ca4", "name": "zeus_modellanslutning_reserv", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "47b51725cfbcdd691691429d29e88f6f", "name": "zeus_moln_begar_intern", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "p_korning uuid, p_github_run_id bigint", "definition": "220a4c0f062f0efa431b314da3ba7f74", "name": "zeus_moln_bygge_start", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "a65c134506fc29af7263ed41a175fb51", "name": "zeus_moln_nasta_bygge", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "22c468f3c6a9a851d9e7fbeccc5846b4", "name": "zeus_selftest_byggorder_budget_229", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "61eec3f71131b2559aaaaaca18f085da", "name": "zeus_selftest_incidenter_261", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "4aec33f865e1671cbbca2fb5db658b03", "name": "zeus_selftest_modellval_anropbar", "owner": "postgres"}, {"acl": "{postgres=X/postgres,service_role=X/postgres}", "args": "", "definition": "45fe8e09af8f429842420329ac94d24a", "name": "zeus_selftest_modellval_uppgift", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "6ccbd3da78985b2fb9b7bdcf1c382aec", "name": "zeus_selftest_openai_aistudio_244", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "9ace56bf6f608975ce04937c99281320", "name": "zeus_selftest_personuppgifter_228", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "69aa80852b3e25cb0b3a0460dc18cbad", "name": "zeus_selftest_trappan_227", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "7305b161693e79ac91ca94b8fd9b037f", "name": "zeus_selftest_utan_sparr_241", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "27e3d8e620d24c4d047e365e294b8f72", "name": "zeus_selftest_utforska_226", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "", "definition": "5b2ba4c324793a879252a92000698459", "name": "zeus_testhjalp_projekt_nycklar", "owner": "postgres"}, {"acl": "{postgres=X/postgres}", "args": "p_inblandade jsonb", "definition": "fff27f5e4539f71550b1e90dc1bd84dc", "name": "zeus_utredning_valj_modell", "owner": "postgres"}], "indexes": [], "scope": {"functions": ["claim_next_task_ws", "claim_specific_task_ws", "zeus_byggorder_egen_modell", "zeus_byggorder_forbedomning_spara", "zeus_byggorder_forbedomning_underlag", "zeus_byggorder_formaga_vanta_279", "zeus_byggorder_fri_modell", "zeus_byggorder_krav_niva_280", "zeus_byggorder_niva_ok_280", "zeus_byggorder_omval", "zeus_byggorder_resurshinder_280", "zeus_byggorder_scope_revision_279", "zeus_byggorder_valj_auto", "zeus_byggorder_vantar", "zeus_edge_read_secret_bunden", "zeus_fore261_selftest_nasta_atgard_251", "zeus_granskare_kandidater", "zeus_granskare_valbar", "zeus_modell_forslag", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_opgate_intern_279", "zeus_modellanslutning_reserv", "zeus_moln_begar_intern", "zeus_moln_bygge_start", "zeus_moln_nasta_bygge", "zeus_selftest_byggorder_budget_229", "zeus_selftest_incidenter_261", "zeus_selftest_modellval_anropbar", "zeus_selftest_modellval_uppgift", "zeus_selftest_openai_aistudio_244", "zeus_selftest_personuppgifter_228", "zeus_selftest_trappan_227", "zeus_selftest_utan_sparr_241", "zeus_selftest_utforska_226", "zeus_testhjalp_modellbevis_279", "zeus_testhjalp_projekt_nycklar", "zeus_utredning_valj_modell"], "indexes": ["zeus_vaxel_aktiv_modell_279", "zeus_vaxel_rollbevis_279"]}}'::jsonb then raise exception '699 recovery did not reproduce original definitions/owner/ACL/indexes'; end if;
end $guard699$;
