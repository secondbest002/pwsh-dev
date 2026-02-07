# 📚 EmptyX.Librarian

> **Version**: 0.9.0 (Beta)
> **Purpose**: Local Knowledge Base & AI Assistant
> **Integrations**: Gemini 1.5 Pro, EmptyX.Core

`EmptyX.Librarian` is your personal documentation assistant. It indexes your local markdown files, code comments, and lesson files to provide context-aware AI answers.

## 🚀 Quick Start

### Chat with your Docs
Open an interactive session to ask questions about your codebase.
```powershell
Enter-LibrarianChat
```

### Ask a Single Question
Quick query without entering chat mode.
```powershell
Ask-Librarian "How do I add a new visual component?"
```

### Update Knowledge Base
Run this after adding new documentation to ensure the AI knows about it.
```powershell
Update-Library
```

## 🧠 How it Works
1.  **Indexing**: `Update-Library` scans `D:\PowerShell` for `.md` and `.ps1` files.
2.  **Vectorization**: Content is chunked and stored in a local vector store (`~/.emptyx/library/`).
3.  **Retrieval**: Questions trigger a semantic search to find relevant context.
4.  **Generation**: The context is fed to the Gemini model to rewrite the answer.
