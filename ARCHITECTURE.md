# System Architecture & Technical Design

This document outlines the architectural blueprint, module boundaries, data flows, and design principles for this application.

See also: GEMINI.md, CLAUDE.md, HANDOFF.md.

---

## 1. High-Level System Architecture

The system is designed for **high velocity, rapid verification, and rock-solid reliability**. It cleanly separates the React client interface, the backend orchestration engine, modular capability capsules, and data persistence.

```mermaid
flowchart TD
    subgraph ClientLayer ["React Client Interface (project/frontend)"]
        UI["React 19 / Vite / Next.js\nTailwind CSS + Lucide Icons"]
        State["State Management & Hooks\n(Context / Zustand / TanStack Query)"]
        UI --- State
    end

    subgraph CoreEngine ["Core Backend & Orchestration (project/backend)"]
        API["API Router & Endpoints\n(FastAPI / Express / Next.js API)"]
        Orchestrator["Agent Orchestration Engine\n(LangGraph / AI SDK / Custom Loop)"]
        ToolManager["Tool Registry & Execution Manager"]
    end

    subgraph CapsuleUnits ["Capsules & Subroutines (capsules/)"]
        C1["Capsule A: Parsing / Ingestion"]
        C2["Capsule B: Reasoning & Plan Extraction"]
        C3["Capsule C: Action Synthesis & Code Exec"]
    end

    subgraph ExternalServices ["External Services & LLMs"]
        LLM["LLM Providers\n(Gemini 2.5 Flash/Pro, Claude, OpenAI)"]
        Search["Web & Retrieval Tools\n(Tavily, Firecrawl, Exa)"]
        DB["Data Layer\n(SQLite / Postgres / Vector Store)"]
    end

    UI -->|HTTP / SSE / WebSocket| API
    API --> Orchestrator
    Orchestrator --> ToolManager
    ToolManager --> CapsuleUnits
    Orchestrator --> LLM
    ToolManager --> Search
    ToolManager --> DB
    CapsuleUnits --> LLM
```

---

## 2. Directory Layout & Module Responsibilities

```text
workspace/
├── project/              # Primary production codebase
│   ├── src/              # Application source code
│   │   ├── components/   # Modular React UI components
│   │   ├── hooks/        # React custom hooks for state & data fetching
│   │   ├── api/          # Route handlers & endpoints
│   │   ├── agent/        # Prompts, agent chains, tool definitions
│   │   └── types/        # TypeScript interfaces & domain models
│   └── tests/            # Smoke tests & validation scripts
│
├── capsules/             # Isolated, self-contained functional modules / micro-tools
│   └── README.md         # Capsule registry and contract specs
│
├── .claude/              # Claude Code configuration & skills
│   └── skills/           # Agent workflows, runbooks, and engineering playbooks
│       ├── rapid-sprint/     # Scope management and sprint velocity
│       ├── release-readiness/# Smoke testing, seed fixtures, and walkthrough verification
│       └── capsule-builder/  # Pattern for creating modular capsules
│
├── .agents/              # Antigravity agent configuration
│   └── rules/            # Antigravity rule triggers & operational policies
│       └── capsule-guidelines.md # Standards for building modular capsules
│
├── ARCHITECTURE.md       # System design and component map (this file)
├── GEMINI.md             # Antigravity / Gemini agent rules and guidelines
├── CLAUDE.md             # Claude Code memory and instructions
├── HANDOFF.md            # Live status board, milestone checklist, blockers
├── .env                  # Local secrets and API keys (git-ignored)
├── .env.example          # Environment variable template
├── .gitignore            # Git exclusion rules
└── .claudeignore         # Claude context reduction rules
```

---

## 3. Data & Interaction Flow

```mermaid
sequenceDiagram
    autonumber
    actor User as User
    participant React as React UI
    participant API as API Handler
    participant Agent as Agent / Orchestrator
    participant Capsule as Functional Capsule
    participant LLM as Gemini / LLM API
    participant Cache as Mock / Cache Layer

    User->>React: Submit prompt / action
    React->>API: POST /api/agent/run
    API->>Agent: Initialize run context

    alt Offline / Fast Verification Mode Enabled
        Agent->>Cache: Retrieve cached fixture
        Cache-->>Agent: Fixture data
    else Live Inference
        Agent->>LLM: Stream prompt + tool definitions
        LLM-->>Agent: Tool call requested
        Agent->>Capsule: Invoke capsule subroutine
        Capsule-->>Agent: Subroutine output
        Agent->>LLM: Stream tool output
        LLM-->>Agent: Final synthesized response
    end

    Agent-->>API: Stream tokens & status updates
    API-->>React: Server-Sent Events (SSE)
    React-->>User: Optimistic render & progressive streaming UI
```

---

## 4. Technology Stack Strategy

| Layer | Technology Choice | Rationale |
| :--- | :--- | :--- |
| **Frontend UI** | **React** + TypeScript + Tailwind CSS | Component reusability, rich ecosystem, instant visual polish. |
| **State / Fetching**| TanStack Query / React Context | Smooth cache management, clean loading/error state handling. |
| **Backend / API** | Python (FastAPI) or Node.js (Next.js/Express) | Async streaming support, strong agent tooling. |
| **Primary LLM** | Google Gemini 2.5 Flash / Pro | Generous context window, ultra-low latency, multimodal. |
| **Database** | SQLite / DuckDB or PostgreSQL | Zero-friction local setup, portable, fast queries. |
| **Tools & Search** | Tavily / Firecrawl / Exa | High accuracy web search and extraction APIs. |

---

## 5. Resiliency & Failure Defense

In production or live walkthroughs, external APIs can experience network latency or rate-limiting. The architecture implements these safeguards:

1. **Dual Mode (Live vs Mock Fixtures):**
   - Toggleable via `MOCK_LLM_RESPONSES=true` in `.env`.
   - Allows recording successful agent trajectories into static JSON fixtures for deterministic verification and offline operation.
2. **Defensive Timeouts & Graceful UI Fallbacks:**
   - Strict 15-second timeouts on external LLM calls.
   - React components render friendly fallback messages and retry options instead of unhandled crashes.
3. **Deterministic Seed State:**
   - Booting with `AUTO_SEED_DATA=true` preloads realistic sample data, ensuring the React UI is instantly interactive.

---

## 6. Development & Milestone Protocol

- **Phase 1: Foundation & Core Loop**
  - Scaffold React application and API service; establish single-command dev environment and verify basic data flow.
- **Phase 2: Core Capability & Capsules**
  - Build primary business logic, agent orchestration, and standalone capabilities in `capsules/`.
- **Phase 3: React UI Polish & Error Boundaries**
  - Refine React UX with responsive layouts, streaming indicators, and robust error recovery.
- **Phase 4: Release Verification & Walkthrough**
  - Run end-to-end smoke tests, verify clean boots, and confirm walkthrough readiness.
