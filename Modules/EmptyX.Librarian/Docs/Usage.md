# 󰂺 EmptyX.Librarian Usage Guide

> Your AI-powered PowerShell documentation companion.

---

## 󱓞 First-Time Setup

### 1. Get a Gemini API Key

1. Visit [Google AI Studio](https://aistudio.google.com/apikey)
2. Create a new API key
3. Copy the key (starts with `AIza...`)

### 2. Configure the Librarian

```powershell
# Import the module
Import-Module EmptyX.Librarian

# Set your API key (stored securely in AppData)
Set-LibrarianAPIKey -APIKey "AIzaSy..."

# Verify it's configured
Get-LibrarianStatus
```

### 3. Build the Library Index

```powershell
# Scan your Modules folder
Update-Library

# This indexes:
#   - Module manifests (.psd1)
#   - Documentation files (Docs/*.md)
#   - Public functions (Public/*.ps1)
```

---

## 󰮥 Basic Usage

### Quick Questions

```powershell
# Ask about any indexed module
lib "How do I use Write-SereneTable?"

# Get help on specific functions
Ask-Librarian "Explain the parameters for Get-ChildItem"
```

### Skip Library Context

```powershell
# Use general AI knowledge only
Ask-Librarian "What is a hash table?" -NoContext
```

---

## 󰭻 Interactive Chat

```powershell
# Start a chat session
Enter-LibrarianChat
# or use the alias:
libchat
```

### Chat Commands

| Command | Description |
|---------|-------------|
| `/help` | Show available commands |
| `/status` | Display Librarian status |
| `/clear` | Clear conversation history |
| `/context` | Toggle library context ON/OFF |
| `/exit` | Exit chat session |

---

## 󰷊 Advanced: Chain-of-Thought

For complex problems, use the thinking mode:

```powershell
# Default 3 reasoning steps
Invoke-LibrarianThink "How should I structure an authentication module?"

# More steps for harder problems
libthink -Problem "Why is my function not exporting?" -Steps 5
```

---

## 󰒓 Configuration Options

### API Key Management

```powershell
# Set (replace existing)
Set-LibrarianAPIKey -APIKey "new-key"

# Check status
Get-LibrarianAPIKey  # Returns masked key preview
```

### Custom Index Paths

```powershell
# Index a specific folder
Update-Library -Path "D:\MyProjects\Modules"
```

---

## 󱂀 Troubleshooting

### "API Key not configured"

```powershell
Set-LibrarianAPIKey -APIKey "your-key"
```

### "No library matches"

The Librarian couldn't find relevant docs. Run `Update-Library` to refresh the index.

### "Error: 429 Too Many Requests"

You've hit the Gemini API rate limit. Wait a moment and try again.

---

## 󰿀 Requirements

- **PowerShell 7.0+**
- **EmptyX.Theme** module (for visual output)
- **Gemini API Key** (free tier available)
