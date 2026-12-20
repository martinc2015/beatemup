import json, subprocess, sys, time, datetime
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
GODOT = Path(r"C:\Users\castr\AppData\Local\Temp\tortugas-godot\Godot_v4.7.2-stable_win64_console.exe")
PROJECT = ROOT / "ninja"
LOG = ROOT / "evidencias" / "ninjas" / "ciclo.jsonl"
LOG.parent.mkdir(parents=True, exist_ok=True)

def run(cmd, timeout=300):
    t=time.time()
    p=subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=str(ROOT))
    return {"code":p.returncode, "sec":round(time.time()-t,2), "tail":(p.stdout+p.stderr)[-1200:]}

def godot_script(script, extra=None):
    cmd=[str(GODOT),"--headless","--path",str(PROJECT),"--script",script,"--","--mute","--no-save"]
    if extra: cmd += extra
    return run(cmd, timeout=300)

def log(it, kind, name, ok, detail):
    row={"ts":datetime.datetime.now().isoformat(timespec='seconds'),"iter":it,"kind":kind,"name":name,"ok":ok,"detail":detail}
    with LOG.open("a", encoding="utf-8") as f: f.write(json.dumps(row, ensure_ascii=False)+"\n")
    print(("OK" if ok else "FAIL"), it, kind, name, detail[:160])

def main():
    start=int(sys.argv[1]) if len(sys.argv)>1 else 1
    end=int(sys.argv[2]) if len(sys.argv)>2 else start
    it=start
    while it<=end:
        kind = "dev" if it % 2 == 1 else "qa"
        if kind=="dev":
            # dev iteration: run a focused check and record
            r=run([sys.executable,"-B","dev/regresion.py","combat","jump","boss1"], timeout=300)
            ok = r["code"]==0 and "FALLO" not in r["tail"]
            log(it,kind,"regresion-core",ok,f"code={r['code']} sec={r['sec']}")
        else:
            r=run([sys.executable,"-B","dev/regresion.py","hazard","relic","respawn","life"], timeout=300)
            ok = r["code"]==0 and "FALLO" not in r["tail"]
            log(it,kind,"regresion-qa",ok,f"code={r['code']} sec={r['sec']}")
        it+=1
    print("DONE", start, end)

if __name__=='__main__':
    main()
