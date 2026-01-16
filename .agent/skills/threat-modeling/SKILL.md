---
name: threat-modeling
description: Security-by-Design skill using STRIDE. Use when asked to "secure", "threat model", "analyze risks", or "review architecture" security.
---

# Threat Modeling Protocol (STRIDE) 🛡️

## Objective
Analyze the system design for vulnerabilities *before* or *during* implementation.

## The STRIDE Matrix
For every data flow or component, ask:

| Threat | Violation | Mitigation Strategy |
| :--- | :--- | :--- |
| **S**poofing | Authentication | Strong Auth, MFA, PKI, Signatures |
| **T**ampering | Integrity | Checksums, HMAC, Immutable Logs, Signatures |
| **R**epudiation | Non-repudiation | Audit Trails, Secure Logging |
| **I**nformation Disclosure | Confidentiality | **Encryption** (At Rest/Transit), ACLs, Scrubbing |
| **D**enial of Service | Availability | Rate Limiting, CDN, Circuit Breakers |
| **E**levation of Privilege | Authorization | Least Privilege, RBAC, Input Validation |

## Output Format
When tasked with a Threat Model, produce this table:

### 1. Asset Analysis
-   **Data Assets**: (e.g., User Credentials, API Keys)
-   **Trust Boundaries**: (e.g., Internet vs. Internal Network)

### 2. Threat Analysis (STRIDE)
-   **[S]poofing**: Risk of XYZ... -> Mitigation: Implement JWT.
-   **[I]nformation Disclosure**: Risk of Logging Secrets... -> Mitigation: Use `Mask-Secret`.

### 3. Security Requirements
-   [ ] Must use TLS 1.3
-   [ ] Must validate all inputs
