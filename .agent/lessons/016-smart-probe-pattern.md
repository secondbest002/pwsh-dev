# Lesson 016: The Smart Probe Pattern 🔎

## The Problem
Users often provide ambiguous inputs (e.g., a bare username like `firdaus_dev`) without specifying the platform. 
In a monolithic design, we might force the user to specify `-Platform Instagram`, creating friction.
In a naive design, we might guess one platform and fail if wrong.

## The Solution
Implement a **Smart Probe** mechanism that sequentially (or in parallel) checks multiple platforms using lightweight methods (e.g., `gallery-dl --simulate` or checking profile page metadata) before committing to a heavy download process.

### Code Example
```powershell
# Naive (Brittle)
if ($Input -match "instagram") { Get-Instagram ... }

# Smart Probe (Robust)
if ($Input -match "^[a-zA-Z0-9_.]+$") {
    # It's a bare username. Probe!
    Write-SereneLog "Probing identity of '$Input'..."
    
    if (Test-InstagramUser $Input) { return Get-Instagram $Input }
    if (Test-TikTokUser $Input)    { return Get-TikTok $Input }
}
```

## The Why
1.  **Zero Friction**: The user enters "what they know" (the name), the system figures out "where it is".
2.  **Resilience**: If one platform is down or the user doesn't exist there, we gracefully fall back to others.
3.  **Future Proofing**: Adding a new platform (e.g., Twitter) only requires adding one probe line; the user interface (`Watch-Downloads`) remains unchanged.
