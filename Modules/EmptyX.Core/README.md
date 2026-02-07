# ⚙️ EmptyX.Core

> **Version**: 1.0.0
> **Purpose**: Infrastructure & Foundation
> **Role**: The "Spine" of EmptyX

`EmptyX.Core` provides the essential services that other modules depend on. It is not meant to be used directly by the user, but ensures the stability of the ecosystem.

## 🏗️ Core Services
- **Event Bus**: Handles inter-module communication (`Publish-EXEvent`).
- **Logging**: Centralized logging system (`Write-EXLog`).
- **Configuration**: Manages `~/.emptyx/config.json`.
- **Preflight Checks**: Verifies environment sanity (Python, Node paths).

## 🛠️ Usage
This module loads automatically. You typically don't need to invoke its commands manually.
