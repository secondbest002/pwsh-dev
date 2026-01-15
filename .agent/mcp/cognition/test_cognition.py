import unittest
import json
from server import CognitionEngine, ProblemDefinition, StrategyOption, CritiqueEvaluation

class TestCognitionSchema(unittest.TestCase):
    
    def setUp(self):
        self.engine = CognitionEngine()

    def test_strict_problem_definition(self):
        """Test that problems require specific fields."""
        # Valid
        p = ProblemDefinition(
            goal="Refactor the user interface for better UX",
            constraints=["Must use Vanilla CSS", "No jQuery"],
            unknowns=["Current browser support targets"]
        )
        self.assertIsInstance(p, ProblemDefinition)

        # Invalid (Goal too short)
        with self.assertRaises(ValueError):
            ProblemDefinition(
                goal="Fix UI", 
                constraints=[], 
                unknowns=[]
            )

    def test_strict_option_generation(self):
        """Test that options require pros/cons."""
        # Valid
        opt = StrategyOption(
            title="Option A", 
            description="Do X", 
            risk_level="low", 
            pros=["Fast"], 
            cons=["Ugly"]
        )
        self.assertIsInstance(opt, StrategyOption)

        # Invalid (Missing risk level)
        with self.assertRaises(ValueError):
            StrategyOption(
                title="Bad Opt", 
                description="test", 
                risk_level="invalid_level", # Schema enforcement check
                pros=[], 
                cons=[]
            )

    def test_engine_flow(self):
        """Test the full flow."""
        # 1. Structure
        pid = self.engine.create_problem(
            goal="Test the engine flow",
            constraints=["None"],
            unknowns=["None"]
        )
        self.assertTrue(pid)

        # 2. Option
        opt = StrategyOption(
            title="Strategy 1",
            description="Test strategy",
            risk_level="low",
            pros=["Simple"],
            cons=["None"]
        )
        oid = self.engine.add_option(pid, opt)
        self.assertTrue(oid)

        # 3. Evaluate
        eval_obj = CritiqueEvaluation(
            option_id=oid,
            feasibility_score=8.5,
            safety_score=9.0,
            impact_score=7.0,
            reasoning="Solid plan"
        )
        cid = self.engine.evaluate(eval_obj)
        self.assertTrue(cid)
        
        # Check score update
        self.assertEqual(self.engine.nodes[oid].score, (8.5+9.0+7.0)/3)

if __name__ == '__main__':
    unittest.main()
