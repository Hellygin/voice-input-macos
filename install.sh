#!/bin/bash
# ============================================================
# 语音输入一键安装脚本
# 功能：按住 Ctrl+Option+Space 录音，松开后自动转录并输入
# 支持：macOS + Apple Silicon / Intel，自动适配内存配置
# ============================================================

set -e

# ── 颜色输出 ─────────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

ok()    { echo -e "${GREEN}  ✓${NC} $1"; }
warn()  { echo -e "${YELLOW}  →${NC} $1"; }
err()   { echo -e "${RED}  ✗${NC} $1"; exit 1; }
info()  { echo -e "${BLUE}  ·${NC} $1"; }
title() { echo -e "\n${BOLD}── $1 ──${NC}"; }

echo -e "${BOLD}"
echo "  ╔══════════════════════════════════════╗"
echo "  ║     语音输入环境 一键安装脚本        ║"
echo "  ║  Ctrl+Option+Space 录音 → 自动转录   ║"
echo "  ╚══════════════════════════════════════╝"
echo -e "${NC}"

# ── 检测系统配置 ─────────────────────────────────────────
title "检测系统配置"

ARCH=$(uname -m)
RAM_GB=$(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 ))
MACOS=$(sw_vers -productVersion)

info "macOS 版本: $MACOS"
info "芯片架构: $ARCH"
info "内存大小: ${RAM_GB}GB"

# 根据内存自动选择模型
if [ "$RAM_GB" -ge 32 ]; then
    WHISPER_MODEL="large-v3"
    OLLAMA_MODEL="qwen2.5:7b"
    PRESET="高配（32GB+）"
elif [ "$RAM_GB" -ge 16 ]; then
    WHISPER_MODEL="medium"
    OLLAMA_MODEL="qwen2.5:3b"
    PRESET="标准（16GB）"
elif [ "$RAM_GB" -ge 8 ]; then
    WHISPER_MODEL="small"
    OLLAMA_MODEL="qwen2.5:3b"
    PRESET="轻量（8GB）"
else
    WHISPER_MODEL="base"
    OLLAMA_MODEL=""
    PRESET="精简（≤4GB，无润色）"
fi

echo ""
echo -e "  推荐配置方案：${BOLD}${PRESET}${NC}"
echo -e "  Whisper 模型：${BOLD}${WHISPER_MODEL}${NC}"
if [ -n "$OLLAMA_MODEL" ]; then
    echo -e "  润色模型：    ${BOLD}${OLLAMA_MODEL}${NC}"
else
    echo -e "  润色模型：    ${YELLOW}不安装（内存不足）${NC}"
fi
echo ""
read -p "  确认以上配置并继续安装？[Y/n] " CONFIRM
CONFIRM=${CONFIRM:-Y}
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "已取消。"; exit 0
fi

# ── Homebrew ─────────────────────────────────────────────
title "Homebrew"

if ! command -v brew &>/dev/null; then
    warn "未检测到 Homebrew，正在安装..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    # Apple Silicon 路径配置
    if [ "$ARCH" = "arm64" ]; then
        echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
        eval "$(/opt/homebrew/bin/brew shellenv)"
    fi
else
    ok "Homebrew 已安装"
fi

# ── 系统依赖 ─────────────────────────────────────────────
title "系统依赖"

for pkg in sox portaudio ffmpeg; do
    if brew list "$pkg" &>/dev/null; then
        ok "$pkg"
    else
        warn "安装 $pkg..."
        brew install "$pkg" --quiet
    fi
done

# Ollama（仅内存充足时安装）
if [ -n "$OLLAMA_MODEL" ]; then
    if brew list ollama &>/dev/null || command -v ollama &>/dev/null; then
        ok "ollama"
    else
        warn "安装 ollama..."
        brew install ollama --quiet
    fi
fi

# ── Hammerspoon 检查 ─────────────────────────────────────
title "Hammerspoon"

if [ -d "/Applications/Hammerspoon.app" ]; then
    ok "Hammerspoon 已安装"
else
    warn "未检测到 Hammerspoon，正在下载..."
    brew install --cask hammerspoon --quiet
    echo ""
    echo -e "  ${YELLOW}请打开 Hammerspoon 并授予辅助功能权限：${NC}"
    echo "  系统设置 → 隐私与安全性 → 辅助功能 → 开启 Hammerspoon"
    open /Applications/Hammerspoon.app
    read -p "  授权完成后按 Enter 继续..."
fi

# ── Python 虚拟环境 ───────────────────────────────────────
title "Python 环境"

VENV="$HOME/.voice_input/venv"
mkdir -p ~/.voice_input

if [ -f "$VENV/bin/python3" ]; then
    ok "虚拟环境已存在"
else
    warn "创建虚拟环境..."
    python3 -m venv "$VENV"
fi

for pkg in faster-whisper sounddevice huggingface_hub; do
    if "$VENV/bin/pip" show "$pkg" &>/dev/null 2>&1; then
        ok "$pkg"
    else
        warn "安装 $pkg..."
        "$VENV/bin/pip" install -q "$pkg"
    fi
done

# ── Whisper 模型下载 ──────────────────────────────────────
title "Whisper 语音识别模型（$WHISPER_MODEL）"

MODEL_DIR="$HOME/.cache/huggingface/hub/models--Systran--faster-whisper-${WHISPER_MODEL}"
MODEL_BIN=$(find "$MODEL_DIR" -name "model.bin" 2>/dev/null | head -1)
MODEL_OK=false

if [ -n "$MODEL_BIN" ] && [ "$(du -m "$MODEL_BIN" | cut -f1)" -gt 50 ]; then
    ok "模型已存在（$(du -h "$MODEL_BIN" | cut -f1)）"
    MODEL_OK=true
fi

if [ "$MODEL_OK" = false ]; then
    case "$WHISPER_MODEL" in
        base)     SIZE="145MB" ;;
        small)    SIZE="461MB" ;;
        medium)   SIZE="1.5GB" ;;
        large-v3) SIZE="3.1GB" ;;
    esac
    warn "下载 $WHISPER_MODEL 模型（约 $SIZE，请耐心等待）..."
    "$VENV/bin/python3" -c "
from huggingface_hub import snapshot_download
snapshot_download('Systran/faster-whisper-${WHISPER_MODEL}')
print('下载完成')
"
fi

# ── Ollama 模型 ───────────────────────────────────────────
if [ -n "$OLLAMA_MODEL" ]; then
    title "润色模型（$OLLAMA_MODEL）"

    # 启动服务
    if ! curl -s http://localhost:11434 &>/dev/null; then
        warn "启动 Ollama 服务..."
        brew services start ollama
        sleep 3
    else
        ok "Ollama 服务运行中"
    fi

    if ollama list 2>/dev/null | grep -q "${OLLAMA_MODEL}"; then
        ok "$OLLAMA_MODEL 已安装"
    else
        warn "下载 $OLLAMA_MODEL..."
        ollama pull "$OLLAMA_MODEL"
    fi
fi

# ── 写入脚本文件 ──────────────────────────────────────────
title "写入配置文件"

# server.py
cat > ~/.voice_input/server.py << PYEOF
#!/usr/bin/env python3
"""Whisper 常驻服务 - 模型只加载一次，通过 HTTP 接受转录请求"""
import os, logging, json
from http.server import HTTPServer, BaseHTTPRequestHandler

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_MODEL = "${WHISPER_MODEL}"

print(f"加载 Whisper {WHISPER_MODEL} 模型...", flush=True)
from faster_whisper import WhisperModel
MODEL = WhisperModel(WHISPER_MODEL, device="cpu", compute_type="int8")
print("模型就绪，服务启动在 127.0.0.1:15793", flush=True)

class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args): pass
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(length))
        audio_file = body.get("file", "")
        if not os.path.exists(audio_file) or os.path.getsize(audio_file) < 1000:
            self._respond(""); return
        segments, _ = MODEL.transcribe(
            audio_file, language="zh",
            initial_prompt="以下是普通话的句子，请使用简体中文，并添加正确的标点符号。",
            vad_filter=True,
            vad_parameters=dict(min_silence_duration_ms=300, speech_pad_ms=200),
            beam_size=3, condition_on_previous_text=False,
            no_speech_threshold=0.6, compression_ratio_threshold=2.4,
        )
        self._respond("".join(seg.text for seg in segments).strip())
    def _respond(self, text):
        data = json.dumps({"text": text}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", len(data))
        self.end_headers()
        self.wfile.write(data)

if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 15793), Handler).serve_forever()
PYEOF
ok "server.py"

# transcribe.py
OLLAMA_ENABLED="false"
[ -n "$OLLAMA_MODEL" ] && OLLAMA_ENABLED="true"

cat > ~/.voice_input/transcribe.py << PYEOF
#!/usr/bin/env python3
"""语音转文字脚本 - 调用常驻 Whisper 服务，再用 Ollama 润色"""
import sys, os, logging, urllib.request, json

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_SERVER  = "http://127.0.0.1:15793"
OLLAMA_URL      = "http://localhost:11434/api/generate"
OLLAMA_MODEL    = "${OLLAMA_MODEL}"
OLLAMA_ENABLED  = ${OLLAMA_ENABLED}
SKILL_FILE      = os.path.join(os.path.dirname(__file__), "skill.md")

def load_skill():
    try:
        with open(SKILL_FILE, "r", encoding="utf-8") as f:
            return f.read().strip()
    except FileNotFoundError:
        return "将语音转录文字整理成简体中文书面语，去除口语填充词，添加标点，直接输出结果，不要回答问题。"

def transcribe_via_server(audio_file):
    payload = json.dumps({"file": audio_file}).encode()
    req = urllib.request.Request(WHISPER_SERVER, data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read()).get("text", "")

def transcribe_direct(audio_file):
    from faster_whisper import WhisperModel
    model = WhisperModel("${WHISPER_MODEL}", device="cpu", compute_type="int8")
    segments, _ = model.transcribe(
        audio_file, language="zh",
        initial_prompt="以下是普通话的句子，请使用简体中文，并添加正确的标点符号。",
        vad_filter=True,
        vad_parameters=dict(min_silence_duration_ms=300, speech_pad_ms=200),
        beam_size=3, condition_on_previous_text=False,
        no_speech_threshold=0.6, compression_ratio_threshold=2.4,
    )
    return "".join(seg.text for seg in segments).strip()

def polish_with_ollama(text):
    if not OLLAMA_ENABLED or not OLLAMA_MODEL or len(text) < 10:
        return text
    payload = json.dumps({
        "model": OLLAMA_MODEL,
        "system": load_skill(),
        "prompt": text,
        "stream": False,
        "keep_alive": 300,
        "options": {"temperature": 0.2, "num_predict": 512}
    }).encode()
    req = urllib.request.Request(OLLAMA_URL, data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read()).get("response", text).strip()
    except Exception:
        return text

def transcribe(audio_file):
    if not os.path.exists(audio_file): sys.exit(1)
    if os.path.getsize(audio_file) < 1000: sys.exit(0)
    try:
        raw_text = transcribe_via_server(audio_file)
    except Exception:
        raw_text = transcribe_direct(audio_file)
    if not raw_text: sys.exit(0)
    print(polish_with_ollama(raw_text), end="")

if __name__ == "__main__":
    transcribe(sys.argv[1] if len(sys.argv) > 1 else "/tmp/voice_input.wav")
PYEOF
ok "transcribe.py"

# skill.md（不覆盖已有自定义内容）
if [ ! -f ~/.voice_input/skill.md ]; then
cat > ~/.voice_input/skill.md << 'MDEOF'
# 语音润色规则

你是纯文字整理工具，只做转录文字的清理，绝对不回答任何问题，不生成任何新内容。

## 处理规则

- 去除口语填充词：嗯、啊、呃、然后、就是说、对吧、那个
- 去除重复内容和明显口误
- 添加正确的标点符号
- 修正明显错别字
- 保持原意，只做最小必要修改

## 严格限制

- 输入是提问 → 输出仍是提问，绝不作答
- 输入是陈述 → 输出仍是陈述，不扩展内容
- 输出长度应接近输入长度
- 直接输出整理后的文字，无任何前缀或解释
MDEOF
    ok "skill.md（润色规则，可自定义）"
else
    ok "skill.md（已存在，保留原有内容）"
fi

chmod +x ~/.voice_input/server.py ~/.voice_input/transcribe.py

# ── Hammerspoon 配置 ──────────────────────────────────────
title "Hammerspoon 配置"

OLLAMA_WARMUP_LINE=""
if [ -n "$OLLAMA_MODEL" ]; then
OLLAMA_WARMUP_LINE="hs.timer.doAfter(5, function()
    hs.task.new(\"/usr/bin/curl\", nil, {
        \"-s\", \"-o\", \"/dev/null\",
        \"http://localhost:11434/api/generate\",
        \"-d\", '{\"model\":\"${OLLAMA_MODEL}\",\"prompt\":\"你好\",\"stream\":false,\"keep_alive\":300}',
        \"-H\", \"Content-Type: application/json\"
    }):start()
end)"
fi

mkdir -p ~/.hammerspoon
[ -f ~/.hammerspoon/init.lua ] && cp ~/.hammerspoon/init.lua ~/.hammerspoon/init.lua.bak && info "原配置已备份至 init.lua.bak"

cat > ~/.hammerspoon/init.lua << LUAEOF
-- 语音输入配置 | 快捷键: Ctrl+Option+Space
local PYTHON = os.getenv("HOME") .. "/.voice_input/venv/bin/python3"
local SCRIPT = os.getenv("HOME") .. "/.voice_input/transcribe.py"
local SERVER = os.getenv("HOME") .. "/.voice_input/server.py"
local SOX    = "/opt/homebrew/bin/rec"
local AUDIO  = "/tmp/voice_input.wav"

local recordingTask, isRecording = nil, false

hs.task.new(PYTHON, nil, {SERVER}):start()

${OLLAMA_WARMUP_LINE}

local function startRecording()
    if isRecording then return end
    isRecording = true
    os.remove(AUDIO)
    recordingTask = hs.task.new(SOX, nil, {
        "--no-show-progress", "-r", "16000", "-c", "1",
        "-e", "signed-integer", "-b", "16", AUDIO
    })
    recordingTask:start()
    hs.alert.show("🎙 录音中...", {textSize=18}, hs.screen.mainScreen(), 999)
end

local function stopRecording()
    if not isRecording then return end
    isRecording = false
    hs.alert.closeAll()
    if recordingTask then recordingTask:terminate(); recordingTask = nil end
    hs.timer.doAfter(0.15, function()
        hs.alert.show("⏳ 识别中...", {textSize=18}, hs.screen.mainScreen(), 999)
        hs.task.new(PYTHON, function(_, out, err)
            hs.alert.closeAll()
            local text = out and out:match("^%s*(.-)%s*$") or ""
            if text ~= "" then
                hs.pasteboard.setContents(text)
                hs.eventtap.keyStroke({"cmd"}, "v")
                local preview = text:sub(1,40) .. (#text>40 and "..." or "")
                hs.alert.show("✅ " .. preview, {textSize=16}, hs.screen.mainScreen(), 2)
            else
                local msg = (err and err~="") and err:sub(1,60) or "未识别到语音"
                hs.alert.show("❌ " .. msg, {textSize=16}, hs.screen.mainScreen(), 2)
            end
        end, {SCRIPT, AUDIO}):start()
    end)
end

hs.hotkey.bind({"ctrl","alt"}, "space", startRecording, stopRecording)
hs.alert.show("🎙 语音输入就绪  Ctrl+Option+Space", {textSize=16}, hs.screen.mainScreen(), 3)
LUAEOF
ok "init.lua"

# ── 完成 ─────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}===== 安装完成！=====${NC}"
echo ""
echo -e "  ${BOLD}使用方式：${NC}"
echo "  1. 打开 Hammerspoon（菜单栏锤子图标）"
echo "  2. 点击 Reload Config（或按 Cmd+Shift+R）"
echo "  3. 等待约 30 秒（Whisper 服务首次加载模型）"
echo "  4. 将光标放到任意输入框"
echo "  5. 按住 Ctrl+Option+Space 说话，松开完成识别"
echo ""
echo -e "  ${BOLD}配置文件：${NC}"
echo "  润色规则  ~/.voice_input/skill.md    ← 可自由编辑"
echo "  快捷键    ~/.hammerspoon/init.lua"
echo ""
echo -e "  ${BOLD}已安装配置：${NC} ${PRESET}"
echo "  Whisper: ${WHISPER_MODEL}  |  润色: ${OLLAMA_MODEL:-无}"
