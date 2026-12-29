"""Server lal tajribe 3al iPhone: akhbar wehmiyye, w /shot/<esem> bya3mol soura, w /log/<kalem>."""
import http.server, os, subprocess, sys, time, urllib.parse
sys.stdout.reconfigure(encoding='utf8', line_buffering=True)
UDID = sys.argv[1]; T0 = time.time()
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        p = urllib.parse.unquote(self.path.split('?')[0]); body = b'ok'
        if p == '/closures.json': body = open('srv/closures.json', 'rb').read()
        elif p.startswith('/shot/'):
            subprocess.run(['xcrun', 'simctl', 'io', UDID, 'screenshot', f'shots/{os.path.basename(p)}.png'], capture_output=True)
        elif p.startswith('/log/'): print(f'{time.time()-T0:4.0f}s {urllib.parse.unquote(p[5:])[:400]}')
        elif p == '/done': open('done', 'w').close()
        self.send_response(200); self.send_header('content-length', str(len(body))); self.end_headers(); self.wfile.write(body)
http.server.ThreadingHTTPServer(('127.0.0.1', 8000), H).serve_forever()
