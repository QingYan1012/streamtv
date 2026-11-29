# 界面取证用的假直播源：把一段 MPEG-TS 按块无限循环投递，形状和真直播一样
# （不送 Content-Length，客户端读不完）。频道页那行「分辨率 · 编码 · 码率」
# 要靠预览探测才填得出来，所以取证需要一个能真解出画面的地址。
#
# 用法：DEMO_PORT=18765 DEMO_CLIP=<clip.ts 路径> python tool/ui_demo_server.py
import http.server
import os
import socketserver
import time

PORT = int(os.environ.get("DEMO_PORT", "18765"))
PATH = os.environ["DEMO_CLIP"]
CHUNK = 16384
PAUSE = 0.02


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if not self.path.startswith("/live"):
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "video/mp2t")
        self.end_headers()
        try:
            with open(PATH, "rb") as stream:
                while True:
                    chunk = stream.read(CHUNK)
                    if not chunk:
                        stream.seek(0)
                        chunk = stream.read(CHUNK)
                    self.wfile.write(chunk)
                    time.sleep(PAUSE)
        except Exception:
            pass

    def log_message(self, *args):
        pass


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


print("listening on %d" % PORT, flush=True)
Server(("127.0.0.1", PORT), Handler).serve_forever()
