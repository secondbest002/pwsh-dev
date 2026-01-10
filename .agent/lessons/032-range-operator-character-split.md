# Lesson 032: Range Operator Character Split

## The Trap

When using PowerShell's range operator `[x..y]` on what appears to be a single-element array but is actually a **string**, the operation iterates over characters instead of returning the string as an element.

```powershell
# TRAP: $Urls contains a single string, not an array
$Urls = "https://example.com/video/123"
$Bucket = $Urls[0..0]  # Returns: @('h', 't', 't', 'p', 's', ...)
```

This commonly occurs when:
- A function returns a single result (auto-unwrapped from array)
- A pipeline produces one item
- ForEach-Object returns one string

## The Solution

**Pattern 1: Force Array Context**
```powershell
$FullUrls = @($Ids | ForEach-Object { "https://example.com/$_" })
```

**Pattern 2: Explicit List Building**
```powershell
$CurrentBucket = [System.Collections.Generic.List[string]]::new()
for ($j = $i; $j -le $EndIndex; $j++) {
    $CurrentBucket.Add($Urls[$j])
}
```

**Pattern 3: Validate Before Slicing**
```powershell
if ($Urls -is [string]) {
    $Urls = @($Urls)  # Wrap single string in array
}
```

## The Why

PowerShell **automatically unwraps** single-element arrays to scalars. When you then apply `[0..0]` to a string, PowerShell treats it as a character array (since strings are indexable). This is "correct" behavior, but surprising when you expect array semantics.

> "Trust no array until you've wrapped it in `@()`." — PowerShell Proverb
