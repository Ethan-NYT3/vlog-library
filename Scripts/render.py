"""Offline edition builder. Inputs have already been checked by the local library."""
import csv
import json
import math
import os
import shutil
import subprocess
import sys
from pathlib import Path

def tool(name):
    override = os.environ.get("VLOG_LIBRARY_FFMPEG_DIR")
    if override:
        choices = [Path(override) / name] if os.path.isabs(override) else []
    else:
        choices = [Path(d) / name for d in ("/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin")]
        found = shutil.which(name)
        if found and os.path.isabs(found):
            choices.append(Path(found))
    for path in choices:
        if path.is_file() and os.access(path, os.X_OK):
            return path
    sys.exit(f"找不到 {name}。请安装 FFmpeg，或指定 VLOG_LIBRARY_FFMPEG_DIR。")


FF, FP = tool('ffmpeg'), tool('ffprobe')

def run(args, timeout=600):
    result = subprocess.run([str(x) for x in args], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    if result.returncode:
        raise ValueError(result.stderr.decode('utf-8','replace')[-900:] or '转码失败')
    return result.stdout

def ff(*args, timeout=600):
    return run([FF, '-hide_banner', '-nostdin', '-nostats', '-v', 'error', '-xerror', '-n', *args],timeout)

def info(path):
    return json.loads(run([FP, '-v','error','-protocol_whitelist','file','-show_streams','-show_format','-of','json',path],60))

def check(path, expected, size):
    data = info(path)
    video = next((s for s in data['streams'] if s['codec_type']=='video'),None)
    audio = next((s for s in data['streams'] if s['codec_type']=='audio'),None)
    if not video or not audio or video['codec_name']!='h264' or audio['codec_name']!='aac' or (video['width'],video['height'])!=size:
        raise ValueError('导出画面或声音轨不符合要求')
    d = float(data['format']['duration'])
    if abs(d-expected) > .14 or abs(float(video['duration'])-expected)>.12:
        raise ValueError(f"转码时长异常，期待 {expected:.2f} 秒，实际 {d:.2f} 秒")
    ff('-protocol_whitelist','file','-i',path,'-map','0:v:0','-map','0:a:0','-f','null','-',timeout=2400)
    return d

def progress(text, index, total):
    Path('status.tmp').write_text(json.dumps([text,index,total],ensure_ascii=False))
    os.replace('status.tmp','status.json')
    if Path('stop').exists():
        raise ValueError('已停止生成')

def fmt(t):
    return f'{t:.6f}'

def clip(source, start, length, out, size, photo, pixels):
    w,h = size
    streams=info(source)['streams']
    video=next((s for s in streams if s['codec_type']=='video' and not s.get('disposition',{}).get('attached_pic')),None)
    if video is None:
        raise ValueError('没有可读取的视频轨')
    audio=next((s for s in streams if s['codec_type']=='audio'),None)
    hdr=video.get('color_transfer') in ['smpte2084','arib-std-b67'] or any('DOVI' in x.get('side_data_type','') for x in video.get('side_data_list',[]))
    ins = ['-loop','1','-framerate','30'] if photo else ['-ss',fmt(start)]
    if pixels:
        ins += ['-display_rotation:v:0','0']
    ins += ['-threads','3','-protocol_whitelist','file','-i',source]
    if not audio:
        ins+=['-f','lavfi','-i','anullsrc=sample_rate=48000:channel_layout=stereo']
    color=':out_color_matrix=bt709:out_primaries=bt709:out_transfer=bt709:out_range=tv' if hdr else ':out_range=tv'
    vw,vh=video['width'],video['height']
    if not pixels and any(abs(int(x.get('rotation',0)))%180==90 for x in video.get('side_data_list',[])):
        vw,vh=vh,vw
    prefix=f"[0:{video['index']}]setpts=PTS-STARTPTS,fps=30,scale={w}:{h}:force_original_aspect_ratio=decrease:force_divisible_by=2:reset_sar=1{color},format=yuv420p"
    if abs(vw/vh-w/h)<0.01:
        vf=prefix+f',pad={w}:{h}:(ow-iw)/2:(oh-ih)/2'
    else:
        # Preserve the entire field of view, filling empty margins with a softened extension.
        vf=prefix+f",split=2[main][bg];[bg]scale={w//4}:{h//4}:force_original_aspect_ratio=increase,crop={w//4}:{h//4},gblur=sigma=13,eq=brightness=-0.16:saturation=0.72,scale={w}:{h}[pad];[pad][main]overlay=(W-w)/2:(H-h)/2"
    vf+=',setsar=1,tpad=stop_mode=clone:stop_duration=0.12[v]'
    fade=min(.075,length/4)
    af=f'aresample=48000:async=1:first_pts=0,apad,atrim=duration={fmt(length)},afade=t=in:d={fmt(fade)},afade=t=out:st={fmt(length-fade)}:d={fmt(fade)}'
    ff(*ins,'-filter_complex_threads','3','-filter_complex',vf,'-map','[v]','-map','0:a:0' if audio else '1:a:0',
       '-t',fmt(length),'-af',af,'-map_metadata','-1','-map_chapters','-1','-c:v','libx264','-preset','veryfast','-threads','4',
       '-crf','18','-pix_fmt','yuv420p','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
       '-c:a','aac','-b:a','192k','-ar','48000','-ac','2','-movflags','+faststart',out)
    check(out,length,size)
    return ('原声' if audio else '静音'), ('HDR 转 SDR' if hdr else 'SDR')

def clean(x):
    s=str(x)
    return "'"+s if s.startswith(('=','-','@','+','\t','\r')) else s

def register(req):
    # The incoming file is already the final mix. Only probe and decode the private copy.
    local = ['-protocol_whitelist', 'file', '-f', 'mov']
    data = json.loads(run([FP, '-v', 'error', *local, '-show_streams', '-show_format',
                           '-of', 'json', '成片.mp4'], 90))
    video = next((s for s in data['streams'] if s['codec_type']=='video'
                  and not s.get('disposition', {}).get('attached_pic')), None)
    if not video:
        raise ValueError('定制成片没有可播放的视频轨')
    audio = next((s for s in data['streams'] if s['codec_type']=='audio'), None)
    duration = float(data['format']['duration'])
    if not math.isfinite(duration) or duration <= 0:
        raise ValueError('定制成片时长无效')
    w, h = video['width'], video['height']
    if any(abs(int(x.get('rotation', 0))) % 180 == 90 for x in video.get('side_data_list', [])):
        w,h = h,w
    aspect = '横屏' if w>h else '竖屏' if h>w else '方形'
    if aspect != req['plan']['aspect']:
        raise ValueError('定制成片的实际方向与剪辑方案不一致')
    ff(*local, '-i', '成片.mp4', '-map', '0:V:0', '-map', '0:a?', '-f', 'null', '-', timeout=3600)
    # Cuts are provenance, not inferred output boundaries. Overlaps and voiceovers are allowed.
    with open('剪辑清单.csv','w',encoding='utf-8-sig',newline='') as f:
        writer=csv.writer(f)
        writer.writerow(['顺序','原片路径','SHA-256','拍摄时间','设备','原片入点秒','原片出点秒','选用理由'])
        for i,r in enumerate(req['rows'],1):
            writer.writerow([clean(v) for v in [i,r['file'],r['id'],r['date'],r['device'],
                                                 fmt(r['start']),fmt(r['end']),r['reason']]])
    result = dict(length=duration, resolution=[w,h], fps=video.get('avg_frame_rate',''),
                  videoCodec=video['codec_name'], audioCodec=audio['codec_name'] if audio else None,
                  sha256=req['sha256'], decoded=True, custom=True, clips=len(req['rows']), notes=req['notes'])
    Path('校验.json').write_text(json.dumps(result, ensure_ascii=False, indent=2))
    Path('job.json').unlink()


def main():
    req=json.loads(Path('job.json').read_text())
    if 'sha256' in req:
        return register(req)
    plan=req['plan']
    size={'横屏':(1920,1080),'竖屏':(1080,1920),'方形':(1080,1080)}[plan['aspect']]
    Path('clips').mkdir()
    rows=[]
    total=len(req['rows'])
    if not 1<=total<=180:
        raise ValueError('请选择 1 至 180 段')
    accumulated=0
    inputs=[]
    for i,r in enumerate(req['rows'],1):
        progress(f'正在导出 {i}/{total} · {r["name"]}',i-1,total+1)
        source=Path(r.get('proxy',r['file']))
        start=r['start']
        nframes=max(1,round((r['end']-start)*30))
        length=nframes/30
        if not 0<=start<r['end']<=r['duration']+.002 or not math.isfinite(length):
            raise ValueError('入点或出点超出原片')
        out=f'clips/{i:03d}_{r["id"][:10]}.mp4'
        sound,color=clip(source,start,length,out,size,r['kind']=='照片',r.get('usePixels',False))
        rows.append([i,out,r['file'],r['id'],r['date'],r['device'],fmt(start),fmt(r['end']),fmt(accumulated),fmt(length),r['reason'],sound,color,'忽略方向标记' if r.get('usePixels') else '设备方向'])
        inputs.append(f"file '{out}'\nduration {fmt(length)}\n")
        accumulated+=length
    progress('合成与完整解码检查',total,total+1)
    Path('list.txt').write_text(''.join(inputs))
    output=Path('成片.mp4')
    args=['-protocol_whitelist','file','-f','concat','-safe','1','-i','list.txt']
    if req.get('music'):
        args+=['-stream_loop','-1','-protocol_whitelist','file','-i',req['music'],'-filter_complex',
               f'[0:a]aresample=48000:async=1:first_pts=0,volume=0.87[orig];[1:a]aresample=48000,volume=0.20,afade=t=in:d=0.5,afade=t=out:st={max(0,accumulated-1.2):.4f}:d=1.2[m];[orig][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]',
               '-map','0:v:0','-map','[a]']
    else:
        args+=['-map','0:v:0','-map','0:a:0','-af','aresample=48000:async=1:first_pts=0']
    ff(*args,'-c:v','copy','-c:a','aac','-b:a','192k','-t',fmt(accumulated),'-map_metadata','-1','-movflags','+faststart',output,timeout=2400)
    real=check(output,accumulated,size)
    with open('剪辑清单.csv','w',encoding='utf-8-sig',newline='') as f:
        writer=csv.writer(f)
        writer.writerow(['顺序','片段','原片路径','SHA-256','拍摄时间','设备','原片入点秒','原片出点秒','时间线起点秒','输出时长秒','选用理由','声音','色彩','方向'])
        writer.writerows([clean(x) for x in row] for row in rows)
    report=dict(length=real,frames=round(accumulated*30),resolution=size,decoded=True,clips=total,music=bool(req.get('music')))
    Path('校验.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    Path('list.txt').unlink()
    Path('status.json').unlink()
    Path('job.json').unlink()

if __name__=='__main__':
    try:
        main()
    except Exception as e:
        print(str(e),file=sys.stderr)
        raise SystemExit(1)
