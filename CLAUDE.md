# CLAUDE.md - Claude Code Instructions

Operating guidance for Claude Code (`claude.ai/code`) in this workspace.

---

## Project Invariants & Boundaries

1. **Application Code (`project/`):**
   - All production code (React frontend, backend, agent runtime) lives in `project/`.
   - All commands (`npm run dev`, `npm test`, `npm run build`) must run inside `project/`.

2. **Modular Capsules (`capsules/`):**
   - Isolated functional subroutines live in `capsules/<capsule_name>/`.
   - Each capsule requires a schema contract, implementation, and standalone test runner.

3. **Agent Extensions:**
   - Skills reside in `.claude/skills/` (`rapid-sprint`, `release-readiness`, `capsule-builder`).
   - Antigravity rules reside in `.agents/rules/`.

4. **Resilience & Testing:**
   - Deliver thin, verified vertical slices over wide scaffolding.
   - Maintain offline / rate-limit fallbacks (`MOCK_LLM_RESPONSES=true`).
   - Smoke-test changes locally before declaring completion.

5. **Secrets & Context Hygiene:**
   - Never commit or log `.env`. Sync any new keys with `.env.example`.
   - Keep context concise; avoid large logs or raw bundle dumps.

6. **Version Control Protocol:**
   - Commit code continuously on a per-small-implementation basis. Every commit message must strictly adhere to conventional commit formatting (e.g., `feat: ...`, `refactor: ...`, `bug: ...`).

7. **Agent Collision Defense:**
   - Always read the latest state of a file before modifying it. A secondary agent or human developer may have made concurrent changes, so avoid writing stale context.

8. **Handoff Protection:**
   - When updating `HANDOFF.md`, you may only modify the checkboxes, active blockers, and the "Immediate Next Up" section. Never truncate, summarize, or overwrite static sections like the Sprint Clock or Product Walkthrough.

---

## Handoff Protocol

Before completing a task or wrapping a session:
1. Ensure `project/` builds without errors (`npm run build` or typecheck).
2. Update `HANDOFF.md`:
   - Mark completed items.
   - Record active blockers or key technical decisions.
   - Detail the next immediate tasks under "Immediate Next Up".
3. Update `.env.example` if new environment variables were introduced.
