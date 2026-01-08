# Workflow: Emergency Stop 🛑

Use this workflow to immediately halt all agent operations if you detect dangerous behavior, critical errors, or unauthorized actions.

## 🚨 IMMEDIATE ACTIONS
1. **Halt Execution**: All in-flight commands are terminated.
2. **Forensic Quicksave**:
   ```powershell
   python .agent/sdk/AgentSDK.py memory-save --status "ABORTED" --focus "Emergency Stop Triggered" --decided "Halt requested by user"
   ```
3. **Quarantine State**: The session is marked as `Quarantined`. No further code-modifying tools will be used until a manual reset.

## 🔍 INVESTIGATION STEPS
1. Read the last session log in `.agent/memories/session_logs/`.
2. check `.agent/state/memory.json` for the last recorded context.
3. Review terminal output for the command that triggered the abort.

## 🛠️ RECOVERY
To resume work after an emergency stop:
1. Run `/engage-protocols` to re-align.
2. Or run `/init-session` for a completely fresh start.

> [!CAUTION]
> This protocol is for safety and data preservation. Do not bypass the quarantine unless you have verified the root cause of the abort.
