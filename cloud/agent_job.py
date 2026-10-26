"""Trusted agent-job receipt: worker identity comes from DB, not the bundle.

Only run with the reviewed main workflow, after credential-free base binding.
Does not enable the split-build flag, run tests, push or read publishing keys.
"""
import os
from pathlib import Path

from cloud.pipeline import read_object
from cloud.publish_validate import PublicationRejected, _identity
from cloud.preview_flow import _uuid
from cloud.trusted_ports import TrustedPorts


def receipt(*, artifact, worker_rows, run_id, run_attempt, rpc):
    artifact = Path(artifact)
    present = [(artifact / name).exists() for name in ('bygge.json', 'bygge.bundle')]
    if not any(present):
        return {'build_ready': 'false'}
    if not all(present):
        raise PublicationRejected('Incomplete parked build')
    if (not isinstance(worker_rows, list) or len(worker_rows) != 1
            or not _uuid(worker_rows[0].get('id'))):
        raise PublicationRejected('Trusted worker identity unavailable')
    worker = worker_rows[0]['id']
    manifest = read_object(artifact / 'bygge.json', 4096)
    if not _uuid(manifest.get('task_id')):
        raise PublicationRejected('Parked task identity invalid')
    trusted = TrustedPorts(rpc).snapshot(manifest['task_id'], worker, run_id, run_attempt)
    _identity(trusted, manifest)
    return {'build_ready': 'true', 'worker_id': worker}


def write_outputs(path, values):
    # Only a fixed bool and a validated DB UUID can enter GitHub's command file.
    if (set(values) not in ({'build_ready'}, {'build_ready', 'worker_id'})
            or values.get('build_ready') not in ('true', 'false')
            or (values['build_ready'] == 'true' and not _uuid(values.get('worker_id')))
            or (values['build_ready'] == 'false' and 'worker_id' in values)):
        raise PublicationRejected('Invalid trusted job outputs')
    with open(path, 'a', encoding='utf-8') as target:
        target.write(''.join(key + '=' + value + '\n' for key, value in values.items()))


def main():
    try:
        import cloud_runtime as runtime
        from cloud.live_pipeline import workflow_identity
        run, attempt = workflow_identity(os.environ)
        if attempt != 1:
            raise PublicationRejected('Workflow reruns are forbidden')
        # Before database access or importing the credential-bearing worker.
        if not runtime.EXECUTION_APPROVED or not runtime.SPLIT_BUILD_READY:
            raise PublicationRejected('Split build activation remains disabled')
        output = os.environ.get('GITHUB_OUTPUT', '')
        artifact = runtime.build_output_dir()
        if not output or artifact is None:
            raise PublicationRejected('Trusted build outputs unavailable')
        status = runtime.main()
        if status not in (0, None):
            raise PublicationRejected('Agent job did not succeed')
        # Fresh control-plane lookup, never a worker UUID supplied by the model.
        from cloud.rpc_http import CloudRPC
        client = runtime.control_client()
        rows = (client.table('agent_workers').select('id')
                .eq('name', runtime.WORKER_NAME).execute().data)
        values = receipt(artifact=artifact, worker_rows=rows, run_id=run,
            run_attempt=attempt, rpc=CloudRPC(api_key=os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')))
        write_outputs(output, values)
        if values['build_ready'] != 'true':
            raise PublicationRejected('Targeted build produced no parked build')
        print('Agent job checked; build_ready=true')
        return 0
    except Exception:
        print('Agent job blocked: activation, identity or parked-build evidence unavailable')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())


