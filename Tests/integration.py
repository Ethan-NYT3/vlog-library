"""Exercise both installed entrypoints using only a disposable catalog and generated media."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

BASE = Path(__file__).resolve().parents[1]
APP = BASE / '我的影像库.app/Contents/MacOS/FilmLibrary'
SKILL = BASE / 'skills/vlog-roughcut'


def read(path):
    return json.loads(path.read_text())


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False))
    return path


def invoke(argv, expected_error=None):
    r = subprocess.run([str(v) for v in argv], stdin=subprocess.DEVNULL, capture_output=True,
                       text=True, timeout=200)
    if expected_error:
        assert r.returncode and expected_error in r.stderr, (argv, r.returncode, r.stderr)
        return None
    assert not r.returncode, (argv, r.returncode, r.stderr)
    return r.stdout


def exercise(tmp, app, skill, ui):
    lib, src = tmp/'library', tmp/'input'
    idx = lib/'全局索引/影像库.json'
    def cli(*args, fail=None):
        text = invoke([app, *args, '--library', lib], fail)
        return json.loads(text) if text and text.strip() else None

    def bridge(*args, fail=None):
        return invoke([sys.executable, '-B', skill/'scripts/vlog.py',
                       '--app', app, '--library', lib, *args], fail)

    def find(folder, *args, fail=None):
        bridge('find', *args, '--out', tmp/folder, fail=fail)
        if not fail:
            return read(tmp/folder/'pool.json')

    def cut(name, pool, edit, *args, fail=None):
        f = write(tmp/(name+'.json'), edit)
        bridge('cut', tmp/pool/'pool.json', f, '--out', tmp/name, *args, fail=fail)

    invoke(['zsh', BASE/'Tests/generate.sh', src])
    baseline = {f:hashlib.sha256(f.read_bytes()).digest() for f in src.rglob('*') if f.is_file()}
    report = cli('import', '--folder', src)
    assert (report['added'], report['skipped']) == (3,1)
    assert not report['failed'] and len(set(report['matching'])) == 3
    assert report['library'] == str(lib) and not report['countOnly']
    assert len(find('import', '--last-import')['items']) == 3
    first = write(tmp/'first.json', report)
    assert set(find('receipt','--receipt',first)['items']) == set(report['matching'])
    find('wrong','--receipt',write(tmp/'bad.json',dict(report, library=str(tmp/'other'))),fail='另一座')
    find('count','--receipt',write(tmp/'count.json',dict(report,countOnly=True)),fail='计数')
    find('failed','--receipt',write(tmp/'failed.json',dict(report,failed=['one'])),fail='失败项')
    # A smaller import with zero new files must replace the batch, not grow it.
    again = cli('import','--folder',src/'more','--videos')
    assert again['added']==0 and again['skipped']==2
    assert set(find('second','--last-import')['items']) == set(again['matching'])
    cli('import','--folder',src,'--from','2024-01-01','--until','2024-01-02')
    cli('receipt','--last-import',fail='没有符合条件')
    cli('import','--folder',src)
    assert cli('search','--query','火星观测站')['count']==0
    assert cli('search','--query','2026年8月')['count']==2
    assert not cli('search','--status','精选')['count']
    a = cli('search','--query','2025年3月1日')['results'][0]['id']
    b = cli('search','--query','竖屏视频')['results'][0]['id']
    c = cli('search','--query','照片')['results'][0]['id']
    assert len({a,b,c})==3
    cli('mark','--id',a,'--status','精选','--pick','0','--labels','新旅途','--notes','桥边手记')
    cli('event','--from','2025-03-01','--until','2025-03-01','--name','一次远行')
    assert cli('search','--query','新旅途')['results'][0]['id']==a
    assert cli('search','--event','一次远行')['count']==1
    assert cli('search','--status','精选')['count']==1
    revision = cli('status')['revision']
    db_before = idx.read_bytes()
    cli('handoff',fail='范围')
    cli('handoff','--draft','--id',a,fail='范围')
    cli('receipt','--id','../影像库',fail='无效')
    hand = cli('handoff','--id',b,'--id',a,'--id',b)
    assert hand['matching']==[b,a]
    assert cli('receipt','--latest')==hand and cli('receipt','--id',hand['id'])==hand
    assert 'file' not in hand and 'plan' not in hand
    paired = find('pair','--handoff',hand['id'])
    assert list(paired['items'])==[b,a] and paired['items'][a]['manual'] and paired['items'][a]['manualPick']
    assert paired['items'][a]['notes']=='桥边手记'
    assert c not in paired['items'] and find('latest','--handoff','latest')==paired
    find('mixed','--handoff',hand['id'],'--query','全部',fail='叠加')
    broader = cli('handoff','--query','全部')
    assert set(broader['matching'])=={a,b,c} and cli('receipt','--id',hand['id'])==hand
    assert idx.read_bytes()==db_before and cli('status')['revision']==revision
    pool = find('whole','--handoff',broader['id'])
    assert set(pool['items']) == {a,b,c}
    print('PASS · import, duplicate and partial batches, scoped and persisted handoff, manual marks, no library edits')
    edit = dict(name='双机',style='按口述',aspect='竖屏',exclude=[c],cuts=[
        dict(id=a,start=.3,end=1.3,reason='开头',lock=True),
        dict(id=b,start=.2,end=1.5,reason='动作')])
    cut('outside','pair',edit,fail='不在候选')
    cut('check','whole',edit)
    assert idx.read_bytes()==db_before
    cut('draft','whole',edit,'--save-draft')
    status=cli('status')
    assert status['draftReview']==dict(locks=[[a,.3,1.3]],exclude=[c])
    assert status['draft']==read(tmp/'draft/plan.json') and not cli('history')
    assert cli('inspect','--id',c)['status']=='待选'
    scene=cli('handoff','--draft')
    res=find('resume','--handoff',scene['id'])
    assert res['locks']==[[a,.3,1.3]] and res['exclude']==[c]
    assert read(tmp/'resume/edit.json')==status['draft']
    cut('fromdraft','resume',read(tmp/'resume/edit.json'))
    cut('over','whole',edit,'--limit','1',fail='超过')
    old_review=tmp/'draft/review.json'
    bad=dict(edit,cuts=[dict(edit['cuts'][0],start=.4),edit['cuts'][1]])
    cut('pin','whole',bad,'--base',old_review,fail='锁定段')
    excluded=dict(edit,cuts=[*edit['cuts'],dict(id=c,start=0,end=1,reason='照片')])
    cut('block','whole',excluded,'--base',old_review,fail='排除')
    replacement=dict(edit,name='另一条片',cuts=[edit['cuts'][0]],exclude=[b])
    cut('protect','whole',replacement,'--export',fail='未归档')
    assert read(tmp/'protect/previous-draft.json')==status['draft'] and not cli('history')
    cli('draft','--plan',tmp/'draft/plan.json','--expected-revision',revision,fail='新变动')
    cut('v1','whole',replacement,'--export','--keep-draft')
    assert cli('status')['draft']==status['draft'] and cli('status')['draftReview']==status['draftReview']
    assert cli('history')[0]['plan']['name']==replacement['name']
    cut('v2','resume',read(tmp/'resume/edit.json'),'--export','--music',src/'music.m4a')
    v2,v1=cli('history')
    assert v2['plan']==status['draft'] and v1['version']!=v2['version']
    version=cli('handoff','--version',v2['version'])
    vpool=find('vpool','--handoff',version['id'])
    assert vpool==find('vagain','--version',v2['version'])
    assert vpool['locks']==res['locks'] and vpool['exclude']==res['exclude']
    assert read(Path(v2['path'])/'校验.json')['resolution']==[1080,1920]
    assert read(Path(v2['path'])/'校验.json')['music']
    score=vpool['soundtrack']
    assert score==dict(file=str((src/'music.m4a').resolve()),sha256=hashlib.sha256((src/'music.m4a').read_bytes()).hexdigest())
    assert score==v2['review']['soundtrack']==cli('status')['draftReview']['soundtrack']
    cli('export',fail='配乐')
    cli('export','--music',shutil.copyfile(src/'music.m4a',tmp/'other.m4a'),fail='配乐路径或指纹')
    cut('voiceOnly','vpool',read(tmp/'vpool/edit.json'),'--original-sound')
    assert 'soundtrack' not in read(tmp/'voiceOnly/review.json')
    fake=dict(vpool,soundtrack=dict(score,file=str(src/'not-authorized.m4a')))
    (tmp/'unverified').mkdir()
    write(tmp/'unverified/pool.json',fake)
    cut('musicError','unverified',read(tmp/'vpool/edit.json'),'--export',fail='未在影像库核实')
    assert read(Path(v2['path'])/'粗剪取舍.json')['version']==v2['version']
    assert cli('inspect','--id',c)['used']==[]
    assert cli('search','--query','未使用')['count']==1
    # Older handoffs remain tied to their own cuts when another version becomes current.
    copy=read(tmp/'vpool/edit.json')
    copy['cuts'][1]['end']=1.2
    cut('v3','vpool',copy,'--export')
    assert len(cli('history'))==3
    v3=cli('history')[0]
    assert v3['review']['soundtrack']==score and read(Path(v3['path'])/'校验.json')['music']
    assert find('current','--draft')['locks']==res['locks']
    assert read(tmp/'current/edit.json')['cuts'][1]['end']==1.2
    find('earlier','--handoff',scene['id'])
    assert read(tmp/'earlier/edit.json')['cuts'][1]['end']==1.5
    assert cli('receipt','--id',scene['id'])==scene
    assert cli('verify','--hash')['changed']==[]
    invoke([sys.executable,BASE/'Tests/check_archive.py',lib,'--decode'])
    print('PASS · plan-only, saved draft, locks, per-film exclusions, stale revisions, keep draft, versions, verified music reuse, decode')
    if ui:
        print(invoke([ui, lib, app.parents[1]/"Resources",BASE/".build/ui-shots"]).strip())
        assert cli("receipt","--latest")["mode"]=="version"
        assert cli("receipt","--latest")["version"]==v2["version"]
        assert find("ui-reopen","--handoff","latest")["locks"]==res["locks"]
    # A separately composed 4:3 final mix must be archived byte-for-byte.
    external=tmp/'custom.mp4'
    origin=cli("inspect","--id",a)["file"]
    invoke(["ffmpeg","-nostdin","-loglevel","error","-ss","0.3","-i",origin,
            "-i",src/"music.m4a","-t","1","-map","0:v:0","-map","1:a:0",
            "-vf","scale=640:360,pad=640:480:0:60,setsar=1,fps=24","-c:v","libx264","-c:a","aac",external])
    custom=dict(replacement,name="定制版",aspect="横屏")
    cut("limitFail","whole",custom,"--register",external,"--limit","0.8",fail="实际时长")
    cut("aspectFail","whole",replacement,"--register",external,fail="方向")
    assert len(cli("history"))==3
    cut("custom","whole",custom,"--register",external,"--production-notes","保留横向全景，原曲第一个乐句","--limit","1.1")
    entry=cli("history")[0]
    delivery=entry["custom"]
    assert delivery["resolution"]==[640,480] and delivery["fps"]=="24/1"
    assert delivery["audioCodec"]=="aac" and "乐句" in delivery["notes"]
    assert (Path(entry["path"])/"成片.mp4").read_bytes()==external.read_bytes()
    assert delivery["sha256"]==hashlib.sha256(external.read_bytes()).hexdigest()
    assert cli("status")["draftCustom"]==delivery
    assert find("customVersion","--version",entry["version"])["custom"]==delivery
    assert find("customDraft","--draft")["custom"]==delivery
    receipt=cli("handoff","--version",entry["version"])
    assert find("customBack","--handoff",receipt["id"])["custom"]==delivery
    assert read(tmp/"customBack/delivery.json")==delivery
    cut("doNotFlatten","customBack",read(tmp/"customBack/edit.json"),"--export",fail="定制")
    cli("export",fail="定制")
    invoke([sys.executable,BASE/"Tests/check_archive.py",lib,"--decode"])
    print("PASS · custom MP4, exact bytes, 4:3 and audio, duration guard, resume metadata, no silent conversion")
    cli('draft','--plan',tmp/'v3/plan.json','--review',tmp/'v3/review.json')
    assert b in {c['id'] for c in cli('status')['draft']['cuts']}
    cli('mark','--id',b,'--status','拒选')
    assert b not in {c['id'] for c in cli('status')['draft']['cuts']}
    assert b not in find('post','--handoff',hand['id'])['items']
    assert cli('handoff','--id',a,'--id',b)['skipped']==1
    cli('handoff','--version',v2['version'],fail='拒选')
    cli('export','--plan',tmp/'v2/plan.json',fail='拒选')
    cut('stale','whole',edit,fail='拒选')
    cli('mark','--id',b,'--status','备选')
    assert cli('status')['draftReview']['locks']==[[a,.3,1.3]]
    cli('draft','--plan',tmp/'v3/plan.json','--review',tmp/'v3/review.json')
    cli('mark','--id',a,'--status','拒选')
    assert cli('status')['draftReview']['locks']==[]
    assert find('lockRemoved','--draft')['locks']==[]
    assert cli('history')[1]['review']['locks']==[[a,.3,1.3]]
    cli('mark','--id',a,'--status','精选')
    cli('plan','--save',fail='vlog-roughcut')
    cli('curate',fail='vlog-roughcut')
    archived=Path(cli('inspect','--id',a)['file'])
    assert archived.is_relative_to(lib)
    st=archived.stat()
    with archived.open('r+b') as f:
        f.write(b'test')
    os.utime(archived,ns=(st.st_atime_ns,st.st_mtime_ns))
    assert cli('verify','--hash')['changed']
    cli('export','--plan',tmp/'v2/plan.json',fail='指纹')
    assert len(cli('history'))==4
    assert all(hashlib.sha256(f.read_bytes()).digest()==h for f,h in baseline.items())
    print('PASS · global rejection, no revival, failed tampered export, original bytes preserved')


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Tests require assertions')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app',type=Path,default=APP)
    parser.add_argument('--skill',type=Path,default=SKILL)
    parser.add_argument('--ui',type=Path)
    args=parser.parse_args()
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix='film-bridge-',dir=BASE/'.build') as tmp:
        exercise(Path(tmp).resolve(),args.app.resolve(),args.skill.resolve(),
                 args.ui.resolve() if args.ui else None)
