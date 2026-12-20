"""Native Godot playtests with simultaneous Windows loopback audio and viewport video."""
import argparse
import hashlib
import importlib
import io
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import time
import wave
import zipfile

from imageio_ffmpeg import get_ffmpeg_exe
from PIL import Image,ImageDraw
import numpy as np
import pyaudiowpatch as pa

ROOT=Path(__file__).resolve().parents[1]
PROJECT=ROOT/'ninja'
EVIDENCE=ROOT/'evidencias'/'ninjas'
EXE=Path(os.environ.get('MAREA_GODOT',Path(os.environ['TEMP'])/'tortugas-godot'/'Godot_v4.7.2-stable_win64_console.exe'))
REFERENCE={'coast':'playa','jump':'muelle','combat':'playa','pier':'muelle','range':'muelle',
           'canal':'canal','hazard':'canal','route':'canal','relic':'canal','boss':'fabrica','core':'fabrica',
           'menus':'playa','life':'playa','respawn':'playa','campaign':'fabrica','defeat':'playa','pickup':'playa'}


class Loopback:
    def __enter__(self):
        self.audio=pa.PyAudio()
        self.host=self.audio.get_default_wasapi_loopback()
        self.rate=int(self.host['defaultSampleRate'])
        self.channels=int(self.host['maxInputChannels'])
        self.blocks=[]
        def collect(data,count,timing,status):
            self.blocks.append(data)
            return None,pa.paContinue
        self.stream=self.audio.open(format=pa.paInt16,channels=self.channels,rate=self.rate,input=True,
                                    input_device_index=self.host['index'],frames_per_buffer=1024,stream_callback=collect)
        return self

    def __exit__(self,*exc):
        self.stream.stop_stream()
        self.stream.close()
        self.audio.terminate()

    def save(self,destination):
        raw=b''.join(self.blocks)
        with wave.open(str(destination),'wb') as f:
            f.setparams((self.channels,2,self.rate,0,'NONE','not compressed'))
            f.writeframes(raw)
        data=np.frombuffer(raw,dtype='<i2').astype(np.float32).reshape(-1,self.channels)/32768
        level=np.sqrt(np.mean(data*data)) if len(data) else 0
        peak=float(abs(data).max()) if len(data) else 0
        metrics={'device':self.host['name'],'rate':self.rate,'channels':self.channels,
                 'seconds':len(data)/self.rate,'peak_dbfs':float(20*np.log10(max(peak,1e-8))),
                 'rms_dbfs':float(20*np.log10(max(float(level),1e-8))),
                 'clipped':int(np.sum(abs(data)>.9999))}
        metrics |= spectrum(data,self.rate,destination.parent/'espectro.png')
        (destination.parent/'sonido.json').write_text(json.dumps(metrics,indent=2),encoding='utf-8')
        return metrics


def spectrum(data,rate,path,source='WASAPI'):
    if len(data)<2048:
        return {}
    mono=data.mean(axis=1)
    positions=np.linspace(0,len(mono)-2048,365,dtype=int)
    spectrogram=np.abs(np.fft.rfft(mono[positions[:,None]+np.arange(2048)]*np.hanning(2048),axis=1))**2
    groups=((45,135),(135,380),(380,1100),(1100,3000),(3000,9000))
    frequencies=np.fft.rfftfreq(2048,1/rate)
    measure={f'{a}-{b}':round(float(spectrogram[:,(frequencies>=a)&(frequencies<b)].sum()),4) for a,b in groups}
    total=max(sum(measure.values()),1e-6)
    measure={name:round(v/total,4) for name,v in measure.items()}
    row=np.clip((10*np.log10(spectrogram+1e-5)+23)/47,0,1)
    spec_bins=np.rint(np.geomspace(2,340,76)).astype(int)
    config=np.flip(row[:,spec_bins].T,axis=0)
    colors=np.stack([18+config*221,18+config*124,34+config*56],axis=-1)
    graphic=Image.new('RGB',(730,159),'#171928')
    graphic.paste(Image.fromarray(np.uint8(colors)).resize((730,86),Image.Resampling.NEAREST),(0,20))
    draw=ImageDraw.Draw(graphic)
    draw.text((8,4),f'{source} · {rate/1000:g} kHz · espectro temporal 45 Hz–8 kHz',fill='#ffe5ba')
    windows=np.array_split(mono,730)
    for x,samples in enumerate(windows):
        peak=min(1.0,float(np.max(np.abs(samples)))*2.5)
        draw.line((x,131-peak*20,x,131+peak*20),fill='#89cabb')
    graphic.save(path)
    return {'energy_ratio':measure,'stereo_corr':float(np.corrcoef(data[:,0],data[:,1])[0,1]) if data.shape[1]>1 else 1.0}


def execute(ident,side,scenario,seconds=12,style=0,scale=2.35,rate=120,res='960x540',project=PROJECT,record=True,extra=(),fullscreen=False):
    folder=EVIDENCE/ident/side
    folder.mkdir(parents=True,exist_ok=True)
    for script in ['main','fighter','view','scenery','qa'] if project.resolve() == PROJECT else ['main','fighter','view','qa']:
        checked=subprocess.run([str(EXE),'--headless','--path',str(project),'--check-only','--script',f'res://src/{script}.gd','--','--mute'],
                               capture_output=True,timeout=20)
        if checked.returncode:
            raise RuntimeError((checked.stdout+checked.stderr).decode('utf-8',errors='replace'))
    legacy_project = project.resolve() == (ROOT/'game').resolve()
    if legacy_project and record:
        raise RuntimeError('La versión archivada solo se ejecuta con el controlador de audio silenciado.')
    command=[str(EXE),'--path',str(project),'--resolution',res,'--position','22,34','--log-file',str(folder/'godot.log')]
    command.append('--fullscreen' if fullscreen else '--windowed')
    if legacy_project:
        command+=['--audio-driver','Dummy']
    window_args = [] if fullscreen else [f'--qa-window={res}']
    command+=['--','--qa','--mute',*window_args,*extra,f'--out={folder}',f'--scenario={scenario}',f'--seconds={seconds}',
             f'--style={style}',f'--scale={scale}',f'--rate={rate}']
    started = time.time_ns()
    if record:
        command.append('--record')
        frames=folder/'frames'
        frames.mkdir(exist_ok=True)
        for stale in frames.glob('*.jpg'):
            stale.unlink()
        finished=subprocess.run(command,capture_output=True,timeout=max(30,seconds/scale*2+16))
        source=folder/'audio.wav'
        if not source.is_file() or source.stat().st_mtime_ns < started:
            raise RuntimeError((finished.stdout+finished.stderr).decode('utf-8',errors='replace')[-6000:])
        with wave.open(str(source),'rb') as w:
            rate_in=w.getframerate()
            channel_count=w.getnchannels()
            samples=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(np.float32).reshape(-1,channel_count)/32768
        peak=float(np.max(np.abs(samples))) if len(samples) else 0
        rms=float(np.sqrt(np.mean(samples**2))) if len(samples) else 0
        metrics={'device':'Godot · bus Mezcla antes del Master silenciado','rate':rate_in,'channels':channel_count,
                 'seconds':len(samples)/rate_in,'peak_dbfs':float(20*np.log10(max(peak,1e-8))),
                 'rms_dbfs':float(20*np.log10(max(rms,1e-8))),'clipped':int(np.sum(abs(samples)>.9999))}
        metrics |= spectrum(samples,rate_in,folder/'espectro.png','Godot · Mezcla')
        (folder/'sonido.json').write_text(json.dumps(metrics,indent=2),encoding='utf-8')
    else:
        finished=subprocess.run(command,capture_output=True,timeout=max(30,seconds/scale*2+16))
        metrics={}
    (folder/'salida.txt').write_bytes(finished.stdout+finished.stderr)
    outcome=folder/'resultado.json'
    if not outcome.exists() or outcome.stat().st_mtime_ns < started or finished.returncode not in (0,14):
        raise RuntimeError((finished.stdout+finished.stderr).decode('utf-8',errors='replace')[-7000:])
    data=json.loads(outcome.read_text(encoding='utf-8'))
    if record:
        make_clip(folder,data,metrics)
    print(ident,side,data['mode'],data['score'],data['wave'],data['stats'],
          f'{data["fps_mean"]:.3f}',data['problems'],metrics.get('rms_dbfs'),flush=True)
    return data,metrics


def make_clip(folder,data,metrics):
    frames=sorted((folder/'frames').glob('*.jpg'))
    if not frames:
        for i,img in enumerate(sorted(folder.glob('juego_*.png'))):
            with Image.open(img) as source:
                source.convert('RGB').save(folder/'frames'/f'{i:05d}.jpg',quality=83)
        frames=sorted((folder/'frames').glob('*.jpg'))
    if frames:
        fps=len(frames)/max(1.0,metrics['seconds'])
        subprocess.run([get_ffmpeg_exe(),'-hide_banner','-loglevel','error','-y','-framerate',f'{fps:.6f}',
                        '-i',str(folder/'frames'/'%05d.jpg'),'-i',str(folder/'audio.wav'),'-c:v','libx264',
                        '-threads','1','-preset','ultrafast','-crf','23','-vf','pad=ceil(iw/2)*2:ceil(ih/2)*2,format=yuv420p','-c:a','aac',
                        '-shortest',str(folder/'gameplay.mp4')],check=True,timeout=30)


def contact(ident,scenario,reference=None):
    root=EVIDENCE/ident
    page=Image.new('RGB',(900,597),'#181926')
    pen=ImageDraw.Draw(page)
    pen.text((8,4),ident+'   /   referencia   /   antes   /   después',fill='#f6b481')
    reference = reference or ROOT/'evidencias'/'referencia'/(REFERENCE.get(scenario,'playa')+'.jpg')
    with Image.open(reference) as frame:
        frame.thumbnail((900,226),Image.Resampling.LANCZOS)
        page.paste(frame,((900-frame.width)//2,21+(226-frame.height)//2))
    for row,side in enumerate(('antes','despues')):
        folder=root/side
        evidence=json.loads((folder/'resultado.json').read_text(encoding='utf-8'))
        candidates=evidence['captures']
        events=[key for key in ('reliquia','altitud','jefe_fase2','jefe_entrada','esquiva','tecnica','remate','proyectil','aviso','recuperacion')
                if key in candidates and (folder/(key+'.png')).is_file()]
        combat=sorted((key for key,val in candidates.items()
                       if val['mode']=='play' and (folder/(key+'.png')).exists()),
                      key=lambda key:(candidates[key]['score'],candidates[key]['enemies'],candidates[key]['second']),reverse=True)
        labels=list(dict.fromkeys([*events[:1],*combat,'00_menu']))[:3]
        for i,label in enumerate(labels):
            x,y=i*300,251+row*173
            with Image.open(folder/(label+'.png')) as pic:
                page.paste(pic.resize((294,159),Image.Resampling.NEAREST),(x,y))
            pen.text((x+4,y+160),side+' / '+label,fill='#d2c7bd')
    page.save(root/'comparacion.jpg',quality=90)


def checkpoint(ident, project=PROJECT):
    folder=EVIDENCE/ident
    folder.mkdir(parents=True,exist_ok=True)
    store=EVIDENCE/'objetos'
    store.mkdir(parents=True,exist_ok=True)
    index={}
    for item in project.rglob('*'):
        if not item.is_file() or '.godot' in item.parts:
            continue
        content=item.read_bytes()
        digest=hashlib.sha256(content).hexdigest()
        index[item.relative_to(project).as_posix()]=digest
        obj=store/digest
        if not obj.exists() or obj.stat().st_size != len(content):
            pending=obj.with_suffix(f'.{os.getpid()}.tmp')
            pending.write_bytes(content)
            pending.replace(obj)
    pending=folder/f'checkpoint.{os.getpid()}.tmp'
    pending.write_text(json.dumps(index,indent=2),encoding='utf-8')
    pending.replace(folder/'checkpoint.json')


def restore(ident,destination):
    folder=EVIDENCE/ident
    index=json.loads((folder/'checkpoint.json').read_text(encoding='utf-8'))
    for name,digest in index.items():
        location=destination/name
        location.parent.mkdir(parents=True,exist_ok=True)
        contents=(EVIDENCE/'objetos'/digest).read_bytes()
        if hashlib.sha256(contents).hexdigest()!=digest:
            raise ValueError(f'Checksum incorrecto para {name}')
        location.write_bytes(contents)


def update_progress():
    EVIDENCE.mkdir(parents=True,exist_ok=True)
    validations=sorted(EVIDENCE.glob('[0-9]*-*/revision.json'))
    observed=[json.loads(p.read_text(encoding='utf-8')) for p in validations]
    caption=(f'Se validaron {len(observed)} iteraciones de Sombra del Eclipse (mínimo pedido: 50).'+
             (' El ciclo concluyó.' if len(observed)>=50 else f' La próxima revisión es la {len(observed)+1:02d}.'))
    sections=['# Sombra del Eclipse','',caption,'',
              'Cada carpeta conserva un antes y un después, imágenes, video de gameplay, audio y telemetría. '
              'Desde la orden de silencio se captura el bus interno de Godot y se mantiene el Master en mudo. '
              'Los checkpoints son manifiestos SHA-256 de todas las fuentes y los recursos, restaurables con `dev/shinobi_lab.py restore`.','']
    for r in observed:
        path='evidencias/ninjas/'+r['id']
        sections += [f'## {r["id"]} · {r["title"]}','',r['issue'],r['fix'],r['review'],
                     f'Impactos {r["motion"][0]} → {r["motion"][1]}. '+
                     f'Niveles RMS de salida {r["audio"][0]:.1f} → {r["audio"][1]:.1f} dBFS.',
                     f'[Comparación]({path}/comparacion.jpg) · [Gameplay]({path}/despues/gameplay.mp4) · '
                     f'[Audio]({path}/despues/audio.wav) · [JSON]({path}/despues/resultado.json) · [Checkpoint]({path}/checkpoint.json)','']
    (ROOT/'PROGRESO_NINJAS.md').write_text('\n'.join(sections),encoding='utf-8')


def result(ident,title,scenario,issue,fix,review):
    folder=EVIDENCE/ident
    old,new=[json.loads((folder/side/'resultado.json').read_text(encoding='utf-8')) for side in ('antes','despues')]
    acoustics=[json.loads((folder/side/'sonido.json').read_text(encoding='utf-8')) for side in ('antes','despues')]
    if new['problems'] or 'SCRIPT ERROR' in (folder/'despues'/'godot.log').read_text(encoding='utf-8',errors='replace'):
        raise RuntimeError(f'{ident}: {new["problems"]}')
    if any(x['rms_dbfs']<-59 for x in acoustics):
        raise RuntimeError(f'{ident}: grabación silenciosa')
    if not (folder/'checkpoint.json').exists():
        checkpoint(ident)
    contact(ident,scenario)
    item=dict(id=ident,title=title,issue=issue,fix=fix,review=review,
              motion=[old['stats']['hits'],new['stats']['hits']],audio=[x['rms_dbfs'] for x in acoustics])
    (folder/'revision.json').write_text(json.dumps(item,indent=2,ensure_ascii=False),encoding='utf-8')
    update_progress()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    action=parser.add_subparsers(dest='command',required=True)
    p=action.add_parser('run')
    p.add_argument('ident');p.add_argument('side');p.add_argument('scenario')
    p.add_argument('--seconds',type=float,default=12);p.add_argument('--style',type=int,default=0)
    p.add_argument('--scale',type=float,default=2.35);p.add_argument('--rate',type=int,default=120)
    p.add_argument('--res',default='960x540');p.add_argument('--legacy',action='store_true')
    p.add_argument('--benchmark',action='store_true')
    p.add_argument('--nocapture',action='store_true')
    p.add_argument('--fullscreen',action='store_true')
    p.add_argument('--project',type=Path)
    p.add_argument('--hero-style',type=int,choices=(0,1))
    p=action.add_parser('restore');p.add_argument('ident');p.add_argument('destination',type=Path)
    p=action.add_parser('confirm')
    for x in ('ident','title','scenario','issue','fix','review'): p.add_argument(x)
    args=parser.parse_args()
    if args.command=='run':
        if args.legacy and args.project is not None:
            parser.error('--legacy y --project son alternativas')
        qa_args = ['--nocapture'] if args.nocapture else []
        if args.hero_style is not None:
            qa_args.append(f'--hero-style={args.hero_style}')
        data, _ = execute(args.ident,args.side,args.scenario,args.seconds,args.style,args.scale,args.rate,args.res,
                          ROOT/'game' if args.legacy else (args.project or PROJECT),not args.benchmark and not args.nocapture,
                          extra=qa_args,fullscreen=args.fullscreen)
        if data['problems']:
            raise SystemExit(14)
    elif args.command=='confirm':
        result(args.ident,args.title,args.scenario,args.issue,args.fix,args.review)
    else:
        restore(args.ident,args.destination)
