"""Regresión a paso fijo, separada de los benchmarks en pantalla."""
import argparse
import json
import subprocess
from shinobi_lab import EVIDENCE, EXE, PROJECT


CASES = {'combat': 14, 'jump': 12, 'coast-route': 7, 'relic': 8, 'hazard': 14,
         'projcover': 6, 'propbreakshot': 6, 'rangerprop': 7, 'boss1': 18,
         'regenterain': 28, 'life': 16, 'respawn': 14, 'campaign': 480}


def test(case, style, rate=120):
    folder = EVIDENCE / 'regresion' / (f'{case}-{style}' + ('-60' if rate == 60 else ''))
    folder.mkdir(parents=True, exist_ok=True)
    args = [str(EXE), '--headless', '--path', str(PROJECT), '--fixed-fps', str(rate),
            '--audio-driver', 'Dummy', '--', '--mute', '--qa', '--nocapture', '--scale=1',
            f'--rate={rate}', f'--out={folder}', f'--scenario={case}', f'--seconds={CASES[case]}',
            f'--hero-style={style}', '--style=7' if case == 'hazard' else '--style=0']
    outcome = folder / 'resultado.json'
    outcome.unlink(missing_ok=True)
    p = subprocess.run(args, capture_output=True, timeout=100)
    log = (p.stdout + p.stderr).decode('utf-8', errors='replace')
    (folder / 'salida.txt').write_text(log, encoding='utf-8')
    data = json.loads(outcome.read_text(encoding='utf-8')) if outcome.exists() else {}
    ok = p.returncode == 0 and data and data['physics_hz'] == rate and not data['problems'] and 'ERROR:' not in log
    if case == 'campaign':
        ok = ok and data['replay_ok'] and data['stage'] == 3
    print(case, style, 'OK' if ok else 'FALLO', data.get('mode'), data.get('score'),
          data.get('problems'), '' if ok else log[-420:], flush=True)
    return bool(ok)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('cases', nargs='*', default=list(CASES))
    parser.add_argument('--heavy', action='store_true')
    parser.add_argument('--rate', type=int, choices=[60,120], default=120)
    opts = parser.parse_args()
    results = [test(c, int(opts.heavy), opts.rate) for c in opts.cases]
    raise SystemExit(0 if all(results) else 1)
