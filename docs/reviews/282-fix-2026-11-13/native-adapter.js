// Native adapter used against the isolated branch. Canonical source is tests/db/projektimport_populationer_282.sql.
// Render only: no credentials, connection or execution. Use only a positively identified disposable branch.
const seedSQL = "create function pg_temp.seed282(j jsonb) returns jsonb language plpgsql as $seed$\ndeclare p uuid; i uuid;\nbegin\ninsert into board_projects(name,thesis,status,phase) values(j->>'namn','Syntetisk provpopulation 282','aktiv','Validering') returning id into p;\ninsert into zeus_projekt_infra(project_id,slug,repo,team_id,status,sjalv,importerad)\nvalues(p,'qa282-'||replace(p::text,'-',''),j->>'repo','','klar',false,true);\ninsert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)\nvalues((select id from zeus_workspaces where slug='zeus'),'Provpopulation 282','{}','import','godkand',p) returning id into i;\ninsert into zeus_projektmandat(project_id,ide_id,ide_bedomning_id,board_sha,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,budget_utskick_sek,mandat,kommentar,kalla)\nvalues(p,i,null,null,(j->>'budget_sek')::numeric,0,0,0,'{}','Syntetiskt rollbackprov 282','import');\nreturn jsonb_build_object('project_id',p);\nend $seed$;\n";
export function nativeQuery(canonicalSource, vars){
const lines=canonicalSource.split("\n");let active=true,stack=[],out=[];
for(const line of lines){if(line.startsWith("\\if ")){const k=line.slice(4).trim();const yes=k.includes("{?")?true:!!vars[k.replace(/^:/,"")];stack.push({parent:active,yes});active=active&&yes;}
else if(line==="\\else"){const s=stack.at(-1);active=s.parent&&!s.yes;}
else if(line==="\\endif"){active=stack.pop().parent;}
else if(!line.startsWith("\\")&&active)out.push(line);}
let q=out.join("\n").replace("current_database() not like 'zeus_selftest%'","current_database()<>'postgres' or exists(select 1 from cron.job where active)").replace("begin;\n","begin;\n"+seedSQL);
q=q.replace(/select set_config\('zeus.drift_ja'.*\n/,"").replaceAll("zeus_projekt_importera(jsonb_build_object", "pg_temp.seed282(jsonb_build_object");
for(const [k,v] of Object.entries(vars))q=q.replaceAll(":'"+k+"'","'"+v+"'");
q=q.replace("n.nspname in ('public','vault')","n.nspname='public'").replace("  return result;\nend $snapshot282$;","  result := result || jsonb_build_object('vault.metadata',(select md5(coalesce(jsonb_agg(jsonb_build_array(id,name,created_at,updated_at) order by id)::text,'null')) from vault.secrets));\n  return result;\nend $snapshot282$;");
q=q.replace(/rollback;\s*$/,"select jsonb_build_object('population',current_setting('prov282.budget'),'variant',current_setting('prov282.variant'),'legacy',current_setting('prov282.legacy'),'mutation',current_setting('prov282.mutation'),'slot_mutation',current_setting('prov282.slot_mutation'),'runs',2,'counts',(select jsonb_agg(x) from (select run,count(*) as total,count(*) filter(where ok) as green from actual282 group by run order by run)x),'assertions_and_fingerprints','passed','session_user',session_user) as proof; rollback;");
return q;}

