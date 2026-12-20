"""Benchmark repetible, sin codificar vídeo ni mezclar capturas con los tiempos."""
import argparse
import contextlib
import io
import json
import statistics
from shinobi_lab import EVIDENCE, execute


def run(label, scenario, rate, seconds, shots=False, fullscreen=True):
    folder = EVIDENCE / 'fluidez' / label
    with contextlib.redirect_stdout(io.StringIO()):
        result, _ = execute('fluidez', label, scenario, seconds=seconds, scale=1, rate=rate,
                            res='1920x1080', fullscreen=fullscreen, record=False,
                            extra=[] if shots else ['--nocapture'])
    log = (folder / 'salida.txt').read_text(errors='replace')
    if result['problems'] or 'ERROR:' in log or result['window_size'] != '(1920, 1080)':
        raise RuntimeError((label, result['problems'], result['window_size'], log[-500:]))
    print(label, *(round(result[k], 2) for k in FIELDS), flush=True)
    return result


FIELDS = ['fps_mean', 'fps_1pct_low', 'combat_low', 'frame_median_ms', 'frame_p95_ms', 'frame_p99_ms', 'frame_max_ms',
          'frames_over_16_67_ms', 'draw_calls_mean', 'video_bytes_peak', 'godot_static_memory_peak_bytes']
if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('label')
    p.add_argument('--runs', type=int, default=3)
    p.add_argument('--seconds', type=float, default=15)
    p.add_argument('--scenario', default='crowd')
    p.add_argument('--rates', type=int, nargs='+', default=[120, 0])
    p.add_argument('--shots', action='store_true')
    p.add_argument('--windowed', action='store_true', help='Ventana de 1920x1080 sin VSync')
    args = p.parse_args()
    print(*FIELDS)
    if args.shots:
        run(args.label, args.scenario, 120, args.seconds, True, not args.windowed)
    else:
        for rate in args.rates:
            prefix = f'{args.label}-{args.scenario}-{rate}'
            rows = [run(f'{prefix}-{i+1}', args.scenario, rate, args.seconds, fullscreen=not args.windowed) for i in range(args.runs)]
            medians = {k: statistics.median(r[k] for r in rows) for k in FIELDS}
            (EVIDENCE / 'fluidez' / (prefix + '.json')).write_text(
                json.dumps(dict(medians=medians, runs=rows), indent=2), encoding='utf-8')
