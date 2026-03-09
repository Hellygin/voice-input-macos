# Voice Input for macOS

本地语音输入工具，按住快捷键录音，松开后自动将语音转文字并输入到光标位置。

**完全本地运行，无需联网，无需订阅。**

## 一键安装

```bash
curl -fsSL https://raw.githubusercontent.com/Hellygin/voice-input-macos/main/install.sh | bash
```

或下载后运行：

```bash
bash install.sh
```

## 使用方法

| 操作 | 说明 |
|------|------|
| **按住** `Ctrl + Option + Space` | 开始录音（屏幕提示"🎙 录音中..."） |
| **松开** | 自动识别，文字粘贴到光标位置 |

支持中文、中英混合输入。

## 系统要求

- macOS 12 或更高版本
- 8GB 内存（推荐 16GB）
- [Hammerspoon](https://www.hammerspoon.org)（安装脚本会自动安装）

## 自动适配配置

安装脚本根据你的内存自动选择合适的模型，无需手动配置：

| 内存 | Apple Silicon | Intel | 润色模型 |
|------|--------------|-------|---------|
| 32GB+ | large-v3-mlx | — | qwen2.5:7b |
| 16GB  | large-v3-turbo（mlx） | medium | qwen2.5:3b |
| 8GB   | medium-mlx | small | qwen2.5:1.5b |
| ≤4GB  | small-mlx | base | 无 |

Apple Silicon 使用 mlx-whisper，调用 GPU/Neural Engine 加速，速度更快。

> 首次安装需要下载模型文件，请保持网络连接并耐心等待。

## 自定义润色规则

编辑 `~/.voice_input/skill.md` 可调整 AI 润色行为，修改后**立即生效**，无需重启。

## 工作原理

```
按住快捷键 → sox 录音 → Whisper 本地转录 → Ollama 本地润色 → 粘贴到光标
```

## 常见问题

**按快捷键没反应？** 点击菜单栏锤子图标 → Reload Config

**需要麦克风权限？** 首次使用时点击"好"授权

**想开机自动运行？** Hammerspoon → Preferences → 勾选 Launch at Login

**想卸载？**
```bash
rm -rf ~/.voice_input && brew services stop ollama
```

## License

MIT
