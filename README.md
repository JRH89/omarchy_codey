# Codey (`omarchy_codey`)

A compact, read-only Omarchy & Arch Linux customization assistant for the Omarchy bar.

## Features
- **Bar popup chat**: Click the bar icon to open a compact `KeyboardPanel` chat window rooted in `~`.
- **Uses your connected Omarchy subscriptions**: Automatically detects connected Antigravity (`agy`), Claude (`claude`), and Codex (`codex`) subscriptions — no separate API keys needed.
- **Read-only by design**: Runs agents in plan / read-only mode so you can safely ask about ricing Omarchy, Hyprland Lua configs, themes, or Linux commands.
- **One-click terminal handoff**: Click `>_` in the header to resume or hand off the conversation to a full `omarchy agent` terminal session in `~` when you're ready to apply changes.
- **Zero idle overhead**: No background daemon or polling timers.

## Install

```bash
omarchy plugin add https://github.com/JRH89/omarchy_codey.git --enable
```
