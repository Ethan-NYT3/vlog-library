"""Offline regression on generated media. No access to a real library is required."""
import argparse, csv, hashlib, json, os, subprocess, sys, tempfile
from pathlib import Path
BASE=Path(__file__).resolve().parents[1]
APP=BASE/'我的影像库.app/Contents/MacOS/FilmLibrary'
def sha(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def exercise(root):
    db=root/'library'
    src=root/'input'
    def run(*args,fail=False):
        r=subprocess.run([APP,*args,'--library',db],capture_output=True,text=True,timeout=220)
        if fail:
            assert r.returncode != 0,(args,r.stdout)
            return r.stderr
        assert not r.returncode,(r.stderr,r.stdout)
        return json.loads(r.stdout) if r.stdout.strip() else None
    subprocess.run(['zsh',BASE/'Tests/generate.sh',src],check=True,stdin=subprocess.DEVNULL)
    first=run('import','--folder',src)
    assert first['added']==3 and first['skipped']==1 and not first['failed']
    initial={p:sha(p) for p in src.rglob('*') if p.is_file()}
    second=run('import','--folder',src)
    assert second['added']==0 and second['skipped']==4 and not second['failed'],second
    assert run('search','--query','2025年3月1日')['count']==1
    assert run('search','--query','2026年8月')['count']==2
    assert run('search','--query','火星观测站')['count']==0
    assert run('search','--query','竖屏视频')['count']==1
    r=run('search','--query','2025年3月1日')['results'][0]
    key=r['id']
    run('mark','--id',key,'--status','精选','--notes','桥边手记','--labels','新旅途')
    assert run('search','--query','新旅途')['results'][0]['id']==key
    assert run('inspect','--id',key)['status']=='精选'
    run('event','--from','2025-03-01','--until','2025-03-01','--name','一次远行')
    assert run('search','--query','一次远行')['count']==1
    assert run('search','--event','一次远行')['count']==1
    def fixed_plan(name):
        # Fixture intervals are explicit. The library has no creative planning step.
        ids=run('handoff','--query','全部')['matching']
        return dict(name=name,style='回归测试',aspect='竖屏',cuts=[
            dict(id=k, shot=0, start=0, end=2, reason='固定测试片段') for k in ids])
    original=fixed_plan('旧方案')
    assert key in {c['id'] for c in original['cuts']}
    old=root/'old.json';old.write_text(json.dumps(original))
    run('draft','--plan',old)
    run('mark','--id',key,'--status','拒选')
    assert key not in {c['id'] for c in run('status')['draft']['cuts']}
    assert '拒选' in run('export','--plan',old,fail=True)
    assert run('inspect','--id',key)['status']=='拒选'
    assert key not in {c['id'] for c in fixed_plan('拒选测试')['cuts']}
    run('mark','--id',key,'--status','备选')
    plan=fixed_plan('横竖合集')
    target=root/'plan.json';target.write_text(json.dumps(plan))
    run('draft','--plan',target)
    assert len(plan['cuts'])==3,plan
    previous=len(run('history'))
    new=run('export','--music',src/'music.m4a')
    assert len(run('history'))==previous+1
    path=Path(new['path'])
    assert path.is_relative_to(db.resolve()) or path.resolve().is_relative_to(db.resolve())
    assert json.loads((path/'校验.json').read_text())['resolution']==[1080,1920]
    assert run('search','--query','未使用')['count']==0
    assert run('verify','--hash')['changed']==[]
    with (path/'剪辑清单.csv').open(encoding='utf-8-sig') as f:
        rows=list(csv.DictReader(f))
    assert len(rows)==3 and all((path/v['片段']).is_file() for v in rows)
    assert Path(r['file']).resolve().is_relative_to(db.resolve())
    f=Path(r['file'])
    oldstat=f.stat()
    with f.open('r+b') as stream:stream.write(b'test')
    os.utime(f,ns=(oldstat.st_atime_ns,oldstat.st_mtime_ns))
    assert run("verify","--hash")["changed"]==[r["name"]]
    assert '指纹' in run('export','--music',src/'music.m4a',fail=True)
    assert len(run('history'))==previous+1
    assert all(sha(p)==digest for p,digest in initial.items())
    print('PASS · import, dedup, search, event, manual status, rejection after restart, stale plan, portrait + music, tamper detection, original preservation')
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    if not __debug__: raise RuntimeError('Tests require assertions')
    os.umask(0o077)
    parser.add_argument('--app',type=Path,default=APP)
    args=parser.parse_args()
    APP=args.app.resolve()
    with tempfile.TemporaryDirectory(prefix='film-regression-') as tmp:
        exercise(Path(tmp))
