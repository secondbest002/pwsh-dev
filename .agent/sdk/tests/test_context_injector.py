"""
Unit tests for Context Injector
Tests rule loading, injection logic, and precedence
"""

import pytest
from pathlib import Path
import sys
import json
import tempfile
import shutil

# Add parent directory to path for imports
# .agent/sdk/tests -> .agent/models
sys.path.insert(0, str(Path(__file__).parent.parent.parent / "models"))

from context_injector import ContextInjector


@pytest.fixture
def temp_rules_dir():
    """Create temporary rules directory with test files"""
    temp_dir = Path(tempfile.mkdtemp())
    
    # Create test rule files
    (temp_dir / "00-core-persona.md").write_text("""
# Core Persona

CRITICAL: Follow the Interactive Execution Loop
MUST: Use sequential-thinking for all complex decisions
**Verb-Noun naming is mandatory**
    """, encoding='utf-8')
    
    (temp_dir / "10-powershell-standards.md").write_text("""
# PowerShell Standards

MANDATORY: Use Pester 5 for testing
**Error handling must be robust**
CRITICAL: No silent failures
    """, encoding='utf-8')
    
    yield temp_dir
    
    # Cleanup
    shutil.rmtree(temp_dir)


@pytest.fixture
def temp_policies_file():
    """Create temporary policies file"""
    temp_file = Path(tempfile.mktemp(suffix='.json'))
    
    policies = {
        "models": {
            "gemini-3-flash": {
                "strictness_tier": "ultra-strict",
                "enforcement_level": "maximum"
            },
            "claude-sonnet-4.5": {
                "strictness_tier": "guided",
                "enforcement_level": "low"
            }
        }
    }
    
    temp_file.write_text(json.dumps(policies, indent=2), encoding='utf-8')
    
    yield temp_file
    
    # Cleanup
    temp_file.unlink(missing_ok=True)


class TestContextInjector:
    """Test suite for ContextInjector"""
    
    def test_initialization(self, temp_rules_dir):
        """Test that injector initializes correctly"""
        injector = ContextInjector(temp_rules_dir)
        
        assert injector.rules_dir == temp_rules_dir
        assert len(injector._universal_rules) > 0
        assert len(injector._task_rules) > 0
        assert len(injector._module_rules) > 0
    
    def test_initialization_with_policies(self, temp_rules_dir, temp_policies_file):
        """Test initialization with model policies"""
        injector = ContextInjector(temp_rules_dir, temp_policies_file)
        
        assert len(injector._model_policies) > 0
        assert "gemini-3-flash" in injector._model_policies
    
    def test_universal_rules_always_injected(self, temp_rules_dir):
        """Test that universal rules are always included"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold")
        
        # Should contain Verb-Noun rule (always injected)
        assert "Verb-Noun" in context
    
    def test_task_specific_rules_scaffold(self, temp_rules_dir):
        """Test scaffold task injects correct rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold")
        
        assert "Enterprise scaffolding pattern" in context
        assert "Separate Logic" in context
    
    def test_task_specific_rules_debug(self, temp_rules_dir):
        """Test debug task injects correct rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("debug")
        
        assert "sequential-thinking" in context
        assert "root cause" in context
        assert "Never silent failures" in context
    
    def test_task_specific_rules_test(self, temp_rules_dir):
        """Test test task injects correct rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("test")
        
        assert "Pester 5" in context
        assert "It blocks" in context or "Mock" in context
    
    def test_module_specific_rules_downloader(self, temp_rules_dir):
        """Test EmptyX.Downloader module injects EXVS rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold", current_module="EmptyX.Downloader")
        
        assert "EXVS" in context
        assert "Write-Serene" in context
        assert "Ghost Protocol" in context
    
    def test_module_specific_rules_librarian(self, temp_rules_dir):
        """Test EmptyX.Librarian module injects correct rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("enhance", current_module="EmptyX.Librarian")
        
        assert "EXVS" in context
        assert "LibrarianBrain" in context
    
    def test_model_hints_gemini_flash(self, temp_rules_dir):
        """Test Gemini Flash gets strict enforcement hints"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold", model="gemini-3-flash")
        
        assert "Gemini Flash" in context
        assert "sequential-thinking" in context
        assert "minimum 4 thoughts" in context
        assert "perplexity-ask" in context
    
    def test_model_hints_claude(self, temp_rules_dir):
        """Test Claude models get lighter hints"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold", model="claude-sonnet-4.5")
        
        # Should still have universal rules but lighter hints
        assert "Verb-Noun" in context
        # Should not have Flash-specific enforcement
        assert "minimum 4 thoughts" not in context
    
    def test_combined_context_injection(self, temp_rules_dir):
        """Test that all context layers combine correctly"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task(
            task_type="debug",
            current_module="EmptyX.Downloader",
            model="gemini-3-flash"
        )
        
        # Should have universal rules
        assert "Verb-Noun" in context
        
        # Should have task-specific rules
        assert "sequential-thinking" in context or "root cause" in context
        
        # Should have module-specific rules
        assert "EXVS" in context
        
        # Should have model-specific hints
        assert "Gemini Flash" in context
    
    def test_unknown_task_type(self, temp_rules_dir):
        """Test that unknown task type still returns universal rules"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("unknown_task")
        
        # Should still have universal rules
        assert "Verb-Noun" in context
        assert len(context) > 0
    
    def test_unknown_module(self, temp_rules_dir):
        """Test that unknown module doesn't break injection"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold", current_module="UnknownModule")
        
        # Should still work with universal + task rules
        assert "Verb-Noun" in context
        assert "Enterprise scaffolding" in context
        assert len(context) > 0
    
    def test_get_task_types(self, temp_rules_dir):
        """Test that task types are retrievable"""
        injector = ContextInjector(temp_rules_dir)
        
        task_types = injector.get_task_types()
        
        assert "scaffold" in task_types
        assert "debug" in task_types
        assert "test" in task_types
        assert "audit" in task_types
        assert "optimize" in task_types
        assert "enhance" in task_types
    
    def test_get_modules(self, temp_rules_dir):
        """Test that modules are retrievable"""
        injector = ContextInjector(temp_rules_dir)
        
        modules = injector.get_modules()
        
        assert "EmptyX.Downloader" in modules
        assert "EmptyX.Librarian" in modules
        assert "EmptyX.Theme" in modules
        assert "EmptyX.EXVS" in modules
        assert "EmptyX.AgentSDK" in modules
    
    def test_formatting_includes_header(self, temp_rules_dir):
        """Test that formatting includes clear headers"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold")
        
        assert "CONTEXT-AWARE RULES" in context
        assert "Governance System" in context
        assert "=" in context  # Should have separators
    
    def test_formatting_numbered_list(self, temp_rules_dir):
        """Test that rules are formatted as numbered list"""
        injector = ContextInjector(temp_rules_dir)
        
        context = injector.inject_for_task("scaffold")
        
        # Should have numbered items
        assert "1." in context
        assert "2." in context
    
    def test_no_duplicate_rules(self, temp_rules_dir):
        """Test that identical rule strings are filtered out"""
        injector = ContextInjector(temp_rules_dir)
        
        # The set-based deduplication should prevent exact duplicate strings
        # Note: "Verb-Noun" can appear in multiple DIFFERENT rules (which is fine)
        # What we want to prevent is the same rule string appearing twice
        context = injector.inject_for_task("scaffold")
        
        # Split into lines and check for exact duplicate lines
        lines = [line.strip() for line in context.split('\n') if line.strip() and line[0].isdigit()]
        unique_lines = set(lines)
        
        # All lines should be unique
        assert len(lines) == len(unique_lines), f"Found duplicate rules: {lines}"
    
    def test_empty_rules_dir(self):
        """Test behavior with non-existent rules directory"""
        temp_dir = Path(tempfile.mkdtemp())
        temp_dir.rmdir()  # Remove it
        
        injector = ContextInjector(temp_dir)
        
        # Should still work with hardcoded rules
        context = injector.inject_for_task("scaffold")
        
        assert "Verb-Noun" in context
        assert len(context) > 0


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
