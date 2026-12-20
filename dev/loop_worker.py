import json, os, time, random, subprocess, sys, shutil, datetime
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

ROOT = Path(__file__).resolve().parents[1]
NINJA = ROOT / 'ninja'
ASSETS = NINJA / 'assets'
SCENERY = ASSETS / 'scenery'
AUDIO = ASSETS / 'audio'
EVID = ROOT / 'evidencias' / 'ninjas' / 'loop'
EVID.mkdir(parents=True, exist_ok=True)
BASE = EVID / 'baselines'
BASE.mkdir(parents=True, exist_ok=True)
STATE = ROOT / 'dev' / 'loop_state.json'
GODOT = Path(r"C:\Users\castr\AppData\Local\Temp\tortugas-godot\Godot_v4.7.2-stable_win64_console.exe")
AREAS = ['graphics','graphics','graphics','graphics','audio','audio','audio','content','content','combat']

def load_state():
    if STATE.exists():
        return json.loads(STATE.read_text(encoding='utf-8'))
    return {"iterations_total":0,"dev_done":0,"qa_done":0,"history":[],"started_at":datetime.datetime.now().isoformat(timespec='seconds'),"last":""}

def save_state(s):
    STATE.write_text(json.dumps(s, ensure_ascii=False, indent=2), encoding='utf-8')

def run(cmd, timeout=240):
    p=subprocess.run(cmd,capture_output=True,text=True,timeout=timeout,cwd=str(ROOT))
    return p.returncode, (p.stdout+p.stderr)[-2000:]

def capture(label, scenario='combat', seconds=6):
    out = EVID / label
    out.mkdir(parents=True, exist_ok=True)
    cmd=[str(GODOT),'--headless','--path',str(NINJA),'--','--qa','--mute','--nocapture','--rate=0',f'--out={out}',f'--scenario={scenario}',f'--seconds={seconds}','--hero-style=0','--style=0']
    code, tail = run(cmd, timeout=240)
    r = out/'resultado.json'
    data = json.loads(r.read_text(encoding='utf-8')) if r.exists() else {}
    return code, data, tail

def ensure_baseline(path: Path):
    b = BASE / path.name
    if not b.exists():
        shutil.copy2(path, b)
    return b

def restore_baseline(path: Path):
    b = BASE / path.name
    if b.exists():
        shutil.copy2(b, path)

def graphics_iteration(i):
    targets = [
        SCENERY/'coast_panorama.webp', SCENERY/'forest_panorama.webp', SCENERY/'storm_panorama.webp', SCENERY/'sanctuary_panorama.webp',
        SCENERY/'coast_floor.webp', SCENERY/'forest_floor.webp', SCENERY/'storm_floor.webp', SCENERY/'sanctuary_floor.webp',
        ASSETS/'sky_0.png', ASSETS/'sky_1.png', ASSETS/'sky_2.png', ASSETS/'sky_3.png',
        ASSETS/'vignette.png', ASSETS/'fog.png'
    ]
    t = targets[i % len(targets)]
    if not t.exists():
        return f"skip missing {t.name}", None
    baseline = ensure_baseline(t)
    im = Image.open(baseline).convert('RGBA')
    w,h=im.size
    # Apply a bounded, single-step enhancement from baseline (no cumulative degradation)
    contrast = 1.02 + (i % 4) * 0.01
    color = 1.01 + (i % 3) * 0.01
    sharp = 1.02 + (i % 2) * 0.02
    enh = ImageEnhance.Contrast(im).enhance(contrast)
    enh = ImageEnhance.Color(enh).enhance(color)
    enh = ImageEnhance.Sharpness(enh).enhance(sharp)
    overlay = Image.new('RGBA',(w,h),(0,0,0,0))
    d = ImageDraw.Draw(overlay)
    if 'floor' in t.name or 'panorama' in t.name:
        for y in range(0,h,max(2,h//120)):
            a = int(10 * (y/h))
            d.line([(0,y),(w,y)], fill=(10,8,20,a))
    if 'sky' in t.name:
        for k in range(24):
            x=(k*97 + i*13) % max(1,w); y=(k*53 + i*7) % max(1,h//2)
            d.ellipse([x-1,y-1,x+2,y+2], fill=(255,245,220,30+(k%20)))
    enh = Image.alpha_composite(enh.convert('RGBA'), overlay)
    enh.save(t)
    return f"graphics from-baseline {t.name} c={contrast:.2f} s={color:.2f} sh={sharp:.2f}", t

def audio_iteration(i):
    script = ROOT/'dev/generar_audio.py'
    if script.exists():
        # regenerate from source script (deterministic source of truth), not cumulative edits
        code, tail = run([sys.executable,'-B',str(script)], timeout=300)
        return f"audio regenerated code={code}", None
    return "audio script missing", None

def content_iteration(i):
    # small safe content tweak with backup/validation
    p = NINJA/'src'/'main.gd'
    ensure_baseline(p)
    s = p.read_text(encoding='utf-8')
    replacements = [
        ('["runner","guard","ranger"],["duelist","ranger","runner"]','["runner","duelist","ranger"],["duelist","ranger","runner"]'),
        ('["duelist","ranger","heavy","runner"]','["duelist","ranger","heavy","runner","guard"]'),
        ('["heavy","duelist","ranger","runner"]','["heavy","ranger","duelist","runner"]'),
    ]
    a,b = replacements[i % len(replacements)]
    if a in s and b not in s:
        backup = EVID/'backups'; backup.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, backup/f"main_{i:03d}.gd")
        p.write_text(s.replace(a,b,1), encoding='utf-8')
        return f"content wave tweaked {i%len(replacements)}", p
    return "content no-op", None

def combat_iteration(i):
    p = NINJA/'src'/'tuning.gd'
    ensure_baseline(p)
    s = p.read_text(encoding='utf-8')
    tweaks = [
        ("const HIT_PAUSE = 0.045", "const HIT_PAUSE = 0.046"),
        ("const CAMERA_SMOOTH = 7.0", "const CAMERA_SMOOTH = 7.2"),
        ("const DODGE_COOLDOWN = 0.51", "const DODGE_COOLDOWN = 0.50"),
        ("const ENEMY_SPEED = 47.0", "const ENEMY_SPEED = 48.0"),
    ]
    a,b = tweaks[i % len(tweaks)]
    if a in s:
        backup = EVID/'backups'; backup.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, backup/f"tuning_{i:03d}.gd")
        p.write_text(s.replace(a,b,1), encoding='utf-8')
        return f"combat tuning {a}->{b}", p
    return "combat no-op", None

def qa_iteration(i):
    scenario = ['combat','jump','boss1','hazard','relic'][i % 5]
    code, data, tail = capture(f"qa_{i:03d}_{scenario}", scenario=scenario, seconds=8)
    ok = code == 0 and not data.get('problems')
    return ok, f"qa {scenario} code={code} problems={data.get('problems',[])}", data

def main():
    s = load_state()
    i = s['iterations_total'] + 1
    area = AREAS[(i-1) % len(AREAS)]
    dev_msg = ''
    qa_msg = ''
    ok = True
    touched = None
    try:
        if area == 'graphics': dev_msg, touched = graphics_iteration(i)
        elif area == 'audio': dev_msg, touched = audio_iteration(i)
        elif area == 'content': dev_msg, touched = content_iteration(i)
        else: dev_msg, touched = combat_iteration(i)
        s['dev_done'] += 1
        qa_ok, qa_msg, data = qa_iteration(i)
        ok = ok and qa_ok
        s['qa_done'] += 1
        # validate performance/compile periodically
        if i % 5 == 0:
            code, tail = run([str(GODOT),'--headless','--path',str(NINJA),'--quit-after','1'], timeout=180)
            ok = ok and code == 0
            qa_msg += f" | compile={code}"
        # revert touched file on failure to avoid degradation
        if not ok and touched and touched.exists():
            restore_baseline(touched)
            qa_msg += " | reverted"
    except Exception as e:
        ok = False
        qa_msg += f" | error={e}"
        if touched and touched.exists():
            restore_baseline(touched)
            qa_msg += " | reverted"
    s['iterations_total'] = i
    s['last'] = datetime.datetime.now().isoformat(timespec='seconds')
    s['history'].append({"i":i,"area":area,"ok":ok,"dev":dev_msg,"qa":qa_msg,"ts":s['last']})
    s['history'] = s['history'][-400:]
    save_state(s)
    print(json.dumps({"i":i,"area":area,"ok":ok,"dev":dev_msg,"qa":qa_msg}, ensure_ascii=False))

if __name__ == '__main__':
    main()
