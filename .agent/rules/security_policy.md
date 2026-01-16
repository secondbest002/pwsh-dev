# PowerShell Security Policy

## 1. Execution Safety
- **No `Invoke-Expression` (`IEX`)**: Strictly forbidden unless approved by Security Lead.
- **No Self-Modifying Code**: Scripts should not rewrite themselves.

## 2. Credential Management
- **No Hardcoded Secrets**: Passwords, tokens, and keys must NEVER be in code.
- **SecureString**: Use `[SecureString]` for sensitive inputs.
- **Credential Objects**: Use `[PSCredential]` objects for passing auth.

## 3. Input Validation
- **Parameter Validation**: Use `[ValidatePattern()]`, `[ValidateSet()]`, `[ValidateNotNullOrEmpty()]`.
- **Path Validation**: Use `Test-Path` and `Resolve-Path` (avoid traversal attacks).

## 4. Remote Execution
- **PSSession**: Use explicit PSSession configurations.
- **Just Enough Administration (JEA)**: Prefer JEA endpoints over full admin access.
