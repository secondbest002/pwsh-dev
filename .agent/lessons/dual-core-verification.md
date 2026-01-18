# Lesson: Dual-Core Verification (The Tribunal Pattern) ⚖️

## The Trap
**Single-Model Blindness**: When an Agent plans and executes alone, it often suffers from "confirmation bias" regarding its own logic. It cannot easily "step outside" itself to critique the plan, leading to logical gaps that are only found after code is written (or worse, executed).

## The Solution
**The Tribunal Pattern (Dual-Core Architecture)**:
Establish a secondary, independent model (in this case, the `Gemini CLI`) to act as a **Critic** or **Judge**.
1.  **Strict separation**: The Judge does not "Write"; it only "Reviews".
2.  **Persona Injection**: The Judge behaves according to a "Core Principles" prompt (Safety, Quality) that is distinct from the Worker's prompt (Speed, Efficiency).
3.  **Mandatory Gate**: The Worker cannot proceed to Execution until the Judge returns `VERDICT: APPROVED`.

## The Why
Two "brains" are better than one, especially when they have opposed goals (Creation vs. Validation). By offloading the critical analysis to a separate process/model:
-   We reduce the cognitive load on the primary agent.
-   We enforce a "Red Team" security layer by default.
-   We create a verifiable "Paper Trail" of decisions (Plan -> Critique -> Verdict).

## Code Example
```powershell
# Worker creates plan
$Plan = Get-Content ./plan.md

# Judge reviews plan
$Verdict = Submit-PlanToJudge -Path ./plan.md

if ($Verdict -match "REJECTED") {
    throw "Plan rejected by Tribunal. Revise immediately."
}
```
