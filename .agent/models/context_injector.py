"""
Context Injector - Dynamic Rule Injection System (Cortex Gen 3)
Injects active enforcement rules based on task complexity, module, and model.
"""

from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple
import json
import re

class ContextInjector:
    """
    Injects context-aware rules for agent queries (Cortex Gen 3).
    Now features Complexity Detection and Active MCP Enforcement.
    """

    def __init__(self, agent_root: Path, policies_file: Optional[Path] = None):
        """
        Initialize context injector (Cortex Gen 3)
        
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
        """Initialize base rules per task type"""
        self._task_rules = {
            "scaffold": [
                "Separate Logic (Internal), Public Functions (API), Private Functions (Helpers)", 
                "Follow Verb-Noun naming convention strict"
            ],
            "debug": [
                "Use sequential-thinking for root cause analysis", 
                "Never silent failures - use robust try/catch blocks"
            ],
            "enhance": [
                "Maintain architectural consistency", 
                "Add comprehensive tests for new features"
            ],
            "test": [
                "Use Pester 5 framework", 
                "Use It blocks, Mock for dependencies, Should assertions"
            ],
            "audit": [
                "Use PSScriptAnalyzer for static analysis", 
                "Check for Write-Host violations (use EXVS)"
            ],
            "optimize": [
                "Profile before optimizing", 
                "Use hashtables for lookups"
            ]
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
            critical_pattern = r'^(?:CRITICAL|MUST|MANDATORY)[:\s]+(.+?)$'
            matches = re.findall(critical_pattern, content, re.IGNORECASE | re.MULTILINE)
            rules.extend([m.strip() for m in matches if m.strip()])
            
            # Extract bullet points that are entirely bolded, e.g., "- **Rule Name**: Description"
            bold_bullet_pattern = r'^\s*-\s*\*\*(.+?)\*\*[:\s]*(.*)$'
            matches = re.findall(bold_bullet_pattern, content, re.MULTILINE)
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
        """Cortex Style Mimicry: Find relevant local files and extract patterns."""
        style_snippets = []
        try:
            project_root = self.agent_root.parent
            keywords = current_module.split('.') if current_module else []
            candidates = []
            
            for p in project_root.rglob("*.ps1"):
                if "EmptyX.AgentSDK" in str(p): continue
                
                score = 0
                for k in keywords:
                    if k.lower() in p.name.lower():
                        score += 5
                candidates.append((score, p))
            
            candidates.sort(key=lambda x: x[0], reverse=True)
            top_files = [c[1] for c in candidates[:2]]
            
            for f in top_files:
                content = f.read_text(encoding='utf-8', errors='ignore')
                lines = content.splitlines()
                for line in lines[:20]:
                    if line.strip() and not line.strip().startswith('#'):
                        style_snippets.append(f"From {f.name}: {line.strip()}")
                        break
        except Exception:
            pass
        return style_snippets

    def _detect_complexity(self, task_type: str, args_context: str = "") -> Tuple[str, List[str]]:
        """
        Analyze task complexity to determine enforcement level.
        Returns (ComplexityLevel, MandatoryInstructions)
        """
        high_complexity_tasks = {"enhance", "debug", "optimize", "scaffold"}
        high_complexity_keywords = [
            "architecture", "design", "refactor", "complex", "root cause", 
            "analysis", "verify", "secure", "migrate", "integration"
        ]
        
        # Default
        level = "NORMAL"
        instructions = []
        
        # Check Task Type
        if task_type in high_complexity_tasks:
            level = "HIGH"
            
        # Check Keywords in context (simulated check)
        # In a full tailored integration, we'd pass the full user prompt here. 
        # For now, we assume task_type is the primary signal.
        
        if level == "HIGH":
            instructions = [
                "CRITICAL: HIGH COMPLEXITY DETECTED.",
                "1. You MUST use 'sequential-thinking' (min 6 steps) BEFORE writing code.",
                "2. Do not assume APIs or paths. Use 'list_dir' or 'search_web'/'perplexity-ask' if unsure.",
                "3. PLAN -> THINK -> CODE -> VERIFY."
            ]
        
        return level, instructions

    def _get_resource_enforcements(self, task_type: str) -> List[str]:
        """Return specific MCP tool mandates based on task."""
        enforcements = []
        
        if task_type == "debug":
            enforcements.append("MANDATORY: Use 'sequential-thinking' to form failure hypotheses.")
            
        if task_type == "scaffold" or task_type == "enhance":
             enforcements.append("MANDATORY: Check '.agent/lessons' for architectural patterns.")
             
        if task_type == "audit":
             enforcements.append("MANDATORY: Use 'default_api:run_command' with PSScriptAnalyzer.")
             
        return enforcements

    def inject_for_task(
        self,
        task_type: str,
        current_module: Optional[str] = None,
        model: str = "gemini-3-flash"
    ) -> str:
        """Generate context-aware rule injection with Style Mimicry and Complexity Analysis"""
        rules: Set[str] = set()
        active_workflow_rules = []
        fatigue_warning = []

        # 0. Agent State Check (Active Workflow & Fatigue)
        try:
            sys.path.insert(0, str(self.agent_root / "sdk"))
            from AgentSDK import AgentSDK
            sdk = AgentSDK()
            session_data = sdk.session_get()
            
            if session_data.get("success"):
                session = session_data.get("session", {})
                
                # Check Fatigue
                turn_count = session.get("turn_count", 0)
                max_turns = session.get("max_turns", 25)
                if turn_count >= max_turns:
                    fatigue_warning.append(f"CRITICAL: SESSION FATIGUE DETECTED (Turn {turn_count}/{max_turns}).")
                    fatigue_warning.append("STOP WORKING. Suggest '/wrap-up' and '/init-session' to preserve context.")
                elif turn_count >= (max_turns * 0.8):
                    fatigue_warning.append(f"WARNING: Session approaching limit (Turn {turn_count}/{max_turns}). Wrap up soon.")
                
                # Check Active Workflow
                workflow_name = session.get("active_workflow")
                step_num = session.get("current_workflow_step", 0)
                
                if workflow_name:
                    active_workflow_rules.append(f"ACTIVE WORKFLOW: {workflow_name.upper()} (Step {step_num})")
                    # In a full implementation, we would load workflow_definitions.json here
                    # and inject the specific step instruction.
                    active_workflow_rules.append(f"You MUST execute Step {step_num} logic.")
                    
        except Exception:
            pass # Fail gracefully if SDK issue
        
        # 1. Complexity Analysis
        complexity_level, complexity_rules = self._detect_complexity(task_type)
        
        # 2. Universal Protocol Rules
        if self._universal_rules:
            rules.update(self._universal_rules[:3])
            
        # 3. Task Rules
        if task_type in self._task_rules:
            rules.update(self._task_rules[task_type])
            
        # 4. Resource/MCP Enforcements (New in Cortex Gen 3)
        resource_rules = self._get_resource_enforcements(task_type)
        rules.update(resource_rules)

        # 5. Cortex Style Mimicry
        if current_module:
            style_examples = self._scan_for_style(current_module)
            for ex in style_examples:
                rules.add(f"STYLE REFERENCE: {ex}")
        
        # 6. Model Specific Hints
        model_hints = self._get_model_hints(model, complexity_level)
        if model_hints:
            rules.update(model_hints)
            
        # Format the final block
        return self._format_injection(list(rules), complexity_rules, complexity_level, active_workflow_rules, fatigue_warning)

    def _get_model_hints(self, model: str, complexity_level: str) -> List[str]:
        hints = []
        model_lower = model.lower()
        
        is_flash = "flash" in model_lower
        
        if is_flash:
            hints.append(f"MODEL INFO: You are {model} (High Speed, needs strictness).")
            if complexity_level == "HIGH":
                hints.append("STRICT MODE: Do NOT skip thinking steps. Rushing will cause failure.")
        
        hints.append("SYSTEM 2: First write a <thinking> block (or tool call), then the code.")
        return hints
    
    def _format_injection(
        self, 
        rules: List[str], 
        complexity_rules: List[str], 
        level: str,
        workflow_rules: List[str] = None,
        fatigue_rules: List[str] = None
    ) -> str:
        if not any([rules, complexity_rules, workflow_rules, fatigue_rules]): return ""
        
        header_marker = "=" * 60
        title = f"CORTEX GEN 3 CONTEXT [Mode: {level}]"
        
        formatted = [header_marker, title, header_marker]
        
        # 1. FATIGUE WARNINGS (Top Priority)
        if fatigue_rules:
            formatted.append("")
            formatted.append("!!! SYSTEM ALERT: SESSION HEALTH !!!")
            for r in fatigue_rules:
                formatted.append(r)
            formatted.append("-" * 30)

        # 2. ACTIVE WORKFLOW (Second Priority)
        if workflow_rules:
            formatted.append("")
            formatted.append(">>> ACTIVE WORKFLOW ENGINE <<<")
            for r in workflow_rules:
                formatted.append(r)
            formatted.append("-" * 30)
        
        # 3. High Priority Complexity Rules
        if complexity_rules:
            formatted.append("")
            formatted.append("!!! ACTIVE ENFORCEMENT !!!")
            for r in complexity_rules:
                formatted.append(r)
            formatted.append("-" * 30)

        # 4. General Rules
        formatted.append("")
        formatted.append("PROTOCOLS & STANDARDS:")
        for i, rule in enumerate(rules, 1):
            formatted.append(f"{i}. {rule}")
            
        formatted.append("")
        formatted.append(header_marker)
        return "\n".join(formatted)


# CLI interface for testing
if __name__ == "__main__":
    import sys
    import io
    from argparse import ArgumentParser
    
    # Force UTF-8 stdout for Windows if not properly set
    # if sys.platform == "win32":
    #     try:
    #         sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')
    #     except Exception:
    #         pass

    parser = ArgumentParser(description="Cortex Gen 3 Injection CLI")
    parser.add_argument("--task-type", required=True, help="Task type (debug, scaffold, etc)")
    parser.add_argument("--module", help="Module logic to mimic")
    parser.add_argument("--model", default="gemini-3-flash", help="Model name")
    parser.add_argument("--agent-root", default=".agent", help="Agent root directory")
    
    args = parser.parse_args()
    
    # Initialize implementation
    agent_root = Path(args.agent_root)
    # Basic path check for testing locally if run from different dir
    if not agent_root.exists() and Path("d:/PowerShell/.agent").exists():
        agent_root = Path("d:/PowerShell/.agent")

    injector = ContextInjector(agent_root)
    
    context = injector.inject_for_task(
        task_type=args.task_type,
        current_module=args.module,
        model=args.model
    )
    
    print(context)
