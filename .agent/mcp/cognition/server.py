import asyncio
import json
import uuid
from typing import List, Dict, Optional, Literal
from datetime import datetime
from pydantic import BaseModel, Field, field_validator

# =============================================================================
# DATA MODELS (The Strict Schema)
# =============================================================================

class ThoughtNode(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    parent_id: Optional[str] = None
    content: str
    type: Literal["problem", "option", "critique", "solution"]
    score: Optional[float] = None
    metadata: Dict = Field(default_factory=dict)
    created_at: str = Field(default_factory=lambda: datetime.now().isoformat())

class ProblemDefinition(BaseModel):
    goal: str = Field(..., min_length=10, description="Clear statement of the objective")
    constraints: List[str] = Field(..., min_items=1, description="List of constraints")
    unknowns: List[str] = Field(..., description="List of missing information")
    
    @field_validator('goal')
    def goal_must_be_specific(cls, v):
        if " " not in v:
            raise ValueError('Goal must be a sentence, not a word')
        return v

class StrategyOption(BaseModel):
    title: str
    description: str
    risk_level: Literal["low", "medium", "high"]
    pros: List[str]
    cons: List[str]

class CritiqueEvaluation(BaseModel):
    option_id: str
    feasibility_score: float = Field(..., ge=0, le=10)
    safety_score: float = Field(..., ge=0, le=10)
    impact_score: float = Field(..., ge=0, le=10)
    reasoning: str

# =============================================================================
# STATE MANAGEMENT (The Tree)
# =============================================================================

class CognitionEngine:
    def __init__(self):
        self.problems: Dict[str, ProblemDefinition] = {}
        self.nodes: Dict[str, ThoughtNode] = {}
        self.active_problem_id: Optional[str] = None

    def create_problem(self, goal: str, constraints: List[str], unknowns: List[str]) -> str:
        problem_id = str(uuid.uuid4())
        
        # Strict Validation happens via Pydantic model instantiation
        problem = ProblemDefinition(goal=goal, constraints=constraints, unknowns=unknowns)
        
        root_node = ThoughtNode(
            id=problem_id,
            content=json.dumps(problem.model_dump()),
            type="problem"
        )
        
        self.problems[problem_id] = problem
        self.nodes[problem_id] = root_node
        self.active_problem_id = problem_id
        return problem_id

    def add_option(self, problem_id: str, option: StrategyOption) -> str:
        if problem_id not in self.problems:
            raise ValueError("Problem ID not found")
        
        node = ThoughtNode(
            parent_id=problem_id,
            content=json.dumps(option.model_dump()),
            type="option"
        )
        self.nodes[node.id] = node
        return node.id

    def evaluate(self, evaluation: CritiqueEvaluation) -> str:
        if evaluation.option_id not in self.nodes:
            raise ValueError("Option ID not found")
        
        final_score = (evaluation.feasibility_score + evaluation.safety_score + evaluation.impact_score) / 3
        
        # Update option score
        self.nodes[evaluation.option_id].score = final_score
        
        critique_node = ThoughtNode(
            parent_id=evaluation.option_id,
            content=json.dumps(evaluation.model_dump()),
            type="critique",
            score=final_score
        )
        self.nodes[critique_node.id] = critique_node
        return critique_node.id

# Global State
ENGINE = CognitionEngine()

# =============================================================================
# EXPOSED TOOLS (The Interface)
# =============================================================================

tools = [
    {
        "name": "structure_problem",
        "description": "Initialize a new thinking session. Forces clear definition of Goal, Constraints, and Unknowns.",
        "input_schema": ProblemDefinition.model_json_schema()
    },
    {
        "name": "generate_options",
        "description": "Generate exactly 3 distinct strategic options for the active problem.",
        "input_schema": {
            "type": "object",
            "properties": {
                "problem_id": {"type": "string"},
                "options": {
                    "type": "array",
                    "minItems": 3,
                    "maxItems": 3,
                    "items": StrategyOption.model_json_schema()
                }
            },
            "required": ["problem_id", "options"]
        }
    },
    {
        "name": "evaluate_options",
        "description": "Critique and score the generated options.",
        "input_schema": {
            "type": "object",
            "properties": {
                "evaluations": {
                    "type": "array",
                    "items": CritiqueEvaluation.model_json_schema()
                }
            },
            "required": ["evaluations"]
        }
    },
    {
        "name": "commit_strategy",
        "description": "Lock in the winning strategy and proceed to execution.",
        "input_schema": {
            "type": "object",
            "properties": {
                "winning_option_id": {"type": "string"},
                "final_justification": {"type": "string"}
            },
            "required": ["winning_option_id", "final_justification"]
        }
    }
]

# =============================================================================
# SERVER ENTRYPOINT (Simulation)
# =============================================================================

if __name__ == "__main__":
    print("EmptyX-Cognition Server Ready")
    print(json.dumps(tools, indent=2))
