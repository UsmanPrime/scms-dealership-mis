"""Execute deployment twice and save real process exit codes and test evidence."""
from pathlib import Path
import subprocess,os,json,datetime,sys
ROOT=Path(__file__).resolve().parents[2]
os.chdir(ROOT)
server=os.environ.get('SQL_SERVER',r'localhost\SCMS2022')
os.environ['SQL_SERVER']=server
events=[]
def run(args,out):
    result=subprocess.run(args,capture_output=True,text=True)
    (ROOT/out).write_text(result.stdout+result.stderr,encoding='utf-8')
    events.append(dict(command=args,exit_code=result.returncode,output=out,utc=datetime.datetime.now(datetime.timezone.utc).isoformat()))
    (ROOT/'db/tests/phase3_execution.json').write_text(json.dumps(events,indent=2)+'\n')
    print(out,'exit',result.returncode,flush=True)
    if result.returncode:
        print((result.stdout+result.stderr)[-2500:]); sys.exit(result.returncode)
base=['sqlcmd','-S',server,'-E','-C','-b','-I','-f','65001','-W','-w','300']
run(base+['-Q',"SELECT CONVERT(varchar(80),@@SERVERNAME) server_name,CONVERT(varchar(80),SERVERPROPERTY('Edition')) edition,CONVERT(varchar(30),SERVERPROPERTY('ProductVersion')) product_version,CONVERT(int,SERVERPROPERTY('ProductMajorVersion')) major_version,CONVERT(varchar(80),SERVERPROPERTY('InstanceName')) instance_name,ORIGINAL_LOGIN() login_name,DB_NAME() current_database; IF CONVERT(int,SERVERPROPERTY('ProductMajorVersion'))<>16 THROW 50003,'Phase 3 verification failed.',1;"],'db/tests/phase3_engine_output.txt')
for attempt in (1,2):
    run(['cmd.exe','/d','/c','db\\run_all.cmd'],f'db/tests/phase3_run{attempt}_output.txt')
for f in ['01_constraints','02_catalog_security','03_helpers','04_roles']:
    run(base+['-i',f'db/tests/{f}_test.sql'],f'db/tests/{f}_output.txt')
run([sys.executable,'tools/database/validate_phase3.py'],'db/tests/phase3_dictionary_output.txt')
run(base+['-i','04_SQL/SSMS_Verification.sql'],'db/tests/SSMS_Verification_output.txt')
print('Deployment and verification completed on',server)
