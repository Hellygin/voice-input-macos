# Voice Input macOS — AI Assistant Guide

This repository provides a local voice-to-text input tool for macOS. It uses faster-whisper for transcription and a fast rule-based cleaner for text polishing. No cloud APIs or LLMs required.

## What This Repo Does

Installs a system-wide voice input shortcut on macOS:
- **Hold** `Ctrl + Option + Space` → record audio
- **Release** → transcribe with Whisper → rule-based text cleaning → paste to cursor

All processing is local. No cloud APIs required.

## How to Help a User Install This

If a user asks you to install or set up this voice input tool, run:

```bash
curl -fsSL https://raw.githubusercontent.com/Hellygin/voice-input-macos/main/install.sh -o /tmp/vi_install.sh && bash /tmp/vi_install.sh
```

The script is fully automated and handles:
1. Detecting system RAM and selecting appropriate Whisper model
2. Installing Homebrew dependencies (sox, portaudio)
3. Installing Hammerspoon if missing
4. Creating Python virtualenv and installing faster-whisper
5. Downloading the Whisper model (size depends on RAM)
6. Writing all scripts to `~/.voice_input/`
7. Configuring Hammerspoon (`~/.hammerspoon/init.lua`)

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
| `~/.voice_input/transcribe.py` | Transcription + rule-based text cleaning client |
| `~/.voice_input/skill.md` | User-editable filler word list (safe to modify) |
| `~/.hammerspoon/init.lua` | Hammerspoon hotkey config |

## Model Selection Logic

The installer auto-selects based on available RAM:

| RAM | Whisper Model |
|-----|--------------|
| 32GB+ | large-v3 |
| 16GB | medium |
| 8GB | small |
| ≤4GB | base |

Text polishing is always done via fast regex rules — no LLM required.

## If the User Wants to Customize Polishing Rules

Tell them to edit `~/.voice_input/skill.md`. It contains a comma-separated list of filler words to filter. Changes take effect immediately without restarting anything.

Example skill.md content:
```
嗯, 啊, 呃, 哦, 哎, 唉, 那个, 就是, 就是说, 然后呢, 对吧
```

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
