"""PostgREST-transport för ordinarie projektworker mot G0-provets tjänsteroll och PostgreSQL-socket."""
from types import SimpleNamespace


# Håll samma typade anropsyta som den verkliga workern. jsonb_to_record binder SQL-NULL och även text[].
RPC_TYPES = {
    "zeus_moln_bygge_start": "p_korning uuid, p_github_run_id bigint",
    "zeus_byggorder_kontext": "p_task uuid",
    "zeus_byggorder_forbedomning_underlag": "p_task uuid",
    "zeus_byggorder_forbedomning_spara": "p_task uuid, p_bedomning jsonb",
    "zeus_byggorder_inlamnad": "p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text",
    "zeus_byggorder_granskad": "p_order uuid, p_godkand boolean, p_motivering text",
    "zeus_projekt_publicerad_moln": "p_order uuid, p_last_commit text, p_mergad_sha text, p_vercel text, p_adress text",
    "zeus_projekt_webblasarprov_moln": "p_order uuid, p_adress text, p_gick boolean, p_priser integer, p_exempel text[]",
    "zeus_projekt_webblasarprov_funktion_moln": ("p_order uuid, p_adress text, p_mergad_sha text, "
                                               "p_prov_start_at timestamptz, p_gick boolean, p_utslag jsonb, p_release jsonb"),
    "zeus_projekt_leveranskvitto_prova": "p_order uuid",
    "zeus_forsok_logga": "p_task uuid, p_utfall jsonb",
    "zeus_moln_klar": "p_korning uuid, p_utfall text, p_sekunder integer, p_orsak text",
}


class LocalClient:
    def __init__(self, database):
        self.database = database
        self.calls = []
        self.rejections = []

    def rpc(self, name, args):
        signature = RPC_TYPES[name]
        keys = [field.split()[0] for field in signature.split(",")]
        assert set(args) == set(keys), (name, keys, args)
        params = ", ".join(f"{key} => r.{key}" for key in keys)
        query = f"select to_jsonb(public.{name}({params})) from jsonb_to_record(:'args'::jsonb) r({signature});"

        def execute():
            try:
                result = self.database.json(query, service=True, args=args)
            except RuntimeError as err:
                self.rejections.append((name, str(err)))
                print(f"G0 lokal PostgreSQL avvisade {name}: {err}", flush=True)
                raise
            self.calls.append((name, dict(args), result))
            return SimpleNamespace(data=result)
        return SimpleNamespace(execute=execute)

    def table(self, name):
        return TableCall(self.database, name)


class TableCall:
    READS = {
        ("agent_workers", "id", "name"): "select id from agent_workers where name=:'value'",
        ("agent_tasks", "status", "id"): "select status from agent_tasks where id=:'value'::uuid",
        ("zeus_installningar", "varde", "nyckel"): "select varde from zeus_installningar where nyckel=:'value'",
        ("zeus_routing", "provider", "klass"): "select provider from zeus_routing where klass=:'value' order by ordning",
    }

    def __init__(self, database, name):
        self.database = database
        self.name = name
        self.column = self.values = None
        self.filters = {}

    def select(self, column):
        self.column = column
        return self

    def update(self, values):
        self.values = values
        return self

    def eq(self, key, value):
        self.filters[key] = value
        return self

    def order(self, key):
        assert self.name == "zeus_routing" and key == "ordning"
        return self

    def execute(self):
        if self.values is None:
            (field, value), = self.filters.items()
            query = self.READS[self.name, self.column, field]
            sql = f"select coalesce(jsonb_agg(to_jsonb(row)), '[]'::jsonb) from ({query}) row;"
            return SimpleNamespace(data=self.database.json(sql, service=True, value=value))
        assert self.name == "agent_tasks" and set(self.filters) == {"id", "status", "claimed_by"}
        state = self.values["status"]
        column = {"completed": "result", "failed": "error"}[state]
        assert set(self.values) == {"status", "completed_at", column}
        sql = f"""
update agent_tasks set status=:'state', completed_at=:'ended'::timestamptz, {column}=:'message'
where id=:'id'::uuid and claimed_by=:'claimed_by'::uuid and status=:'status'
returning jsonb_build_array(jsonb_build_object('id',id,'status',status));
"""
        row = self.database.json(sql, service=True, **self.filters, state=state,
                                 ended=self.values["completed_at"], message=self.values[column])
        assert row and row[0]["id"] == self.filters["id"], (self.filters, row)
        return SimpleNamespace(data=row)
