# Codey (`omarchy_codey`)

A compact Omarchy & Arch Linux customization assistant for the Omarchy bar.

![Codey popup preview](assets/preview.png)

## Features
- **Bar popup chat**: Click the bar icon to open a compact `KeyboardPanel` chat window rooted in `~`.
- **Uses your connected Omarchy subscriptions**: Automatically detects connected Antigravity (`agy`), Claude (`claude`), and Codex (`codex`) subscriptions — no separate API keys needed.
- **Direct customization**: Ask Codey to change your theme, bar, dock, Hyprland configs, fonts, keybindings, or answer Linux/Omarchy questions right from the popup.
- **One-click terminal handoff**: Click `>_` in the header anytime to resume or pop out into a full `omarchy agent` terminal session in `~`.
- **Zero idle overhead**: No background daemon or polling timers.

## Install

```bash
omarchy plugin add https://github.com/JRH89/omarchy_codey.git --after omarchy.agents
```

`--after omarchy.agents` enables the plugin and places the magic wand icon right beside the built-in Agents widget (or in the right section if Agents isn't on your bar).
