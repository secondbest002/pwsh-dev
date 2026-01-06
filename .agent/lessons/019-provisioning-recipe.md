# Lesson 019: The Provisioning Recipe (Environment Parity)

## The Trap
Synchronizing source code via Git is not enough if the environment relies on external tools (Scoop, Winget, NPM). When moving to a new device, the project may fail to run because the "Kitchen" (environment) is missing the dependencies.

## The Solution
Create and maintain a `Bootstrap.ps1` script that acts as an **Automated Provisioner**. This script should:
1. Detect and install Package Managers (Scoop/Winget).
2. Install all required CLI tools and PowerShell modules.
3. Automatically link or copy configuration files (like `starship.toml`).

## The Why (Analogy)
Moving a shop requires moving the tools and the manual, not just the raw materials. The `Bootstrap.ps1` is your "Construction Team" that rebuilds the workshop on any new planet (device) you land on.
