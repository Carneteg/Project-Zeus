"""Trusted recovery/verifier entry: DB worker identity, never artifact identity."""
import argparse
import os

from cloud.preview_flow import _uuid


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('operation', choices=('recover', 'verify'))
    args = parser.parse_args(argv)
    try:
        import cloud_runtime as runtime
        from cloud.live_pipeline import main as live_main
        from cloud.workflow_identity import workflow_invocation
        workflow_invocation(os.environ)
        if not runtime.EXECUTION_APPROVED or not runtime.SPLIT_BUILD_READY:
            raise ValueError()
        rows = (runtime.control_client().table('agent_workers').select('id,name,enabled')
                .eq('name', runtime.WORKER_NAME).execute().data)
        if (not isinstance(rows, list) or len(rows) != 1
                or not _uuid(rows[0].get('id')) or rows[0].get('name') != 'zeus-cloud'
                or rows[0].get('enabled') is not True):
            raise ValueError()
        previous = os.environ.get('ZEUS_WORKER_ID')
        try:
            os.environ['ZEUS_WORKER_ID'] = rows[0]['id']
            return live_main([args.operation])
        finally:
            if previous is None:
                os.environ.pop('ZEUS_WORKER_ID', None)
            else:
                os.environ['ZEUS_WORKER_ID'] = previous
    except Exception:
        print('Reconciliation blocked: activation or trusted worker unavailable')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())

