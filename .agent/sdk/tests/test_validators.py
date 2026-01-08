"""
Unit tests for Model Validators
Tests VerbNounValidator, EXVSEnforcementValidator, ErrorHandlingValidator
"""

import pytest
from pathlib import Path
import sys

# Add parent directory to path for imports
sys.path.insert(0, str(Path(__file__).parent.parent.parent / "models"))

from model_validators import (
    ValidationResult,
    VerbNounValidator,
    EXVSEnforcementValidator,
    ErrorHandlingValidator,
    ValidatorRegistry,
    VALIDATORS
)


class TestValidationResult:
    """Tests for ValidationResult dataclass"""
    
    def test_default_values(self):
        """Test default values"""
        result = ValidationResult(passed=True)
        
        assert result.passed is True
        assert result.violations == []
        assert result.severity == "LOW"
        assert result.auto_fix_hint is None
    
    def test_to_dict(self):
        """Test JSON serialization"""
        result = ValidationResult(
            passed=False,
            violations=["Error 1", "Error 2"],
            severity="HIGH",
            auto_fix_hint="Fix it",
            validator_name="Test"
        )
        
        d = result.to_dict()
        
        assert d["passed"] is False
        assert len(d["violations"]) == 2
        assert d["severity"] == "HIGH"


class TestVerbNounValidator:
    """Tests for VerbNounValidator"""
    
    @pytest.fixture
    def validator(self):
        return VerbNounValidator()
    
    def test_valid_verb_noun_function(self, validator):
        """Test valid Verb-Noun function passes"""
        code = """
        function Get-MyData {
            param($Name)
            return $Name
        }
        """
        result = validator.validate(code)
        
        assert result.passed is True
        assert len(result.violations) == 0
    
    def test_multiple_valid_functions(self, validator):
        """Test multiple valid functions pass"""
        code = """
        function Get-User { }
        function Set-Config { }
        function New-Item { }
        function Remove-OldData { }
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_missing_hyphen(self, validator):
        """Test function without hyphen fails"""
        code = """
        function myFunction {
            return "test"
        }
        """
        result = validator.validate(code)
        
        assert result.passed is False
        assert len(result.violations) == 1
        assert "no hyphen" in result.violations[0].lower()
    
    def test_unapproved_verb(self, validator):
        """Test unapproved verb fails"""
        code = """
        function Fetch-Data {
            return "data"
        }
        """
        result = validator.validate(code)
        
        assert result.passed is False
        assert "unapproved verb" in result.violations[0].lower()
    
    def test_private_function_allowed(self, validator):
        """Test private functions (underscore) are allowed"""
        code = """
        function _privateHelper {
            return "internal"
        }
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_mixed_valid_invalid(self, validator):
        """Test mix of valid and invalid functions"""
        code = """
        function Get-Valid { }
        function badFunction { }
        function Set-AnotherValid { }
        """
        result = validator.validate(code)
        
        assert result.passed is False
        assert len(result.violations) == 1  # Only badFunction
    
    def test_case_insensitive(self, validator):
        """Test that function detection is case-insensitive"""
        code = """
        FUNCTION Get-Test { }
        Function set-config { }
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_severity_is_high(self, validator):
        """Test that severity is HIGH for this validator"""
        code = "function badName { }"
        result = validator.validate(code)
        
        assert result.severity == "HIGH"


class TestEXVSEnforcementValidator:
    """Tests for EXVSEnforcementValidator"""
    
    @pytest.fixture
    def validator(self):
        return EXVSEnforcementValidator()
    
    def test_exvs_module_with_write_host(self, validator):
        """Test Write-Host in EXVS module fails"""
        code = """
        function Show-Status {
            Write-Host "Status: OK"
        }
        """
        result = validator.validate(code, module="EmptyX.Downloader")
        
        assert result.passed is False
        assert "Write-Host" in result.violations[0]
    
    def test_exvs_module_with_write_serene(self, validator):
        """Test Write-Serene in EXVS module passes"""
        code = """
        function Show-Status {
            Write-SereneInfo "Status: OK"
        }
        """
        result = validator.validate(code, module="EmptyX.Downloader")
        
        assert result.passed is True
    
    def test_non_exvs_module_allowed(self, validator):
        """Test Write-Host in non-EXVS module passes"""
        code = """
        function Show-Status {
            Write-Host "Status: OK"
        }
        """
        result = validator.validate(code, module="SomeOtherModule")
        
        assert result.passed is True
    
    def test_no_module_specified(self, validator):
        """Test validation passes when no module specified"""
        code = """
        Write-Host "Hello"
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_suppression_attribute_allowed(self, validator):
        """Test suppression attribute allows Write-Host"""
        code = """
        [Diagnostics.CodeAnalysis.SuppressMessage('PSAvoidUsingWriteHost', '')]
        function Show-Status {
            Write-Host "Intentional"
        }
        """
        result = validator.validate(code, module="EmptyX.Downloader")
        
        assert result.passed is True
    
    def test_invoke_exvs_passes(self, validator):
        """Test Invoke-EXVS usage passes"""
        code = """
        function Show-Table {
            Invoke-EXVS -Type table -Data $data
        }
        """
        result = validator.validate(code, module="EmptyX.Librarian")
        
        assert result.passed is True
    
    def test_all_exvs_modules(self, validator):
        """Test all EXVS modules are validated"""
        code = "Write-Host 'test'"
        
        for module in ["EmptyX.Downloader", "EmptyX.Librarian", "EmptyX.Theme", "EmptyX.EXVS"]:
            result = validator.validate(code, module=module)
            assert result.passed is False, f"Module {module} should enforce EXVS"


class TestErrorHandlingValidator:
    """Tests for ErrorHandlingValidator"""
    
    @pytest.fixture
    def validator(self):
        return ErrorHandlingValidator()
    
    def test_risky_op_with_try_catch(self, validator):
        """Test risky operation with try/catch passes"""
        code = """
        function Get-WebContent {
            try {
                Invoke-WebRequest -Uri $url
            } catch {
                Write-Error "Failed: $_"
            }
        }
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_risky_op_without_try_catch(self, validator):
        """Test risky operation without try/catch fails"""
        code = """
        function Get-WebContent {
            Invoke-WebRequest -Uri $url
        }
        """
        result = validator.validate(code)
        
        assert result.passed is False
        assert "try/catch" in result.violations[0].lower()
    
    def test_empty_catch_block(self, validator):
        """Test empty catch block fails (silent failure)"""
        code = """
        function Do-Something {
            try {
                Get-Content $file
            } catch { }
        }
        """
        result = validator.validate(code)
        
        assert result.passed is False
        assert "empty catch" in result.violations[0].lower()
    
    def test_file_operations_need_handling(self, validator):
        """Test file operations need error handling"""
        code = """
        function Remove-OldFiles {
            Remove-Item $path -Force
        }
        """
        result = validator.validate(code)
        
        assert result.passed is False
    
    def test_safe_operations_pass(self, validator):
        """Test safe operations don't need try/catch"""
        code = """
        function Get-Status {
            $status = "OK"
            return $status
        }
        """
        result = validator.validate(code)
        
        assert result.passed is True
    
    def test_proper_catch_with_handler(self, validator):
        """Test catch with proper handler passes"""
        code = """
        function Save-Data {
            try {
                Set-Content -Path $file -Value $data
            } catch {
                Write-Warning "Failed to save: $_"
                throw
            }
        }
        """
        result = validator.validate(code)
        
        assert result.passed is True


class TestValidatorRegistry:
    """Tests for ValidatorRegistry"""
    
    def test_default_validators_registered(self):
        """Test default validators are registered"""
        registry = ValidatorRegistry()
        
        validators = registry.list_validators()
        
        assert "VerbNoun" in validators
        assert "EXVS" in validators
        assert "ErrorHandling" in validators
    
    def test_get_validator(self):
        """Test getting validator by name"""
        registry = ValidatorRegistry()
        
        validator = registry.get("VerbNoun")
        
        assert validator is not None
        assert isinstance(validator, VerbNounValidator)
    
    def test_get_nonexistent_validator(self):
        """Test getting non-existent validator returns None"""
        registry = ValidatorRegistry()
        
        validator = registry.get("NonExistent")
        
        assert validator is None
    
    def test_validate_all(self):
        """Test running all validators"""
        registry = ValidatorRegistry()
        code = """
        function Get-Data {
            Write-Host "test"
        }
        """
        
        results = registry.validate_all(code, module="EmptyX.Downloader")
        
        assert len(results) == 3  # VerbNoun, EXVS, ErrorHandling
    
    def test_validate_specific(self):
        """Test running specific validators only"""
        registry = ValidatorRegistry()
        code = "function badName { }"
        
        results = registry.validate_all(code, validators=["VerbNoun"])
        
        assert len(results) == 1
        assert results[0].validator_name == "VerbNoun"
    
    def test_combined_result(self):
        """Test combined result aggregation"""
        registry = ValidatorRegistry()
        code = """
        function badName {
            Write-Host "test"
        }
        """
        
        result = registry.get_combined_result(code, module="EmptyX.Downloader")
        
        assert result.passed is False
        assert len(result.violations) >= 2  # At least VerbNoun + EXVS
        assert result.severity == "HIGH"  # Highest severity from validators


class TestGlobalRegistry:
    """Tests for global VALIDATORS instance"""
    
    def test_global_registry_exists(self):
        """Test global registry is available"""
        assert VALIDATORS is not None
        assert isinstance(VALIDATORS, ValidatorRegistry)
    
    def test_global_registry_has_validators(self):
        """Test global registry has default validators"""
        validators = VALIDATORS.list_validators()
        
        assert len(validators) >= 3


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
