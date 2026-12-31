"""Serveur de l'essai iPhone : trois fichiers lents, avec reprise. Note chaque demande, et le nombre de connexions en même temps."""
import http.server, threading, time, urllib.parse, sys
TAILLE = {'a': 24_000_000, 'b': 6_000_000, 'c': 9_000_000, 'z': 60_000_000}
bloc = bytes((i * 31 + i // 7) & 255 for i in range(256 * 7 * 64)); en, pire, V = 0, 0, threading.Lock()
def octets(a, n): return bytes((i * 31 + i // 7) & 255 for i in range(a, a + n))
class S(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def dit(self, t): print(f'{time.time() - T0:6.1f} {t}', flush=True)
    def do_GET(self):
        global en, pire
        u = urllib.parse.urlparse(self.path)
        if u.path == '/dis':
            self.dit('APPLI ' + urllib.parse.parse_qs(u.query)['s'][0][:700]); self.send_response(200); self.send_header('Content-Length', '0'); self.end_headers(); return
        k = u.path[1:]; n = TAILLE[k]; r = self.headers.get('Range'); d = int(r.split('=')[1].split('-')[0]) if r else 0
        if k == 'z' and (self.headers.get('Accept') or self.headers.get('Accept-Language')):
            self.dit('REFUS z (session iOS)'); self.close_connection = True; self.connection.close(); return
        with V: en += 1; pire = max(pire, en)
        self.dit(f'DEMANDE {k} {r} en même temps={en}')
        self.send_response(206 if r else 200); self.send_header('Content-Type', 'video/x-matroska'); self.send_header('Content-Length', str(n - d)); self.send_header('Accept-Ranges', 'bytes'); self.send_header('ETag', f'"{k}"'); self.send_header('Last-Modified', 'Wed, 01 Jan 2025 00:00:00 GMT')
        if r: self.send_header('Content-Range', f'bytes {d}-{n - 1}/{n}')
        self.end_headers(); p = d
        try:
            while p < n: m = min(200_000, n - p); self.wfile.write(octets(p, m)); p += m; time.sleep(.15)
        except OSError: pass
        with V: en -= 1
        self.dit(f'FIN {k} à {p}/{n} (pire en même temps={pire})')
T0 = time.time(); http.server.ThreadingHTTPServer(('127.0.0.1', 8099), S).serve_forever()
