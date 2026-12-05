# Tests/Unit/Wave3TuiPolish.Tests.ps1
# ==============================================================================
#  Wave 3 (BP 20) TDD Tests: lg_tui ? Help & Preset Switcher + ig_tui exvs_tui
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path "$PSScriptRoot/../..").Path
    $script:LgPyDir = (Resolve-Path "$PSScriptRoot/../../Private/Engines/LeakGallery").Path
    $script:IgPyDir = (Resolve-Path "$PSScriptRoot/../../Private/Engines/Instagram").Path
    $VenvPy = Join-Path $script:ModuleRoot "Private\Resources\Python\.venv\Scripts\python.exe"
    $script:PyExe = if (Test-Path -LiteralPath $VenvPy) { $VenvPy } else { "python" }
}

Describe "Wave 3 (BP 20): LeakGallery TUI ? Help Overlay & [P] Preset Switcher" {
    It "Toggles ? help overlay cleanly and renders plain-English shortcut guide" {
        $PyCode = @"
import io, sys, tempfile
from pathlib import Path
sys.path.insert(0, r'$($script:LgPyDir)')
import lg_tui
from rich.console import Console

with tempfile.TemporaryDirectory() as tmp:
    t = Path(tmp)
    app = lg_tui.LeakGalleryTUIApp(output_dir=t, watchlist_path=t / 'wl.json', archive_path=t / 'arc.sqlite')
    assert hasattr(app, 'show_help'), 'Missing show_help state on LeakGalleryTUIApp'
    assert app.show_help is False

    app.handle_key('?')
    assert app.show_help is True
    c = Console(file=io.StringIO(), width=110, height=32, force_terminal=False, record=True)
    c.print(app.build_layout(terminal_height=32))
    out = c.export_text()
    assert 'Keyboard Help' in out, f'Expected Keyboard Help panel in rendered output'

    app.handle_key('?')
    assert app.show_help is False
    print('LG_HELP_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "LG_HELP_OK"
    }

    It "Cycles presets from Data/presets.json via Shift+P and applies LeakGallery options" {
        $PyCode = @"
import sys, tempfile
from pathlib import Path
sys.path.insert(0, r'$($script:LgPyDir)')
import lg_tui

with tempfile.TemporaryDirectory() as tmp:
    t = Path(tmp)
    app = lg_tui.LeakGalleryTUIApp(output_dir=t, watchlist_path=t / 'wl.json', archive_path=t / 'arc.sqlite')
    assert hasattr(app, 'available_presets'), 'Missing available_presets'
    assert len(app.available_presets) >= 2, f'Expected >=2 built-in presets, got {app.available_presets}'

    before = app.active_preset
    app.handle_key('P')
    after = app.active_preset
    assert after and after != before, f'Expected preset to advance from {before}, got {after}'
    print('LG_PRESET_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "LG_PRESET_OK"
    }

    It "Passes lg_tui.py --test-headless cleanly" {
        $TuiScript = Join-Path $script:LgPyDir "lg_tui.py"
        $Out = & $script:PyExe $TuiScript --test-headless 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
    }
}

Describe "Wave 3 (BP 20): Instagram TUI exvs_tui Theme Migration" {
    It "Loads theme tokens through exvs_tui _load_ig_theme and maps semantic tokens into THEME keys" {
        $PyCode = @"
import sys
sys.path.insert(0, r'$($script:IgPyDir)')
import ig_tui

assert hasattr(ig_tui, '_load_ig_theme'), 'Missing _load_ig_theme() in ig_tui.py'
assert hasattr(ig_tui, 'load_tui_theme'), 'Missing exvs_tui load_tui_theme import in ig_tui.py'

custom = ig_tui._load_ig_theme(loader=lambda: {
    'accent': '#112233',
    'success': '#22aa44',
    'warning': '#eeaa00',
    'error': '#cc2233',
    'text': '#f0f0f0',
    'muted': '#888888',
})
assert custom['blue'] == '#112233', f'Expected accent mapped to blue: {custom}'
assert custom['green'] == '#22aa44'
assert custom['yellow'] == '#eeaa00'
assert custom['red'] == '#cc2233'
assert custom['text'] == '#f0f0f0'
assert custom['subtext0'] == '#888888'

def broken_loader():
    raise RuntimeError('theme unavailable')

fallback = ig_tui._load_ig_theme(loader=broken_loader)
assert fallback['blue'] and fallback['red'] and fallback['text']
print('IG_THEME_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "IG_THEME_OK"
    }
}
