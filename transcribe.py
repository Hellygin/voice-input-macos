#!/usr/bin/env python3
"""
语音转文字脚本 - 调用常驻 Whisper 服务，规则清理 + 大模型润色
用法: python3 transcribe.py <音频文件>
"""
import sys
import os
import re
import logging
import urllib.request
import json

logging.getLogger("faster_whisper").setLevel(logging.ERROR)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

WHISPER_SERVER = "http://127.0.0.1:15793"
OLLAMA_URL     = "http://localhost:11434/api/generate"
OLLAMA_MODEL   = "qwen2.5:3b"
SKILL_FILE     = os.path.join(os.path.dirname(__file__), "skill.md")

SYSTEM_PROMPT = """你是语音识别后处理工具，处理 Whisper 转录的中文语音文字。

任务：
1. 根据上下文自动判断所属领域（软件开发、影视制作、自媒体、法律、金融、医疗等）
2. 纠正该领域常见的同音错别字和误识别术语（如"继续"误为"技术"、"模型"误为"木瓶"）
3. 去除残余口语填充词（这个、那个、然后、就是、嗯、啊等）
4. 保持原意，最小化改动

严格限制：
- 你是转录纠错工具，不是对话助手。绝对禁止回答、解释、补充任何内容
- 输入是问句 → 输出仍是问句，绝不作答
- 输入是陈述 → 输出仍是陈述，不扩展内容
- 说话者本来说出的词不得替换成其他表达，只纠正 Whisper 的识别错误
- 中英夹杂时，保留说话者原本使用的英文词汇，不得翻译
- 直接输出处理后的文字，无任何前缀或解释
- 禁止输出"好的"、"以下是"、"修改后"等任何非原文内容"""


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
    """第一步：规则清理，去填充词和重复"""
    fillers = load_filler_words()
    for word in fillers:
        # 句首或标点后
        text = re.sub(rf'(^|(?<=[，,。！？、]))\s*{re.escape(word)}\s*', r'\1', text)
        # 两个汉字之间
        text = re.sub(rf'(?<=[\u4e00-\u9fff]){re.escape(word)}(?=[\u4e00-\u9fff])', '', text)
    # 连续重复词
    text = re.sub(r'([\u4e00-\u9fff]{1,4})\1+', r'\1', text)
    text = re.sub(r'\s+', ' ', text).strip()
    return text


def _zh_chars(text):
    """提取文本中的汉字列表"""
    return [c for c in text if '\u4e00' <= c <= '\u9fff']


def _char_overlap_ratio(src, tgt):
    """src 中的汉字有多少比例出现在 tgt 中"""
    src_chars = _zh_chars(src)
    if not src_chars:
        return 1.0
    tgt_set = set(_zh_chars(tgt))
    return sum(1 for c in src_chars if c in tgt_set) / len(src_chars)


def _is_valid_polish(original, polished):
    """
    判断 LLM 输出是否为合法的纠错结果，过滤两类失控情况：
    1. 内容偏离原文太远（字符重合率 < 40%）
    2. 原文是问句但 LLM 输出了答案（重合率 < 50% 且输出不以问号结尾）
    """
    if not polished:
        return False

    # 输出比输入长超过 30%：失控（可能在回答或解释）
    if len(polished) > len(original) * 1.3:
        return False

    # 输出比输入短超过 30%：过度删减
    if len(polished) < len(original) * 0.7:
        return False

    overlap = _char_overlap_ratio(original, polished)

    # 字符重合率低于 80%：不是在纠错，而是在改写或回答
    if overlap < 0.8:
        return False

    return True


def llm_polish(text):
    """第二步：大模型润色，纠正同音错别字和专业术语"""
    if len(text) < 5:
        return text
    payload = json.dumps({
        "model": OLLAMA_MODEL,
        "system": SYSTEM_PROMPT,
        "prompt": text,
        "stream": False,
        "keep_alive": 300,
        "options": {"temperature": 0.1, "num_predict": max(400, len(text) * 2)}
    }).encode()
    req = urllib.request.Request(
        OLLAMA_URL, data=payload,
        headers={"Content-Type": "application/json"}, method="POST"
    )
    try:
        timeout = max(5, len(text) // 50 + 5)
        with urllib.request.urlopen(req, timeout=timeout) as resp:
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
        audio_file,
        language="zh",
        initial_prompt="以下是普通话的句子，请使用简体中文，并添加正确的标点符号。常见专有名词：Claude Code、Hammerspoon、Ollama、Whisper、Python、GitHub、Homebrew、macOS、Openclaw。",
        vad_filter=True,
        vad_parameters=dict(min_silence_duration_ms=300, speech_pad_ms=200),
        beam_size=3,
        condition_on_previous_text=False,
        no_speech_threshold=0.6,
        compression_ratio_threshold=2.4,
    )
    return "".join(seg.text for seg in segments).strip()


def _restart_server():
    """杀掉旧的 whisper server 并重启，等待就绪"""
    import subprocess, time, signal
    # 杀掉旧进程
    try:
        result = subprocess.run(
            ["pgrep", "-f", "voice_input/server.py"],
            capture_output=True, text=True
        )
        for pid in result.stdout.strip().split("\n"):
            if pid:
                os.kill(int(pid), signal.SIGTERM)
    except Exception:
        pass
    time.sleep(1)
    # 重启
    server_path = os.path.join(os.path.dirname(__file__), "server.py")
    venv_python = os.path.join(os.path.dirname(__file__), "venv", "bin", "python3")
    subprocess.Popen(
        [venv_python, server_path],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        start_new_session=True
    )
    # 等待服务就绪（最多 15 秒）
    for _ in range(30):
        time.sleep(0.5)
        try:
            req = urllib.request.Request(WHISPER_SERVER + "/health")
            with urllib.request.urlopen(req, timeout=2) as resp:
                if resp.status == 200:
                    return True
        except Exception:
            pass
    return False


def transcribe(audio_file):
    if not os.path.exists(audio_file):
        sys.exit(1)
    if os.path.getsize(audio_file) < 1000:
        sys.exit(0)

    raw_text = ""
    try:
        raw_text = transcribe_via_server(audio_file)
    except Exception:
        # 服务器不可用，尝试重启后再试一次
        if _restart_server():
            try:
                raw_text = transcribe_via_server(audio_file)
            except Exception:
                raw_text = transcribe_direct(audio_file)
        else:
            raw_text = transcribe_direct(audio_file)

    if not raw_text:
        sys.exit(0)

    cleaned = rule_clean(raw_text)
    print(llm_polish(cleaned), end="")


if __name__ == "__main__":
    audio_file = sys.argv[1] if len(sys.argv) > 1 else "/tmp/voice_input.wav"
    transcribe(audio_file)
