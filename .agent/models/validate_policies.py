#!/usr/bin/env python3
"""
Validator for model-policies.json
Tests that the governance policies file is valid and loadable
"""

import json
import sys
from pathlib import Path
from typing import Dict, Any, List

class PolicyValidator:
    """Validates model-policies.json structure and content"""
    
    REQUIRED_FIELDS = [
        "display_name",
        "strictness_tier",
        "governance_tier",
        "enforcement_level",
        "validators",
        "auto_retry",
        "behavioral_notes"
    ]
    
    VALID_TIERS = ["ultra-strict", "moderate-strict", "guided"]
    VALID_ENFORCEMENT = ["maximum", "medium", "low", "minimal"]
    
    def __init__(self, policy_file: Path):
        self.policy_file = policy_file
        self.errors: List[str] = []
        self.warnings: List[str] = []
    
    def validate(self) -> bool:
        """Run all validations"""
        
        # Test 1: File exists
        if not self.policy_file.exists():
            self.errors.append(f"Policy file not found: {self.policy_file}")
            return False
        
        # Test 2: Valid JSON
        try:
            with open(self.policy_file, 'r', encoding='utf-8') as f:
                data = json.load(f)
        except json.JSONDecodeError as e:
            self.errors.append(f"Invalid JSON: {e}")
            return False
        
        # Test 3: Has required top-level keys
        if "models" not in data:
            self.errors.append("Missing 'models' key")
            return False
        
        if "default_policy" not in data:
            self.warnings.append("Missing 'default_policy' - recommended for unknown models")
        
        # Test 4: Validate each model policy
        models = data.get("models", {})
        for model_name, policy in models.items():
            self._validate_policy(model_name, policy)
        
        # Test 5: Validate default policy
        if "default_policy" in data:
            self._validate_policy("default_policy", data["default_policy"])
        
        return len(self.errors) == 0
    
    def _validate_policy(self, model_name: str, policy: Dict[str, Any]):
        """Validate a single model policy"""
        
        # Check required fields
        for field in self.REQUIRED_FIELDS:
            if field not in policy:
                self.errors.append(f"{model_name}: Missing required field '{field}'")
        
        # Validate strictness tier
        if policy.get("strictness_tier") not in self.VALID_TIERS:
            self.errors.append(
                f"{model_name}: Invalid strictness_tier '{policy.get('strictness_tier')}'. "
                f"Must be one of: {self.VALID_TIERS}"
            )
        
        # Validate enforcement level
        if policy.get("enforcement_level") not in self.VALID_ENFORCEMENT:
            self.errors.append(
                f"{model_name}: Invalid enforcement_level '{policy.get('enforcement_level')}'. "
                f"Must be one of: {self.VALID_ENFORCEMENT}"
            )
        
        # Validate validators structure
        validators = policy.get("validators", {})
        if not isinstance(validators.get("mandatory"), list):
            self.errors.append(f"{model_name}: validators.mandatory must be a list")
        if not isinstance(validators.get("recommended"), list):
            self.errors.append(f"{model_name}: validators.recommended must be a list")
        
        # Validate auto_retry structure
        auto_retry = policy.get("auto_retry", {})
        if not isinstance(auto_retry.get("enabled"), bool):
            self.errors.append(f"{model_name}: auto_retry.enabled must be boolean")
        if not isinstance(auto_retry.get("max_attempts"), int):
            self.errors.append(f"{model_name}: auto_retry.max_attempts must be integer")
    
    def print_results(self):
        """Print validation results"""
        if self.errors:
            print("[X] VALIDATION FAILED")
            print("\nErrors:")
            for error in self.errors:
                print(f"  - {error}")
        else:
            print("[OK] VALIDATION PASSED")
        
        if self.warnings:
            print("\nWarnings:")
            for warning in self.warnings:
                print(f"  [!] {warning}")
        
        return len(self.errors) == 0


def test_load_policies(policy_file: Path) -> bool:
    """Test that policies can be loaded and parsed"""
    try:
        with open(policy_file, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        models = data.get("models", {})
        print(f"\n[INFO] Loaded {len(models)} model policies:")
        for model_name, policy in models.items():
            tier = policy.get("governance_tier", "Unknown")
            enforcement = policy.get("enforcement_level", "Unknown")
            print(f"  - {model_name}: {tier} ({enforcement} enforcement)")
        
        return True
    except Exception as e:
        print(f"[X] Failed to load policies: {e}")
        return False


def main():
    """Main validation entry point"""
    # Find policy file
    script_dir = Path(__file__).parent
    policy_file = script_dir / "model-policies.json"
    
    print("=" * 60)
    print("Model Policies Validator")
    print("=" * 60)
    print(f"\nValidating: {policy_file}")
    
    # Run validation
    validator = PolicyValidator(policy_file)
    is_valid = validator.validate()
    validator.print_results()
    
    # Test loading
    if is_valid:
        print("\n" + "=" * 60)
        test_load_policies(policy_file)
    
    # Exit code
    sys.exit(0 if is_valid else 1)


if __name__ == "__main__":
    main()
