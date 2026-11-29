"""Disposable loopback database; never deploys or reviews existing applications."""
import argparse
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--postgres-bin', type=Path, required=True)
p.add_argument('--output', type=Path, required=True)
p.add_argument('--extra-test', action='append', choices=['booking_conflict_recovery','notification_action_deadline'], default=[])
a = p.parse_args()
root = Path(__file__).resolve().parents[1]
a.output.mkdir(parents=True, exist_ok=True)
receipts = []
for broad in (True, False):
    work = Path(tempfile.mkdtemp(prefix='provider-review-', dir=a.output.resolve()))
    data = work / 'data'
    pw = work / 'password.tmp'
    env = os.environ.copy()
    env['PGPASSWORD'] = secrets.token_urlsafe(32)
    env['PGCLIENTENCODING'] = 'UTF8'
    pw.write_text(env['PGPASSWORD'])
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        port = s.getsockname()[1]
    started, logs = False, []
    def run(binary, arguments, sql=None):
        with tempfile.TemporaryFile(mode='w+', encoding='utf-8') as out:
            result = subprocess.run([str(a.postgres_bin / binary), *arguments], input=sql,
                stdout=out, stderr=subprocess.STDOUT, env=env, encoding='utf-8',
                creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0), timeout=90)
            out.seek(0)
            output = out.read()
        logs.append(output)
        if result.returncode:
            raise RuntimeError(binary + ': ' + output[-4500:])
        return output
    try:
        run('initdb.exe', ['-D', str(data), '-U', 'postgres', '--pwfile=' + str(pw),
                          '--auth-host=scram-sha-256', '--encoding=UTF8', '--locale=C'])
        pw.unlink()
        # Redirect the server's inherited pipes using its own log file.
        run('pg_ctl.exe', ['-D', str(data), '-l', str(work / 'server.log'), '-w', 'start',
                          '-o', f'-h 127.0.0.1 -p {port} -c wal_level=logical'])
        started = True
        conn = ['-X', '-q', '-h', '127.0.0.1', '-p', str(port), '-U', 'postgres', '-d',
                'postgres', '-v', 'ON_ERROR_STOP=1', '-v', 'broad_defaults=' + str(broad).lower()]
        run('psql.exe', conn + ['-f', str(root / 'supabase/tests/local_supabase_shim.sql')])
        run('psql.exe', conn, "create schema cron;create function cron.schedule(text,text,text) returns bigint language sql as $$select 1::bigint$$;alter table storage.objects add column owner uuid,add column owner_id text;grant update,delete on storage.objects to authenticated;")
        migrations = sorted((root / 'supabase/migrations').glob('*.sql'))
        sql = 'begin;\n' + '\n'.join(f.read_text(encoding='utf-8').replace(
            'create extension if not exists pg_cron;', '-- shim cron') for f in migrations) + '\ncommit;'
        run('psql.exe', conn, sql)
        for name in ['provider_profile_editor_media', 'provider_application_review', *a.extra_test]:
            run('psql.exe', conn + ['-f', str(root / f'supabase/tests/{name}.sql')])
        receipts.append({'broadDefaults': broad, 'migrations': len(migrations),
                         'reviewAclReadinessStaleTokenResubmitAndBooking': 'passed',
                         'existingProfileAvatarRegression': 'passed'})
        receipts[-1]['additionalSuitesPassed'] = a.extra_test
    finally:
        (work / 'checks.log').write_text('\n'.join(logs), encoding='utf-8')
        if started:
            run('pg_ctl.exe', ['-D', str(data), '-m', 'fast', '-w', 'stop'])
(a.output / 'receipt.json').write_text(json.dumps(receipts, indent=2), encoding='utf-8')
print(json.dumps(receipts))
