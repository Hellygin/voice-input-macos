#!/usr/bin/env python3
"""
Whisper 常驻服务 - mlx-whisper（Apple GPU/Neural Engine 加速）
端口: 15793
"""
import os
import logging
import json
from http.server import HTTPServer, BaseHTTPRequestHandler

os.environ["TOKENIZERS_PARALLELISM"] = "false"

MLX_MODEL = "mlx-community/whisper-large-v3-turbo"

PROMPT = (
    "以下是普通话的句子，请使用简体中文，并添加正确的标点符号。"
    "常见专有名词：Claude Code、Hammerspoon、Ollama、Whisper、"
    "Python、GitHub、Homebrew、macOS、Openclaw。"
)

print(f"加载 mlx-whisper {MLX_MODEL}...", flush=True)
import mlx_whisper
print("模型就绪，服务启动在 127.0.0.1:15793", flush=True)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def do_GET(self):
        """健康检查: curl http://127.0.0.1:15793/health"""
        self._respond("ok")

    def do_POST(self):
        try:
            length = int(self.headers.get("Content-Length", 0))
            body = json.loads(self.rfile.read(length))
            audio_file = body.get("file", "")

            if not os.path.exists(audio_file) or os.path.getsize(audio_file) < 1000:
                self._respond("")
                return

            result = mlx_whisper.transcribe(
                audio_file,
                path_or_hf_repo=MLX_MODEL,
                language="zh",
                initial_prompt=PROMPT,
                verbose=False,
                fp16=True,
                temperature=0.0,
                condition_on_previous_text=False,
                compression_ratio_threshold=2.4,
                no_speech_threshold=0.6,
            )
            text = result.get("text", "").strip()
            self._respond(text)
        except Exception as e:
            logging.error(f"转录失败: {e}")
            self._respond("")

    def _respond(self, text):
        data = json.dumps({"text": text}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", len(data))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 15793), Handler).serve_forever()
