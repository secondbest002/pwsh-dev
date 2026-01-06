# 󰂺 EmptyX.Librarian

> **The Universal Knowledge Keeper** — AI-powered documentation reader and chat assistant.

[![PowerShell 7+](https://img.shields.io/badge/PowerShell-7.0+-5391FE?logo=powershell&logoColor=white)](https://github.com/PowerShell/PowerShell)
[![EmptyX Ecosystem](https://img.shields.io/badge/EmptyX-Ecosystem-blueviolet)](https://github.com/firda)

---

## 󰗊 Table of Contents

- [Features](#-features)
- [Quick Start](#-quick-start)
- [Commands](#-commands)
- [Configuration](#-configuration)
- [Functions Reference](#-functions-reference)

---

## 󱃖 Features

- **󰮥 AI-Powered Answers** — Ask questions about your PowerShell modules and get context-aware responses
- **󰂺 Library Indexing** — Automatically scans and indexes your module documentation
- **󰭻 Interactive Chat** — Full conversational interface with history and commands
- **󰷊 Chain-of-Thought** — Advanced reasoning mode for complex problems
- **󰌵 Serene Design** — Beautiful output via the EmptyX.Theme EXVS engine

---

## 󱓞 Quick Start

```powershell
# 1. Import the module
Import-Module EmptyX.Librarian

# 2. Configure your API key (Gemini)
Set-LibrarianAPIKey -APIKey "YOUR_GEMINI_API_KEY"

# 3. Build the library index
Update-Library

# 4. Ask a question!
Ask-Librarian "How do I use Write-SereneTable?"

# Or start an interactive chat
Enter-LibrarianChat
```

---

## 󰘳 Commands

### Quick Query
```powershell
# Ask a single question
Ask-Librarian "Explain Get-Process parameters"

# Skip library context (general AI knowledge only)
Ask-Librarian "What is recursion?" -NoContext
```

### Interactive Chat
```powershell
# Start chat session
Enter-LibrarianChat

# Available chat commands:
#   /help     - Show command help
#   /status   - Show Librarian status
#   /clear    - Clear conversation history
#   /context  - Toggle library context on/off
#   /exit     - Exit chat
```

### Chain-of-Thought Reasoning
```powershell
# Complex problem solving
Invoke-LibrarianThink "How should I structure a module for authentication?"

# More reasoning steps
Invoke-LibrarianThink -Problem "Debug CommandNotFoundException" -Steps 5
```

---

## 󰒓 Configuration

### API Key Setup
```powershell
# Set the API key (stored securely)
Set-LibrarianAPIKey -APIKey "your-key"

# Get current key status
Get-LibrarianAPIKey
```

### Library Index
```powershell
# Rebuild the index (scans Modules folder)
Update-Library

# Scan custom path
Update-Library -Path "C:\MyCustomModules"

# Check current status
Get-LibrarianStatus
```

---

## 󰊕 Functions Reference

| Function | Alias | Description |
|----------|-------|-------------|
| `Ask-Librarian` | `lib`, `ask-lib` | Ask a question with library context |
| `Enter-LibrarianChat` | `libchat` | Start interactive chat session |
| `Invoke-LibrarianThink` | `libthink` | Chain-of-thought reasoning |
| `Update-Library` | — | Rebuild documentation index |
| `Get-LibrarianStatus` | — | Show current configuration |
| `Get-LibrarianConfig` | — | Get configuration object |
| `Set-LibrarianConfig` | — | Update configuration |
| `Get-LibrarianAPIKey` | — | Get API key status |
| `Set-LibrarianAPIKey` | — | Set Gemini API key |

---

## 󰿀 Dependencies

- **EmptyX.Theme** — Required for Serene visual output (EXVS engine)
- **PowerShell 7.0+** — Required for modern features

---

## 󰏫 License

Part of the EmptyX Ecosystem. MIT License.
