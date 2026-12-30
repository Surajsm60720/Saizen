"""Loopback-only origin for real URLSession downloads. Never serves arbitrary files."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys
import time

video = Path(sys.argv[1]).read_bytes()
playlist = b'#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=800000\nmedia.m3u8\n'


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        name = self.path.strip('/')
        status, mime, data = 200, 'video/mp4', video
        if name == 'redirect':
            self.send_response(302)
            self.send_header('Location', '/signed')
            self.end_headers()
            return
        if name == 'signed':
            mime, data = 'application/vnd.apple.mpegurl', playlist
        elif name == 'binary':
            mime = 'application/octet-stream'
        elif name == 'disguised':
            data = playlist
        elif name == 'empty':
            data = b''
        elif name == 'html':
            mime, data = 'text/html', b'<html>Login required</html>'
        elif name == 'missing':
            status, data = 404, b'Not found'
        elif name == 'expired':
            status, data = 403, b'Expired'
        elif name == 'truncated':
            data = video[:512]
        elif name == 'tail':
            data = video[:-4096]
        elif name == 'header' and self.headers.get('Referer') != 'https://example.org/':
            status, data = 403, b'No referer'
        elif name == 'retry' and self.headers.get('X-Attempt') == '1':
            status, data = 503, b'Unavailable'
        elif name == 'slow':
            time.sleep(0.4)
        self.send_response(status)
        self.send_header('Content-Type', mime)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        try:
            if name == 'pause':
                self.wfile.write(data[:len(data) // 2])
                self.wfile.flush()
                time.sleep(1.5)
                data = data[len(data) // 2:]
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass


with ThreadingHTTPServer(('127.0.0.1', 0), Handler) as server:
    Path(sys.argv[2]).write_text(str(server.server_port))
    server.serve_forever()
