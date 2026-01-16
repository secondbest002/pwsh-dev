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
    Injects context-aware rules for agent queries (Cortex Gen 2)
    """

    def __init__(self, agent_root: Path, policies_file: Optional[Path] = None):
        """
        Initialize context injector (Cortex Gen 2)
        
        Args:
            agent_root: Path to .agent directory root
            policies_file: Optional path to model-policies.json
        """
        self.agent_root = Path(agent_root)
        self.protocols_dir = self.agent_root / "protocols"
        self.policies_file = policies_file
        
        # Rule cache
        self._universal_rules: List[str] = []
        self._task_rules: Dict[str, List[str]] = {}
        self._module_rules: Dict[str, List[str]] = {}
        self._model_policies: Dict = {}
        
        # Load rules from PROTOCOLS (New SOT)
        self._load_protocols()
        if self.policies_file:
            self._load_policies()
            
        # Initialize hardcoded task maps (fallback)
        self._init_task_maps()
    
    def _init_task_maps(self):
        self._task_rules = {
            "scaffold": ["Separate Logic (Internal), Public Functions (API), Private Functions (Helpers)", "Follow Verb-Noun naming convention strict"],
            "debug": ["Use sequential-thinking for root cause analysis", "Never silent failures - use robust try/catch blocks"],
            "enhance": ["Maintain architectural consistency", "Add comprehensive tests for new features"],
            "test": ["Use Pester 5 framework", "Use It blocks, Mock for dependencies, Should assertions"],
            "audit": ["Use PSScriptAnalyzer for static analysis", "Check for Write-Host violations (use EXVS)"],
            "optimize": ["Profile before optimizing", "Use hashtables for lookups"]
        }
    
    def _load_protocols(self):
        """Load rules from .agent/protocols/governance/*.md"""
        if not self.protocols_dir.exists():
            return
            
        gov_dir = self.protocols_dir / "governance"
        
        # 1. Core Principles
        core_file = gov_dir / "00-core-principles.md"
        if core_file.exists():
            self._universal_rules.extend(self._extract_critical_rules(core_file))
            
        # 2. Interaction Protocols
        inter_file = gov_dir / "20-interaction-protocols.md"
        if inter_file.exists():
            self._universal_rules.extend(self._extract_critical_rules(inter_file))

    def _extract_critical_rules(self, rule_file: Path) -> List[str]:
        """Extract critical rules from markdown file"""
        rules = []
        try:
            content = rule_file.read_text(encoding='utf-8')
            # Look for "CRITICAL", "MUST", or "MANDATORY" followed by text until newline
            # Ignore headers (lines starting with #)
            critical_pattern = r'^(?:CRITICAL|MUST|MANDATORY)[:\s]+(.+?)$'
            matches = re.findall(critical_pattern, content, re.IGNORECASE | re.MULTILINE)
            rules.extend([m.strip() for m in matches if m.strip()])
            
            # Extract bullet points that are entirely bolded, e.g., "- **Rule Name**: Description"
            # We want the Rule Name + Description
            bold_bullet_pattern = r'^\s*-\s*\*\*(.+?)\*\*[:\s]*(.*)$'
            matches = re.findall(bold_bullet_pattern, content, re.MULTILINE)
            # Combine the bold part and the description
            for bold, desc in matches[:3]: # Top 3
                cleaned = f"{bold}: {desc}".strip()
                rules.append(cleaned)

        except Exception:
            pass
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
            pass

    def _scan_for_style(self, current_module: str) -> List[str]:
        """
        Cortex Style Mimicry: Find relevant local files and extract patterns.
        """
        style_snippets = []
        try:
            # Assume 2 levels up from .agent is project root
            project_root = self.agent_root.parent
            
            # Simple keyword match
            keywords = current_module.split('.') if current_module else []
            candidates = []
            
            for p in project_root.rglob("*.ps1"):
                if "EmptyX.AgentSDK" in str(p): continue # Skip SDK itself
                
                score = 0
                for k in keywords:
                    if k.lower() in p.name.lower():
                        score += 5
                candidates.append((score, p))
            
            # Sort by relevance
            candidates.sort(key=lambda x: x[0], reverse=True)
            top_files = [c[1] for c in candidates[:2]] # Top 2 files
            
            for f in top_files:
                content = f.read_text(encoding='utf-8', errors='ignore')
                lines = content.splitlines()
                # Extract first non-comment/whitespace line (Pattern check)
                for line in lines[:20]:
                    if line.strip() and not line.strip().startswith('#'):
                        style_snippets.append(f"From {f.name}: {line.strip()}")
                        break
        except Exception:
            pass # Fail gracefully
            
        return style_snippets

    def inject_for_task(
        self,
        task_type: str,
        current_module: Optional[str] = None,
        model: str = "gemini-3-flash"
    ) -> str:
        """Generate context-aware rule injection with Style Mimicry"""
        rules: Set[str] = set()
        
        # 1. Universal Protocol Rules
        if self._universal_rules:
            rules.update(self._universal_rules[:3])
            
        # 2. Task Rules
        if task_type in self._task_rules:
            rules.update(self._task_rules[task_type])
            
        # 3. Cortex Style Mimicry (Dynamic)
        if current_module:
            style_examples = self._scan_for_style(current_module)
            for ex in style_examples:
                rules.add(f"STYLE REFERENCE: {ex}")
        
        model_hints = self._get_model_hints(model)
        if model_hints:
            rules.update(model_hints)
            
        return self._format_injection(list(rules))

    def _get_model_hints(self, model: str) -> List[str]:
        hints = []
        model_lower = model.lower()
        if "flash" in model_lower:
            hints.append("CRITICAL: You are Gemini Flash. You MUST use sequential-thinking (min 4 thoughts).")
        # Add System 2 Prompt
        hints.append("SYSTEM 2: First write a <thinking> block, then the code.")
        return hints
    
    def _format_injection(self, rules: List[str]) -> str:
        if not rules: return ""
        header = "=" * 60
        formatted = [header, "CORTEX GEN 2 CONTEXT (Protocols + Style Mimicry)", header, ""]
        for i, rule in enumerate(rules, 1):
            formatted.append(f"{i}. {rule}")
        formatted.append("")
        formatted.append(header)
        return "\n".join(formatted)


# CLI interface for testing
if __name__ == "__main__":
    import sys
    import io
    
    # Force UTF-8 stdout for Windows
    if sys.platform == "win32":
        sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

    from argparse import ArgumentParser
    
    parser = ArgumentParser(description="Cortex Gen 2 Injection CLI")
    parser.add_argument("--task-type", required=True, help="Task type")
    parser.add_argument("--module", help="Module logic to mimic")
    parser.add_argument("--model", default="gemini-3-flash", help="Model name")
    parser.add_argument("--agent-root", default=".agent", help="Agent root directory")
    parser.add_argument("--policies-file", help="Model policies JSON file")
    
    args = parser.parse_args()
    
    # Initialize injector
    agent_root = Path(args.agent_root)
    policies_file = Path(args.policies_file) if args.policies_file else None
    
    injector = ContextInjector(agent_root, policies_file)
    
    # Generate context
    context = injector.inject_for_task(
        task_type=args.task_type,
        current_module=args.module,
        model=args.model
    )
    
    print(context)
