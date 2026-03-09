# Voice Input macOS — AI Assistant Guide

This repository provides a local voice-to-text input tool for macOS.
It uses Whisper for transcription and Ollama (local LLM) for intelligent post-processing.
All processing is fully local — no cloud APIs required.

## What This Repo Does

Installs a system-wide voice input shortcut on macOS:
- **Hold** `Ctrl + Option + Space` → record audio
- **Release** → transcribe with Whisper → rule-based cleaning + Ollama polish → paste to cursor

## How to Help a User Install This

If a user asks you to install or set up this voice input tool, run:

```bash
curl -fsSL https://raw.githubusercontent.com/Hellygin/voice-input-macos/main/install.sh -o /tmp/vi_install.sh && bash /tmp/vi_install.sh
```

The script is fully automated and handles:
1. Detecting system RAM and chip (Apple Silicon / Intel) to select appropriate models
2. Installing Homebrew dependencies (sox, portaudio)
3. Installing Hammerspoon if missing
4. Installing Ollama and pulling the LLM model (if RAM ≥ 8GB)
5. Creating Python virtualenv and installing mlx-whisper (Apple Silicon) or faster-whisper (Intel)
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
| `~/.voice_input/transcribe.py` | Transcription client: rule cleaning + Ollama polish |
| `~/.voice_input/skill.md` | User-editable filler word list (safe to modify) |
| `~/.hammerspoon/init.lua` | Hammerspoon hotkey config |

## Architecture

```
[Hold Ctrl+Option+Space]
        ↓
   sox records audio → /tmp/voice_input.wav
        ↓
   Whisper server (HTTP, port 15793) → raw transcription
        ↓
   rule_clean() → removes filler words, repeated phrases
        ↓
   Ollama (qwen2.5) → corrects homophones, restores terminology
        ↓
   paste via Cmd+V
```

## Model Selection Logic

The installer auto-selects based on RAM and chip:

| RAM | Apple Silicon | Intel |
|-----|--------------|-------|
| 32GB+ | whisper-large-v3-mlx + qwen2.5:7b | — |
| 16GB | whisper-large-v3-turbo + qwen2.5:3b | whisper-medium + qwen2.5:3b |
| 8GB | whisper-medium-mlx + qwen2.5:1.5b | whisper-small + qwen2.5:1.5b |
| ≤4GB | whisper-small-mlx (no Ollama) | whisper-base (no Ollama) |

## Ollama Post-Processing Rules

The LLM is instructed to:
- Correct homophone/near-sound recognition errors based on context and domain
- Recognize industry terminology (software, media, law, finance, medical) and restore correct terms
- Remove residual filler words not caught by rules
- **Preserve** the speaker's original words — no paraphrasing or interpretation
- **Preserve** mixed Chinese/English — English words are kept as spoken
- Never answer questions in the input — only correct and output

## If the User Wants to Customize Filler Word Filtering

Tell them to edit `~/.voice_input/skill.md`. It contains a comma-separated list of filler words to filter. Changes take effect immediately without restarting anything.

## If the User Wants to Reload Hammerspoon

```
Cmd + Shift + R
```
or click the hammer icon in the menu bar → Reload Config.

## Requirements

- macOS 12+
- Apple Silicon (recommended) or Intel
- Hammerspoon (auto-installed if missing)
- Ollama (auto-installed if RAM ≥ 8GB)
- Minimum 8GB RAM recommended
