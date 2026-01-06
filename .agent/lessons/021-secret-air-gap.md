# Lesson 021: The Secret Air-Gap (Out-of-Workspace Storage)

## The Trap
Hardcoding API keys or storing session cookies inside the project folder that is synced to GitHub. Even in a private repository, this is a security risk and can lead to accidental exposure.

## The Solution
Store sensitive data **Outside the Workspace** (Air-Gapping). 
1. Use `$HOME\.config` or `$HOME\.emptyx\` for local secrets.
2. Use Environment Variables (`$env:KEY`) for runtime configuration.
3. Ensure `.gitignore` explicitly blocks all patterns related to these secrets just in case.

## The Why (Analogy)
When you move to a new house, you send your furniture (code) via a truck, but you carry your jewelry and house keys (API Keys) in your own pocket. You don't leave the keys in the truck for everyone to see.
