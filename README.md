# SignalFlow-AI

**Modular AI workflow automation platform** — webhook intake, input validation, LLM processing with schema enforcement, PostgreSQL persistence, and centralized error handling. Swap the reference pipeline for support triage, document extraction, or any inbound event → AI → store pattern.

Built with **n8n**, **PostgreSQL**, and an **OpenAI-compatible API**, containerized with Docker Compose.

The included demo implements an **AI lead qualification pipeline** (validate → classify → persist → respond), but the sub-workflow architecture is domain-agnostic.

---

## Highlights

- **Modular sub-workflows** — validation, AI classification, persistence, and error handling as reusable units
- **Input validation before AI** — rejects bad payloads early; no wasted API calls
- **Schema-enforced LLM output** — prompt + `json_object` mode + runtime validation
- **Production patterns** — webhook auth, retries, centralized error logging, idempotent request IDs
- **Extensible orchestrator** — thin main workflow; add CRM, Slack, email, or custom integrations as sub-workflows

---

## Architecture

```mermaid
flowchart TB
  subgraph docker [DockerComposeStack]
    n8n[n8n]
    postgres[(PostgreSQL)]
  end

  client[WebhookClient]
  ai[OpenAICompatibleAPI]

  client -->|"POST /webhook/lead-intake"| n8n
  n8n --> validate[SubValidateInput]
  validate --> classify[SubAIClassifyLead]
  classify --> ai
  classify --> persist[SubSaveResult]
  persist --> postgres
  n8n -->|"JSON response"| client

  errorFlow[SubErrorHandler]
  n8n -.->|on failure| errorFlow
  errorFlow --> postgres
```

### Components

| Component | Role |
|-----------|------|
| `docker-compose.yml` | Runs n8n + PostgreSQL locally |
| `init-db/01-lead-results.sql` | Creates `lead_results` and `workflow_errors` tables |
| `workflows/sub-validate-input.json` | Input validation and normalization |
| `workflows/sub-ai-classify-lead.json` | OpenAI-compatible API call + schema validation |
| `workflows/sub-save-result.json` | Persists results to PostgreSQL |
| `workflows/sub-error-handler.json` | Centralized error logging |
| `workflows/main-lead-intake.json` | Webhook orchestrator |
| `schemas/ai-lead-response.schema.json` | Strict AI output contract |
| `sample-data/` | Valid and invalid test payloads |
| `scripts/test-webhook.ps1` | Windows test helper |

---

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (Windows/macOS/Linux)
- An OpenAI-compatible API key (OpenAI, Azure OpenAI, local LM Studio, etc.)
- PowerShell or bash for test scripts

---

## Quick start

### 1. Configure environment variables

```powershell
cd path/to/SignalFlow-AI
copy .env.example .env
```

Edit `.env` and set real values:

| Variable | Purpose |
|----------|---------|
| `POSTGRES_PASSWORD` | PostgreSQL password |
| `N8N_BASIC_AUTH_PASSWORD` | Protects n8n UI |
| `N8N_ENCRYPTION_KEY` | 32+ char random string (required by n8n) |
| `OPENAI_API_KEY` | Your AI provider API key |
| `OPENAI_BASE_URL` | Default: `https://api.openai.com/v1` |
| `OPENAI_MODEL` | Default: `gpt-4o-mini` |
| `WEBHOOK_SECRET` | Shared secret for `X-Webhook-Secret` header |

Generate an encryption key (PowerShell):

```powershell
-join ((48..57) + (65..90) + (97..122) | Get-Random -Count 32 | ForEach-Object {[char]$_})
```

### 2. Start the stack

```powershell
docker compose up -d
```

Verify services:

```powershell
docker compose ps
docker compose logs -f n8n
```

Open n8n: [http://localhost:5678](http://localhost:5678)

Login with `N8N_BASIC_AUTH_USER` / `N8N_BASIC_AUTH_PASSWORD` from `.env`.

### 3. Create the PostgreSQL credential in n8n

1. Go to **Credentials → Add credential → Postgres**
2. Name it **`Postgres - SignalFlow`** (must match workflow imports)
3. Use these settings:

| Field | Value |
|-------|-------|
| Host | `postgres` |
| Port | `5432` |
| Database | value of `POSTGRES_DB` (default `n8n`) |
| User | value of `POSTGRES_USER` (default `n8n`) |
| Password | value of `POSTGRES_PASSWORD` |
| SSL | Disabled |

Click **Test**, then **Save**.

> AI API keys are read from container env vars (`OPENAI_API_KEY`, etc.) inside workflow expressions — they are **not** hardcoded in workflow JSON.

### 4. Import workflows (order matters)

Import from the n8n UI: **Workflows → Import from File**

Import in this order:

1. `workflows/sub-validate-input.json`
2. `workflows/sub-ai-classify-lead.json`
3. `workflows/sub-save-result.json`
4. `workflows/sub-error-handler.json`
5. `workflows/main-lead-intake.json`

After import:

- Open **`Sub - Save Result`** and **`Sub - Error Handler`**
- On each **Postgres** node, select the **`Postgres - SignalFlow`** credential
- Save both workflows

### 5. Activate workflows

Activate these workflows (toggle top-right):

- `Sub - Error Handler` (must be active for error routing)
- `Main - Lead Intake`

Sub-workflows called via **Execute Workflow** do not need to be active unless you want to test them manually.

### 6. Confirm webhook URL

Open **`Main - Lead Intake`** → **Webhook** node.

Production URL (when active):

```text
http://localhost:5678/webhook/lead-intake
```

---

## Workflow map (node by node)

### Main - Lead Intake

| Node | Purpose |
|------|---------|
| **Webhook** | Receives `POST /webhook/lead-intake` |
| **IF Auth Valid** | Compares `X-Webhook-Secret` header to `$env.WEBHOOK_SECRET` |
| **Respond Unauthorized** | Returns HTTP 401 if secret is invalid |
| **Execute Workflow Validate Input** | Calls validation sub-workflow |
| **IF Validation Passed** | Branches on `valid === true` |
| **Respond Validation Error** | Returns HTTP 400 with `errors[]` |
| **Execute Workflow AI Classify** | Calls AI sub-workflow |
| **Execute Workflow Save Result** | Persists to PostgreSQL |
| **Respond Success** | Returns HTTP 200 with structured JSON |

Error routing: workflow settings point to **`Sub - Error Handler`**.

### Sub - Validate Input

| Node | Purpose |
|------|---------|
| **Execute Workflow Trigger** | Entry point for sub-workflow calls |
| **Validate and Normalize** | Code node: required fields, email pattern, source enum, UUID `requestId` |

### Sub - AI Classify Lead

| Node | Purpose |
|------|---------|
| **Execute Workflow Trigger** | Receives validated lead payload |
| **Build AI Prompt** | Builds system/user prompts from lead fields |
| **Call OpenAI Compatible API** | HTTP POST with retries (3 tries, 2s wait) |
| **Parse and Validate AI Response** | Parses JSON and enforces strict schema |

### Sub - Save Result

| Node | Purpose |
|------|---------|
| **Prepare Save Payload** | Maps fields for DB insert; includes CRM integration stub note |
| **Insert Lead Result** | Writes to `lead_results` table |
| **Format Save Response** | Returns `{ success, requestId, lead, ai, savedAt, recordId }` |

### Sub - Error Handler

| Node | Purpose |
|------|---------|
| **Error Trigger** | Runs when linked workflows fail |
| **Format Error Log** | Builds safe error payload |
| **Log Error to Database** | Inserts into `workflow_errors` |

---

## Webhook contract

### Request

```http
POST /webhook/lead-intake HTTP/1.1
Host: localhost:5678
Content-Type: application/json
X-Webhook-Secret: your_webhook_secret_from_env
```

### Input JSON

Required fields:

- `firstName`, `lastName`, `email`, `company`, `message`

Optional fields:

- `jobTitle`, `phone`
- `source` — one of: `website`, `referral`, `event`, `partner`, `other` (defaults to `website`)

Example: see [`sample-data/valid-lead.json`](sample-data/valid-lead.json).

### Success response (HTTP 200)

```json
{
  "success": true,
  "requestId": "uuid",
  "lead": { "...normalized lead..." },
  "ai": {
    "qualification": "hot",
    "score": 87,
    "intent": "buy",
    "urgency": "high",
    "recommendedAction": "Schedule discovery call within 24 hours",
    "reasoning": "Decision-maker with approved budget and clear timeline",
    "tags": ["budget-approved", "decision-maker"],
    "confidence": 0.91
  },
  "savedAt": "2026-06-13T12:00:00.000Z",
  "recordId": 1
}
```

### Validation error (HTTP 400)

```json
{
  "success": false,
  "requestId": "uuid",
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Input validation failed"
  },
  "errors": [
    { "field": "email", "message": "email is required" }
  ]
}
```

### Unauthorized (HTTP 401)

```json
{
  "success": false,
  "error": {
    "code": "UNAUTHORIZED",
    "message": "Invalid or missing X-Webhook-Secret header"
  }
}
```

---

## Strict AI JSON schema

Defined in [`schemas/ai-lead-response.schema.json`](schemas/ai-lead-response.schema.json):

| Field | Type | Allowed values / limits |
|-------|------|-------------------------|
| `qualification` | string | `hot`, `warm`, `cold`, `disqualified` |
| `score` | integer | 0–100 |
| `intent` | string | `buy`, `evaluate`, `support`, `unknown` |
| `urgency` | string | `high`, `medium`, `low` |
| `recommendedAction` | string | max 200 chars |
| `reasoning` | string | max 500 chars |
| `tags` | string[] | max 10 items, each max 50 chars |
| `confidence` | number | 0.0–1.0 |

Enforcement layers:

1. System prompt requires JSON-only output
2. API `response_format: { "type": "json_object" }`
3. Code node validates types/ranges; throws on failure (triggers error handler)

---

## Testing

### Happy path (PowerShell)

```powershell
.\scripts\test-webhook.ps1 -Verbose
```

### Validation failure (missing email)

```powershell
.\scripts\test-webhook.ps1 -PayloadFile "sample-data/invalid-missing-email.json"
```

Expected: HTTP 400, no AI call, no DB insert in `lead_results`.

### Invalid source enum

```powershell
.\scripts\test-webhook.ps1 -PayloadFile "sample-data/invalid-bad-source.json"
```

Expected: HTTP 400 with `source must be one of: ...`.

### bash (Git Bash / WSL)

```bash
chmod +x scripts/test-webhook.sh
./scripts/test-webhook.sh sample-data/valid-lead.json
```

### Verify database rows

```powershell
docker exec -it signalflow-postgres psql -U n8n -d n8n -c "SELECT id, request_id, lead_email, ai_result->>'qualification' AS qualification, created_at FROM lead_results ORDER BY created_at DESC LIMIT 5;"
```

### Verify error logs

```powershell
docker exec -it signalflow-postgres psql -U n8n -d n8n -c "SELECT id, workflow_name, node_name, error_message, created_at FROM workflow_errors ORDER BY created_at DESC LIMIT 5;"
```

---

## Debugging checklist

1. **Executions panel** in n8n — open failed runs and inspect each node's input/output
2. Enable **Save execution progress** in workflow settings during development
3. Container logs: `docker compose logs -f n8n`
4. Confirm `.env` values are loaded: `docker compose exec n8n printenv OPENAI_MODEL`
5. Confirm Postgres credential host is `postgres` (Docker service name, not `localhost`)
6. Confirm import order and that sub-workflow names match Execute Workflow node selections
7. If webhook returns 404, ensure **`Main - Lead Intake`** is **active**

### Common issues

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| 401 Unauthorized | Wrong/missing `X-Webhook-Secret` | Match header to `.env` `WEBHOOK_SECRET` |
| 404 on webhook | Main workflow inactive | Activate `Main - Lead Intake` |
| Postgres node fails | Wrong credential host | Use host `postgres` inside Docker network |
| AI node fails | Invalid API key or model | Check `OPENAI_*` env vars and provider limits |
| Execute Workflow not found | Import order | Re-import sub-workflows before main workflow |

---

## Extending SignalFlow

| Integration | Where to add it |
|-------------|-----------------|
| **Zoho CRM / HubSpot** | New sub-workflow `sub-sync-crm.json`, called after `Sub - Save Result` |
| **Slack** | Branch on `ai.qualification === 'hot'` in main workflow |
| **Email** | Notification node after save step |
| **Database** | Extend `init-db` SQL with new tables/views |

The main orchestrator stays thin: add a sub-workflow, then one **Execute Workflow** node.

---

## Project structure

```text
SignalFlow-AI/
├── docker-compose.yml
├── .env.example
├── .gitignore
├── README.md
├── init-db/
│   └── 01-lead-results.sql
├── schemas/
│   └── ai-lead-response.schema.json
├── sample-data/
│   ├── valid-lead.json
│   ├── invalid-missing-email.json
│   └── invalid-bad-source.json
├── workflows/
│   ├── main-lead-intake.json
│   ├── sub-validate-input.json
│   ├── sub-ai-classify-lead.json
│   ├── sub-save-result.json
│   └── sub-error-handler.json
└── scripts/
    ├── test-webhook.ps1
    └── test-webhook.sh
```

---

## Stop and reset

Stop containers:

```powershell
docker compose down
```

Stop and remove volumes (deletes n8n + DB data):

```powershell
docker compose down -v
```

---

## Security notes

- Never commit `.env` — it is gitignored
- API keys and webhook secrets are injected via Docker env vars
- n8n UI is protected with basic auth
- Webhook requests require `X-Webhook-Secret`

---

## Branching (Gitflow)

This repository follows [Gitflow](https://nvie.com/posts/a-successful-git-branching-model/):

| Branch | Purpose |
|--------|---------|
| `main` | Production-ready code only |
| `develop` | Main integration branch for ongoing development |

Temporary branches (created when needed, not kept as empty placeholders):

| Prefix | Created from | Merged into |
|--------|--------------|-------------|
| `feature/<name>` | `develop` | `develop` |
| `release/<version>` | `develop` | `main` and `develop` |
| `hotfix/<name>` | `main` | `main` and `develop` |

---

## Roadmap

1. CRM sync sub-workflow (`sub-sync-crm.json`) — push qualified leads to Zoho or HubSpot
2. Slack alerts for `hot` leads
3. Automated confirmation email to the lead submitter
4. Optional: swap HTTP Request node for n8n's native OpenAI node
