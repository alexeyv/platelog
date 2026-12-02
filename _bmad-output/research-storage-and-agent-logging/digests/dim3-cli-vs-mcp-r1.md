# Digest: Dimension 3 — CLI + Agent Skill vs. MCP Server Architecture

**Accessed:** 2026-12-01  
**Scope:** Token/context overhead, progressive disclosure, portability across Claude Code / Codex / OpenClaw / Antigravity / VPS remote sessions, agent-first CLI design contracts (`--json`, structured errors, `--dry-run`, idempotency, introspection), and when MCP still wins.

## Claims Extracted

1. **Upfront MCP schema bloat vs. filesystem/code progressive disclosure (Anthropic Engineering, Nov 2025)**
   - Claim: Loading full MCP tool definitions upfront into context causes severe token bloat (e.g., 150,000 tokens across large multi-server toolsets); exposing tools via filesystem/code discovery reduced token consumption from 150,000 to 2,000 tokens — a 98.7% reduction — while enabling local data filtering and multi-step orchestration without bouncing intermediate payloads through model context.
   - Source: https://www.anthropic.com/research/code-execution-with-mcp
   - Publisher: Anthropic Engineering
   - Pub date: 2025-11-04
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: performance/architecture

2. **Empirical MCP vs. CLI token & latency benchmark (`scalekit-inc/mcp-vs-cli-benchmark`, 2026)**
   - Claim: Across 5 identical GitHub tasks run with Claude Sonnet 4, MCP consumed 1.3x to 80x more tokens than CLI (`gh`) due to per-turn tool schema injection (e.g., repo info: 1,365 CLI vs 27,313 MCP tokens; PR details: 1,648 vs 19,085; summarize PRs by contributor: 4,998 vs 400,013). Both achieved 100% task completion; CLI was faster on simple single-command lookups (3.6s vs 7.5s), while MCP was faster on complex structured metadata queries where CLI incurred trial-and-error shell calls (7.7s / 2 calls vs 50.8s / 8 calls).
   - Source: https://github.com/scalekit-inc/mcp-vs-cli-benchmark
   - Publisher: Scalekit (GitHub)
   - Pub date: 2026 (repo README)
   - Accessed: 2026-12-01
   - Confidence: high (note: secondary blog summaries claimed a 28% MCP failure rate; primary GitHub repo reports 100% completion on both — primary source wins)
   - Class: performance/scale

3. **Practitioner token measurement of real MCP servers vs. minimal CLI scripts (Mario Zechner, Nov 2025)**
   - Claim: Real-world browser MCP servers consume substantial static context before any user turn — Playwright MCP (21 tools) uses 13.7k tokens (6.8% of a 200k window) and Chrome DevTools MCP (26 tools) uses 18.0k tokens (9.0%) — and force all intermediate output through the agent's context, whereas small Bash-invoked CLI tools compose via pipes/files with near-zero idle context overhead.
   - Source: https://mariozechner.at/posts/2025-11-02-what-if-you-dont-need-mcp/
   - Publisher: Mario Zechner
   - Pub date: 2025-11-02
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: performance/architecture

4. **Cloudflare Code Mode confirms code-writing over discrete JSON tool-calling (Cloudflare, 2025)**
   - Claim: Cloudflare's "Code Mode" engineering writeup independently confirmed Anthropic's finding: LLMs perform better and use far fewer tokens when writing code/commands against concise typed interfaces than orchestrating dozens of discrete JSON-schema tool calls.
   - Source: https://blog.cloudflare.com/code-mode/
   - Publisher: Cloudflare Blog
   - Pub date: 2025
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/pattern

5. **Agent Skills open specification & 3-tier progressive disclosure (Anthropic Oct 2025 + `agentskills.io`)**
   - Claim: The Agent Skills format (`agentskills.io`, originally introduced by Anthropic Oct 16, 2025) packages domain instructions (`SKILL.md` with YAML frontmatter `name`/`description` + optional `scripts/`, `references/`, `assets/`) using 3-level progressive disclosure: (1) only `name` + `description` pre-loaded at startup, (2) full `SKILL.md` loaded on trigger, (3) bundled references/scripts loaded only when needed. The open format runs portably across Claude Code, OpenAI Codex, OpenClaw, Antigravity, and other compliant harnesses.
   - Sources: https://www.anthropic.com/research/equipping-agents-for-the-real-world-with-agent-skills ; https://agentskills.io/specification
   - Publisher: Anthropic Engineering / Agent Skills Specification (`agentskills.io`)
   - Pub date: 2025-10-16 / 2026
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: compatibility/ecosystem

6. **Agent-first CLI design contract (Justin Poehnelt Mar 2026 + Anthropic Tool Design Sep 2025 + `clig.dev`)**
   - Claim: Retrofitting a human-first CLI for agents fails because human DX optimizes for forgiveness/interactive prompts while agent DX requires determinism and defense-in-depth: machine-readable `--json` on `stdout` (logs/warnings on `stderr`), raw JSON payload inputs alongside ergonomic flags, runtime schema introspection (`--describe` / concise `--help`), non-interactive fail-fast defaults, `--dry-run` simulation, idempotency, semantic exit codes, actionable structured error payloads enumerating valid values/next commands, and field/pagination limits to prevent context bloat.
   - Sources: https://justin.poehnelt.com/posts/rewrite-your-cli-for-ai-agents/ ; https://www.anthropic.com/research/writing-tools-for-agents ; https://clig.dev/
   - Publisher: Justin Poehnelt / Anthropic Engineering / Command Line Interface Guidelines
   - Pub date: 2026-03-04 / 2025-09-11 / ongoing
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: pattern/architecture

7. **When MCP beats CLI (verified from `macro-mcp` & `johnste/eats` architectures)**
   - Claim: MCP remains essential when the client has **no local shell or filesystem access** — notably consumer mobile/web chat apps (Claude.ai iOS/Android/Web) connecting remotely over Streamable HTTP with OAuth 2.1 (`RFC 9728` resource metadata, as implemented in both `macro-mcp` and `johnste/eats`) — or when strict remote credential isolation / multi-tenant sandboxing is required.
   - Sources: https://github.com/johnste/eats/blob/main/apps/api/src/routes/mcp.ts ; https://github.com/frictionlesscode/macro-mcp/blob/main/src/macro_mcp/server.py
   - Publisher: `johnste/eats` & `frictionlesscode/macro-mcp`
   - Pub date: 2026-10 / 2026-11
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/integration


## Round 2 Freshness Verification (Late-2026 MCP Tool Search Check)

8. **Anthropic Tool Search (`defer_loading: true`) mitigates — but does not erase — the MCP overhead tradeoff**
   - Claim: Anthropic's official Tool Search capability (`defer_loading: true`, on by default in Claude Code for MCP tools per `code.claude.com/docs/en/mcp` and `platform.claude.com/docs/en/agents-and-tools/tool-use/tool-search-tool`) keeps deferred MCP schemas out of initial context and dynamically expands only matched `tool_reference` blocks (up to 5 by default). Consequently, raw eager-loading MCP bloat benchmarks (2025–early 2026) represent the worst case on older/non-deferring clients; however, MCP still carries daemon/OAuth/transport setup, gateway compatibility edge cases, and non-composability compared to a local CLI + `agentskills/agentskills` skill (27.8k stars, pushed 2026-11-04).
   - Sources: https://platform.claude.com/docs/en/agents-and-tools/tool-use/tool-search-tool ; https://code.claude.com/docs/en/mcp ; https://github.com/agentskills/agentskills ; https://github.com/modelcontextprotocol/modelcontextprotocol
   - Publisher: Anthropic (Claude Platform & Claude Code Docs) / GitHub
   - Pub date: 2026-11 / 2026-12 (live docs & repo commits)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: compatibility/ai-landscape
