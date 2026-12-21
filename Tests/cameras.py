"""Import simulated camera cards into a temporary library. No USB or Photos access."""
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
BUNDLE = BASE / '我的影像库.app'
SKILL = BASE / 'skills/vlog-roughcut/scripts/vlog.py'


def fingerprint(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(root, app):
    library = root / 'Test library'
    idx = library / '全局索引/影像库.json'
    recent = idx.parent / '最近导入.json'
    env = dict(os.environ, VLOG_LIBRARY_HOME=str(library), VLOG_LIBRARY_APP=str(app.parents[2]))

    def call(argv, fail=None):
        p = subprocess.run([str(a) for a in argv], text=True, capture_output=True,
                           stdin=subprocess.DEVNULL, env=env, timeout=120)
        if fail:
            assert p.returncode and fail in p.stderr, (argv, p.returncode, p.stderr)
        else:
            assert not p.returncode, (argv, p.stderr, p.stdout[:700])
        return p.stdout

    def cli(*args, fail=None):
        out = call([app, *args], fail)
        if out.strip() and not fail:
            return json.loads(out)

    def skill(*args, fail=None):
        return call([sys.executable, '-B', SKILL, *args], fail)

    def movie(path, color, model=None):
        path.parent.mkdir(parents=True, exist_ok=True)
        flags = ['-movflags','use_metadata_tags','-metadata','com.apple.quicktime.make=DJI',
                 '-metadata','com.apple.quicktime.model='+model] if model else []
        call(['ffmpeg','-nostdin','-loglevel','error','-n','-f','lavfi','-i',f'color=c={color}:s=240x180:r=24',
              '-t','1.5','-c:v','libx264','-pix_fmt','yuv420p',*flags,path])
        return path

    cards = root / 'cards'
    pocket = cards / 'OSMO POCKET 3'
    action = cards / 'UNTITLED'
    nano = cards / 'OSMO_NANO'
    generic = cards / 'NO NAME'
    alt = cards / 'SD CARD'
    raw = root / 'Local'
    sub = pocket/'DCIM/100MEDIA'
    first = movie(sub/'DJI_20250301091213_0001_D.MP4','blue')
    second = movie(action/'dcim/100MEDIA/DJI_20250301101213_0002_D.MOV','green','Osmo Action 5 Pro')
    third = movie(nano/'DCIM/DJI_001/DJI_20250302112233_0001_D.mp4','red')
    other = movie(generic/'DCIM/100MEDIA/DJI_0001.MP4','orange')
    custom = movie(alt/'DCIM/2025/TREK_003.MP4','yellow')
    other_cam = movie(raw/'day-one.mov','maroon','Osmo Pocket 3')
    slow = movie(raw/'day-two.mov','cyan')
    photo = sub/'DJI_20250301091217_0002_D.JPG'
    call(['ffmpeg','-nostdin','-loglevel','error','-n','-f','lavfi','-i','color=c=gray:s=360x240','-frames:v','1',photo])
    for file in ('DJI_PROXY.LRF','DJI_0001.SRT','.hidden.MOV','DJI_0003.THM','notes.txt'):
        (sub/file).write_text('ignored companion')
    shutil.copyfile(custom,sub/'non-camera.mp4')
    (sub/'DJI_link.mov').symlink_to(slow)
    (sub/'external').symlink_to(raw,target_is_directory=True)
    hidden = cards/'untrusted'
    hidden.mkdir()
    (hidden/'DCIM').symlink_to(sub,target_is_directory=True)
    source = {p:fingerprint(p) for d in (cards,raw) for p in d.rglob('*') if p.is_file()}
    cli('devices','--folder',hidden,fail='DCIM')
    cli('devices','--folder',hidden/'DCIM',fail='DCIM')
    alias = cards/'alias'
    alias.symlink_to(pocket, target_is_directory=True)
    cli('devices','--folder',alias,fail='DCIM')
    assert cli('devices','--folder',pocket)[0]['hint']=='DJI Pocket'
    assert cli('devices','--folder',action/'dcim')[0]['recognized']
    assert cli('devices','--folder',nano)[0]['hint']=='DJI Nano'
    assert not cli('devices','--folder',alt)[0]['recognized']
    assert not library.exists()
    preflight = root / 'No index'
    cli('dji','--folder',pocket,'--count','--library',preflight)
    assert not preflight.exists()
    cli('dji','--folder',pocket,'--reference',fail='未知')
    cli('dji','--folder',pocket,'--source',nano,fail='一个来源')
    cli('dji','--folder',pocket,'--from','--count',fail='缺少')
    cli('dji','--folder',pocket,'--from','2025-02-30',fail='日期')
    cli('nano','--folder',pocket,fail='其他机型')
    tally=cli('dji','--folder',pocket,'--count')
    assert tally['countOnly'] and (tally['videos'],tally['photos'])==(1,1),tally
    assert tally['bytes']==first.stat().st_size+photo.stat().st_size
    assert not idx.exists() and not recent.exists()
    assert cli('dji','--folder',pocket,'--count','--include-other')['videos']==2
    assert cli('dji','--folder',pocket,'--count','--videos')['photos']==0
    assert cli('dji','--folder',pocket,'--count','--until','2025-02-28')['videos']==0
    first_batch=cli('dji','--folder',pocket/'DCIM','--from','2025-03-01','--until','2025-03-01')
    assert first_batch['added']==2 and set(first_batch['matching'])=={fingerprint(first),fingerprint(photo)}
    original=(idx.read_bytes(),recent.read_bytes())
    cli('dji','--folder',action,'--count')
    assert (idx.read_bytes(),recent.read_bytes())==original
    print('PASS · mount shapes, lowercase DCIM, sidecars, links, date filter, count-only and source protection')
    assert cli('dji','--folder',action)['added']==1
    assert cli('nano','--folder',nano)['added']==1
    assert cli('dji','--folder',generic)['added']==1
    cli('dji','--folder',alt,fail='包含其他文件名')
    cli('receipt','--last-import',fail='未完成')
    assert cli('dji','--folder',alt,'--include-other','--device','action')['added']==1
    assert cli('import','--folder',raw)['added']==2
    labels={first:'DJI Pocket',photo:'DJI Pocket',second:'DJI Action',third:'DJI Nano',other:'DJI',
            custom:'DJI Action',other_cam:'DJI Pocket',slow:'其他'}
    def inspect(p):
        return cli('inspect','--id',fingerprint(p))
    for p, expected in labels.items():
        entry=inspect(p)
        assert entry['device']==expected,(p.name,entry['device'],expected,entry.get('deviceSource'))
        assert entry['managed'] and Path(entry['file']).is_relative_to(library)
        assert fingerprint(Path(entry['file']))==fingerprint(p)
    assert inspect(second)['deviceSource']=='相机元数据'
    assert inspect(first)['date']=='2025-03-01 09:12:13'
    assert cli('dji','--folder',action,'--device','pocket')['skipped']==1
    assert inspect(second)['device']=='DJI Action'
    print('PASS · Pocket, Action, Nano, generic DJI, QuickTime metadata, custom prefix and deduplication')
    for query,count in [('大疆',7),('DJI',7),('osmo',7),('Osmo Pocket 3',3),('Pocket 视频',2),
                        ('Action 5 Pro',2),('DJI Nano',1),('Pocket 和 Action',5),('口袋相机',3),
                        ('运动相机',2),('DJI_0001.MP4',1),('2025年3月1日 Pocket',2)]:
        results=cli('search','--query',query)
        assert results['count']==count,(query,results['count'],results['summary'])
    for name,expected in [('pocket',3),('DJI Action',2),('Nano',1),('DJI',7)]:
        assert cli('search','--device',name)['count']==expected
    receipt=cli('handoff','--device','Action')
    ids={fingerprint(second),fingerprint(custom)}
    assert set(receipt['matching'])==ids
    skill('find','--handoff',receipt['id'],'--out',root/'from-code')
    skill('find','--device','action','--out',root/'from-search')
    pools=[json.loads((root/d/'pool.json').read_text())['items'] for d in ('from-code','from-search')]
    assert all(set(x)==ids and all(i['device']=='DJI Action' for i in x.values()) for x in pools)
    p=inspect(second)
    cli('mark','--id',p['id'],'--device','pocket')
    changed=inspect(second)
    assert changed['device']=='DJI Pocket' and changed['deviceSource']=='手动更正'
    assert p['file']==changed['file'] and p['status']==changed['status'] and not changed['manual']
    edit=root/'edit.json'
    edit.write_text(json.dumps(dict(name='Demo',style='Travel',aspect='横屏',cuts=[dict(id=p['id'],start=0,end=1,reason='Intro')])))
    skill('cut',root/'from-code/pool.json',edit,'--out',root/'stale',fail='更新')
    cli('mark','--id',p['id'],'--device','action')
    cli('mark','--id',fingerprint(slow),'--device','Studio camera')
    assert cli('search','--device','Studio camera')['count']==1
    assert cli('verify','--hash')['changed']==[]
    assert all(fingerprint(p)==digest for p,digest in source.items())
    call([sys.executable,'-B',BASE/'Tests/check_archive.py',library])
    print('PASS · natural search, family filters, exact handoff, portable skill, manual correction, stale pick rejection')


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Tests require assertions')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app',type=Path,default=BUNDLE/'Contents/MacOS/FilmLibrary')
    args=parser.parse_args()
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix='camera-cards-',dir=BASE/'.build') as temp:
        run(Path(temp).resolve(),args.app.resolve())
