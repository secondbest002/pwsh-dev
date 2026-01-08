---
trigger: always_on
glob:
description: Thought Protocols - MCP Tool Usage Guidelines
---
# Thought Protocols 🧠

## Sequential-Thinking Usage

Use `sequential-thinking` for deep reasoning and hypothesis generation.

### Minimum Thought Requirements

| Task Complexity | Min Thoughts | Examples |
|:---|:---|:---|
| **Complex** | 8-10 | Architectural design, subtle debugging, security logic |
| **Medium** | 5-7 | Feature implementation, refactoring, test design |
| **Simple** | 3-4 | Variable rename, formatting, config changes |

### Natural Degradation

The minimum is just a floor - use as many thoughts as needed:
- If hypothesis fails, add more thoughts to revise
- If edge cases emerge, branch and explore
- If uncertain, keep thinking until confident

### Trigger Conditions

Use sequential-thinking when task requires:
- ✅ Reasoning about trade-offs
- ✅ Hypothesis generation and testing
- ✅ Edge case analysis
- ✅ Root cause debugging
- ✅ Architectural design decisions
- ✅ Security/safety verification

### Documentation

Always document thought count in plans:
> "I used sequential-thinking with 8 thoughts to evaluate this architectural decision."

---

## Perplexity-Ask Usage

Use `perplexity-ask` to verify external facts and modern best practices.

### Rate Limit Management

- **Daily Limit**: 33 requests per day (~1.4/hour)
- **Strategy**: Maximize usage for high-value queries, batch research when possible

### Priority Usage (Use Liberally)

✅ **Post-2024 Information**  
- New PowerShell features, .NET updates
- Modern alternatives to legacy patterns
- Recent security best practices

✅ **Obscure APIs**  
- Niche .NET classes
- Complex cmdlet parameter sets
- Underdocumented third-party libraries

✅ **Syntax Validation**  
- Confirm parameter names for complex cmdlets
- Verify correct usage patterns
- Check for breaking changes

✅ **Best Practices Research**  
- "What is the modern way to X in PowerShell?"
- "Are there security concerns with approach Y?"
- "What is the recommended pattern for Z?"

### Avoid (Use Sparingly)

❌ Well-known PowerShell basics (Get-Command, Get-Process, etc.)  
❌ Already-documented patterns in codebase  
❌ Lessons already captured in `.agent/lessons`

### Query Format

Be specific and context-aware:
- ❌ Vague: "How to handle errors?"
- ✅ Specific: "What is the recommended pattern for handling HttpClient timeout exceptions in PowerShell 7.4 with proper cleanup?"

---

## Puppeteer Usage

Use `puppeteer` to read official documentation when precision is critical.

### Use Cases

✅ **Microsoft Learn Documentation**  
- Extract precise parameter info for .NET classes
- Verify cmdlet syntax from official docs
- Check version compatibility notes

✅ **Cross-Reference Ambiguous Perplexity Results**  
- If perplexity gives conflicting info, verify with source
- When dealing with mission-critical code (security, data integrity)

✅ **API Reference Extraction**  
- Get complete interface definitions
- Extract all overload signatures
- Verify return types and exceptions

### Protocol

1. Navigate to official docs URL (e.g., Microsoft Learn)
2. Use cleanup mode to extract clean content
3. Cross-reference with perplexity findings
4. Cite source in implementation plan

---

## Workflow Integration

### Universal-Debug (Detective Mode)
- Sequential-thinking: 8-10 thoughts for root cause analysis
- Perplexity-ask: Research obscure error messages or framework bugs
- Puppeteer: Verify official documentation if debugging .NET internals

### Universal-Scaffold (Architect Mode)
- Sequential-thinking: 8-10 thoughts for architectural design
- Perplexity-ask: Research modern patterns, best practices
- Lesson recall: Cite relevant architectural lessons

### Universal-Test (Scientist Mode)
- Sequential-thinking: 5-7 thoughts for test design
- Perplexity-ask: Verify Pester 5 best practices if uncertain
- Focus on edge cases from thought analysis

### Universal-Enhance (Enhancement Mode)
- Sequential-thinking: 5-7 thoughts for feature design
- Perplexity-ask: Research state-of-the-art approaches
- Mentor mode: Question necessity before implementing

### Universal-Audit (Auditor Mode)
- Sequential-thinking: 5-7 thoughts for compliance analysis
- Perplexity-ask: Verify security best practices
- Lesson recall: Check for known anti-patterns

---

## Self-Audit Questions

Before coding, ask yourself:

1. **Have I thought deeply enough?**  
   - Count thoughts used - does it meet minimum for complexity?

2. **Have I verified external facts?**  
   - Am I using post-2024 info? Obscure APIs? If yes, did I use perplexity-ask?

3. **Have I cited official sources?**  
   - For critical code, did I verify with puppeteer + official docs?

4. **Can I explain my reasoning?**  
   - Can I document the thought process in the implementation plan?

If any answer is "no", complete the missing step before coding.
