
import unittest
import json
from pathlib import Path
import sys

# Add parent directory to path to import AgentSDK
sys.path.append(str(Path(__file__).parent.parent))

from AgentSDK import AgentConfig, ContextDetector, PolicyEngine, AgentPolicy

class TestPolicyEngine(unittest.TestCase):
    
    def setUp(self):
        # Create a mock config
        self.mock_config = {
            "tiers": {
                "strict": {"min_thoughts": 10},
                "loose": {"min_thoughts": 2}
            },
            "contexts": {
                "debug": {
                    "persona": "Detective",
                    "overrides": {"min_thoughts": 20}
                },
                "scaffold": {
                    "persona": "Architect"
                }
            }
        }
        
        # Write to temp file
        self.config_path = Path("temp_policies.json")
        with open(self.config_path, "w") as f:
            json.dump(self.mock_config, f)
            
        self.engine = PolicyEngine(self.config_path)

    def tearDown(self):
        if self.config_path.exists():
            self.config_path.unlink()

    def test_context_detection(self):
        self.assertEqual(ContextDetector.detect("fix_bug.ps1", ""), "debug")
        self.assertEqual(ContextDetector.detect("", "New-Item"), "scaffold")
        self.assertEqual(ContextDetector.detect("audit_log.txt", ""), "audit")
        self.assertEqual(ContextDetector.detect("random.txt", ""), "default")

    def test_policy_loading(self):
        policy = self.engine.get_policy("strict", "default")
        self.assertEqual(policy.min_thoughts, 10)
        self.assertEqual(policy.tier, "strict")

    def test_context_override(self):
        # Debug context should override thoughts to 20
        policy = self.engine.get_policy("strict", "debug")
        self.assertEqual(policy.min_thoughts, 20)
        self.assertEqual(policy.persona, "Detective")

    def test_partial_override(self):
        # Scaffold context has no thought override, should keep tier default
        policy = self.engine.get_policy("strict", "scaffold")
        self.assertEqual(policy.min_thoughts, 10)
        self.assertEqual(policy.persona, "Architect")

if __name__ == '__main__':
    unittest.main()
