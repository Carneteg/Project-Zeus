"""Failure-safe cleanup for an exclusively owned, disposable local cluster."""
import shutil
import subprocess


def cleanup_cluster(data, socket, pg_ctl, env, report, save):
    errors = report.setdefault('cleanup_errors', [])
    try:
        # A start timeout can leave a server alive even when start never returned.
        if (data / 'postmaster.pid').exists():
            subprocess.run([str(pg_ctl), '-D', str(data), '-m', 'fast', '-w', 'stop'],
                           env=env, check=True, capture_output=True, timeout=30)
        if (data / 'postmaster.pid').exists():
            raise RuntimeError('Server may still be running; retaining data and socket')
        # The caller refused existing directories before init; partial init is ours too.
        if data.exists():
            shutil.rmtree(data)
        if socket.exists():
            shutil.rmtree(socket)
    except Exception as error:
        errors.append({'type': type(error).__name__, 'message': str(error)})
    finally:
        report['cleanup'] = not data.exists() and not socket.exists()
        save()


def restore_helper(sql, obj, before, report, save):
    try:
        # Restore every mutable field, not assumptions about the fixture defaults.
        def literal(value):
            return "'" + str(value).replace("'", "''") + "'"
        sql('select cron.alter_job(job_id:=1::bigint,schedule:=' + literal(before['schedule'])
            + ',command:=' + literal(before['command'])
            + ',database:=' + literal(before['database'])
            + ',username:=' + literal(before['username'])
            + ',active:=' + ('true' if before['active'] else 'false') + ');')
        report['after'] = obj('select to_jsonb(j) from cron.job j where jobid=1;')
        report['helper_metadata_restored'] = report['after'] == before
    except Exception as error:
        report['cleanup_error'] = {'type': type(error).__name__, 'message': str(error)}
        report['helper_metadata_restored'] = False
    finally:
        save()
