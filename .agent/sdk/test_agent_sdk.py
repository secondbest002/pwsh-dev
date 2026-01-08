#!/usr/bin/env python3
"""
test_agent_sdk.py - Pytest tests for AgentSDK
==============================================

Run with: python -m pytest test_agent_sdk.py -v
"""

import pytest
import json
import os
from pathlib import Path
from datetime import datetime

# Import SDK
from AgentSDK import AgentSDK, AgentConfig, SessionState


class TestAgentConfig:
    """Tests for AgentConfig class."""
    
    def test_get_agent_root(self):
        """Test that agent root discovery works."""
        root = AgentConfig.get_agent_root()
        assert root.exists()
        # Should contain brain_manifest.json
        manifest = root / "brain_manifest.json"
        assert manifest.exists()
    
    def test_get_tier_for_model_gemini_flash(self):
        """Test tier mapping for Gemini Flash."""
        tier = AgentConfig.get_tier_for_model("gemini-3-flash")
        assert tier == "ultra-strict"
    
    def test_get_tier_for_model_claude(self):
        """Test tier mapping for Claude models."""
        tier = AgentConfig.get_tier_for_model("claude-sonnet")
        assert tier == "guided"
    
    def test_get_tier_for_model_unknown(self):
        """Test tier mapping for unknown model."""
        tier = AgentConfig.get_tier_for_model("unknown-model-xyz")
        assert tier == "moderate-strict"  # Default


class TestSessionState:
    """Tests for SessionState dataclass."""
    
    def test_session_to_dict(self):
        """Test session serialization."""
        session = SessionState(
            session_id="test-001",
            started_at="2026-01-08T00:00:00",
            model="test-model",
            tier="moderate-strict"
        )
        data = session.to_dict()
        assert data["session_id"] == "test-001"
        assert data["model"] == "test-model"
        assert data["status"] == "active"
    
    def test_session_from_dict(self):
        """Test session deserialization."""
        data = {
            "session_id": "test-002",
            "started_at": "2026-01-08T00:00:00",
            "model": "test-model",
            "tier": "moderate-strict",
            "status": "active",
            "mcp_usage": [],
            "confidence_scores": [],
            "task_count": 0,
            "notes": "",
            "ended_at": None
        }
        session = SessionState.from_dict(data)
        assert session.session_id == "test-002"
        assert session.tier == "moderate-strict"


class TestAgentSDK:
    """Tests for AgentSDK class."""
    
    @pytest.fixture
    def sdk(self):
        """Create SDK instance."""
        return AgentSDK()
    
    def test_session_start(self, sdk):
        """Test session initialization."""
        result = sdk.session_start(model="pytest-model")
        assert result["success"] == True
        assert "session" in result
        assert result["session"]["model"] == "pytest-model"
        assert result["session"]["status"] == "active"
        
        # Clean up
        sdk.session_end()
    
    def test_session_get(self, sdk):
        """Test session retrieval."""
        # Start a session first
        sdk.session_start(model="test-get")
        
        result = sdk.session_get()
        assert result["success"] == True
        assert result["session"]["model"] == "test-get"
        
        # Clean up
        sdk.session_end()
    
    def test_session_get_no_session(self, sdk):
        """Test session retrieval when no active session."""
        # Ensure no active session
        sdk.session_end()
        
        result = sdk.session_get()
        assert result["success"] == False
        assert "error" in result
    
    def test_mcp_log(self, sdk):
        """Test MCP usage logging."""
        sdk.session_start(model="test-mcp")
        
        result = sdk.mcp_log(
            tool="sequential-thinking",
            thoughts=8
        )
        assert result["success"] == True
        assert result["entry"]["tool"] == "sequential-thinking"
        assert result["entry"]["thoughts"] == 8
        assert result["total_usage"] == 1
        
        # Clean up
        sdk.session_end()
    
    def test_confidence_log(self, sdk):
        """Test confidence score logging."""
        sdk.session_start(model="test-confidence")
        
        result = sdk.confidence_log(
            score=85.0,
            justification="Verified via official docs"
        )
        assert result["success"] == True
        assert result["entry"]["score"] == 85.0
        assert result["average_confidence"] == 85.0
        
        # Clean up
        sdk.session_end()
    
    def test_get_stats(self, sdk):
        """Test statistics retrieval."""
        sdk.session_start(model="test-stats")
        sdk.mcp_log(tool="sequential-thinking", thoughts=10)
        sdk.mcp_log(tool="perplexity-ask", query="test query")
        
        result = sdk.get_stats()
        assert result["success"] == True
        assert result["total_mcp_calls"] == 2
        assert result["total_thoughts"] == 10
        assert "sequential-thinking" in result["mcp_usage_counts"]
        
        # Clean up
        sdk.session_end()
    
    def test_session_end(self, sdk):
        """Test session finalization."""
        sdk.session_start(model="test-end")
        
        result = sdk.session_end()
        assert result["success"] == True
        assert result["session"]["status"] == "completed"
        assert result["session"]["ended_at"] is not None
    
    def test_get_version(self, sdk):
        """Test version info."""
        result = sdk.get_version()
        assert "version" in result
        assert "author" in result
        assert result["version"] == "1.0.0"


if __name__ == "__main__":
    pytest.main([__file__, "-v"])
