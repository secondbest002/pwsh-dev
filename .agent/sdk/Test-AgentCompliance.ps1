<#
.SYNOPSIS
    Test PowerShell code for governance compliance.

.DESCRIPTION
    Validates PowerShell code against governance validators (VerbNoun, EXVS, ErrorHandling).
    Uses the HARD layer of the three-tier governance system.

.PARAMETER Code
    PowerShell code string to validate

.PARAMETER Path
    Path to PowerShell file to validate

.PARAMETER Validators
    Comma-separated list of validators to run (default: all)
    Options: VerbNoun, EXVS, ErrorHandling

.PARAMETER Module
    Module name for context-aware validation (e.g., EmptyX.Downloader)

.PARAMETER AsObject
    Return as PSCustomObject instead of formatted output

.EXAMPLE
    Test-AgentCompliance -Path ./MyScript.ps1
    Validates a PowerShell file.

.EXAMPLE
    Get-Content ./Script.ps1 | Test-AgentCompliance
    Validates code from pipeline.

.EXAMPLE
    Test-AgentCompliance -Code 'function badName { }' -Validators VerbNoun
    Validates code with specific validator.
#>
function Test-AgentCompliance {
    [CmdletBinding(DefaultParameterSetName = 'Code')]
    param(
        [Parameter(ParameterSetName = 'Code', ValueFromPipeline = $true)]
        [string]$Code,

        [Parameter(ParameterSetName = 'Path', Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [string]$Validators,

        [Parameter()]
        [string]$Module,

        [Parameter()]
        [switch]$AsObject
    )

    begin {
        $allCode = @()
    }

    process {
        if ($Code) {
            $allCode += $Code
        }
    }

    end {
        $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
        $tempFile = $null

        try {
            # Handle code vs path input
            if ($Path) {
                $validatePath = $Path
            }
            else {
                # Write code to temp file
                $codeContent = $allCode -join "`n"
                $tempFile = [System.IO.Path]::GetTempFileName() + '.ps1'
                Set-Content -Path $tempFile -Value $codeContent -Encoding UTF8
                $validatePath = $tempFile
            }

            # Build Python command
            $args = @('governance-validate', '--file', $validatePath)

            if ($Validators) {
                $args += @('--validators', $Validators)
            }

            if ($Module) {
                $args += @('--module', $Module)
            }

            # Execute Python SDK
            $result = python $sdkPath @args 2>&1

            if ($LASTEXITCODE -ne 0 -and -not $result) {
                Write-Error "Failed to run validation"
                return
            }

            # Parse JSON result
            $json = $result | ConvertFrom-Json

            if (-not $json.success) {
                Write-Error "Validation failed: $($json.error)"
                return
            }

            if ($AsObject) {
                return $json
            }

            # Format output
            Write-Host ""
            if ($json.passed) {
                Write-Host "[PASS] " -ForegroundColor Green -NoNewline
                Write-Host "All governance checks passed" -ForegroundColor White
            }
            else {
                Write-Host "[FAIL] " -ForegroundColor Red -NoNewline
                Write-Host "Governance violations detected" -ForegroundColor White
                Write-Host ""
                Write-Host "Severity: " -NoNewline
                $color = switch ($json.severity) {
                    'HIGH' { 'Red' }
                    'MEDIUM' { 'Yellow' }
                    'LOW' { 'Cyan' }
                    default { 'White' }
                }
                Write-Host $json.severity -ForegroundColor $color
                Write-Host ""
                Write-Host "Violations:" -ForegroundColor Red
                foreach ($violation in $json.violations) {
                    Write-Host "  - $violation" -ForegroundColor Yellow
                }
                Write-Host ""
                if ($json.auto_fix_hint) {
                    Write-Host "Hint: " -NoNewline -ForegroundColor Cyan
                    Write-Host $json.auto_fix_hint -ForegroundColor White
                }
            }
            Write-Host ""
            Write-Host "Validators: $($json.validators_used -join ', ')" -ForegroundColor DarkGray
        }
        catch {
            Write-Error "Exception during validation: $_"
        }
        finally {
            # Cleanup temp file
            if ($tempFile -and (Test-Path $tempFile)) {
                Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

