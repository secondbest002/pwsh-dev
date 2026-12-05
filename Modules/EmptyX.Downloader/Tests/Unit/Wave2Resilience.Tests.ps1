# Tests/Unit/Wave2Resilience.Tests.ps1
# ==============================================================================
#  Wave 2 (BP 19) TDD Tests: dl-doctor, BandwidthLimit/DefaultProxy, MissAV Resilience
# ==============================================================================

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    $script:EnginePyDir = Resolve-Path "$PSScriptRoot/../../Private/Engines/JAV"
    $VenvPy = Join-Path (Resolve-Path "$PSScriptRoot/../..") "Private\Resources\Python\.venv\Scripts\python.exe"
    $script:PyExe = if (Test-Path -LiteralPath $VenvPy) { $VenvPy } else { "python" }
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Wave 2 (BP 19): Global Config Keys (BandwidthLimit & DefaultProxy)" {
    It "Includes BandwidthLimit and DefaultProxy in Get-DLConfig defaults" {
        InModuleScope "EmptyX.Downloader" {
            $ConfigScript = Join-Path $Script:DLModuleRoot "Private\Core\Config.ps1"
            . $ConfigScript
            $Script:DLDefaultConfig.ContainsKey("BandwidthLimit") | Should -BeTrue
            $Script:DLDefaultConfig.ContainsKey("DefaultProxy") | Should -BeTrue
        }

        { Get-DLConfig -Key "BandwidthLimit" } | Should -Not -Throw
        { Get-DLConfig -Key "DefaultProxy" } | Should -Not -Throw
    }
}

Describe "Wave 2 (BP 19): Unified Health Doctor (Test-DLHealth / dl-doctor)" {
    It "Exports Test-DLHealth and alias dl-doctor" {
        Get-Command -Name "Test-DLHealth" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        $Alias = Get-Alias -Name "dl-doctor" -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Test-DLHealth"
    }

    It "Returns structured health report via -PassThru and valid JSON via -Json" {
        InModuleScope "EmptyX.Downloader" {
            Mock Test-DLToolInstalled { return $true }
            Mock Test-DLDiskSpace {
                param($Path)
                return [PSCustomObject]@{ Path = $Path; Drive = "C:"; FreeGB = 50.0; RequiredGB = 2.0; Passed = $true }
            }
            Mock Get-SafetyStatus { return [PSCustomObject]@{ Allowed = $true; CooldownActive = $false } }
            Mock Get-DLRequirementsHashInfo { return [PSCustomObject]@{ InSync = $true } }

            $Report = Test-DLHealth -PassThru
            $Report | Should -Not -BeNullOrEmpty
            $Report.Healthy | Should -BeTrue
            @($Report.Tools.Keys).Count | Should -BeGreaterOrEqual 3
            @($Report.DiskChecks).Count | Should -Be 3
            $Report.Config.PSObject.Properties.Name | Should -Contain "BandwidthLimit"

            $JsonOut = Test-DLHealth -Json
            $Parsed = $JsonOut | ConvertFrom-Json
            $Parsed.Healthy | Should -BeTrue
        }
    }
}

Describe "Wave 2 (BP 19): MissAV Search Mirror Fallback & HLS Proxy Retries" {
    It "search_missav falls back to secondary mirror when primary domain fails" {
        $PyCode = @"
import sys
sys.path.insert(0, r'$($script:EnginePyDir.Path)')
import missav_engine

calls = []
class FakeResp:
    def __init__(self, status_code, text=''):
        self.status_code = status_code
        self.text = text

class FakeSession:
    def __init__(self, *args, **kwargs): pass
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def get(self, url, **kwargs):
        calls.append(url)
        if 'missav.ws' in url:
            return FakeResp(503, '')
        if 'missav.ai' in url and 'page=1' in url:
            return FakeResp(200, '<a href="/en/snos-334"><img alt="SNOS-334 Demo Title"/></a>')
        return FakeResp(200, '')

orig = missav_engine.requests.Session
missav_engine.requests.Session = FakeSession
try:
    res = missav_engine.search_missav('SNOS', max_pages=1)
finally:
    missav_engine.requests.Session = orig

assert len(res) == 1, f'Expected 1 result, got {len(res)} (calls={calls})'
assert res[0]['code'] == 'SNOS-334'
assert 'missav.ai' in res[0]['url'], f'Expected missav.ai URL, got {res[0]}'
print('MIRROR_FALLBACK_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "MIRROR_FALLBACK_OK"
    }

    It "HLSLoopbackProxy._fetch_remote retries transient 503 and succeeds on retry" {
        $PyCode = @"
import asyncio, sys
sys.path.insert(0, r'$($script:EnginePyDir.Path)')
import missav_engine

attempts = 0
class FakeResp:
    def __init__(self, status_code):
        self.status_code = status_code

class FakeAsyncSession:
    async def get(self, url, **kwargs):
        global attempts
        attempts += 1
        if attempts < 3:
            return FakeResp(503)
        return FakeResp(200)

proxy = missav_engine.HLSLoopbackProxy('https://cdn.example/master.m3u8', 'https://missav.ws/')
proxy.session = FakeAsyncSession()

async def run():
    resp = await proxy._fetch_remote('https://cdn.example/seg_1.ts', timeout=5)
    assert resp.status_code == 200, f'Expected 200, got {resp.status_code}'
    assert attempts == 3, f'Expected 3 attempts, got {attempts}'
    print('HLS_RETRY_OK')

asyncio.run(run())
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "HLS_RETRY_OK"
    }
}

Describe "Wave 2 (BP 19) Part 2: Global Guardrail Forwarding & Polite Circuit Breaker" {
    It "Get-MissAV inherits DefaultProxy from config when -Proxy is omitted" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedProxy = $null
            Mock Assert-DLDiskSpace {}
            Mock Resolve-MissAVStoragePath { return [System.IO.Path]::GetTempPath() }
            Mock Get-DLConfig {
                param($Key)
                if ($Key -eq "DefaultProxy") { return "http://127.0.0.1:8888" }
                return $null
            }
            Mock Invoke-MissAVDownload {
                param($Proxy)
                $script:CapturedProxy = $Proxy
                return [PSCustomObject]@{ Status = "Success"; Target = "SNOS-334" }
            }

            $null = Get-MissAV -Target "SNOS-334" -PassThru
            $script:CapturedProxy | Should -Be "http://127.0.0.1:8888"
        }
    }

    It "Get-LeakGallery inherits BandwidthLimit and DefaultProxy from config when omitted" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedRate = $null
            $script:CapturedProxy = $null
            Mock Assert-DLDiskSpace {}
            Mock Resolve-LeakGalleryStoragePath { return [System.IO.Path]::GetTempPath() }
            Mock Get-DLConfig {
                param($Key)
                switch ($Key) {
                    "BandwidthLimit" { return "3M" }
                    "DefaultProxy" { return "http://127.0.0.1:9999" }
                    default { return [System.IO.Path]::GetTempPath() }
                }
            }
            Mock Invoke-LeakGalleryDownload {
                param($RateLimit, $Proxy)
                $script:CapturedRate = $RateLimit
                $script:CapturedProxy = $Proxy
                return [PSCustomObject]@{ Status = "Success"; Target = "alice" }
            }

            $null = Get-LeakGallery -Target "alice" -PassThru
            $script:CapturedRate | Should -Be "3M"
            $script:CapturedProxy | Should -Be "http://127.0.0.1:9999"
        }
    }

    It "instagram.py _build_command forwards optional rate_limit and proxy flags" {
        $IgPyRoot = (Resolve-Path "$PSScriptRoot/../../Private/Resources/Python").Path
        $PyCode = @"
import sys
sys.path.insert(0, r'$IgPyRoot')
from core.engines.instagram import InstagramEngine, parse_target

eng = InstagramEngine()
parsed = parse_target('nasa')
cmd = eng._build_command(
    parsed=parsed,
    include_tabs=['posts'],
    output_dir='.',
    eff_cookie=None,
    eff_browser=None,
    archive_file=None,
    smart_update=False,
    abort_after=5,
    max_items=None,
    dry_run=True,
    fast_mode=False,
    emergency_mode=False,
    verbose=False,
    metadata=False,
    rate_limit='4M',
    proxy='http://127.0.0.1:8080',
)
assert '--limit-rate' in cmd and '4M' in cmd, f'Missing --limit-rate: {cmd}'
assert '--proxy' in cmd and 'http://127.0.0.1:8080' in cmd, f'Missing --proxy: {cmd}'
print('IG_FLAGS_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "IG_FLAGS_OK"
    }

    It "leakgallery_engine.py CircuitBreaker opens after threshold failures and halts requests during cooldown" {
        $LgPyDir = (Resolve-Path "$PSScriptRoot/../../Private/Engines/LeakGallery").Path
        $PyCode = @"
import sys
sys.path.insert(0, r'$LgPyDir')
import leakgallery_engine as lg

cb = lg.CircuitBreaker(threshold=2, cooldown_seconds=60.0)
assert not cb.is_open()
cb.record_failure(429)
assert not cb.is_open()
cb.record_failure(429)
assert cb.is_open(), 'CircuitBreaker should open at threshold'

client = lg.LeakGalleryClient(doh_fallback=False)
client.circuit_breaker = cb
called = False
class GuardSession:
    def get(self, *args, **kwargs):
        global called
        called = True
        raise AssertionError('Should not call session.get while circuit is open')
client._local.session = GuardSession()
resp = client._request_with_retry('https://api.leakgallery.com/test', max_attempts=1)
assert resp is None and not called, 'Expected fail-fast None when circuit breaker is open'
cb.record_success()
assert not cb.is_open()
print('CIRCUIT_BREAKER_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "CIRCUIT_BREAKER_OK"
    }
}
