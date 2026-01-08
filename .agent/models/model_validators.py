"""
Model Validators - Runtime Compliance Checking System
Validates agent output for governance compliance before presenting to user
"""

from dataclasses import dataclass, field
from typing import Dict, List, Optional, Callable
from abc import ABC, abstractmethod
import re


@dataclass
class ValidationResult:
    """Result of a validation check"""
    passed: bool
    violations: List[str] = field(default_factory=list)
    severity: str = "LOW"  # HIGH, MEDIUM, LOW
    auto_fix_hint: Optional[str] = None
    validator_name: str = ""
    
    def to_dict(self) -> dict:
        """Convert to dictionary for JSON serialization"""
        return {
            "passed": self.passed,
            "violations": self.violations,
            "severity": self.severity,
            "auto_fix_hint": self.auto_fix_hint,
            "validator_name": self.validator_name
        }


class ValidatorBase(ABC):
    """Abstract base class for all validators"""
    
    name: str = "BaseValidator"
    description: str = "Base validator"
    severity: str = "MEDIUM"
    
    @abstractmethod
    def validate(self, code: str, **context) -> ValidationResult:
        """
        Validate code for compliance
        
        Args:
            code: The code string to validate
            **context: Additional context (e.g., module name)
        
        Returns:
            ValidationResult with pass/fail and violations
        """
        pass
    
    def _create_result(
        self, 
        passed: bool, 
        violations: List[str] = None,
        auto_fix_hint: str = None
    ) -> ValidationResult:
        """Helper to create validation result"""
        return ValidationResult(
            passed=passed,
            violations=violations or [],
            severity=self.severity,
            auto_fix_hint=auto_fix_hint,
            validator_name=self.name
        )


class VerbNounValidator(ValidatorBase):
    """Enforce PowerShell Verb-Noun naming convention"""
    
    name = "VerbNoun"
    description = "Validates PowerShell function names follow Verb-Noun convention"
    severity = "HIGH"
    
    # Standard PowerShell approved verbs
    APPROVED_VERBS = {
        # Common
        "Add", "Clear", "Close", "Copy", "Enter", "Exit", "Find", "Format",
        "Get", "Hide", "Join", "Lock", "Move", "New", "Open", "Optimize",
        "Pop", "Push", "Redo", "Remove", "Rename", "Reset", "Resize",
        "Search", "Select", "Set", "Show", "Skip", "Split", "Step",
        "Switch", "Undo", "Unlock", "Watch",
        # Communications
        "Connect", "Disconnect", "Read", "Receive", "Send", "Write",
        # Data
        "Backup", "Checkpoint", "Compare", "Compress", "Convert",
        "ConvertFrom", "ConvertTo", "Dismount", "Edit", "Expand",
        "Export", "Group", "Import", "Initialize", "Limit", "Merge",
        "Mount", "Out", "Publish", "Restore", "Save", "Sync", "Unpublish",
        "Update",
        # Diagnostic
        "Debug", "Measure", "Ping", "Repair", "Resolve", "Test", "Trace",
        # Lifecycle
        "Approve", "Assert", "Build", "Complete", "Confirm", "Deny",
        "Deploy", "Disable", "Enable", "Install", "Invoke", "Register",
        "Request", "Restart", "Resume", "Start", "Stop", "Submit",
        "Suspend", "Uninstall", "Unregister", "Wait",
        # Security
        "Block", "Grant", "Protect", "Revoke", "Unblock", "Unprotect",
        # Other
        "Use"
    }
    
    # Regex to extract function definitions
    FUNCTION_PATTERN = re.compile(
        r'^\s*function\s+([\w-]+)',
        re.MULTILINE | re.IGNORECASE
    )
    
    def validate(self, code: str, **context) -> ValidationResult:
        """Validate all function names follow Verb-Noun convention"""
        violations = []
        
        # Extract all function definitions
        functions = self.FUNCTION_PATTERN.findall(code)
        
        for func_name in functions:
            # Skip private functions (starting with underscore is allowed internally)
            if func_name.startswith('_'):
                continue
            
            # Check for hyphen (Verb-Noun separator)
            if '-' not in func_name:
                violations.append(
                    f"Function '{func_name}' missing Verb-Noun format (no hyphen)"
                )
                continue
            
            # Extract verb
            parts = func_name.split('-', 1)
            verb = parts[0]
            
            # Check if verb is approved (case-insensitive via title case)
            verb_normalized = verb.title()
            if verb_normalized not in self.APPROVED_VERBS:
                violations.append(
                    f"Function '{func_name}' uses unapproved verb '{verb}'"
                )
        
        return self._create_result(
            passed=len(violations) == 0,
            violations=violations,
            auto_fix_hint="Use Get-Verb to see approved PowerShell verbs"
        )


class EXVSEnforcementValidator(ValidatorBase):
    """Ensure EXVS Engine is used instead of Write-Host in designated modules"""
    
    name = "EXVS"
    description = "Validates EXVS Engine usage for visual output in EmptyX modules"
    severity = "MEDIUM"
    
    # Modules that require EXVS
    EXVS_MODULES = {
        "EmptyX.Downloader",
        "EmptyX.Librarian", 
        "EmptyX.Theme",
        "EmptyX.EXVS"
    }
    
    # Patterns to detect Write-Host usage
    WRITE_HOST_PATTERN = re.compile(
        r'Write-Host\s+',
        re.IGNORECASE
    )
    
    # Patterns to detect EXVS/Write-Serene usage
    EXVS_PATTERN = re.compile(
        r'(?:Write-Serene\w*|Invoke-EXVS)',
        re.IGNORECASE
    )
    
    # Pattern to detect suppression attributes
    SUPPRESSION_PATTERN = re.compile(
        r'\[Diagnostics\.CodeAnalysis\.SuppressMessage.*?PSAvoidUsingWriteHost',
        re.IGNORECASE | re.DOTALL
    )
    
    def validate(self, code: str, module: str = None, **context) -> ValidationResult:
        """Validate Write-Host is not used in EXVS-required modules"""
        
        # Only validate for designated modules
        if module not in self.EXVS_MODULES:
            return self._create_result(
                passed=True,
                violations=[],
                auto_fix_hint=None
            )
        
        violations = []
        
        # Check for Write-Host usage
        write_host_matches = self.WRITE_HOST_PATTERN.findall(code)
        
        if write_host_matches:
            # Check if there's a suppression attribute
            has_suppression = bool(self.SUPPRESSION_PATTERN.search(code))
            
            # Check if EXVS is also being used (might be legitimate mixed usage)
            has_exvs = bool(self.EXVS_PATTERN.search(code))
            
            if not has_suppression:
                count = len(write_host_matches)
                violations.append(
                    f"Found {count} Write-Host usage(s) in {module} - use EXVS (Write-Serene*) instead"
                )
                
                if not has_exvs:
                    violations.append(
                        "No Write-Serene* or Invoke-EXVS found - module should use EXVS Engine"
                    )
        
        return self._create_result(
            passed=len(violations) == 0,
            violations=violations,
            auto_fix_hint="Replace Write-Host with Write-SereneInfo/Warning/Success/Error or add SuppressMessage attribute"
        )


class ErrorHandlingValidator(ValidatorBase):
    """Validate robust error handling in PowerShell functions"""
    
    name = "ErrorHandling"
    description = "Validates functions have proper error handling with try/catch"
    severity = "MEDIUM"
    
    # Pattern to detect function definitions with their body
    FUNCTION_BODY_PATTERN = re.compile(
        r'function\s+([\w-]+)\s*(?:\([^)]*\))?\s*\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}',
        re.MULTILINE | re.IGNORECASE | re.DOTALL
    )
    
    # Pattern to detect try/catch blocks
    TRY_CATCH_PATTERN = re.compile(
        r'try\s*\{[^}]*\}\s*catch',
        re.IGNORECASE | re.DOTALL
    )
    
    # Pattern to detect risky operations that should have error handling
    RISKY_OPERATIONS = re.compile(
        r'(?:Invoke-WebRequest|Invoke-RestMethod|Get-Content|Set-Content|'
        r'Remove-Item|New-Item|Copy-Item|Move-Item|'
        r'Start-Process|Invoke-Expression|'
        r'\$\w+\.Invoke\(|\.GetResponse\(\))',
        re.IGNORECASE
    )
    
    # Pattern to detect empty catch blocks (silent failures)
    EMPTY_CATCH_PATTERN = re.compile(
        r'catch\s*(?:\[[^\]]+\])?\s*\{\s*\}',
        re.IGNORECASE
    )
    
    def validate(self, code: str, **context) -> ValidationResult:
        """Validate error handling in functions"""
        violations = []
        
        # Find all functions with their bodies
        functions = self.FUNCTION_BODY_PATTERN.findall(code)
        
        for func_name, func_body in functions:
            # Check for risky operations
            has_risky_ops = bool(self.RISKY_OPERATIONS.search(func_body))
            
            if has_risky_ops:
                # Check for try/catch
                has_try_catch = bool(self.TRY_CATCH_PATTERN.search(func_body))
                
                if not has_try_catch:
                    violations.append(
                        f"Function '{func_name}' has risky operations without try/catch"
                    )
        
        # Check for empty catch blocks (silent failures)
        empty_catches = self.EMPTY_CATCH_PATTERN.findall(code)
        if empty_catches:
            violations.append(
                f"Found {len(empty_catches)} empty catch block(s) - avoid silent failures"
            )
        
        return self._create_result(
            passed=len(violations) == 0,
            violations=violations,
            auto_fix_hint="Wrap risky operations in try/catch with meaningful error handling"
        )


# =============================================================================
# Validator Registry
# =============================================================================

class ValidatorRegistry:
    """Registry for all available validators"""
    
    def __init__(self):
        self._validators: Dict[str, ValidatorBase] = {}
        self._register_defaults()
    
    def _register_defaults(self):
        """Register default validators"""
        self.register(VerbNounValidator())
        self.register(EXVSEnforcementValidator())
        self.register(ErrorHandlingValidator())
    
    def register(self, validator: ValidatorBase):
        """Register a validator"""
        self._validators[validator.name] = validator
    
    def get(self, name: str) -> Optional[ValidatorBase]:
        """Get a validator by name"""
        return self._validators.get(name)
    
    def list_validators(self) -> List[str]:
        """List all registered validator names"""
        return list(self._validators.keys())
    
    def validate_all(
        self, 
        code: str, 
        validators: List[str] = None,
        **context
    ) -> List[ValidationResult]:
        """
        Run multiple validators on code
        
        Args:
            code: Code to validate
            validators: List of validator names (None = all)
            **context: Additional context for validators
        
        Returns:
            List of ValidationResult objects
        """
        results = []
        
        validator_names = validators or self.list_validators()
        
        for name in validator_names:
            validator = self.get(name)
            if validator:
                result = validator.validate(code, **context)
                results.append(result)
        
        return results
    
    def get_combined_result(
        self,
        code: str,
        validators: List[str] = None,
        **context
    ) -> ValidationResult:
        """
        Run validators and combine into single result
        
        Returns:
            Combined ValidationResult with all violations
        """
        results = self.validate_all(code, validators, **context)
        
        all_violations = []
        max_severity = "LOW"
        severity_order = {"LOW": 0, "MEDIUM": 1, "HIGH": 2}
        
        for result in results:
            all_violations.extend(result.violations)
            if severity_order.get(result.severity, 0) > severity_order.get(max_severity, 0):
                max_severity = result.severity
        
        return ValidationResult(
            passed=len(all_violations) == 0,
            violations=all_violations,
            severity=max_severity,
            auto_fix_hint="Fix violations and re-validate",
            validator_name="Combined"
        )


# Global registry instance
VALIDATORS = ValidatorRegistry()


# =============================================================================
# CLI Interface
# =============================================================================

if __name__ == "__main__":
    import sys
    import json
    from argparse import ArgumentParser
    
    parser = ArgumentParser(description="Model Validators CLI")
    parser.add_argument("--code-file", required=True, help="Path to code file to validate")
    parser.add_argument("--validators", help="Comma-separated validator names")
    parser.add_argument("--module", help="Module name for context")
    parser.add_argument("--json", action="store_true", help="Output as JSON")
    
    args = parser.parse_args()
    
    # Read code file
    try:
        with open(args.code_file, 'r', encoding='utf-8') as f:
            code = f.read()
    except Exception as e:
        print(f"[X] Failed to read file: {e}")
        sys.exit(1)
    
    # Parse validators
    validators = None
    if args.validators:
        validators = [v.strip() for v in args.validators.split(',')]
    
    # Run validation
    result = VALIDATORS.get_combined_result(
        code,
        validators=validators,
        module=args.module
    )
    
    # Output
    if args.json:
        print(json.dumps(result.to_dict(), indent=2))
    else:
        if result.passed:
            print("[OK] All validations passed")
        else:
            print("[X] Validation FAILED")
            print(f"Severity: {result.severity}")
            print("\nViolations:")
            for v in result.violations:
                print(f"  - {v}")
            if result.auto_fix_hint:
                print(f"\nHint: {result.auto_fix_hint}")
    
    sys.exit(0 if result.passed else 1)
