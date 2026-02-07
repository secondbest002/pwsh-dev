# Lesson 001: The Hybrid Shell-Core Architecture

## The Trap
Building complex business logic, especially for media processing or API interaction involving JSON, directly in **PowerShell**.
- **Issue 1**: Handling JSON output from CLI tools often requires brittle regex or heavy object parsing.
- **Issue 2**: Advanced features (concurrency, async IO) are cumbersome in PowerShell (Jobs/Runspaces are heavy).
- **Issue 3**: Lack of direct library integration forces "shelling out", meaning we lose fine-grained control over execution.

## The Solution
**"PowerShell for Hands, Python for Brains."**
- **Public Layer (PowerShell)**: Thin cmdlets that handle user input, argument parsing, and piping. They invoke the Core.
- **core Layer (Python)**: A dedicated Python package that handles the heavy lifting.
    - Uses libraries directly (e.g., `yt-dlp` instead of `yt-dlp.exe`).
    - Manages state (Config/History) with strong typing and efficient data structures.
    - Exposes a simple CLI or API for the PowerShell layer.

## The Why
Python has a vast ecosystem of stable libraries for data and media. PowerShell has an unbeatable interactive shell experience. By combining them:
1.  **Stability**: We stop parsing text output and start using structured data.
2.  **Speed**: Python's startup and data processing for JSON/APIs is often faster than creating thousands of .NET objects.
3.  **Maintainability**: Logic is isolated in standard Python modules, testable with `pytest`, and decoupled from the shell environment.
