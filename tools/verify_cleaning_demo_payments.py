"""Verify DEMO payment migration/RLS/retries/concurrency in disposable loopback PostgreSQL.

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
    work=Path(tempfile.mkdtemp(prefix='demo-'+profile+'-',dir=args.output.resolve()))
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
            if p.name[:14]<'20261129000063': execute(p.name,path=p)
        execute('record 053 for wrapper prerequisite',sql="insert into supabase_migrations.schema_migrations(version,name) values('20261125000053','owner_cleaning_packages') on conflict do nothing;")
        acl_sql="""select jsonb_object_agg(id,acl) from (
          select 'f:'||p.oid::text id,coalesce(p.proacl::text,'') acl from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
          union all select 't:'||c.oid::text,coalesce(c.relacl::text,'') from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public')x;"""
        acl=lambda:json.loads(run('psql.exe',connection+['-A','-t','-c',acl_sql],env))
        before=acl()
        execute('guarded 063 bundle',path=root/'supabase/deploy/upgrade_cleaning_demo_payments.sql')
        assert all(acl().get(k)==v for k,v in before.items()),'Existing public ACL changed'
        execute('synthetic payment regression',path=root/'supabase/tests/cleaning_demo_payments.sql')
        try:execute('reject repeated 063',path=root/'supabase/deploy/upgrade_cleaning_demo_payments.sql')
        except RuntimeError as e:assert '063 already recorded' in str(e)
        else:raise AssertionError('Repeated upgrade accepted')
        # Separate committed fixtures exist only in this disposable database.
        fixtures=(root/'supabase/tests/cleaning_demo_payments.sql').read_text(encoding='utf-8').split('-- End fixtures.')[0]
        execute('concurrency fixtures',sql=fixtures+'\ncommit;')
        actor='62000000-0000-4000-8000-000000000001';booking='62000000-0000-4000-8000-000000000023'
        def reserve(n):
            token=f'62000000-0000-4000-8000-{n:012d}'
            sql=f"begin;set local role authenticated;set local request.jwt.claim.sub='{actor}';select public.begin_cleaning_demo_payment('{booking}','card','{token}')->>'attempt_id';select pg_sleep(0.15);commit;"
            result=run('psql.exe',connection+['-A','-t','-c',sql],env)
            return next(line for line in result.splitlines() if line.startswith('6200') is False and len(line)==36)
        with ThreadPoolExecutor(max_workers=2) as pool:ids=list(pool.map(reserve,[91,92]))
        assert ids[0]==ids[1],'Concurrent requests created different attempts'
        count=run('psql.exe',connection+['-A','-t','-c',f"select count(*) from app_private.cleaning_demo_payment_attempt where booking_id='{booking}';"],env).strip()
        assert count=='1'
        receipts.append({'profile':profile,'passed':True,'existing_public_acl_entries_preserved':len(before),
            'concurrent_begins_share_one_attempt':True,'rollback_regression_passed':True,'repeated_upgrade_rejected':True,
            'hosted_services_tested':False,'workspace':str(work)})
        print('PASSED '+profile+': payment lifecycle, role checks, idempotency and concurrency',flush=True)
    finally:
        if pwfile.exists():pwfile.unlink()
        if started:run('pg_ctl.exe',['-D',str(data),'-m','fast','-w','-t','30','stop'],env)
        (work/'verification.log').write_text(''.join(log),encoding='utf-8');env.pop('PGPASSWORD',None)
(args.output/'demo-payment-sql-receipt.json').write_text(json.dumps(receipts,indent=2),encoding='utf-8')
