#!/bin/bash
# ============================================================
# 语音输入一键安装脚本
# 功能：按住 Ctrl+Option+Space 录音，松开后自动转录并输入
# 支持：macOS + Apple Silicon（mlx-whisper）/ Intel（faster-whisper）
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

# 根据芯片和内存选择模型
if [ "$ARCH" = "arm64" ]; then
    USE_MLX=true
    if [ "$RAM_GB" -ge 32 ]; then
        MLX_MODEL="mlx-community/whisper-large-v3-mlx"
        OLLAMA_MODEL="qwen2.5:7b"
        PRESET="高配（32GB+ Apple Silicon）"
    elif [ "$RAM_GB" -ge 16 ]; then
        MLX_MODEL="mlx-community/whisper-large-v3-turbo"
        OLLAMA_MODEL="qwen2.5:3b"
        PRESET="标准（16GB Apple Silicon）"
    elif [ "$RAM_GB" -ge 8 ]; then
        MLX_MODEL="mlx-community/whisper-medium-mlx"
        OLLAMA_MODEL="qwen2.5:1.5b"
        PRESET="轻量（8GB Apple Silicon）"
    else
        MLX_MODEL="mlx-community/whisper-small-mlx"
        OLLAMA_MODEL=""
        PRESET="精简（≤4GB Apple Silicon）"
    fi
else
    USE_MLX=false
    if [ "$RAM_GB" -ge 16 ]; then
        WHISPER_MODEL="medium"
        OLLAMA_MODEL="qwen2.5:3b"
        PRESET="标准（16GB+ Intel）"
    elif [ "$RAM_GB" -ge 8 ]; then
        WHISPER_MODEL="small"
        OLLAMA_MODEL="qwen2.5:1.5b"
        PRESET="轻量（8GB Intel）"
    else
        WHISPER_MODEL="base"
        OLLAMA_MODEL=""
        PRESET="精简（≤4GB Intel）"
    fi
fi

echo ""
echo -e "  推荐配置方案：${BOLD}${PRESET}${NC}"
if [ "$USE_MLX" = true ]; then
    echo -e "  Whisper 模型：${BOLD}$(basename $MLX_MODEL)${NC}（mlx-whisper，GPU 加速）"
else
    echo -e "  Whisper 模型：${BOLD}${WHISPER_MODEL}${NC}（faster-whisper）"
fi
if [ -n "$OLLAMA_MODEL" ]; then
    echo -e "  文字润色：    ${BOLD}Ollama ${OLLAMA_MODEL}${NC}（本地 LLM）"
else
    echo -e "  文字润色：    ${BOLD}规则清理（内存不足，跳过 LLM）${NC}"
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
    if [ "$ARCH" = "arm64" ]; then
        echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
        eval "$(/opt/homebrew/bin/brew shellenv)"
    fi
else
    ok "Homebrew 已安装"
fi

# ── 系统依赖 ─────────────────────────────────────────────
title "系统依赖"

for pkg in sox portaudio; do
    if brew list "$pkg" &>/dev/null; then
        ok "$pkg"
    else
        warn "安装 $pkg..."
        brew install "$pkg" --quiet
    fi
done

# ── Ollama ───────────────────────────────────────────────
if [ -n "$OLLAMA_MODEL" ]; then
    title "Ollama（本地 LLM）"

    if command -v ollama &>/dev/null; then
        ok "Ollama 已安装"
    else
        warn "安装 Ollama..."
        brew install ollama --quiet
        ok "Ollama 安装完成"
    fi

    # 确保 Ollama 服务运行
    if ! curl -s http://localhost:11434/api/tags &>/dev/null; then
        warn "启动 Ollama 服务..."
        brew services start ollama
        sleep 3
    fi

    # 下载模型
    if ollama list 2>/dev/null | grep -q "${OLLAMA_MODEL%%:*}"; then
        ok "模型 $OLLAMA_MODEL 已存在"
    else
        warn "下载 $OLLAMA_MODEL（首次需数分钟）..."
        ollama pull "$OLLAMA_MODEL"
        ok "模型下载完成"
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

if [ "$USE_MLX" = true ]; then
    for pkg in mlx-whisper sounddevice; do
        if "$VENV/bin/pip" show "$pkg" &>/dev/null 2>&1; then
            ok "$pkg"
        else
            warn "安装 $pkg..."
            "$VENV/bin/pip" install -q "$pkg"
        fi
    done
else
    for pkg in faster-whisper sounddevice huggingface_hub; do
        if "$VENV/bin/pip" show "$pkg" &>/dev/null 2>&1; then
            ok "$pkg"
        else
            warn "安装 $pkg..."
            "$VENV/bin/pip" install -q "$pkg"
        fi
    done

    # Intel：下载 faster-whisper 模型
    title "Whisper 语音识别模型（$WHISPER_MODEL）"
    MODEL_DIR="$HOME/.cache/huggingface/hub/models--Systran--faster-whisper-${WHISPER_MODEL}"
    MODEL_BIN=$(find "$MODEL_DIR" -name "model.bin" 2>/dev/null | head -1)
    if [ -n "$MODEL_BIN" ] && [ "$(du -m "$MODEL_BIN" | cut -f1)" -gt 50 ]; then
        ok "模型已存在（$(du -h "$MODEL_BIN" | cut -f1)）"
    else
        warn "下载 $WHISPER_MODEL 模型..."
        "$VENV/bin/python3" -c "
from huggingface_hub import snapshot_download
snapshot_download('Systran/faster-whisper-${WHISPER_MODEL}')
print('下载完成')
"
    fi
fi

# ── 写入脚本文件 ──────────────────────────────────────────
title "写入配置文件"

# Apple Silicon: server.py（mlx-whisper）
if [ "$USE_MLX" = true ]; then
cat > ~/.voice_input/server.py << PYEOF
#!/usr/bin/env python3
"""Whisper 常驻服务 - mlx-whisper（Apple GPU/Neural Engine 加速）"""
import os, logging, json
from http.server import HTTPServer, BaseHTTPRequestHandler

os.environ["TOKENIZERS_PARALLELISM"] = "false"

MLX_MODEL = "${MLX_MODEL}"

PROMPT = (
    "以下是普通话的句子，请使用简体中文，并添加正确的标点符号。"
    "常见专有名词：Claude Code、Hammerspoon、Ollama、Whisper、"
    "Python、GitHub、Homebrew、macOS、Openclaw。"
)

print(f"加载 mlx-whisper {MLX_MODEL}...", flush=True)
import mlx_whisper
print("模型就绪，服务启动在 127.0.0.1:15793", flush=True)

class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args): pass
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(length))
        audio_file = body.get("file", "")
        if not os.path.exists(audio_file) or os.path.getsize(audio_file) < 1000:
            self._respond(""); return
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
        self._respond(result.get("text", "").strip())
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

# Intel: server.py（faster-whisper）
else
cat > ~/.voice_input/server.py << PYEOF
#!/usr/bin/env python3
"""Whisper 常驻服务 - faster-whisper（Intel / CPU）"""
import os, logging, json
from http.server import HTTPServer, BaseHTTPRequestHandler

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_MODEL = "${WHISPER_MODEL}"

PROMPT = (
    "以下是普通话的句子，请使用简体中文，并添加正确的标点符号。"
    "常见专有名词：Claude Code、Hammerspoon、Ollama、Whisper、"
    "Python、GitHub、Homebrew、macOS、Openclaw。"
)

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
            audio_file, language="zh", initial_prompt=PROMPT,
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
fi
ok "server.py"

# transcribe.py（有 Ollama 和无 Ollama 两个版本）
if [ -n "$OLLAMA_MODEL" ]; then
cat > ~/.voice_input/transcribe.py << PYEOF
#!/usr/bin/env python3
"""
语音转文字脚本 - 调用常驻 Whisper 服务，规则清理 + 大模型润色
用法: python3 transcribe.py <音频文件>
"""
import sys, os, re, logging, urllib.request, json

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_SERVER = "http://127.0.0.1:15793"
OLLAMA_URL     = "http://localhost:11434/api/generate"
OLLAMA_MODEL   = "${OLLAMA_MODEL}"
SKILL_FILE     = os.path.join(os.path.dirname(__file__), "skill.md")

SYSTEM_PROMPT = """你是语音识别后处理工具，处理 Whisper 转录的中文语音文字。

任务：
1. 根据上下文自动判断所属领域（软件开发、影视制作、自媒体、法律、金融、医疗等）
2. 纠正该领域常见的同音错别字和误识别术语（如"继续"误为"技术"、"模型"误为"木瓶"）
3. 去除残余口语填充词（这个、那个、然后、就是、嗯、啊等）
4. 保持原意，最小化改动

严格限制：
- 输入是问句 → 输出仍是问句，绝不作答
- 输入是陈述 → 输出仍是陈述，不扩展内容
- 说话者本来说出的词不得替换成其他表达，只纠正 Whisper 的识别错误
- 中英夹杂时，保留说话者原本使用的英文词汇，不得翻译
- 直接输出处理后的文字，无任何前缀或解释"""


def load_filler_words():
    try:
        with open(SKILL_FILE, "r", encoding="utf-8") as f:
            content = f.read()
        for line in content.splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                return [w.strip() for w in line.split(",") if w.strip()]
    except FileNotFoundError:
        pass
    return ["嗯", "啊", "呃", "哦", "这个", "那个", "然后", "就是", "就是说", "然后呢", "对吧"]


def rule_clean(text):
    fillers = load_filler_words()
    for word in fillers:
        text = re.sub(rf'(^|(?<=[，,。！？、]))\s*{re.escape(word)}\s*', r'\1', text)
        text = re.sub(rf'(?<=[\u4e00-\u9fff]){re.escape(word)}(?=[\u4e00-\u9fff])', '', text)
    text = re.sub(r'([\u4e00-\u9fff]{1,4})\1+', r'\1', text)
    text = re.sub(r'\s+', ' ', text).strip()
    return text


def _zh_chars(text):
    return [c for c in text if '\u4e00' <= c <= '\u9fff']


def _char_overlap_ratio(src, tgt):
    src_chars = _zh_chars(src)
    if not src_chars:
        return 1.0
    tgt_set = set(_zh_chars(tgt))
    return sum(1 for c in src_chars if c in tgt_set) / len(src_chars)


def _is_valid_polish(original, polished):
    """
    过滤两类 LLM 失控情况：
    1. 内容偏离原文太远（字符重合率 < 40%）
    2. 原文是问句但 LLM 输出了答案（重合率 < 50% 且输出不以问号结尾）
    """
    if not polished:
        return False
    if len(polished) > len(original) * 1.3:
        return False
    overlap = _char_overlap_ratio(original, polished)
    if overlap < 0.4:
        return False
    q_markers = ('？', '?', '吗', '呢', '吧')
    if any(original.rstrip().endswith(m) for m in q_markers):
        if not any(polished.rstrip().endswith(m) for m in q_markers):
            if overlap < 0.5:
                return False
    return True


def llm_polish(text):
    if len(text) < 5:
        return text
    payload = json.dumps({
        "model": OLLAMA_MODEL,
        "system": SYSTEM_PROMPT,
        "prompt": text,
        "stream": False,
        "keep_alive": 300,
        "options": {"temperature": 0.1, "num_predict": 400}
    }).encode()
    req = urllib.request.Request(
        OLLAMA_URL, data=payload,
        headers={"Content-Type": "application/json"}, method="POST"
    )
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            result = json.loads(resp.read()).get("response", "").strip()
        if _is_valid_polish(text, result):
            return result
    except Exception:
        pass
    return text


def transcribe_via_server(audio_file):
    payload = json.dumps({"file": audio_file}).encode()
    req = urllib.request.Request(
        WHISPER_SERVER, data=payload,
        headers={"Content-Type": "application/json"}, method="POST"
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read()).get("text", "")


def transcribe_direct(audio_file):
    from faster_whisper import WhisperModel
    model = WhisperModel("medium", device="cpu", compute_type="int8")
    segments, _ = model.transcribe(
        audio_file, language="zh",
        initial_prompt="以下是普通话的句子，请使用简体中文，并添加正确的标点符号。",
        vad_filter=True,
        vad_parameters=dict(min_silence_duration_ms=300, speech_pad_ms=200),
        beam_size=3, condition_on_previous_text=False,
        no_speech_threshold=0.6, compression_ratio_threshold=2.4,
    )
    return "".join(seg.text for seg in segments).strip()


def transcribe(audio_file):
    if not os.path.exists(audio_file):
        sys.exit(1)
    if os.path.getsize(audio_file) < 1000:
        sys.exit(0)
    try:
        raw_text = transcribe_via_server(audio_file)
    except Exception:
        raw_text = transcribe_direct(audio_file)
    if not raw_text:
        sys.exit(0)
    cleaned = rule_clean(raw_text)
    print(llm_polish(cleaned), end="")


if __name__ == "__main__":
    audio_file = sys.argv[1] if len(sys.argv) > 1 else "/tmp/voice_input.wav"
    transcribe(audio_file)
PYEOF

else
# 无 Ollama 版（内存不足时）
cat > ~/.voice_input/transcribe.py << 'PYEOF'
#!/usr/bin/env python3
"""语音转文字脚本 - 规则清理版（无 LLM）"""
import sys, os, re, logging, urllib.request, json

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_SERVER = "http://127.0.0.1:15793"
SKILL_FILE     = os.path.join(os.path.dirname(__file__), "skill.md")

def load_filler_words():
    try:
        with open(SKILL_FILE, "r", encoding="utf-8") as f:
            content = f.read()
        for line in content.splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                return [w.strip() for w in line.split(",") if w.strip()]
    except FileNotFoundError:
        pass
    return ["嗯", "啊", "呃", "哦", "这个", "那个", "然后", "就是", "就是说", "然后呢", "对吧"]

def rule_clean(text):
    fillers = load_filler_words()
    for word in fillers:
        text = re.sub(rf'(^|(?<=[，,。！？、]))\s*{re.escape(word)}\s*', r'\1', text)
        text = re.sub(rf'(?<=[\u4e00-\u9fff]){re.escape(word)}(?=[\u4e00-\u9fff])', '', text)
    text = re.sub(r'([\u4e00-\u9fff]{1,4})\1+', r'\1', text)
    text = re.sub(r'\s+', ' ', text).strip()
    return text

def transcribe_via_server(audio_file):
    payload = json.dumps({"file": audio_file}).encode()
    req = urllib.request.Request(
        WHISPER_SERVER, data=payload,
        headers={"Content-Type": "application/json"}, method="POST"
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read()).get("text", "")

def transcribe(audio_file):
    if not os.path.exists(audio_file): sys.exit(1)
    if os.path.getsize(audio_file) < 1000: sys.exit(0)
    try:
        raw_text = transcribe_via_server(audio_file)
    except Exception:
        sys.exit(1)
    if not raw_text: sys.exit(0)
    print(rule_clean(raw_text), end="")

if __name__ == "__main__":
    audio_file = sys.argv[1] if len(sys.argv) > 1 else "/tmp/voice_input.wav"
    transcribe(audio_file)
PYEOF
fi
ok "transcribe.py"

# skill.md（不覆盖已有自定义内容）
if [ ! -f ~/.voice_input/skill.md ]; then
cat > ~/.voice_input/skill.md << 'MDEOF'
# 语音润色规则（词汇配置文件）
# 以下是要过滤的口语填充词，逗号分隔，可自由编辑

嗯, 啊, 呃, 哦, 哎, 唉, 嗯哼, 那个, 就是, 就是说, 然后呢, 对吧, 对不对, 你知道吗, 怎么说呢, 这个这个, 那个那个
MDEOF
    ok "skill.md（词汇配置，可自定义）"
else
    ok "skill.md（已存在，保留原有内容）"
fi

chmod +x ~/.voice_input/server.py ~/.voice_input/transcribe.py

# ── Hammerspoon 配置 ──────────────────────────────────────
title "Hammerspoon 配置"

mkdir -p ~/.hammerspoon
[ -f ~/.hammerspoon/init.lua ] && cp ~/.hammerspoon/init.lua ~/.hammerspoon/init.lua.bak && info "原配置已备份至 init.lua.bak"

if [ -n "$OLLAMA_MODEL" ]; then
    OLLAMA_WARMUP="-- 预热 Ollama：启动时加载模型到内存
hs.timer.doAfter(5, function()
    hs.task.new(\"/usr/bin/curl\", nil, {
        \"-s\", \"-o\", \"/dev/null\",
        \"http://localhost:11434/api/generate\",
        \"-d\", '{\"model\":\"${OLLAMA_MODEL}\",\"prompt\":\"你好\",\"stream\":false,\"keep_alive\":300}',
        \"-H\", \"Content-Type: application/json\"
    }):start()
end)"
else
    OLLAMA_WARMUP=""
fi

cat > ~/.hammerspoon/init.lua << LUAEOF
-- ============================================================
-- 语音输入配置 (Voice Input)
-- 快捷键: 按住 Ctrl+Option+Space 录音，松开后自动识别并输入
-- ============================================================

local PYTHON  = os.getenv("HOME") .. "/.voice_input/venv/bin/python3"
local SCRIPT  = os.getenv("HOME") .. "/.voice_input/transcribe.py"
local SERVER  = os.getenv("HOME") .. "/.voice_input/server.py"
local SOX     = "/opt/homebrew/bin/rec"
local AUDIO   = "/tmp/voice_input.wav"

local recordingTask = nil
local isRecording   = false

hs.task.new(PYTHON, nil, {SERVER}):start()

${OLLAMA_WARMUP}

local function startRecording()
    if isRecording then return end
    isRecording = true
    os.remove(AUDIO)
    recordingTask = hs.task.new(SOX, nil, {
        "--no-show-progress", "-r", "16000", "-c", "1",
        "-e", "signed-integer", "-b", "16", AUDIO
    })
    recordingTask:start()
    hs.alert.show("🎙 录音中...", { textSize = 18 }, hs.screen.mainScreen(), 999)
end

local function stopRecording()
    if not isRecording then return end
    isRecording = false
    hs.alert.closeAll()
    if recordingTask then recordingTask:terminate(); recordingTask = nil end
    hs.timer.doAfter(0.15, function()
        hs.alert.show("⏳ 识别中...", { textSize = 18 }, hs.screen.mainScreen(), 999)
        hs.task.new(PYTHON, function(exitCode, stdOut, stdErr)
            hs.alert.closeAll()
            local text = stdOut and stdOut:match("^%s*(.-)%s*$") or ""
            if text ~= "" then
                hs.pasteboard.setContents(text)
                hs.eventtap.keyStroke({"cmd"}, "v")
                local preview = text:sub(1, 40)
                if #text > 40 then preview = preview .. "..." end
                hs.alert.show("✅ " .. preview, { textSize = 16 }, hs.screen.mainScreen(), 2)
            else
                local errMsg = (stdErr and stdErr ~= "") and stdErr:sub(1, 60) or "未识别到语音"
                hs.alert.show("❌ " .. errMsg, { textSize = 16 }, hs.screen.mainScreen(), 2)
            end
        end, {SCRIPT, AUDIO}):start()
    end)
end

hs.hotkey.bind({"ctrl", "alt"}, "space", startRecording, stopRecording)
hs.alert.show("🎙 语音输入就绪  Ctrl+Option+Space", { textSize = 16 }, hs.screen.mainScreen(), 3)
LUAEOF
ok "init.lua"

# ── 完成 ─────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}===== 安装完成！=====${NC}"
echo ""
echo -e "  ${BOLD}使用方式：${NC}"
echo "  1. 打开 Hammerspoon（菜单栏锤子图标）"
echo "  2. 点击 Reload Config（或按 Cmd+Shift+R）"
if [ "$USE_MLX" = true ]; then
    echo "  3. 等待约 15-30 秒（首次加载 mlx-whisper 模型）"
else
    echo "  3. 等待约 30-60 秒（首次加载 Whisper 模型）"
fi
echo "  4. 将光标放到任意输入框"
echo "  5. 按住 Ctrl+Option+Space 说话，松开完成识别"
echo ""
echo -e "  ${BOLD}配置文件：${NC}"
echo "  口语词过滤  ~/.voice_input/skill.md    ← 可自由编辑"
echo "  快捷键      ~/.hammerspoon/init.lua"
echo ""
echo -e "  ${BOLD}已安装配置：${NC} ${PRESET}"
