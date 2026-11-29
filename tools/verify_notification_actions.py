"""Verify notification action deadlines and existing demo payment behaviour in disposable loopback PostgreSQL.

Never connects to Supabase. Auth/Storage/cron are synthetic. Requires trusted binaries.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--postgres-bin',required=True,type=Path)
parser.add_argument('--output',required=True,type=Path)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
bin_dir=args.postgres_bin.resolve(strict=True)
args.output.mkdir(parents=True,exist_ok=True)
for name in ('initdb.exe','pg_ctl.exe','psql.exe'):
    assert (bin_dir/name).is_file(),name

def run(name,arguments,env,sql=None):
    if name=='pg_ctl.exe':
        with tempfile.TemporaryFile(mode='w+',encoding='utf-8') as output:
            p=subprocess.run([str(bin_dir/name),*arguments],env=env,stdout=output,stderr=subprocess.STDOUT,
                creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),timeout=45)
            output.seek(0);message=output.read()
    else:
        p=subprocess.run([str(bin_dir/name),*arguments],env=env,input=sql,encoding='utf-8',errors='replace',
            capture_output=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),timeout=90)
        message=p.stdout+p.stderr
    if p.returncode: raise RuntimeError(name+': '+message[-4500:])
    return message

receipts=[]
for profile in ('legacy','disabled'):
    work=Path(tempfile.mkdtemp(prefix='notifications-'+profile+'-',dir=args.output.resolve()))
    data=work/'data';pwfile=work/'init-password.tmp';env=os.environ.copy()
    env['PGPASSWORD']=secrets.token_urlsafe(32);env['PGCLIENTENCODING']='UTF8'
    pwfile.write_text(env['PGPASSWORD'],encoding='utf-8')
    with socket.socket() as listener: listener.bind(('127.0.0.1',0));port=listener.getsockname()[1]
    log=[];started=False
    try:
        run('initdb.exe',['-D',str(data),'-U','postgres','--pwfile='+str(pwfile),
            '--auth-host=scram-sha-256','--auth-local=scram-sha-256','--encoding=UTF8','--locale=C'],env)
        pwfile.unlink()
        run('pg_ctl.exe',['-D',str(data),'-l',str(work/'server.log'),'-w','-t','30','start',
            '-o',f'-h 127.0.0.1 -p {port} -c wal_level=logical'],env);started=True
        connection=['-X','-q','-h','127.0.0.1','-p',str(port),'-U','postgres','-d','postgres',
            '-v','ON_ERROR_STOP=1','-v','broad_defaults='+('true' if profile=='legacy' else 'false')]
        def execute(label,sql=None,path=None):
            log.append('CHECK '+label+'\n')
            value=run('psql.exe',connection+(['-f',str(path)] if path else []),env,sql)
            log.append(value);return value
        execute('platform shim',path=root/'supabase/tests/local_supabase_shim.sql')
        execute('cron shim',sql="create schema cron;create function cron.schedule(text,text,text) returns bigint language sql as $$select 1::bigint$$;alter table storage.objects add column owner uuid,add column owner_id text;grant update,delete on storage.objects to authenticated;")
        migrations=sorted((root/'supabase/migrations').glob('*.sql'))
        baseline=[p for p in migrations if p.name[:14]<='20261123000046']
        sql='begin;\n'+'\n'.join(p.read_text(encoding='utf-8') for p in baseline)+'\ncommit;'
        execute('baseline 001-046',sql=sql.replace('create extension if not exists pg_cron;','-- shim cron'))
        for p in migrations[len(baseline):]:
            if p.name[:14]<'20261129000064': execute(p.name,path=p)
        execute('record 063 prerequisite',sql="insert into supabase_migrations.schema_migrations(version,name) values('20261129000063','owner_cleaning_demo_payments') on conflict do nothing;")
        acl_sql="""select jsonb_object_agg(id,acl) from (
          select 'f:'||p.oid::text id,coalesce(p.proacl::text,'') acl from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
          union all select 't:'||c.oid::text,coalesce(c.relacl::text,'') from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public')x;"""
        acl=lambda:json.loads(run('psql.exe',connection+['-A','-t','-c',acl_sql],env))
        before=acl()
        execute('guarded 064 bundle',path=root/'supabase/deploy/upgrade_notification_action_deadline.sql')
        assert all(acl().get(k)==v for k,v in before.items()),'Existing public ACL changed'
        execute('notification deadline regression',path=root/'supabase/tests/notification_action_deadline.sql')
        execute('payment regression unchanged',path=root/'supabase/tests/cleaning_demo_payments.sql')
        try:execute('reject repeated 064',path=root/'supabase/deploy/upgrade_notification_action_deadline.sql')
        except RuntimeError as e:assert '064 already recorded' in str(e)
        else:raise AssertionError('Repeated upgrade accepted')
        receipts.append({'profile':profile,'passed':True,'existing_public_acl_entries_preserved':len(before),
            'expired_and_boundary_not_actionable':True,'future_pending_actionable':True,
            'all_unread_and_owner_review_preserved':True,'payment_regression_passed':True,
            'repeated_upgrade_rejected':True,'hosted_services_tested':False,'workspace':str(work)})
        print('PASSED '+profile+': expired/boundary/future request filters, read receipts, roles and payment regression',flush=True)
    finally:
        if pwfile.exists():pwfile.unlink()
        if started:run('pg_ctl.exe',['-D',str(data),'-m','fast','-w','-t','30','stop'],env)
        (work/'verification.log').write_text(''.join(log),encoding='utf-8');env.pop('PGPASSWORD',None)
(args.output/'notification-deadline-sql-receipt.json').write_text(json.dumps(receipts,indent=2),encoding='utf-8')
