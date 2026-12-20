import json, http.server, socketserver, os, time
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT/'dev'/'loop_state.json'
PORT = 8765

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/state.json':
            data = STATE.read_text(encoding='utf-8') if STATE.exists() else '{}'
            b=data.encode('utf-8')
            self.send_response(200); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b); return
        s = json.loads(STATE.read_text(encoding='utf-8')) if STATE.exists() else {}
        hist = s.get('history',[])[-30:]
        rows=''.join(f"<tr><td>{h['i']}</td><td>{h.get('ts','')}</td><td>{h.get('area')}</td><td>{'OK' if h.get('ok') else 'FAIL'}</td><td>{(h.get('dev') or '')[:80]}</td><td>{(h.get('qa') or '')[:80]}</td></tr>" for h in reversed(hist))
        html=f"""<html><head><meta charset='utf-8'><meta http-equiv='refresh' content='5'><title>Sombra Loop</title>
        <style>body{{font-family:Arial;background:#111;color:#eee;padding:20px}} table{{border-collapse:collapse;width:100%}} td,th{{border:1px solid #444;padding:6px;font-size:13px}} .ok{{color:#7fd}} .bad{{color:#f88}}</style></head>
        <body><h2>Sombra del Eclipse - Loop Dashboard</h2>
        <p>Iteraciones: <b>{s.get('iterations_total',0)}</b> | Dev: {s.get('dev_done',0)} | QA: {s.get('qa_done',0)} | Última: {s.get('last','')}</p>
        <p>Inicio: {s.get('started_at','')} | Estado: {'<span class=ok>ACTIVO</span>' if (ROOT/'dev'/'loop.lock').exists() else '<span class=bad>DETENIDO</span>'}</p>
        <table><tr><th>#</th><th>Hora</th><th>Área</th><th>OK</th><th>Dev</th><th>QA</th></tr>{rows}</table></body></html>"""
        b=html.encode('utf-8')
        self.send_response(200); self.send_header('Content-Type','text/html; charset=utf-8'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass

if __name__=='__main__':
    os.chdir(ROOT)
    with socketserver.TCPServer(('127.0.0.1', PORT), H) as httpd:
        print('dashboard http://127.0.0.1:%d' % PORT)
        httpd.serve_forever()
