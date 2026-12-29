<div align="center">

<img src="assets/logo.svg" width="112" alt="AgentPeek logo">

# AgentPeek

**What is left of your AI plans in the menu bar, for about 11 MB of memory.**

Claude Code, Codex, Gemini and Grok at a glance: plan, limits and reset times.

[![Release](https://img.shields.io/github/v/release/nandahadymulya/agentpeek?color=0a84ff)](https://github.com/nandahadymulya/agentpeek/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/nandahadymulya/agentpeek/AgentPeek.zip?displayAssetName=false&color=0a84ff)](https://github.com/nandahadymulya/agentpeek/releases)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-0a84ff?logo=apple)](https://github.com/nandahadymulya/agentpeek/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-0a84ff)](LICENSE)

</div>

## Overview

AgentPeek is a small native macOS app in the style of Control Center.

| Part | What you get |
|---|---|
| **Menu Bar** | Two rings show what is left for the agent closest to its limit: weekly outside, 5-hour inside |
| **Panel** | One card per agent: plan, percent left and reset time |
| **Offers** | A badge such as 2x while Claude Code reports a usage offer |
| **Settings** | A switch for each agent, and Open at Login. All on by default |
| **Warning Colors** | Orange at 15% left, red at 5% left |

<img src="assets/memory.svg" width="100%" alt="AgentPeek memory use. Menu bar, always: 11 MB. Panel, only while it is open: 20 MB more.">

> Measured with `footprint`. A check runs the tools of your agents for a few seconds. 0.7 MB on disk.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/nandahadymulya/agentpeek/main/install.sh | sh
```

Installs, updates or repairs it. Use this line, not a browser download: the app is not notarized by Apple. [Read the script](install.sh) first if you like.

## Why

- **Every agent hides its limits somewhere else.** AgentPeek puts them side by side, so you know which one still has room before you start.
- **It never touches your logins.** AgentPeek asks the tools you already have (`claude`, `codex`, `agy` and `grok`) for their own usage. No tokens, and no model turn.
- **A monitor should not add to the load.** AgentPeek checks every 30 minutes, and when you open the panel with numbers older than five minutes. An agent you turn off is not checked at all.
- **It stays out of your way.** No dependencies and no special permissions.

<div align="center">

<img src="assets/demo.gif" width="50%" alt="The AgentPeek panel with a card for Claude Code, Codex, Gemini and Grok. Turning Codex off in Settings removes its card">

<br>

[Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md) · [MIT License](LICENSE)

</div>
