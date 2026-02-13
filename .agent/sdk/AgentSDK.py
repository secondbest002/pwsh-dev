#!/usr/bin/env python3
"""
AgentSDK.py - Project SOUL Foundation Layer
============================================

A lightweight Python SDK for .agent session state management.
Follows the EXVS.py single-file pattern for simplicity.

Usage:
    python AgentSDK.py session-start --model "gemini-flash"
    python AgentSDK.py session-get
    python AgentSDK.py mcp-log --tool "sequential-thinking" --thoughts 8
    python AgentSDK.py session-end

Version: 4.0.0 (Advanced Intelligence)
"""

import sys
import json
import argparse
import os
import io
from datetime import datetime

# Ensure UTF-8 output for Windows
if sys.platform == "win32":
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')
from pathlib import Path
from dataclasses import dataclass, field, asdict
from typing import Dict, Any, Optional, List
import re

# =============================================================================
# VERSION & CONSTANTS
# =============================================================================

__version__ = "4.0.0"
__author__ = "EmptyX Team"
__description__ = "Project SOUL - Session + Lessons + Quality + Advanced Intelligence"

# =============================================================================
# CONFIGURATION
# =============================================================================

class AgentConfig:
    """Path discovery and constants for .agent system."""
    
    # Tier mapping for model strictness
    TIER_MAP: Dict[str, str] = {
        "gemini-3-flash": "ultra-strict",
        "gemini-flash": "ultra-strict",
        "gemini-3-pro": "moderate-strict",
        "gemini-pro": "moderate-strict",
        "claude-sonnet": "guided",
        "claude-opus": "guided",
        "claude-4-sonnet": "guided",
        "claude-4-opus": "guided",
        "default": "moderate-strict"
    }
    
    @classmethod
    def get_agent_root(cls) -> Path:
        """Discover .agent directory by looking for brain_manifest.json."""
        current = Path(__file__).resolve()
        for parent in current.parents:
            manifest = parent / "brain_manifest.json"
            if manifest.exists():
                return parent
        # Fallback: assume we're in .agent/sdk/
        return current.parent.parent
    
    @classmethod
    def get_state_dir(cls) -> Path:
        """Get the state directory for session persistence."""
        return cls.get_agent_root() / "state"
    
    @classmethod
    def get_sessions_dir(cls) -> Path:
        """Get the sessions directory."""
        return cls.get_state_dir() / "sessions"
    
    @classmethod
    def get_current_session_file(cls) -> Path:
        """Get the current session pointer file."""
        return cls.get_state_dir() / "current_session.json"

    @classmethod
    def get_memory_file(cls) -> Path:
        """Get the structured session memory file."""
        return cls.get_state_dir() / "memory.json"
    
    @classmethod
    def get_tier_for_model(cls, model: str) -> str:
        """Get strictness tier for a given model."""
        model_lower = model.lower().replace("_", "-").replace(" ", "-")
        for key, tier in cls.TIER_MAP.items():
            if key in model_lower:
                return tier
        return cls.TIER_MAP["default"]
    
    @classmethod
    def detect_model(cls) -> str:
        """Detect current model from environment or config."""
        # 1. Check environment variable
        env_model = os.environ.get("ANTIGRAVITY_MODEL", "")
        if env_model:
            return env_model
        
        # 2. Check config file
        config_file = cls.get_agent_root() / "config" / "model_override.json"
        if config_file.exists():
            try:
                with open(config_file, "r", encoding="utf-8") as f:
                    config = json.load(f)
                    if "model" in config:
                        return config["model"]
            except Exception:
                pass
        
        # 3. Default
        return "unknown"

# =============================================================================
# DATA MODELS
# =============================================================================

@dataclass
class LessonEntry:
    """Indexed lesson metadata."""
    id: str
    filename: str
    title: str
    tags: List[str] = field(default_factory=list)
    date: str = ""
    core_lesson: str = ""
    
    def to_dict(self) -> Dict[str, Any]:
        return asdict(self)
    
    @classmethod
    def from_dict(cls, data: Dict[str, Any]) -> "LessonEntry":
        return cls(**data)

@dataclass
class MCPUsageEntry:
    """Record of a single MCP tool usage."""
    tool: str
    timestamp: str
    thoughts: Optional[int] = None  # For sequential-thinking
    query: Optional[str] = None      # For perplexity-ask
    duration_ms: Optional[int] = None
    metadata: Dict[str, Any] = field(default_factory=dict)

@dataclass
class SessionState:
    """Complete session state."""
    session_id: str
    started_at: str
    model: str
    tier: str
    status: str = "active"
    mcp_usage: List[Dict[str, Any]] = field(default_factory=list)
    confidence_scores: List[Dict[str, Any]] = field(default_factory=list)
    task_count: int = 0
    turn_count: int = 0
    max_turns: int = 25
    active_workflow: Optional[str] = None
    current_workflow_step: int = 0
    notes: str = ""
    ended_at: Optional[str] = None
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary for JSON serialization."""
        return asdict(self)
    
    @classmethod
    def from_dict(cls, data: Dict[str, Any]) -> "SessionState":
        """Create from dictionary."""
        return cls(**data)

@dataclass
class ContextMemory:
    """Structured context memory for session recall."""
    focus: str = ""
    status: str = ""
    decided: List[str] = field(default_factory=list)
    pending: List[str] = field(default_factory=list)
    updated_at: str = ""

    def to_dict(self) -> Dict[str, Any]:
        return asdict(self)

    @classmethod
    def from_dict(cls, data: Dict[str, Any]) -> "ContextMemory":
        return cls(**data)

# =============================================================================
# DYNAMIC GOVERNANCE ENGINE (Phase 1)
# =============================================================================

@dataclass
class AgentPolicy:
    """Resolved policy for the current execution context."""
    tier: str
    context: str
    persona: str
    min_thoughts: int
    require_research: bool
    require_lesson_scan: bool
    forbidden_patterns: List[str]
    
    def to_dict(self) -> Dict[str, Any]:
        return asdict(self)

class ContextDetector:
    """Detects average intent/context based on environment state."""
    
    PATTERNS = {
        "debug": [r"debug", r"fix", r"error", r"fail", r"break", r"exception"],
        "scaffold": [r"new", r"create", r"scaffold", r"generate", r"init"],
        "audit": [r"audit", r"review", r"scan", r"check", r"lint"],
        "learn": [r"learn", r"lesson", r"extract", r"summarize"]
    }
    
    @classmethod
    def detect(cls, active_file: str = "", recent_command: str = "") -> str:
        """
        Detect context from signals.
        Returns: 'debug', 'scaffold', 'audit', 'learn', or 'default'
        """
        signals = (active_file + " " + recent_command).lower()
        
        # 1. Check strong keywords
        for context, patterns in cls.PATTERNS.items():
            for pattern in patterns:
                if re.search(pattern, signals):
                    return context
                    
        # 2. Check file extensions/types? (Reserved for Phase 2)
        
        return "default"

class PolicyEngine:
    """Manages ruleSets and context merging."""
    
    def __init__(self, config_path: Path):
        self.config_path = config_path
        self._rules = self._load_rules()
        
    def _load_rules(self) -> Dict[str, Any]:
        if not self.config_path.exists():
            return {}
        try:
            with open(self.config_path, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            return {}
            
    def get_policy(self, tier: str, context: str) -> AgentPolicy:
        """Resolves final policy by merging Tier + Context."""
        
        # 1. Get Base Tier Config
        tier_config = self._rules.get("tiers", {}).get(tier, {})
        if not tier_config:
            # Fallback to moderate if tier unknown
            tier_config = self._rules.get("tiers", {}).get("moderate-strict", {
                "min_thoughts": 5, "require_research": False, 
                "require_lesson_scan": True, "forbidden_patterns": []
            })
            
        # 2. Get Context Overrides
        context_def = self._rules.get("contexts", {}).get(context, {})
        overrides = context_def.get("overrides", {})
        persona = context_def.get("persona", "The Agent 🤖")
        
        # 3. Merge (Override wins)
        return AgentPolicy(
            tier=tier,
            context=context,
            persona=persona,
            min_thoughts=overrides.get("min_thoughts", tier_config.get("min_thoughts", 5)),
            require_research=overrides.get("require_research", tier_config.get("require_research", False)),
            require_lesson_scan=overrides.get("require_lesson_scan", tier_config.get("require_lesson_scan", True)),
            forbidden_patterns=overrides.get("forbidden_patterns", tier_config.get("forbidden_patterns", []))
        )

# =============================================================================
# AGENT SDK CLASS
# =============================================================================

class AgentSDK:
    """
    Main SDK interface for .agent session management.
    
    Provides:
    - Session lifecycle (start, get, update, end)
    - MCP usage tracking
    - Confidence score logging
    - Statistics and metrics
    """
    
    def __init__(self):
        self.config = AgentConfig
        self._ensure_directories()
    
    def _ensure_directories(self):
        """Ensure required directories exist."""
        self.config.get_state_dir().mkdir(parents=True, exist_ok=True)
        self.config.get_sessions_dir().mkdir(parents=True, exist_ok=True)
    
    def _generate_session_id(self) -> str:
        """Generate unique session ID based on date."""
        today = datetime.now().strftime("%Y%m%d")
        sessions_dir = self.config.get_sessions_dir()
        
        # Count existing sessions today
        existing = list(sessions_dir.glob(f"{today}-*.json"))
        next_num = len(existing) + 1
        
        return f"{today}-{next_num:03d}"
    
    def _get_current_session_id(self) -> Optional[str]:
        """Get the current active session ID."""
        pointer_file = self.config.get_current_session_file()
        if pointer_file.exists():
            try:
                with open(pointer_file, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    return data.get("session_id")
            except Exception:
                pass
        return None
    
    def _save_session(self, session: SessionState):
        """Save session to file."""
        session_file = self.config.get_sessions_dir() / f"{session.session_id}.json"
        with open(session_file, "w", encoding="utf-8") as f:
            json.dump(session.to_dict(), f, indent=2, ensure_ascii=False)
        
        # Update current session pointer
        pointer_file = self.config.get_current_session_file()
        with open(pointer_file, "w", encoding="utf-8") as f:
            json.dump({"session_id": session.session_id}, f, indent=2)
    
    def _load_session(self, session_id: str) -> Optional[SessionState]:
        """Load session from file."""
        session_file = self.config.get_sessions_dir() / f"{session_id}.json"
        if session_file.exists():
            try:
                with open(session_file, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    return SessionState.from_dict(data)
            except Exception:
                pass
        return None
    
    # =========================================================================
    # PUBLIC API
    # =========================================================================
    
    def session_start(self, model: Optional[str] = None) -> Dict[str, Any]:
        """
        Start a new session.
        
        Args:
            model: Model name (auto-detected if not provided)
            
        Returns:
            Session state as dictionary
        """
        # Detect model if not provided
        if not model:
            model = self.config.detect_model()
        
        # Get tier for model
        tier = self.config.get_tier_for_model(model)
        
        # Generate session ID
        session_id = self._generate_session_id()
        
        # Create session
        session = SessionState(
            session_id=session_id,
            started_at=datetime.now().isoformat(),
            model=model,
            tier=tier,
            status="active"
        )
        
        # Save session
        self._save_session(session)
        
        return {
            "success": True,
            "session": session.to_dict()
        }
    
    def session_get(self, session_id: Optional[str] = None) -> Dict[str, Any]:
        """
        Get session state.
        
        Args:
            session_id: Specific session ID, or None for current
            
        Returns:
            Session state or error
        """
        if not session_id:
            session_id = self._get_current_session_id()
        
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        return {
            "success": True,
            "session": session.to_dict()
        }
    
    def session_update(self, **kwargs) -> Dict[str, Any]:
        """
        Update current session fields.
        
        Args:
            **kwargs: Fields to update (model, tier, notes, etc.)
            
        Returns:
            Updated session state
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        # Update allowed fields
        allowed_fields = ["model", "tier", "notes", "status", "task_count"]
        for key, value in kwargs.items():
            if key in allowed_fields and hasattr(session, key):
                setattr(session, key, value)
        
        self._save_session(session)
        
        return {
            "success": True,
            "session": session.to_dict()
        }
    
    def session_end(self) -> Dict[str, Any]:
        """
        End the current session.
        
        Returns:
            Final session state
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        # Finalize session
        session.status = "completed"
        session.ended_at = datetime.now().isoformat()
        
        self._save_session(session)
        
        # Clear current session pointer
        pointer_file = self.config.get_current_session_file()
        if pointer_file.exists():
            pointer_file.unlink()
        
        return {
            "success": True,
            "session": session.to_dict()
        }
    
    def mcp_log(self, tool: str, **kwargs) -> Dict[str, Any]:
        """
        Log MCP tool usage.
        
        Args:
            tool: Tool name (e.g., "sequential-thinking", "perplexity-ask")
            **kwargs: Additional data (thoughts, query, duration_ms, etc.)
            
        Returns:
            Updated session state
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        # Create usage entry
        entry = {
            "tool": tool,
            "timestamp": datetime.now().isoformat(),
            **kwargs
        }
        
        session.mcp_usage.append(entry)
        self._save_session(session)
        
        return {
            "success": True,
            "entry": entry,
            "total_usage": len(session.mcp_usage)
        }
    
    def confidence_log(self, score: float, justification: str = "") -> Dict[str, Any]:
        """
        Log confidence score.
        
        Args:
            score: Confidence score (0-100)
            justification: Reason for the score
            
        Returns:
            Updated session state
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        entry = {
            "score": score,
            "justification": justification,
            "timestamp": datetime.now().isoformat()
        }
        
        session.confidence_scores.append(entry)
        self._save_session(session)
        
        return {
            "success": True,
            "entry": entry,
            "average_confidence": sum(e["score"] for e in session.confidence_scores) / len(session.confidence_scores)
        }
    
    def get_stats(self) -> Dict[str, Any]:
        """
        Get session statistics.
        
        Returns:
            Statistics dictionary
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found: {session_id}"}
        
        # Calculate stats
        mcp_counts = {}
        for entry in session.mcp_usage:
            tool = entry.get("tool", "unknown")
            mcp_counts[tool] = mcp_counts.get(tool, 0) + 1
        
        total_thoughts = sum(
            entry.get("thoughts", 0) 
            for entry in session.mcp_usage 
            if entry.get("tool") == "sequential-thinking"
        )
        
        avg_confidence = 0
        if session.confidence_scores:
            avg_confidence = sum(e["score"] for e in session.confidence_scores) / len(session.confidence_scores)
        
        return {
            "success": True,
            "session_id": session.session_id,
            "model": session.model,
            "tier": session.tier,
            "status": session.status,
            "duration_minutes": self._calculate_duration(session),
            "mcp_usage_counts": mcp_counts,
            "total_mcp_calls": len(session.mcp_usage),
            "total_thoughts": total_thoughts,
            "confidence_entries": len(session.confidence_scores),
            "average_confidence": round(avg_confidence, 1)
        }
    
    def _calculate_duration(self, session: SessionState) -> float:
        """Calculate session duration in minutes."""
        start = datetime.fromisoformat(session.started_at)
        end = datetime.fromisoformat(session.ended_at) if session.ended_at else datetime.now()
        delta = end - start
        return round(delta.total_seconds() / 60, 1)
    
    # =========================================================================
    # CORTEX ACTIVATION (Workflow Enforcer)
    # =========================================================================

    def run_turn(self, increment: int = 1) -> Dict[str, Any]:
        """
        Record a turn (interaction) and check for fatigue.
        """
        session_id = self._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self._load_session(session_id)
        if not session:
            return {"success": False, "error": f"Session not found"}
            
        session.turn_count += increment
        self._save_session(session)
        
        fatigue_status = "OK"
        warning = None
        
        if session.turn_count >= session.max_turns:
             fatigue_status = "CRITICAL"
             warning = f"FATIGUE LIMIT REACHED ({session.turn_count}/{session.max_turns}). Recommend /wrap-up immediately."
        elif session.turn_count >= (session.max_turns * 0.8):
             fatigue_status = "WARNING"
             warning = f"Approaching fatigue limit ({session.turn_count}/{session.max_turns})."
             
        return {
            "success": True,
            "turn_count": session.turn_count,
            "max_turns": session.max_turns,
            "status": fatigue_status,
            "warning": warning
        }

    def workflow_activate(self, workflow_name: str) -> Dict[str, Any]:
        """Activate a specific workflow context."""
        session_id = self._get_current_session_id()
        if not session_id: return {"success": False}
        
        session = self._load_session(session_id)
        session.active_workflow = workflow_name
        session.current_workflow_step = 1 # Start at step 1
        
        self._save_session(session)
        return {"success": True, "workflow": workflow_name, "step": 1}

    def workflow_advance(self) -> Dict[str, Any]:
        """Advance current workflow step."""
        session_id = self._get_current_session_id()
        if not session_id: return {"success": False}
        
        session = self._load_session(session_id)
        if not session.active_workflow:
            return {"success": False, "error": "No active workflow"}
            
        session.current_workflow_step += 1
        self._save_session(session)
        return {"success": True, "workflow": session.active_workflow, "step": session.current_workflow_step}

    def workflow_clear(self) -> Dict[str, Any]:
        """Clear active workflow."""
        session_id = self._get_current_session_id()
        if not session_id: return {"success": False}
        
        session = self._load_session(session_id)
        session.active_workflow = None
        session.current_workflow_step = 0
        self._save_session(session)
        return {"success": True}

    def get_version(self) -> Dict[str, Any]:
        """Get SDK version info."""
        return {
            "version": __version__,
            "features": ["session", "mcp-tracking", "lesson-search", "quality-gates", "semantic-search", "context-injection", "auto-learning", "governance", "structured-memory", "active-workflows", "turn-limits"],
            "author": __author__,
            "description": __description__
        }

    # =========================================================================
    # STRUCTURED MEMORY (Phase 4 Enhancement)
    # =========================================================================

    def memory_save(self, focus: str = "", status: str = "", decided: Optional[List[str]] = None, pending: Optional[List[str]] = None) -> Dict[str, Any]:
        """Save structured context memory."""
        memory_file = self.config.get_memory_file()
        
        # Load existing if available
        memory = ContextMemory()
        if memory_file.exists():
            try:
                with open(memory_file, "r", encoding="utf-8") as f:
                    memory = ContextMemory.from_dict(json.load(f))
            except Exception:
                pass

        # Update fields
        if focus: memory.focus = focus
        if status: memory.status = status
        if decided is not None: memory.decided = decided
        if pending is not None: memory.pending = pending
        memory.updated_at = datetime.now().isoformat()

        # Save
        with open(memory_file, "w", encoding="utf-8") as f:
            json.dump(memory.to_dict(), f, indent=2, ensure_ascii=False)

        return {"success": True, "memory": memory.to_dict()}

    def memory_get(self) -> Dict[str, Any]:
        """Retrieve structured context memory."""
        memory_file = self.config.get_memory_file()
        if not memory_file.exists():
            return {"success": False, "error": "No memory file found"}

        try:
            with open(memory_file, "r", encoding="utf-8") as f:
                memory = ContextMemory.from_dict(json.load(f))
            return {"success": True, "memory": memory.to_dict()}
        except Exception as e:
            return {"success": False, "error": str(e)}
    
    # =========================================================================
    # GOVERNANCE INTEGRATION (Phase 5 - Three-Tier System)
    # =========================================================================
    
    def governance_inject_context(
        self, 
        task_type: str, 
        module: Optional[str] = None,
        model: Optional[str] = None
    ) -> Dict[str, Any]:
        """
        Inject context-aware rules for governance enforcement.
        
        Uses .agent/models/context_injector.py for dynamic rule injection.
        
        Args:
            task_type: Type of task (scaffold, debug, enhance, test, audit, optimize)
            module: Optional module name (e.g., "EmptyX.Downloader")
            model: Model name (auto-detected if not provided)
            
        Returns:
            Dictionary with injected rules
        """
        try:
            # Import context injector from models
            models_dir = self.config.get_agent_root() / "models"
            sys.path.insert(0, str(models_dir))
            
            from context_injector import ContextInjector as ModelContextInjector
            

            # Get agent root
            agent_root = self.config.get_agent_root()
            policies_file = models_dir / "model-policies.json"
            
            # Initialize injector (Cortex Gen 2)
            injector = ModelContextInjector(
                agent_root=agent_root,
                policies_file=policies_file if policies_file.exists() else None
            )
            
            # Detect model if not provided
            if not model:
                session_result = self.session_get()
                if session_result.get("success"):
                    model = session_result.get("session", {}).get("model", "gemini-3-flash")
                else:
                    model = self.config.detect_model() or "gemini-3-flash"
            
            # Generate context
            context = injector.inject_for_task(
                task_type=task_type,
                current_module=module,
                model=model
            )
            
            return {
                "success": True,
                "task_type": task_type,
                "module": module,
                "model": model,
                "context": context,
                "rule_count": context.count("\n") - 5 if context else 0  # Approximate
            }
            
        except ImportError as e:
            return {
                "success": False,
                "error": f"Context injector not found: {e}",
                "hint": "Ensure .agent/models/context_injector.py exists"
            }
        except Exception as e:
            return {
                "success": False,
                "error": str(e)
            }
    
    def governance_validate(
        self,
        code: str,
        validators: Optional[List[str]] = None,
        module: Optional[str] = None
    ) -> Dict[str, Any]:
        """
        Validate code for governance compliance.
        
        Uses .agent/models/model_validators.py for runtime validation.
        
        Args:
            code: Code string to validate
            validators: List of validator names (None = all: VerbNoun, EXVS, ErrorHandling)
            module: Module name for context (e.g., "EmptyX.Downloader")
            
        Returns:
            Validation result with violations
        """
        try:
            # Import validators from models
            models_dir = self.config.get_agent_root() / "models"
            sys.path.insert(0, str(models_dir))
            
            from model_validators import VALIDATORS
            
            # Run validation
            result = VALIDATORS.get_combined_result(
                code=code,
                validators=validators,
                module=module
            )
            
            return {
                "success": True,
                "passed": result.passed,
                "violations": result.violations,
                "severity": result.severity,
                "auto_fix_hint": result.auto_fix_hint,
                "validators_used": validators or VALIDATORS.list_validators()
            }
            
        except ImportError as e:
            return {
                "success": False,
                "error": f"Validators not found: {e}",
                "hint": "Ensure .agent/models/model_validators.py exists"
            }
        except Exception as e:
            return {
                "success": False,
                "error": str(e)
            }
    
    def governance_validate_file(
        self,
        file_path: str,
        validators: Optional[List[str]] = None,
        module: Optional[str] = None
    ) -> Dict[str, Any]:
        """
        Validate a file for governance compliance.
        
        Args:
            file_path: Path to file to validate
            validators: List of validator names
            module: Module name for context
            
        Returns:
            Validation result
        """
        try:
            file_path = Path(file_path)
            if not file_path.exists():
                return {"success": False, "error": f"File not found: {file_path}"}
            
            code = file_path.read_text(encoding="utf-8")
            
            # Auto-detect module from path if not provided
            if not module:
                # Try to detect from path (e.g., Modules/EmptyX.Downloader/...)
                parts = file_path.parts
                for i, part in enumerate(parts):
                    if part == "Modules" and i + 1 < len(parts):
                        module = parts[i + 1]
                        break
            
            result = self.governance_validate(code, validators, module)
            result["file_path"] = str(file_path)
            return result
            
        except Exception as e:
            return {"success": False, "error": str(e)}
    
    def governance_get_policy(self, model: Optional[str] = None) -> Dict[str, Any]:
        """
        Get governance policy for a model.
        
        Args:
            model: Model name (auto-detected if not provided)
            
        Returns:
            Model policy from model-policies.json
        """
        try:
            # Detect model if not provided
            if not model:
                session_result = self.session_get()
                if session_result.get("success"):
                    model = session_result.get("session", {}).get("model", "unknown")
                else:
                    model = self.config.detect_model() or "unknown"
            
            # Load policies
            policies_file = self.config.get_agent_root() / "models" / "model-policies.json"
            if not policies_file.exists():
                return {"success": False, "error": "model-policies.json not found"}
            
            with open(policies_file, "r", encoding="utf-8") as f:
                data = json.load(f)
            
            # Find matching policy
            models = data.get("models", {})
            policy = None
            
            # Try exact match first
            if model in models:
                policy = models[model]
            else:
                # Try partial match
                model_lower = model.lower()
                for key, val in models.items():
                    if key.lower() in model_lower or model_lower in key.lower():
                        policy = val
                        break
            
            # Fall back to default
            if not policy:
                policy = data.get("default_policy", {})
            
            return {
                "success": True,
                "model": model,
                "policy": policy
            }
            
        except Exception as e:
            return {"success": False, "error": str(e)}

    # =========================================================================
    # DYNAMIC GOVERNANCE (Phase 1)
    # =========================================================================

    def get_active_policy(self, active_file: str = "", command: str = "") -> Dict[str, Any]:
        """
        Get the resolved policy for the current moment.
        
        Args:
            active_file: Currently open file (context signal)
            command: Last user command (context signal)
            
        Returns:
            Resolved AgentPolicy as dict
        """
        try:
            # 1. Get current session for Tier
            session_id = self._get_current_session_id()
            tier = "moderate-strict" # Default
            if session_id:
                session = self._load_session(session_id)
                if session:
                    tier = session.tier
                    
            # 2. Detect Context
            context = ContextDetector.detect(active_file, command)
            
            # 3. Load Engine & Resolve
            config_path = self.config.get_agent_root() / "config" / "policies.json"
            engine = PolicyEngine(config_path)
            policy = engine.get_policy(tier, context)
            
            return {
                "success": True,
                "policy": policy.to_dict()
            }
        except Exception as e:
            return {"success": False, "error": str(e)}


# =============================================================================
# LESSON INDEX CLASS
# =============================================================================

class LessonIndex:
    """
    Lesson indexing and search for .agent/lessons.
    
    Features:
    - Parse YAML frontmatter from lesson files
    - Cache index to JSON for fast lookup
    - Keyword and tag-based search
    - Relevance scoring for queries
    """
    
    def __init__(self):
        self.config = AgentConfig
        self.lessons: List[LessonEntry] = []
        self._load_index()
    
    def _get_lessons_dir(self) -> Path:
        """Get lessons directory."""
        return self.config.get_agent_root() / "lessons"
    
    def _get_index_file(self) -> Path:
        """Get lesson index cache file."""
        return self.config.get_state_dir() / "lesson_index.json"
    
    def _parse_frontmatter(self, content: str) -> Dict[str, Any]:
        """
        Parse YAML frontmatter from markdown content.
        
        Expected format:
        ---
        id: 001
        title: The Scope Bug
        tags: [powershell, module-design]
        ---
        """
        frontmatter = {}
        
        # Match frontmatter block
        match = re.match(r'^---\s*\n(.*?)\n---', content, re.DOTALL)
        if not match:
            return frontmatter
        
        yaml_text = match.group(1)
        
        # Simple YAML parsing (no external dependency)
        for line in yaml_text.split('\n'):
            line = line.strip()
            if ':' in line:
                key, value = line.split(':', 1)
                key = key.strip()
                value = value.strip()
                
                # Handle list values [tag1, tag2]
                if value.startswith('[') and value.endswith(']'):
                    items = value[1:-1].split(',')
                    value = [item.strip().strip('"').strip("'") for item in items if item.strip()]
                
                frontmatter[key] = value
        
        return frontmatter
    
    def index_lessons(self) -> Dict[str, Any]:
        """
        Scan all lesson files and build index.
        
        Returns:
            Index statistics
        """
        lessons_dir = self._get_lessons_dir()
        if not lessons_dir.exists():
            return {"success": False, "error": "Lessons directory not found"}
        
        self.lessons = []
        errors = []
        
        for md_file in sorted(lessons_dir.glob("*.md")):
            if md_file.name == "README.md":
                continue  # Skip index file
            
            try:
                content = md_file.read_text(encoding="utf-8")
                frontmatter = self._parse_frontmatter(content)
                
                # Extract lesson ID from filename if not in frontmatter
                lesson_id = frontmatter.get("id", "")
                if not lesson_id:
                    # Try to extract from filename like "001-powershell-scoping.md"
                    match = re.match(r'^(\d+)', md_file.stem)
                    if match:
                        lesson_id = match.group(1)
                
                # Get title from frontmatter or first heading
                title = frontmatter.get("title", "")
                if not title:
                    # Try to find first heading
                    heading_match = re.search(r'^#\s+(.+)$', content, re.MULTILINE)
                    if heading_match:
                        title = heading_match.group(1)
                
                # Get tags
                tags = frontmatter.get("tags", [])
                if isinstance(tags, str):
                    tags = [tags]
                
                # Extract core lesson from README.md if available
                core_lesson = frontmatter.get("core_lesson", "")
                
                lesson = LessonEntry(
                    id=str(lesson_id),
                    filename=md_file.name,
                    title=title,
                    tags=tags,
                    date=frontmatter.get("date", ""),
                    core_lesson=core_lesson
                )
                
                self.lessons.append(lesson)
                
            except Exception as e:
                errors.append(f"{md_file.name}: {str(e)}")
        
        # Save index
        self._save_index()
        
        return {
            "success": True,
            "indexed": len(self.lessons),
            "errors": errors if errors else None
        }
    
    def _save_index(self):
        """Save index to cache file."""
        index_file = self._get_index_file()
        index_file.parent.mkdir(parents=True, exist_ok=True)
        
        data = {
            "updated_at": datetime.now().isoformat(),
            "lesson_count": len(self.lessons),
            "lessons": [lesson.to_dict() for lesson in self.lessons]
        }
        
        with open(index_file, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
    
    def _load_index(self):
        """Load index from cache file."""
        index_file = self._get_index_file()
        if index_file.exists():
            try:
                with open(index_file, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    self.lessons = [LessonEntry.from_dict(l) for l in data.get("lessons", [])]
            except Exception:
                self.lessons = []
    
    def list_lessons(self) -> Dict[str, Any]:
        """
        List all indexed lessons.
        
        Returns:
            List of lessons with basic info
        """
        if not self.lessons:
            self.index_lessons()
        
        return {
            "success": True,
            "count": len(self.lessons),
            "lessons": [
                {
                    "id": l.id,
                    "title": l.title,
                    "tags": l.tags
                }
                for l in sorted(self.lessons, key=lambda x: x.id)
            ]
        }
    
    def search_by_keywords(self, query: str, limit: int = 5) -> Dict[str, Any]:
        """
        Search lessons by keyword matching.
        
        Args:
            query: Search query (keywords)
            limit: Maximum results
            
        Returns:
            Matching lessons with scores
        """
        if not self.lessons:
            self.index_lessons()
        
        query_lower = query.lower()
        keywords = [w.strip() for w in query_lower.split() if len(w.strip()) >= 2]
        
        if not keywords:
            return {"success": True, "results": [], "query": query}
        
        scored_lessons = []
        
        for lesson in self.lessons:
            score = 0
            
            # Check title
            title_lower = lesson.title.lower()
            for keyword in keywords:
                if keyword in title_lower:
                    score += 3  # Title match is high value
            
            # Check tags
            for tag in lesson.tags:
                tag_lower = tag.lower()
                for keyword in keywords:
                    if keyword in tag_lower:
                        score += 2  # Tag match
            
            # Check core lesson
            if lesson.core_lesson:
                core_lower = lesson.core_lesson.lower()
                for keyword in keywords:
                    if keyword in core_lower:
                        score += 1  # Core lesson match
            
            # Check filename
            filename_lower = lesson.filename.lower()
            for keyword in keywords:
                if keyword in filename_lower:
                    score += 1
            
            if score > 0:
                scored_lessons.append((lesson, score))
        
        # Sort by score descending
        scored_lessons.sort(key=lambda x: x[1], reverse=True)
        
        results = [
            {
                "id": lesson.id,
                "title": lesson.title,
                "filename": lesson.filename,
                "tags": lesson.tags,
                "score": score
            }
            for lesson, score in scored_lessons[:limit]
        ]
        
        return {
            "success": True,
            "query": query,
            "results": results
        }
    
    def search_by_tags(self, tags: List[str], limit: int = 10) -> Dict[str, Any]:
        """
        Search lessons by tag.
        
        Args:
            tags: List of tags to match
            limit: Maximum results
            
        Returns:
            Matching lessons
        """
        if not self.lessons:
            self.index_lessons()
        
        tags_lower = [t.lower() for t in tags]
        matching = []
        
        for lesson in self.lessons:
            lesson_tags_lower = [t.lower() for t in lesson.tags]
            matched_tags = [t for t in tags_lower if t in lesson_tags_lower]
            
            if matched_tags:
                matching.append((lesson, len(matched_tags)))
        
        # Sort by number of matched tags
        matching.sort(key=lambda x: x[1], reverse=True)
        
        results = [
            {
                "id": lesson.id,
                "title": lesson.title,
                "tags": lesson.tags,
                "matched_tags": count
            }
            for lesson, count in matching[:limit]
        ]
        
        return {
            "success": True,
            "searched_tags": tags,
            "results": results
        }
    
    def get_relevant(self, query: str, limit: int = 3) -> Dict[str, Any]:
        """
        Get lessons most relevant to a query/context.
        
        This is the main entry point for intelligent lesson retrieval.
        Combines keyword matching with heuristics.
        
        Args:
            query: Context or task description
            limit: Maximum lessons to return
            
        Returns:
            Most relevant lessons
        """
        # Use keyword search as base
        search_result = self.search_by_keywords(query, limit=limit * 2)
        
        if not search_result.get("success"):
            return search_result
        
        results = search_result.get("results", [])[:limit]
        
        return {
            "success": True,
            "query": query,
            "relevant_count": len(results),
            "lessons": results
        }

# =============================================================================
# QUALITY TRACKER CLASS
# =============================================================================

class QualityTracker:
    """
    Quality metrics and gate checking for .agent sessions.
    
    Features:
    - Task completion logging with duration/complexity
    - Quality gate verification (thought depth, research, lessons)
    - Session summary generation
    """
    
    # Tier-specific thresholds
    TIER_THRESHOLDS = {
        "ultra-strict": {
            "min_thoughts_complex": 8,
            "min_thoughts_medium": 5,
            "min_thoughts_simple": 3,
            "require_research": True,
            "require_lessons": True
        },
        "moderate-strict": {
            "min_thoughts_complex": 6,
            "min_thoughts_medium": 4,
            "min_thoughts_simple": 0,
            "require_research": True,
            "require_lessons": True
        },
        "guided": {
            "min_thoughts_complex": 5,
            "min_thoughts_medium": 0,
            "min_thoughts_simple": 0,
            "require_research": False,
            "require_lessons": True
        }
    }
    
    def __init__(self):
        self.config = AgentConfig
        self.sdk = AgentSDK()
    
    def _get_current_session(self) -> Optional[SessionState]:
        """Get current session state."""
        session_id = self.sdk._get_current_session_id()
        if session_id:
            return self.sdk._load_session(session_id)
        return None
    
    def log_task(self, name: str, complexity: int = 5, duration_min: float = 0) -> Dict[str, Any]:
        """
        Log task completion.
        
        Args:
            name: Task name
            complexity: 1-10 complexity rating
            duration_min: Duration in minutes
            
        Returns:
            Updated session info
        """
        session = self._get_current_session()
        if not session:
            return {"success": False, "error": "No active session"}
        
        session.task_count += 1
        
        # Store task info in notes (simple approach)
        task_log = f"[Task {session.task_count}] {name} (C:{complexity}, D:{duration_min}m)\n"
        session.notes = (session.notes or "") + task_log
        
        self.sdk._save_session(session)
        
        return {
            "success": True,
            "task_number": session.task_count,
            "name": name,
            "complexity": complexity,
            "duration_min": duration_min
        }
    
    def check_quality_gates(self) -> Dict[str, Any]:
        """
        Check quality gate compliance for current session.
        
        Evaluates:
        - Thought depth (sequential-thinking usage)
        - Research verification (perplexity-ask usage)
        - Lesson consultation
        
        Returns:
            Quality gate status and recommendations
        """
        session = self._get_current_session()
        if not session:
            return {"success": False, "error": "No active session"}
        
        tier = session.tier
        thresholds = self.TIER_THRESHOLDS.get(tier, self.TIER_THRESHOLDS["moderate-strict"])
        
        # Analyze MCP usage
        thought_count = 0
        research_count = 0
        
        for entry in session.mcp_usage:
            tool = entry.get("tool", "")
            if tool == "sequential-thinking":
                thought_count += entry.get("thoughts", 0)
            elif tool == "perplexity-ask":
                research_count += 1
        
        # Evaluate gates
        gates = []
        passed = 0
        total = 0
        
        # Gate 1: Thought depth
        total += 1
        min_thoughts = thresholds["min_thoughts_medium"]  # Use medium as baseline
        if thought_count >= min_thoughts:
            gates.append({
                "gate": "Thought Depth",
                "status": "PASS",
                "detail": f"{thought_count} thoughts (min: {min_thoughts})"
            })
            passed += 1
        else:
            gates.append({
                "gate": "Thought Depth",
                "status": "FAIL",
                "detail": f"{thought_count} thoughts (need: {min_thoughts})",
                "recommendation": "Use sequential-thinking for complex decisions"
            })
        
        # Gate 2: Research
        if thresholds["require_research"]:
            total += 1
            if research_count > 0:
                gates.append({
                    "gate": "Research Verification",
                    "status": "PASS",
                    "detail": f"{research_count} perplexity queries"
                })
                passed += 1
            else:
                gates.append({
                    "gate": "Research Verification",
                    "status": "WARN",
                    "detail": "No external research logged",
                    "recommendation": "Use perplexity-ask for external facts"
                })
        
        # Gate 3: Confidence logging
        total += 1
        if len(session.confidence_scores) > 0:
            avg_conf = sum(e["score"] for e in session.confidence_scores) / len(session.confidence_scores)
            gates.append({
                "gate": "Confidence Calibration",
                "status": "PASS",
                "detail": f"Avg confidence: {avg_conf:.0f}%"
            })
            passed += 1
        else:
            gates.append({
                "gate": "Confidence Calibration",
                "status": "INFO",
                "detail": "No confidence scores logged",
                "recommendation": "Log confidence for critical decisions"
            })
        
        overall = "PASS" if passed == total else ("PARTIAL" if passed > 0 else "FAIL")
        
        return {
            "success": True,
            "tier": tier,
            "overall": overall,
            "passed": passed,
            "total": total,
            "gates": gates
        }
    
    def get_session_summary(self) -> Dict[str, Any]:
        """
        Generate comprehensive session summary.
        
        Returns:
            Summary with metrics, MCP usage, quality status
        """
        session = self._get_current_session()
        if not session:
            return {"success": False, "error": "No active session"}
        
        # Calculate metrics
        stats = self.sdk.get_stats()
        quality = self.check_quality_gates()
        
        # Build summary
        summary = {
            "success": True,
            "session_id": session.session_id,
            "model": session.model,
            "tier": session.tier,
            "status": session.status,
            "duration_minutes": stats.get("duration_minutes", 0),
            "metrics": {
                "tasks_completed": session.task_count,
                "mcp_calls": stats.get("total_mcp_calls", 0),
                "total_thoughts": stats.get("total_thoughts", 0),
                "confidence_entries": stats.get("confidence_entries", 0),
                "avg_confidence": stats.get("average_confidence", 0)
            },
            "mcp_breakdown": stats.get("mcp_usage_counts", {}),
            "quality_status": quality.get("overall", "UNKNOWN"),
            "quality_details": quality.get("gates", [])
        }
        
        return summary

# =============================================================================
# PHASE 5A: SEMANTIC SEARCH
# =============================================================================

class SemanticSearch:
    """
    Semantic search using embeddings for intent-based lesson matching.
    
    Falls back to keyword search if embeddings are unavailable.
    Uses simple cosine similarity with TF-IDF as a lightweight alternative
    to full embedding models (no external dependencies required).
    """
    
    def __init__(self):
        self.config = AgentConfig
        self._embeddings_cache: Dict[str, List[float]] = {}
        self._load_embeddings_cache()
    
    def _get_embeddings_file(self) -> Path:
        """Get embeddings cache file path."""
        return self.config.get_state_dir() / "lesson_embeddings.json"
    
    def _load_embeddings_cache(self):
        """Load cached embeddings."""
        cache_file = self._get_embeddings_file()
        if cache_file.exists():
            try:
                with open(cache_file, "r", encoding="utf-8") as f:
                    self._embeddings_cache = json.load(f)
            except Exception:
                self._embeddings_cache = {}
    
    def _save_embeddings_cache(self):
        """Save embeddings to cache."""
        cache_file = self._get_embeddings_file()
        cache_file.parent.mkdir(parents=True, exist_ok=True)
        with open(cache_file, "w", encoding="utf-8") as f:
            json.dump(self._embeddings_cache, f, indent=2)
    
    def _tokenize(self, text: str) -> List[str]:
        """Simple tokenization."""
        text = text.lower()
        # Remove punctuation and split
        text = re.sub(r'[^\w\s]', ' ', text)
        return [w for w in text.split() if len(w) >= 2]
    
    def _compute_tfidf_vector(self, tokens: List[str], vocabulary: Dict[str, int]) -> List[float]:
        """Compute simple TF vector (simplified TF-IDF)."""
        vector = [0.0] * len(vocabulary)
        for token in tokens:
            if token in vocabulary:
                vector[vocabulary[token]] += 1.0
        # Normalize
        magnitude = sum(v * v for v in vector) ** 0.5
        if magnitude > 0:
            vector = [v / magnitude for v in vector]
        return vector
    
    def _cosine_similarity(self, vec1: List[float], vec2: List[float]) -> float:
        """Compute cosine similarity between two vectors."""
        if len(vec1) != len(vec2):
            return 0.0
        dot_product = sum(a * b for a, b in zip(vec1, vec2))
        return dot_product  # Already normalized
    
    def search_semantic(self, query: str, lessons: List[Dict], limit: int = 5) -> Dict[str, Any]:
        """
        Semantic search using TF-IDF similarity.
        
        Args:
            query: Search query
            lessons: List of lesson dictionaries with 'title', 'tags', 'filename'
            limit: Maximum results
            
        Returns:
            Matching lessons with similarity scores
        """
        if not lessons:
            return {"success": True, "results": [], "method": "semantic"}
        
        # Build vocabulary from all lesson content
        all_tokens = set()
        lesson_tokens = []
        
        for lesson in lessons:
            text = f"{lesson.get('title', '')} {' '.join(lesson.get('tags', []))} {lesson.get('filename', '')}"
            tokens = self._tokenize(text)
            lesson_tokens.append(tokens)
            all_tokens.update(tokens)
        
        # Query tokens
        query_tokens = self._tokenize(query)
        all_tokens.update(query_tokens)
        
        # Create vocabulary mapping
        vocabulary = {token: idx for idx, token in enumerate(sorted(all_tokens))}
        
        # Compute query vector
        query_vector = self._compute_tfidf_vector(query_tokens, vocabulary)
        
        # Compute similarities
        scored_lessons = []
        for i, lesson in enumerate(lessons):
            lesson_vector = self._compute_tfidf_vector(lesson_tokens[i], vocabulary)
            similarity = self._cosine_similarity(query_vector, lesson_vector)
            
            if similarity > 0:
                scored_lessons.append((lesson, similarity))
        
        # Sort by similarity
        scored_lessons.sort(key=lambda x: x[1], reverse=True)
        
        results = [
            {
                "id": lesson.get("id", ""),
                "title": lesson.get("title", ""),
                "filename": lesson.get("filename", ""),
                "tags": lesson.get("tags", []),
                "similarity": round(score, 3)
            }
            for lesson, score in scored_lessons[:limit]
        ]
        
        return {
            "success": True,
            "query": query,
            "method": "semantic",
            "results": results
        }

# =============================================================================
# PHASE 5B: CONTEXT INJECTOR
# =============================================================================

class ContextInjector:
    """
    Proactive context injection based on current task/module.
    
    Automatically gathers relevant information without being asked:
    - Related lessons
    - Recent session notes
    - Known patterns
    """
    
    def __init__(self):
        self.config = AgentConfig
        self.lesson_index = LessonIndex()
        self.semantic = SemanticSearch()
        self.sdk = AgentSDK()
    
    def get_context_for_module(self, module_name: str) -> Dict[str, Any]:
        """
        Get all relevant context for a specific module.
        
        Args:
            module_name: Name of the module (e.g., "EmptyX.Downloader")
            
        Returns:
            Comprehensive context package
        """
        context = {
            "success": True,
            "module": module_name,
            "lessons": [],
            "recent_sessions": [],
            "patterns": [],
            "last_worked": None
        }
        
        # Get relevant lessons
        lessons_result = self.lesson_index.get_relevant(module_name, limit=5)
        if lessons_result.get("success"):
            context["lessons"] = lessons_result.get("lessons", [])
        
        # Search session history for this module
        sessions_dir = self.config.get_state_dir() / "sessions"
        if sessions_dir.exists():
            recent_notes = []
            module_lower = module_name.lower()
            
            for session_file in sorted(sessions_dir.glob("*.json"), reverse=True)[:10]:
                try:
                    with open(session_file, "r", encoding="utf-8") as f:
                        session_data = json.load(f)
                        notes = session_data.get("notes", "")
                        if module_lower in notes.lower():
                            recent_notes.append({
                                "session_id": session_data.get("session_id"),
                                "date": session_data.get("started_at", "")[:10],
                                "notes_snippet": notes[:200] if notes else ""
                            })
                            if not context["last_worked"]:
                                context["last_worked"] = session_data.get("started_at", "")[:10]
                except Exception:
                    continue
            
            context["recent_sessions"] = recent_notes[:3]
        
        # Extract patterns from lessons
        for lesson in context["lessons"]:
            if lesson.get("tags"):
                context["patterns"].extend(lesson["tags"][:2])
        context["patterns"] = list(set(context["patterns"]))[:5]
        
        return context
    
    def get_context_for_task(self, task_description: str) -> Dict[str, Any]:
        """
        Get context relevant to a task description.
        
        Args:
            task_description: Description of the current task
            
        Returns:
            Context package with relevant lessons and patterns
        """
        context = {
            "success": True,
            "task": task_description,
            "lessons": [],
            "suggested_workflows": [],
            "quality_requirements": []
        }
        
        # Semantic search for lessons
        lessons_data = self.lesson_index.list_lessons()
        if lessons_data.get("success"):
            semantic_result = self.semantic.search_semantic(
                task_description, 
                lessons_data.get("lessons", []),
                limit=5
            )
            context["lessons"] = semantic_result.get("results", [])
        
        # Suggest workflows based on task keywords
        task_lower = task_description.lower()
        workflows = []
        if any(w in task_lower for w in ["bug", "error", "fix", "debug"]):
            workflows.append("/universal-debug")
        if any(w in task_lower for w in ["new", "create", "add", "implement"]):
            workflows.append("/universal-enhance")
        if any(w in task_lower for w in ["test", "pester", "verify"]):
            workflows.append("/universal-test")
        if any(w in task_lower for w in ["optimize", "performance", "speed"]):
            workflows.append("/universal-optimize")
        if any(w in task_lower for w in ["scaffold", "module", "function"]):
            workflows.append("/universal-scaffold")
        
        context["suggested_workflows"] = workflows[:3]
        
        # Add quality requirements based on complexity hints
        if any(w in task_lower for w in ["complex", "architecture", "design", "security"]):
            context["quality_requirements"] = [
                "Use sequential-thinking (8+ thoughts)",
                "Verify with perplexity-ask",
                "Present alternatives before implementing"
            ]
        else:
            context["quality_requirements"] = [
                "Use sequential-thinking for decisions",
                "Check relevant lessons"
            ]
        
        return context
    
    def get_full_context(self, query: str) -> Dict[str, Any]:
        """
        Get comprehensive context for any query (module or task).
        
        Args:
            query: Module name or task description
            
        Returns:
            Full context package
        """
        # Check if it looks like a module name (contains dots or starts with capital)
        if "." in query or (query and query[0].isupper() and " " not in query):
            return self.get_context_for_module(query)
        else:
            return self.get_context_for_task(query)

# =============================================================================
# PHASE 5C: WISDOM EXTRACTOR (AUTO-LEARNING)
# =============================================================================

class WisdomExtractor:
    """
    Automatic learning suggestion from session analysis.
    
    Analyzes current session and suggests potential lessons to create.
    """
    
    def __init__(self):
        self.config = AgentConfig
        self.sdk = AgentSDK()
        self.lesson_index = LessonIndex()
    
    def analyze_session(self) -> Dict[str, Any]:
        """
        Analyze current session for learning opportunities.
        
        Returns:
            Analysis results with patterns and suggestions
        """
        session_id = self.sdk._get_current_session_id()
        if not session_id:
            return {"success": False, "error": "No active session"}
        
        session = self.sdk._load_session(session_id)
        if not session:
            return {"success": False, "error": "Could not load session"}
        
        analysis = {
            "success": True,
            "session_id": session_id,
            "duration_minutes": 0,
            "patterns_detected": [],
            "mcp_insights": [],
            "potential_lessons": []
        }
        
        # Calculate duration
        start = datetime.fromisoformat(session.started_at)
        now = datetime.now()
        analysis["duration_minutes"] = round((now - start).total_seconds() / 60, 1)
        
        # Analyze MCP usage patterns
        mcp_counts: Dict[str, int] = {}
        total_thoughts = 0
        
        for entry in session.mcp_usage:
            tool = entry.get("tool", "unknown")
            mcp_counts[tool] = mcp_counts.get(tool, 0) + 1
            if tool == "sequential-thinking":
                total_thoughts += entry.get("thoughts", 0)
        
        # Generate insights
        if mcp_counts.get("sequential-thinking", 0) >= 3:
            analysis["mcp_insights"].append({
                "type": "heavy_reasoning",
                "detail": f"Used sequential-thinking {mcp_counts['sequential-thinking']} times with {total_thoughts} total thoughts",
                "suggestion": "Complex problem solving - consider documenting the approach"
            })
        
        if mcp_counts.get("perplexity-ask", 0) >= 2:
            analysis["mcp_insights"].append({
                "type": "research_heavy",
                "detail": f"Made {mcp_counts['perplexity-ask']} research queries",
                "suggestion": "New territory explored - document findings"
            })
        
        # Analyze notes for patterns
        notes = session.notes or ""
        
        # Detect bug fix pattern
        if any(w in notes.lower() for w in ["fix", "bug", "error", "resolved"]):
            analysis["patterns_detected"].append("bug_fix")
            analysis["potential_lessons"].append({
                "type": "Bug Fix",
                "trigger": "Detected bug fix activity in session",
                "suggested_title": "Bug Fix Pattern: [Describe the issue]",
                "template": "What was broken, why, and how it was fixed"
            })
        
        # Detect new implementation
        if any(w in notes.lower() for w in ["implement", "create", "add", "new feature"]):
            analysis["patterns_detected"].append("new_feature")
            analysis["potential_lessons"].append({
                "type": "Implementation Pattern",
                "trigger": "Detected new implementation activity",
                "suggested_title": "Implementation: [Feature Name]",
                "template": "Design decisions, trade-offs, and best practices discovered"
            })
        
        # Check for high confidence decisions
        if session.confidence_scores:
            high_conf = [c for c in session.confidence_scores if c.get("score", 0) >= 85]
            if high_conf:
                analysis["patterns_detected"].append("high_confidence_decision")
                analysis["potential_lessons"].append({
                    "type": "Verified Pattern",
                    "trigger": f"Made {len(high_conf)} high-confidence decisions",
                    "suggested_title": "Verified Approach: [Topic]",
                    "template": "What was verified and why it's reliable"
                })
        
        # Task count suggests significant work
        if session.task_count >= 3:
            analysis["patterns_detected"].append("multi_task_session")
            analysis["mcp_insights"].append({
                "type": "productive_session",
                "detail": f"Completed {session.task_count} tasks",
                "suggestion": "Productive session - summarize key learnings"
            })
        
        return analysis
    
    def suggest_lessons(self) -> Dict[str, Any]:
        """
        Generate lesson suggestions based on session analysis.
        
        Returns:
            List of suggested lessons with templates
        """
        analysis = self.analyze_session()
        if not analysis.get("success"):
            return analysis
        
        suggestions = []
        
        for potential in analysis.get("potential_lessons", []):
            existing = self.lesson_index.search_by_keywords(
                potential.get("suggested_title", "").replace("[", "").replace("]", ""),
                limit=1
            )
            
            # Only suggest if no similar lesson exists
            if not existing.get("results"):
                suggestions.append({
                    "type": potential["type"],
                    "trigger": potential["trigger"],
                    "suggested_title": potential["suggested_title"],
                    "template": potential["template"],
                    "priority": "high" if "bug" in potential["type"].lower() else "medium"
                })
        
        return {
            "success": True,
            "session_id": analysis["session_id"],
            "duration_minutes": analysis["duration_minutes"],
            "patterns_detected": analysis["patterns_detected"],
            "suggestions": suggestions,
            "suggestion_count": len(suggestions)
        }

# =============================================================================
# CLI INTERFACE
# =============================================================================

def main():
    parser = argparse.ArgumentParser(
        description="AgentSDK - Project SOUL Session Management + Lesson Intelligence",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Session commands
  python AgentSDK.py session-start --model "gemini-flash"
  python AgentSDK.py session-get
  python AgentSDK.py mcp-log --tool "sequential-thinking" --thoughts 8
  python AgentSDK.py session-end
  python AgentSDK.py get-stats
  
  # Lesson commands
  python AgentSDK.py lesson-index
  python AgentSDK.py lesson-list
  python AgentSDK.py lesson-search --query "scope"
  python AgentSDK.py lesson-relevant --query "module loading issue"
  python AgentSDK.py lesson-tags --tags "powershell,module-design"
  
  python AgentSDK.py version
        """
    )
    
    subparsers = parser.add_subparsers(dest="command", help="Available commands")
    
    # === SESSION COMMANDS ===
    
    # session-start
    start_parser = subparsers.add_parser("session-start", help="Start a new session")
    start_parser.add_argument("--model", type=str, help="Model name")
    
    # session-get
    get_parser = subparsers.add_parser("session-get", help="Get current session")
    get_parser.add_argument("--session-id", type=str, help="Specific session ID")
    
    # session-update
    update_parser = subparsers.add_parser("session-update", help="Update session")
    update_parser.add_argument("--model", type=str, help="Update model")
    update_parser.add_argument("--tier", type=str, help="Update tier")
    update_parser.add_argument("--notes", type=str, help="Add notes")
    update_parser.add_argument("--task-count", type=int, help="Update task count")
    
    # session-end
    subparsers.add_parser("session-end", help="End current session")
    
    # mcp-log
    mcp_parser = subparsers.add_parser("mcp-log", help="Log MCP tool usage")
    mcp_parser.add_argument("--tool", type=str, required=True, help="Tool name")
    mcp_parser.add_argument("--thoughts", type=int, help="Number of thoughts (sequential-thinking)")
    mcp_parser.add_argument("--query", type=str, help="Query text (perplexity-ask)")
    mcp_parser.add_argument("--duration-ms", type=int, help="Duration in milliseconds")
    
    # confidence-log
    conf_parser = subparsers.add_parser("confidence-log", help="Log confidence score")
    conf_parser.add_argument("--score", type=float, required=True, help="Confidence score (0-100)")
    conf_parser.add_argument("--justification", type=str, default="", help="Justification")
    
    # get-stats
    subparsers.add_parser("get-stats", help="Get session statistics")
    
    # === LESSON COMMANDS ===
    
    # lesson-index
    subparsers.add_parser("lesson-index", help="Rebuild lesson index")
    
    # lesson-list
    subparsers.add_parser("lesson-list", help="List all indexed lessons")
    
    # lesson-search
    search_parser = subparsers.add_parser("lesson-search", help="Search lessons by keyword")
    search_parser.add_argument("--query", type=str, required=True, help="Search query")
    search_parser.add_argument("--limit", type=int, default=5, help="Max results")
    
    # lesson-relevant
    relevant_parser = subparsers.add_parser("lesson-relevant", help="Find relevant lessons")
    relevant_parser.add_argument("--query", type=str, required=True, help="Task/context query")
    relevant_parser.add_argument("--limit", type=int, default=3, help="Max results")
    
    # lesson-tags
    tags_parser = subparsers.add_parser("lesson-tags", help="Search lessons by tags")
    tags_parser.add_argument("--tags", type=str, required=True, help="Comma-separated tags")
    tags_parser.add_argument("--limit", type=int, default=10, help="Max results")
    
    # === QUALITY COMMANDS ===
    
    # task-log
    task_parser = subparsers.add_parser("task-log", help="Log task completion")
    task_parser.add_argument("--name", type=str, required=True, help="Task name")
    task_parser.add_argument("--complexity", type=int, default=5, help="Complexity 1-10")
    task_parser.add_argument("--duration", type=float, default=0, help="Duration in minutes")
    
    # quality-check
    subparsers.add_parser("quality-check", help="Check quality gate compliance")
    
    # session-summary
    subparsers.add_parser("session-summary", help="Get comprehensive session summary")
    
    # === PHASE 5 ADVANCED COMMANDS ===
    
    # semantic-search
    semantic_parser = subparsers.add_parser("semantic-search", help="Semantic lesson search")
    semantic_parser.add_argument("--query", type=str, required=True, help="Search query")
    semantic_parser.add_argument("--limit", type=int, default=5, help="Max results")
    
    # get-context
    context_parser = subparsers.add_parser("get-context", help="Get proactive context for module/task")
    context_parser.add_argument("--query", type=str, required=True, help="Module name or task description")
    
    # analyze-session
    subparsers.add_parser("analyze-session", help="Analyze current session for patterns")
    
    # suggest-lessons
    subparsers.add_parser("suggest-lessons", help="Get auto-learning suggestions")
    
    # === MEMORY COMMANDS ===
    
    # memory-save
    ms_parser = subparsers.add_parser("memory-save", help="Save structured session memory")
    ms_parser.add_argument("--focus", type=str, help="Current focus")
    ms_parser.add_argument("--status", type=str, help="Current status")
    ms_parser.add_argument("--decided", type=str, help="Semicolon-separated decisions")
    ms_parser.add_argument("--pending", type=str, help="Semicolon-separated pending tasks")

    # memory-get
    subparsers.add_parser("memory-get", help="Get structured session memory")
    
    # === GOVERNANCE COMMANDS ===
    
    # governance-inject
    gov_inject_parser = subparsers.add_parser("governance-inject", help="Inject context-aware governance rules")
    gov_inject_parser.add_argument("--task-type", type=str, required=True, help="Task type: scaffold, debug, enhance, test, audit, optimize")
    gov_inject_parser.add_argument("--module", type=str, help="Module name (e.g., EmptyX.Downloader)")
    gov_inject_parser.add_argument("--model", type=str, help="Model name (auto-detected)")
    
    # governance-validate
    gov_validate_parser = subparsers.add_parser("governance-validate", help="Validate code for governance compliance")
    gov_validate_parser.add_argument("--file", type=str, required=True, help="Path to file to validate")
    gov_validate_parser.add_argument("--validators", type=str, help="Comma-separated validators (VerbNoun,EXVS,ErrorHandling)")
    gov_validate_parser.add_argument("--module", type=str, help="Module name for context")
    
    # Governance Policy
    gov_policy_parser = subparsers.add_parser("governance-policy", help="Get model policy")
    gov_policy_parser.add_argument("--model", type=str, help="Model name")
    
    # Active Policy (Dynamic)
    active_policy_parser = subparsers.add_parser("get-active-policy", help="Get resolved dynamic policy")
    active_policy_parser.add_argument("--active-file", type=str, default="", help="Active file path")
    active_policy_parser.add_argument("--command", type=str, default="", help="Recent command")

    # Version
    subparsers.add_parser("version", help="Get SDK version")
    
    args = parser.parse_args()
    
    sdk = AgentSDK()
    lesson_index = LessonIndex()
    quality_tracker = QualityTracker()
    semantic_search = SemanticSearch()
    context_injector = ContextInjector()
    wisdom_extractor = WisdomExtractor()
    result = {}
    
    # Session commands
    if args.command == "session-start":
        result = sdk.session_start(model=args.model)
    elif args.command == "session-get":
        result = sdk.session_get(session_id=getattr(args, "session_id", None))
    elif args.command == "session-update":
        kwargs = {}
        if args.model:
            kwargs["model"] = args.model
        if args.tier:
            kwargs["tier"] = args.tier
        if args.notes:
            kwargs["notes"] = args.notes
        if args.task_count:
            kwargs["task_count"] = args.task_count
        result = sdk.session_update(**kwargs)
    elif args.command == "session-end":
        result = sdk.session_end()
    elif args.command == "mcp-log":
        kwargs = {"tool": args.tool}
        if args.thoughts:
            kwargs["thoughts"] = args.thoughts
        if args.query:
            kwargs["query"] = args.query
        if args.duration_ms:
            kwargs["duration_ms"] = args.duration_ms
        result = sdk.mcp_log(**kwargs)
    elif args.command == "confidence-log":
        result = sdk.confidence_log(score=args.score, justification=args.justification)
    elif args.command == "get-stats":
        result = sdk.get_stats()
    
    # Lesson commands
    elif args.command == "lesson-index":
        result = lesson_index.index_lessons()
    elif args.command == "lesson-list":
        result = lesson_index.list_lessons()
    elif args.command == "lesson-search":
        result = lesson_index.search_by_keywords(args.query, limit=args.limit)
    elif args.command == "lesson-relevant":
        result = lesson_index.get_relevant(args.query, limit=args.limit)
    elif args.command == "lesson-tags":
        tags = [t.strip() for t in args.tags.split(",")]
        result = lesson_index.search_by_tags(tags, limit=args.limit)
    
    # Quality commands
    elif args.command == "task-log":
        result = quality_tracker.log_task(
            name=args.name,
            complexity=args.complexity,
            duration_min=args.duration
        )
    elif args.command == "quality-check":
        result = quality_tracker.check_quality_gates()
    elif args.command == "session-summary":
        result = quality_tracker.get_session_summary()
    
    # Phase 5 Advanced commands
    elif args.command == "semantic-search":
        lessons_data = lesson_index.list_lessons()
        if lessons_data.get("success"):
            result = semantic_search.search_semantic(
                args.query, 
                lessons_data.get("lessons", []),
                limit=args.limit
            )
        else:
            result = lessons_data
    elif args.command == "get-context":
        result = context_injector.get_full_context(args.query)
    elif args.command == "analyze-session":
        result = wisdom_extractor.analyze_session()
    elif args.command == "suggest-lessons":
        result = wisdom_extractor.suggest_lessons()
    
    # Memory commands
    elif args.command == "memory-save":
        decided = [d.strip() for d in args.decided.split(";")] if args.decided else None
        pending = [p.strip() for p in args.pending.split(";")] if args.pending else None
        result = sdk.memory_save(
            focus=args.focus,
            status=args.status,
            decided=decided,
            pending=pending
        )
    elif args.command == "memory-get":
        result = sdk.memory_get()
    
    # Governance commands
    elif args.command == "governance-inject":
        result = sdk.governance_inject_context(
            task_type=args.task_type,
            module=getattr(args, "module", None),
            model=getattr(args, "model", None)
        )
    elif args.command == "governance-validate":
        validators = None
        if getattr(args, "validators", None):
            validators = [v.strip() for v in args.validators.split(",")]
        result = sdk.governance_validate_file(
            file_path=args.file,
            validators=validators,
            module=getattr(args, "module", None)
        )
    elif args.command == "governance-policy":
        result = sdk.governance_get_policy(model=getattr(args, "model", None))
    
    elif args.command == "get-active-policy":
        result = sdk.get_active_policy(
            active_file=getattr(args, "active_file", ""), 
            command=getattr(args, "command", "")
        )

    elif args.command == "version":
        result = sdk.get_version()
    else:
        parser.print_help()
        sys.exit(1)
    
    # Output as JSON
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result.get("success", True) else 1

if __name__ == "__main__":
    sys.exit(main())
