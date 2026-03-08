# Voice Input macOS — AI Assistant Guide

This repository provides a local voice-to-text input tool for macOS. It uses faster-whisper for transcription and a local LLM (via Ollama) for text polishing.

## What This Repo Does

Installs a system-wide voice input shortcut on macOS:
- **Hold** `Ctrl + Option + Space` → record audio
- **Release** → transcribe with Whisper → polish with local LLM → paste to cursor

All processing is local. No cloud APIs required.

## How to Help a User Install This

If a user asks you to install or set up this voice input tool, run:

```bash
curl -fsSL https://raw.githubusercontent.com/Hellygin/voice-input-macos/main/install.sh -o /tmp/vi_install.sh && bash /tmp/vi_install.sh
```

The script is fully automated and handles:
1. Detecting system RAM and selecting appropriate models
2. Installing Homebrew dependencies (sox, portaudio, ffmpeg, ollama)
3. Installing Hammerspoon if missing
4. Creating Python virtualenv and installing faster-whisper
5. Downloading the Whisper model (size depends on RAM)
6. Downloading the Ollama polishing model
7. Writing all scripts to `~/.voice_input/`
8. Configuring Hammerspoon (`~/.hammerspoon/init.lua`)

## Repository Structure

```
voice-input-macos/
├── install.sh       # Main installer — run this to set up everything
├── README.md        # User-facing documentation
└── CLAUDE.md        # This file — guide for AI assistants
```

## Key Files Created by the Installer

| Path | Purpose |
|------|---------|
| `~/.voice_input/server.py` | Persistent Whisper HTTP server (keeps model in memory) |
| `~/.voice_input/transcribe.py` | Transcription + Ollama polishing client |
| `~/.voice_input/skill.md` | User-editable polishing rules (safe to modify) |
| `~/.hammerspoon/init.lua` | Hammerspoon hotkey config |

## Model Selection Logic

The installer auto-selects based on available RAM:

| RAM | Whisper Model | Ollama Model |
|-----|--------------|-------------|
| 32GB+ | large-v3 | qwen2.5:7b |
| 16GB | medium | qwen2.5:3b |
| 8GB | small | qwen2.5:3b |
| ≤4GB | base | none |

## If the User Wants to Customize Polishing Rules

Tell them to edit `~/.voice_input/skill.md`. Changes take effect immediately without restarting anything.

## If the User Wants to Reload Hammerspoon

```
Cmd + Shift + R  (inside Hammerspoon)
```
or click the hammer icon in the menu bar → Reload Config.

## Requirements

- macOS 12+
- Apple Silicon or Intel
- Hammerspoon (auto-installed if missing)
- Minimum 8GB RAM recommended
