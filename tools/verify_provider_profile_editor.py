"""Disposable loopback PostgreSQL: full migrations and profile/avatar regression."""
import argparse,os,secrets,socket,subprocess,tempfile,json
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--postgres-bin',type=Path,required=True);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1];a.output.mkdir(parents=True,exist_ok=True)
receipts=[]
for broad in (True,False):
 work=Path(tempfile.mkdtemp(prefix='profile-editor-',dir=a.output.resolve()));data=work/'data';pw=work/'password.tmp'
 env=os.environ.copy();env['PGPASSWORD']=secrets.token_urlsafe(32);env['PGCLIENTENCODING']='UTF8';pw.write_text(env['PGPASSWORD'])
 with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
 started=False;logs=[]
 def run(binary,arguments,sql=None):
  with tempfile.TemporaryFile(mode='w+',encoding='utf-8') as out:
   r=subprocess.run([str(a.postgres_bin/binary),*arguments],input=sql,stdout=out,stderr=subprocess.STDOUT,
    env=env,encoding='utf-8',creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),timeout=90)
   out.seek(0);text=out.read();logs.append(text)
   if r.returncode:raise RuntimeError(binary+': '+text[-4500:])
  return text
 try:
  run('initdb.exe',['-D',str(data),'-U','postgres','--pwfile='+str(pw),'--auth-host=scram-sha-256','--encoding=UTF8','--locale=C']);pw.unlink()
  run('pg_ctl.exe',['-D',str(data),'-l',str(work/'server.log'),'-w','start','-o',f'-h 127.0.0.1 -p {port} -c wal_level=logical']);started=True
  connection=['-X','-q','-h','127.0.0.1','-p',str(port),'-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-v','broad_defaults='+str(broad).lower()]
  run('psql.exe',connection+['-f',str(root/'supabase/tests/local_supabase_shim.sql')])
  run('psql.exe',connection,"create schema cron;create function cron.schedule(text,text,text) returns bigint language sql as $$select 1::bigint$$;alter table storage.objects add column owner uuid,add column owner_id text;grant update,delete on storage.objects to authenticated;")
  sql='begin;\n'+'\n'.join(f.read_text(encoding='utf-8').replace('create extension if not exists pg_cron;','-- shim cron') for f in sorted((root/'supabase/migrations').glob('*.sql')))+'\ncommit;'
  run('psql.exe',connection,sql)
  run('psql.exe',connection+['-f',str(root/'supabase/tests/provider_profile_editor_media.sql')])
  receipts.append({'broadDefaults':broad,'migrations':'001–065','profileAvatarRlsAndRollback':'passed'})
 finally:
  (work/'checks.log').write_text('\n'.join(logs),encoding='utf-8')
  if started:run('pg_ctl.exe',['-D',str(data),'-m','fast','-w','stop'])
(a.output/'receipt.json').write_text(json.dumps(receipts,indent=2),encoding='utf-8');print(json.dumps(receipts))
