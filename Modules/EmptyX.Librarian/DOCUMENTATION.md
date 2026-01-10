# EmptyX.Librarian - Universal Knowledge Keeper Documentation

> **Version**: 1.1.0  
> **Type**: AI-Powered Documentation Assistant  
> **Dependencies**: EmptyX.Theme (required)

---

## 📋 Overview

EmptyX.Librarian is an **AI-powered documentation reader and chat assistant** that helps you find PowerShell documentation, get command suggestions, and learn from your command history using Gemini AI.

---

## 🎯 Core Features

### 1️⃣ **AI Chat & Q&A**
- `Ask-Librarian` (alias: `lib`, `ask-lib`) - Ask questions about PowerShell
- `Enter-LibrarianChat` (alias: `libchat`) - Interactive chat mode
- `Invoke-LibrarianThink` (alias: `libthink`) - Deep thinking mode with reasoning

### 2️⃣ **Documentation Search**
- `Search-LibrarianDocs` (alias: `libdocs`) - Search Stack Overflow & Microsoft Learn
- `Update-Library` - Update local documentation cache

### 3️⃣ **Analytics & Insights**
- `Get-LibrarianInsights` (alias: `libinsights`) - Command frequency analysis
- `Get-LibrarianChains` (alias: `libchains`) - Common command patterns
- `Get-LibrarianSuggestion` (alias: `libsuggest`) - Get command suggestions

### 4️⃣ **Ghost Mode (Invisible Librarian)**
- `Enable-LibrarianGhost` - Activate invisible mode
- `Disable-LibrarianGhost` - Deactivate invisible mode
- `Clear-LibrarianGhost` - Clear ghost buffer

### 5️⃣ **Status & Configuration**
- `Get-LibrarianStatus` - Check Librarian status
- `Enter-LibrarianTUI` - Terminal UI mode

---

## 📊 Terminal Command Examples

### Basic Q&A
```powershell
# Ask a question
lib "How do I list all files recursively?"

# Output:
# 󰙅 Librarian's Answer
# ─────────────────────────────────────────────
# Use Get-ChildItem with -Recurse parameter:
#
# Get-ChildItem -Path C:\Folder -Recurse
#
# For files only:
# Get-ChildItem -Path C:\Folder -Recurse -File
```

### Interactive Chat
```powershell
# Enter chat mode
libchat

# Interactive session:
# You: How do I filter objects?
# Librarian: Use Where-Object...
# You: Show me an example
# Librarian: Get-Process | Where-Object CPU -gt 100
```

### Deep Thinking Mode
```powershell
# Complex problem solving
libthink "Design a script to monitor folder changes and send notifications"

# Output shows:
# 🧠 Thinking Process (5 steps)
# 1. Analyzing requirements...
# 2. Considering FileSystemWatcher...
# 3. Evaluating notification methods...
# 4. Designing error handling...
# 5. Finalizing solution...
#
# 💡 Solution: [detailed implementation]
```

### Documentation Search
```powershell
# Search external docs
libdocs "Get-ChildItem examples"

# Searches:
# - Stack Overflow (top answers)
# - Microsoft Learn (official docs)
# - Returns formatted results with links
```

### Analytics & Insights
```powershell
# View command frequency
libinsights

# Output:
# ╭─ Command Frequency (Last 30 Days) ─╮
# │ Get-ChildItem    │ ████████ 45    │
# │ Set-Location     │ ██████   32    │
# │ Get-Content      │ ████     21    │
# ╰─────────────────────────────────────╯

# View command chains
libchains

# Output:
# Common Command Patterns:
# 1. cd → ls → cat (15 times)
# 2. git status → git add → git commit (12 times)

# Get suggestions
libsuggest

# Output:
# 💡 Based on your history, you might want to try:
# - Get-Process | Sort-Object CPU -Descending
# - Test-Path before Get-Content
```

### Ghost Mode (Invisible Librarian)
```powershell
# Enable ghost mode
Enable-LibrarianGhost

# Librarian silently watches your commands
# and builds context without interrupting

# Check what it learned
Get-LibrarianInsights

# Disable ghost mode
Disable-LibrarianGhost

# Clear ghost buffer
Clear-LibrarianGhost
```

---

## 🏗️ Architecture

```
EmptyX.Librarian
├── Internal/
│   ├── LibrarianConfig.ps1      # API key & config
│   ├── LibrarianContext.ps1     # Context generation
│   ├── LibrarianLogic.ps1       # Query parsing
│   ├── LibrarianAnalytics.ps1   # Frequency analysis
│   ├── LibrarianDocs.ps1        # External docs fetcher
│   ├── LibrarianOutput.ps1      # EXVS rendering
│   ├── LibrarianGhost.ps1       # Ghost engine
│   ├── LibrarianBrain.ps1       # Gemini AI engine
│   └── Engines/
│       └── GeminiCLI.ps1        # Local Gemini CLI
└── Public/
    ├── Ask-Librarian.ps1
    ├── Enter-LibrarianChat.ps1
    ├── Invoke-LibrarianThink.ps1
    ├── Search-LibrarianDocs.ps1
    ├── Get-LibrarianInsights.ps1
    ├── Get-LibrarianChains.ps1
    ├── Get-LibrarianSuggestion.ps1
    ├── Get-LibrarianStatus.ps1
    ├── Librarian.Ghost.ps1
    ├── Enter-LibrarianTUI.ps1
    └── Update-Library.ps1
```

---

## 🤖 AI Engines

### 1. **Gemini API** (Primary)
- Cloud-based Gemini Pro
- Requires API key
- Best for complex queries

### 2. **Gemini CLI** (Fallback)
- Local `@google/gemini-cli`
- No API key needed
- Good for simple queries

### 3. **Ghost Engine**
- Passive learning mode
- Builds context from command history
- No interruptions

---

## 🔧 Configuration

```powershell
# Set API key (stored in EmptyX.Config)
Set-EXConfig -Key "Librarian.ApiKey" -Value "your-api-key"

# Configure cache location
Set-EXConfig -Key "Librarian.CachePath" -Value "C:\Cache\Librarian"

# Enable/disable features
Set-EXConfig -Key "Librarian.EnableGhost" -Value $true
Set-EXConfig -Key "Librarian.EnableAnalytics" -Value $true
```

---

## 📝 Features in Detail

### Ghost Protocol
The Ghost Engine passively monitors your PowerShell session and builds context:
- **Silent Operation**: No interruptions
- **Context Building**: Learns from your patterns
- **Smart Suggestions**: Proactive recommendations
- **Privacy**: Buffer stored locally

### Analytics Engine
Tracks command usage and patterns:
- **Frequency Analysis**: Most-used commands
- **Command Chains**: Common sequences
- **Time-Based**: Daily/weekly/monthly trends
- **Suggestions**: Based on your workflow

### External Docs Integration
Fetches documentation from:
- **Stack Overflow**: Top-voted answers
- **Microsoft Learn**: Official PowerShell docs
- **Cached**: Reduces API calls

---

## 🚀 Quick Start

```powershell
# Import module
Import-Module EmptyX.Librarian

# Ask a question
lib "How do I sort objects?"

# Enter chat mode
libchat

# View insights
libinsights

# Enable ghost mode
Enable-LibrarianGhost

# Search external docs
libdocs "Get-Process examples"
```

---

## 🎨 EXVS Integration

Librarian uses EXVS for beautiful output:
- `Write-SereneStatus` - Status messages
- `Write-SereneTable` - Results tables
- `Write-SereneBox` - Answer panels
- `Write-SereneChart` - Analytics charts

---

**Total Functions**: 12  
**Aliases**: 8 (lib, ask-lib, libchat, libthink, libinsights, libchains, libdocs, libsuggest)  
**AI Engines**: 3 (Gemini API, Gemini CLI, Ghost)  
**Module Type**: AI Assistant
