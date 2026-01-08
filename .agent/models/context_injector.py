"""
Context Injector - Dynamic Rule Injection System
Injects relevant rules based on task type, module context, and model
"""

from pathlib import Path
from typing import Dict, List, Optional, Set
import json
import re


class ContextInjector:
    """
    Injects context-aware rules for agent queries
    
    Reduces cognitive load by injecting only relevant rules based on:
    - Task type (scaffold, debug, enhance, etc.)
    - Current module (EmptyX.Downloader, EmptyX.Librarian, etc.)
    - Model being used (Gemini Flash, Claude, etc.)
    """
    
    def __init__(self, rules_dir: Path, policies_file: Optional[Path] = None):
        """
        Initialize context injector
        
        Args:
            rules_dir: Path to .agent/rules directory
            policies_file: Optional path to model-policies.json
        """
        self.rules_dir = Path(rules_dir)
        self.policies_file = policies_file
        
        # Rule cache
        self._universal_rules: List[str] = []
        self._task_rules: Dict[str, List[str]] = {}
        self._module_rules: Dict[str, List[str]] = {}
        self._model_policies: Dict = {}
        
        # Load rules
        self._load_rules()
        if self.policies_file:
            self._load_policies()
    
    def _load_rules(self):
        """Load rules from .agent/rules/*.md files"""
        if not self.rules_dir.exists():
            return
        
        # Universal rules (from 00-core-persona.md)
        core_file = self.rules_dir / "00-core-persona.md"
        if core_file.exists():
            self._universal_rules.extend(self._extract_critical_rules(core_file))
        
        # PowerShell standards (from 10-powershell-standards.md)
        ps_file = self.rules_dir / "10-powershell-standards.md"
        if ps_file.exists():
            self._universal_rules.extend(self._extract_critical_rules(ps_file))
        
        # Task-specific rules mapping
        self._task_rules = {
            "scaffold": [
                "Use Enterprise scaffolding pattern",
                "Separate Logic (Internal), Public Functions (API), Private Functions (Helpers)",
                "Follow Verb-Noun naming convention strictly",
                "Implement robust error handling with try/catch blocks"
            ],
            "debug": [
                "Use sequential-thinking for root cause analysis",
                "Never silent failures - use robust try/catch blocks",
                "Provide meaningful custom error messages",
                "Check edge cases: null/empty input, service down, scale issues"
            ],
            "enhance": [
                "Maintain architectural consistency",
                "Follow existing patterns in the module",
                "Add comprehensive tests for new features",
                "Update documentation and examples"
            ],
            "test": [
                "Use Pester 5 framework",
                "Use It blocks, Mock for dependencies, Should assertions",
                "Cover critical paths with integration tests",
                "Test edge cases: null input, invalid data, boundary conditions"
            ],
            "audit": [
                "Use PSScriptAnalyzer for static analysis",
                "Check for Write-Host violations (use EXVS)",
                "Verify Verb-Noun compliance",
                "Ensure error handling is robust"
            ],
            "optimize": [
                "Profile before optimizing",
                "Focus on algorithmic improvements first",
                "Use hashtables for lookups (not linear search)",
                "Cache expensive operations where appropriate"
            ]
        }
        
        # Module-specific rules mapping
        self._module_rules = {
            "EmptyX.Downloader": [
                "Use EXVS Engine for output - NO Write-Host",
                "Implement Ghost Protocol for anti-ban delays",
                "Use Write-Serene* wrappers (Info/Warning/Success/Error)",
                "Integrate Invoke-EXVS for tables/panels/trees"
            ],
            "EmptyX.Librarian": [
                "Use EXVS Engine for output - NO Write-Host",
                "Integrate with LibrarianBrain for context",
                "Use Write-Serene* wrappers for user-facing output",
                "Cache Get-Command results for performance"
            ],
            "EmptyX.Theme": [
                "Use EXVS Engine for all visual output",
                "Follow Serene/Calm aesthetic (muted tones, low contrast)",
                "Use NerdFonts maximalist icons",
                "Ensure breathable whitespace in terminal output"
            ],
            "EmptyX.EXVS": [
                "Python Rich-based renderer",
                "Support renderers: table, panel, tree, syntax, chart, breakdown, dashboard",
                "Ensure Windows console compatibility (no emoji in print)",
                "Use UTF-8 encoding for file operations"
            ],
            "EmptyX.AgentSDK": [
                "Follow SDK design patterns",
                "Use Python type hints",
                "Comprehensive error handling",
                "Provide clear CLI interfaces"
            ]
        }
    
    def _extract_critical_rules(self, rule_file: Path) -> List[str]:
        """Extract critical rules from markdown file"""
        rules = []
        
        try:
            content = rule_file.read_text(encoding='utf-8')
            
            # Look for "CRITICAL" or "MUST" markers
            critical_pattern = r'(?:CRITICAL|MUST|MANDATORY)[:\s]+(.+?)(?:\n|$)'
            matches = re.findall(critical_pattern, content, re.IGNORECASE)
            rules.extend([m.strip() for m in matches if m.strip()])
            
            # Extract bullet points marked with emphasis
            emphasis_pattern = r'\*\*(.+?)\*\*'
            matches = re.findall(emphasis_pattern, content)
            rules.extend([m.strip() for m in matches[:3] if m.strip()])  # Top 3 emphasized
            
        except Exception:
            pass  # Silent failure - rules are optional
        
        return rules
    
    def _load_policies(self):
        """Load model policies from JSON"""
        if not self.policies_file or not self.policies_file.exists():
            return
        
        try:
            with open(self.policies_file, 'r', encoding='utf-8') as f:
                data = json.load(f)
                self._model_policies = data.get("models", {})
        except Exception:
            pass  # Silent failure - policies are optional
    
    def inject_for_task(
        self,
        task_type: str,
        current_module: Optional[str] = None,
        model: str = "gemini-3-flash"
    ) -> str:
        """
        Generate context-aware rule injection
        
        Args:
            task_type: Type of task (scaffold, debug, enhance, test, audit, optimize)
            current_module: Optional module name (e.g., "EmptyX.Downloader")
            model: Model identifier
        
        Returns:
            Formatted string of rules to inject
        """
        rules: Set[str] = set()
        
        # 1. Universal rules (always inject top 3)
        if self._universal_rules:
            rules.update(self._universal_rules[:3])
        
        # Always add Verb-Noun (critical)
        rules.add("CRITICAL: Use Verb-Noun naming convention for all PowerShell functions")
        
        # 2. Task-specific rules
        if task_type in self._task_rules:
            rules.update(self._task_rules[task_type])
        
        # 3. Module-specific rules
        if current_module and current_module in self._module_rules:
            rules.update(self._module_rules[current_module])
        
        # 4. Model-specific enforcement hints
        model_hints = self._get_model_hints(model)
        if model_hints:
            rules.update(model_hints)
        
        return self._format_injection(list(rules))
    
    def _get_model_hints(self, model: str) -> List[str]:
        """Get model-specific enforcement hints"""
        hints = []
        
        # Normalize model name
        model_lower = model.lower()
        
        # Gemini Flash needs extra enforcement
        if "flash" in model_lower:
            hints.append("CRITICAL: You are Gemini Flash. You MUST use sequential-thinking with minimum 4 thoughts.")
            hints.append("CRITICAL: Do NOT rush through phases. Wait for explicit 'Execute Phase X' command.")
            hints.append("CRITICAL: Use perplexity-ask for ALL external facts and post-2024 information.")
        
        # Gemini Pro (High/Low) needs perplexity for recent info
        elif "gemini" in model_lower and "pro" in model_lower:
            hints.append("IMPORTANT: Use perplexity-ask for post-2024 information (18% hallucination risk).")
            hints.append("IMPORTANT: Use sequential-thinking for architectural decisions (min 5 thoughts).")
        
        # Claude models are trusted but still get reminders
        elif "claude" in model_lower:
            if "opus" not in model_lower:
                hints.append("REMINDER: While you are reliable, still verify edge cases and error handling.")
        
        # GPT-OSS has knowledge cutoff
        elif "gpt-oss" in model_lower:
            hints.append("CRITICAL: June 2024 knowledge cutoff - use perplexity-ask for recent information.")
        
        return hints
    
    def _format_injection(self, rules: List[str]) -> str:
        """Format rules for injection"""
        if not rules:
            return ""
        
        header = "=" * 60
        formatted = [
            header,
            "CONTEXT-AWARE RULES (Injected by Governance System)",
            header,
            ""
        ]
        
        for i, rule in enumerate(rules, 1):
            formatted.append(f"{i}. {rule}")
        
        formatted.append("")
        formatted.append(header)
        
        return "\n".join(formatted)
    
    def get_task_types(self) -> List[str]:
        """Get available task types"""
        return list(self._task_rules.keys())
    
    def get_modules(self) -> List[str]:
        """Get available modules"""
        return list(self._module_rules.keys())


# CLI interface for testing
if __name__ == "__main__":
    import sys
    from argparse import ArgumentParser
    
    parser = ArgumentParser(description="Context Injector CLI")
    parser.add_argument("--task-type", required=True, help="Task type")
    parser.add_argument("--module", help="Module name")
    parser.add_argument("--model", default="gemini-3-flash", help="Model name")
    parser.add_argument("--rules-dir", default=".agent/rules", help="Rules directory")
    parser.add_argument("--policies-file", help="Model policies JSON file")
    
    args = parser.parse_args()
    
    # Initialize injector
    rules_dir = Path(args.rules_dir)
    policies_file = Path(args.policies_file) if args.policies_file else None
    
    injector = ContextInjector(rules_dir, policies_file)
    
    # Generate context
    context = injector.inject_for_task(
        task_type=args.task_type,
        current_module=args.module,
        model=args.model
    )
    
    print(context)
