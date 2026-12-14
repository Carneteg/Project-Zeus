"""Allowlisted, bounded PostgREST transport for the existing cloud contracts.

No table access, SQL endpoint, generic RPC dispatch, retries or redirects.
Only reviewed infrastructure code may instantiate this credential-bearing class.
"""
import json
from cloud.preview_http import bounded_request
from cloud.preview_flow import _uuid
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected, _json

HOST = 'zxxxmxrhvhxpvgqebqhb.supabase.co'
COMMON = {'p_task', 'p_worker', 'p_run_id', 'p_run_attempt'}
CHECKPOINT = COMMON | {'p_bygge', 'p_owner_run_id', 'p_owner_attempt'}
METHODS = {
    'zeus_namnko_466': (set(), set()),
    'zeus_namnresultat_466': ({'p_forslag', 'p_resultat'}, set()),
    'zeus_v5_dispatch_reservera': ({'p_markor', 'p_bygg_task_id',
        'p_github_repository', 'p_github_workflow', 'p_github_ref', 'p_github_sha',
        'p_pris_sek_per_minut', 'p_max_minuter', 'p_pris_kalla',
        'p_pris_sha256', 'p_pris_kontrollerad_at'}, set()),
    'zeus_v5_dispatch_bind': ({'p_markor', 'p_dispatch_nonce', 'p_bygg_task_id',
        'p_github_repository', 'p_github_workflow', 'p_github_ref', 'p_github_sha',
        'p_run_id', 'p_run_attempt'}, set()),
    'zeus_moln_vercel_nyckel_publicera': (CHECKPOINT | {'p_fence'}, set()),
    'zeus_moln_vercel_nyckel_verifiera': ({'p_preview', 'p_task', 'p_worker', 'p_run_id'}, set()),
    'zeus_projekt_infra_ta': ({'p_run_id'}, set()),
    'zeus_projekt_infra_kontrollera': ({'p_project', 'p_lease', 'p_run_id'}, set()),
    'zeus_projekt_infra_resultat': ({'p_project', 'p_lease', 'p_run_id', 'p_result'}, set()),
    'zeus_planrepo_ta_383': ({'p_run_id'}, set()),
    'zeus_planrepo_kontrollera_383': ({'p_project', 'p_lease', 'p_run_id'}, set()),
    'zeus_planrepo_resultat_383': ({'p_project', 'p_lease', 'p_run_id', 'p_result'}, set()),
    'zeus_planrepo_forlagg_383': (set(), set()),
    'zeus_projekt_infra_nyckel': ({'p_project', 'p_lease', 'p_run_id', 'p_kind'}, set()),
    # 237: projektets underlag, skrivskyddat insamlat av provisioneringen.
    'zeus_projekt_underlag_ta': ({'p_run_id'}, set()),
    'zeus_projekt_underlag_fil': ({'p_project', 'p_lease', 'p_run_id', 'p_fil'}, set()),
    'zeus_projekt_underlag_klar': ({'p_project', 'p_lease', 'p_run_id', 'p_result'}, set()),
    'zeus_moln_publicering_snapshot': (COMMON, set()),
    'zeus_moln_preview_bindning': ({'p_preview', 'p_task', 'p_worker', 'p_run_id'}, set()),
    'zeus_moln_deployment_hamta': (CHECKPOINT, set()),
    'zeus_moln_deployment_spara': (CHECKPOINT | {'p_fence', 'p_pin'}, set()),
    'zeus_moln_deployment_aterhamta': ({'p_worker', 'p_antal'}, set()),
    'zeus_moln_bygge_hamta': (COMMON, set()),
    'zeus_moln_bygge_kontrollera': (COMMON | {'p_test', 'p_mal_ref'}, set()),
    'zeus_moln_bygge_avsluta': (COMMON | {'p_utfall', 'p_kvitto', 'p_orsak'}, set()),
    'zeus_moln_preview_registrera': (COMMON | {'p_url'}, {'p_minuter'}),
    'zeus_moln_preview_forsok': ({'p_worker', 'p_run_id', 'p_antal'}, set()),
    'zeus_moln_preview_resultat': ({'p_preview', 'p_worker', 'p_run_id', 'p_ok',
                                   'p_bevis', 'p_orsak'}, set()),
    'zeus_moln_preview_svep': (set(), set()),
}


class CloudRPC:
    def __init__(self, *, api_key, url='https://' + HOST, request=bounded_request):
        if (url != 'https://' + HOST or not isinstance(api_key, str)
                or not api_key or len(api_key) > 8192
                or any(ord(c) <= 32 or ord(c) >= 127 for c in api_key)):
            raise PublicationRejected('Cloud RPC configuration invalid')
        self._key = api_key
        self._request = request

    def __call__(self, name, arguments):
        if not isinstance(name, str) or name not in METHODS:
            raise PublicationRejected('Cloud RPC is not allowlisted')
        args = _json(arguments, 40000)
        required, optional = METHODS[name]
        if name == 'zeus_projekt_infra_nyckel' and args.get('p_kind') not in ('github','vercel'):
            raise PublicationRejected('Only approved infrastructure credentials are available')
        if not required <= args.keys() or not args.keys() <= required | optional:
            raise PublicationRejected('Cloud RPC arguments invalid')
        for key in ('p_forslag', 'p_task', 'p_worker', 'p_preview', 'p_bygge', 'p_project', 'p_lease',
                    'p_bygg_task_id', 'p_dispatch_nonce'):
            if key in args and not _uuid(args[key]):
                raise PublicationRejected('Cloud RPC identity invalid')
        for key in ('p_run_id', 'p_run_attempt', 'p_owner_run_id', 'p_owner_attempt', 'p_fence'):
            if key in args and (type(args[key]) is not int or args[key] <= 0):
                raise PublicationRejected('Cloud RPC run identity invalid')
        if 'p_owner_attempt' in args and args['p_owner_attempt'] > 100:
            raise PublicationRejected('Cloud RPC owner attempt invalid')
        if name == 'zeus_v5_dispatch_bind' and args['p_run_attempt'] != 1:
            raise PublicationRejected('V5 workflow reruns are forbidden')
        if 'p_antal' in args and (type(args['p_antal']) is not int or args['p_antal'] != 1):
            raise PublicationRejected('Cloud RPC lease count invalid')
        if 'p_ok' in args and type(args['p_ok']) is not bool:
            raise PublicationRejected('Cloud RPC result invalid')
        body = json.dumps(args, allow_nan=False, ensure_ascii=True, separators=(',', ':')).encode()
        headers = {'apikey': self._key, 'Content-Type': 'application/json',
                   'Accept': 'application/json'}
        # New secret API keys are API-gateway credentials, not JWT bearer tokens.
        if not self._key.startswith('sb_secret_'):
            headers['Authorization'] = 'Bearer ' + self._key
        try:
            status, raw = self._request(HOST, '/rest/v1/rpc/' + name, headers,
                                        64000, method='POST', body=body)
            if not isinstance(raw, bytes) or len(raw) > 64000:
                raise ValueError()
            if type(status) is not int:
                raise ValueError()
            if status in (401, 403):
                raise DatabaseDenied('Cloud database access denied')
            data = _json(b'{"value":' + raw + b'}', 64020)['value']
            if not 200 <= status < 300:
                # Main can contain X6 before migration 383 is installed.
                if (status == 404 and name in ('zeus_planrepo_ta_383', 'zeus_planrepo_forlagg_383')
                        and isinstance(data, dict) and data.get('code') == 'PGRST202'):
                    return None
                if status in (401, 403) or (
                        isinstance(data, dict) and data.get('code') == 'P0001'
                        and isinstance(data.get('message'), str)
                        and data['message'].startswith('zeus_spärr:')):
                    raise DatabaseDenied('Cloud database gate denied request')
                raise ValueError()
            return data
        except DatabaseDenied:
            raise
        except Exception:
            # Request may have committed; reconciliation/idempotency belongs to DB.
            raise PublicationPending('Cloud RPC outcome unavailable; reconcile before retry') from None


