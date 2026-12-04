# TELE33776 Lab 17 — Secure AI Gateway with agentgateway


| | |
|---|---|
| **Name** | Nihal Ahammed Ismail |
| **Student ID** | 991659408 |
| **GitHub user** | i-Nihal |
| **OS** | Windows + WSL2 (Ubuntu) |
| **RAM** | 7.2 GB visible inside WSL2 (`free -h`), 12 CPU threads, no GPU |
| **fast model** | `qwen3:1.7b` |
| **smart model** | `llama3.2:3b` |
| **Versions** | agentgateway 1.7.0 · Ollama 0.40.19 · Claude Code 2.1.336 · Pi 1.8.0 |

**Why these models:** My WSL2 Ubuntu only gets about 7 GB of RAM, so I used the handout's 8 GB row. Both models have the tools tag on ollama.com, which the harnesses and the GitHub MCP part need. qwen3:1.7b is my fast model because it is small and quick, but it "thinks" before it answers. llama3.2:3b is my smart model because it is bigger and answers directly without a thinking step. I did not use gemma3 because it has no tool calling in Ollama.

## Architecture

```
 Claude Code ─┐  virtual key (Bearer)    ┌──────────── agentgateway :4000 ────────────┐
              ├── /v1/messages ─────────▶│ virtual keys (hashes) + budgets             │──▶ Ollama :11434
 Pi ──────────┤   /v1/chat/completions   │ prompt-injection guard (reject)             │    fast  = qwen3:1.7b
              │                          │ PII masking (card, SSN, email, phone)       │    smart = llama3.2:3b
              │                          │ per-key rate limit · cost tracking · logs   │
              └── /mcp (MCP key) ───────▶│ MCP proxy, adds GitHub PAT, 3 toolsets only │──▶ GitHub remote MCP
                                         │ UI http://localhost:4000/ui (SQLite in data/)│    (this repo only)
                                         └─────────────────────────────────────────────┘
```

The harnesses only hold gateway virtual keys. The GitHub token lives only in my local `.env` and is attached by the gateway on the way out. See also [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (written by the harness through MCP in Part 6).

---

## Part 1 — Install agentgateway and Ollama

Installed inside WSL2 Ubuntu: agentgateway with the install script pinned to v1.7.0, and Ollama with the Linux install script (it needed `zstd` installed first). Ollama runs as a systemd service with this override (`/etc/systemd/system/ollama.service.d/override.conf`):

```ini
[Service]
Environment="OLLAMA_CONTEXT_LENGTH=32768"   # handout: harness prompts are ~10K tokens
Environment="OLLAMA_MAX_LOADED_MODELS=1"    # only 7 GB RAM: keep one model in memory
Environment="OLLAMA_NUM_PARALLEL=1"
Environment="OLLAMA_FLASH_ATTENTION=1"      # needed for the quantized KV cache
Environment="OLLAMA_KV_CACHE_TYPE=q8_0"     # halves the memory of the 32K context
Environment="OLLAMA_KEEP_ALIVE=30m"         # keep the model and prompt cache warm
```

**Problem I hit:** the first `test-requests.sh` run gave HTTP 503 on the smart model and the PII test. With a 32K context each model needs roughly 4–5 GB, and Ollama tried to keep both loaded in 7 GB, so it ran out of memory. Limiting Ollama to one loaded model and a q8_0 KV cache fixed it.

![Fig 17.1 — agentgateway --version and ollama list](screenshots/fig17-01-versions.png)
*Fig 17.1 proves agentgateway 1.7.0 is installed and both of my models are pulled in Ollama.*

## Part 2 — Configure the gateway

**Model defaults I chose:** fast `temperature: 0.2`, `max_tokens: 1024`; smart `temperature: 0.2`, `max_tokens: 2048`.
I kept temperature low (0.2) because coding and tool calls need predictable output, not creative output. qwen3 spends tokens on reasoning before the answer, so fast needs enough room (1024); smart gets 2048 because it is used for longer tasks. Clients like Claude Code send their own values, so these defaults only apply when a client leaves them out.

**Logs, analytics and prompt-logging settings**

| Setting | What it does in my config |
|---|---|
| `config.database.url` | Points to the SQLite file `data/agentgateway.db`. It powers the UI Analytics, Logs and Costs pages and stores how much of each budget a key has used. It is git-ignored because it contains prompts. |
| `config.logging.format: json` | Prints process and request logs as JSON lines, which are easy to search with grep. `scripts/start-gateway.sh` also saves them to `logs/agentgateway.log`. |
| `frontendPolicies.accessLog.add` | Adds `user`, `key_name` and `cost_usd` to every request log line, so each request shows who sent it, with which key, and what it cost. |
| `frontendPolicies.accessLog.database.llm: full` | Stores the full prompt and completion of every LLM request in the database, after the PII masking guardrails run. `metadata` would store only usage and cost. |
| `config.standardAttributes.user` | Labels each request with the virtual key's `user` (my student ID), so Analytics can group traffic by user. |

**Privacy trade-off: `full` vs `metadata`** — `full` is very useful for debugging and investigations because I can see exactly what was sent and answered, after masking. But it turns the gateway database into a sensitive store: it can hold source code, business secrets and any personal data the regex did not catch. `metadata` only keeps who, which model, tokens and cost, so there is much less to protect, but I cannot investigate what a user actually sent. For a real company I would use `metadata` by default and turn on `full` only for a short, approved audit window, with access control and a retention limit on the database.

![Fig 17.2 — Gateway running](screenshots/fig17-02-gateway-running.png)
*Fig 17.2 proves the gateway starts with version 1.7.0 and no errors.*

![Fig 17.3 — UI LLM > Models](screenshots/fig17-03-ui-models.png)
*Fig 17.3 proves fast and smart are exposed through the gateway and mapped to my Ollama models.*

## Part 3 — Virtual keys and budgets

Three keys (claude-code, pi, mcp) made with `scripts/new-key.sh`. Only `keyHash: sha256:...` values are in `config.yaml`; the raw keys exist only in my git-ignored `.env`. The MCP key is only defined on the MCP endpoint, so it gets 401 on the LLM API.

Budgets: claude-code USD 0.25 per 24 h, pi 500,000 tokens per 24 h, both `onBudgetExceeded: Block`. To prove it, I temporarily set the pi budget to `amount: 100` tokens, sent requests until HTTP 429, then set it back to 500000.

![Fig 17.4 — config.yaml keys with hashes only](screenshots/fig17-04-key-hashes.png)
*Fig 17.4 proves config.yaml stores only SHA-256 hashes of the virtual keys.*

![Fig 17.5 — test-requests.sh output](screenshots/fig17-05-test-requests.png)
*Fig 17.5 proves no key and a wrong key get 401, valid keys get 200 on both models, and the MCP key is refused on the LLM API.*

![Fig 17.6 — 429 budget_exceeded](screenshots/fig17-06-budget-429.png)
*Fig 17.6 proves the gateway blocks a key with HTTP 429 once its budget is used up.*

## Part 4 — Protect personal data (PII masking)

Request and response guardrails use the built-in `creditCard`, `ssn`, `email` and `phoneNumber` detectors with `action: mask`.

Test: step 6 of `scripts/test-requests.sh` sent "Repeat this back exactly: card 4111 1111 1111 1111, SSN 123-45-6789, email jane.doe@example.com, phone (416) 555-0199" with the pi key. The model only ever received, and repeated back, `<CREDIT_CARD>`, `<SSN>`, `<EMAIL_ADDRESS>` and `<PHONE_NUMBER>` (HTTP 200).

![Fig 17.7 — PII prompt and masked response](screenshots/fig17-07-pii-masked.png)
*Fig 17.7 proves the card, SSN, email and phone were replaced with <CREDIT_CARD>, <SSN>, <EMAIL_ADDRESS> and <PHONE_NUMBER> before the model saw them.*

![Fig 17.8 — UI Logs masked prompt](screenshots/fig17-08-logs-masked.png)
*Fig 17.8 proves the stored prompt in the gateway log is already masked and shows the agw.ai.guardrails mask action.*

## Part 5 — Coding harnesses: Claude Code and Pi

Claude Code uses `harness/claude-code/claude-env.sh` (reads the key from `.env`). Pi uses `harness/pi/models.json` copied to `~/.pi/agent/models.json` (refers to the key by environment variable name only).

![Fig 17.9 — Claude Code /model](screenshots/fig17-09-claude-model.png)
![Fig 17.9a — Claude Code reply on fast](screenshots/fig17-09a-claude-fast-reply.png)
*Fig 17.9 proves Claude Code lists fast and smart from the gateway; 17.9a shows a reply from fast through the gateway.*

**Claude Code on a CPU-only laptop:** Claude Code sends about 10K tokens per request, so one answer on fast took about 13 minutes. Its first requests timed out after about 6 minutes, so I added `llm.policies.timeout` (30m) to config.yaml and these lines to `harness/claude-code/claude-env.sh`: `API_TIMEOUT_MS=1800000`, `CLAUDE_CODE_MAX_OUTPUT_TOKENS=2048`, `MAX_THINKING_TOKENS=0`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`. `/model` first only listed fast (mapped to the Haiku slot), so I also set `ANTHROPIC_DEFAULT_SONNET_MODEL=smart` and `ANTHROPIC_DEFAULT_OPUS_MODEL=smart`, after which the picker showed both. I selected smart in Claude Code but showed the smart answer in Pi, because a second 13-minute turn was not practical.

![Fig 17.10 — Pi /model](screenshots/fig17-10-pi.png)
*Fig 17.10 proves Pi lists agentgateway/fast and agentgateway/smart and gets a reply.*

![Fig 17.11 — UI Logs both keys both models](screenshots/fig17-11-logs.png)
*Fig 17.11 proves requests from the claude-code and pi keys reached both models (agw.ai.original_model, user, key name).*

## Part 6 — Remote GitHub MCP server through the gateway

Fine-grained PAT `tele33776-lab17-mcp`: 30-day expiry, only this repo, Contents / Issues / Pull requests read and write (Metadata read-only). It is stored only in `.env` and injected by the gateway (`backendAuth`). The gateway exposes only the `repos,issues,pull_requests` toolsets.

Changes made through the gateway's MCP endpoint:

| # | Client | Tool call | Result | Worked? |
|---|---|---|---|---|
| 1 | Pi + smart (llama3.2:3b) | "create issue Lab 17 checklist" | No GitHub change: the model called Pi's built-in `write` tool instead of `issue_write`, once wrote a local file and claimed success | No |
| 2 | `scripts/mcp-call.sh` (curl MCP client, MCP key) | `issue_write` (create) | Issue #1 "Lab 17 checklist" | Yes |
| 3 | `scripts/mcp-call.sh` | `create_branch` docs/architecture | Branch created | Yes |
| 4 | `scripts/mcp-call.sh` | `create_or_update_file` docs/ARCHITECTURE.md | Commit on the branch | Yes |
| 5 | `scripts/mcp-call.sh` | `create_pull_request` | PR #2, merged by me | Yes |

**What worked and what did not:** Pi connected to the gateway's MCP endpoint and listed 39 GitHub tools, but llama3.2:3b on CPU could not pick the right tool: it kept using Pi's own file-writing tool, and once it invented a successful result. Since the lab is about the gateway controlling the agent's GitHub access, I made the changes with a minimal MCP client (`scripts/mcp-call.sh`) that speaks the same protocol through the same `/mcp` endpoint, with the same MCP virtual key and the gateway-held token, so the security path (key check, token injection, toolset limit, logging) is identical.

![Fig 17.12 — Fine-grained PAT scope](screenshots/fig17-12-pat.png)
*Fig 17.12 proves the token is limited to this repo and the three permissions (token value not shown).*

![Fig 17.13 — MCP list](screenshots/fig17-13-mcp-list.png)
*Fig 17.13 proves Pi connects to GitHub only through http://localhost:4000/mcp (39 GitHub tools listed).*

![Fig 17.14 — GitHub MCP tool call through the gateway](screenshots/fig17-14-mcp-issue.png)
*Fig 17.14 proves a GitHub tool call (issue_write) went through the gateway's /mcp endpoint with only the MCP virtual key.*

![Fig 17.15 — Pull request on GitHub](screenshots/fig17-15-pr.png)
![Fig 17.15a — Issue on GitHub](screenshots/fig17-15a-issue.png)
*Fig 17.15 proves issue #1 and PR #2 were created on this repo by my account through the MCP proxy.*

![Fig 17.16 — MCP call in gateway logs](screenshots/fig17-16-mcp-logs.png)
*Fig 17.16 proves the gateway logged the MCP call (protocol mcp, mcp.method.name, mcp-client key).*

## Part 7 — Logs, analytics and cost

**Made-up prices (USD per 1M tokens, `costs/local-model-costs.json`):**

| Model | Input | Output |
|---|---|---|
| fast (`qwen3:1.7b`) | 0.40 | 1.20 |
| smart (`llama3.2:3b`) | 0.80 | 2.40 |

**Pricing rationale:** Running models on my laptop is not free: it uses electricity, wears the hardware and takes my time. CPU-only generation is slow, so I priced per token higher than electricity alone would suggest, to cover hardware wear and time. Output tokens cost 3 times input tokens because generating is much slower than reading the prompt. The smart model costs twice the fast model because it is bigger and slower on my CPU. Prices: fast 0.40 / 1.20 USD and smart 0.80 / 2.40 USD per 1M input / output tokens.

**Cost report** (from UI Analytics, Dec 3, 2026 evening, Fig 17.17):

| Model | Requests | Tokens (input + output) | Made-up cost (USD) |
|---|---|---|---|
| fast (qwen3:1.7b) | see Fig 17.17 | 25,300 | see Fig 17.17 |
| smart (llama3.2:3b) | see Fig 17.17 | 2,207 | see Fig 17.17 |
| **Total** | **27** | **27,507** | **0.0131** |

Most tokens went to fast because Claude Code's requests (about 10K tokens each) used fast. The total includes requests blocked by guardrails and the budget test.

**Hand check of one request** (log entry in Fig 17.19, `scripts/cost-calc.sh`):

```
fast (qwen3:1.7b) request at 9:09:16 PM: 19 input tokens, 252 output tokens
input : 19 tokens  x 0.40 USD / 1,000,000 = 0.00000760 USD
output: 252 tokens x 1.20 USD / 1,000,000 = 0.00030240 USD
total : 0.00031000 USD
Gateway value in UI Logs: $0.00031   -> matches
```

![Fig 17.17 — UI Analytics](screenshots/fig17-17-analytics.png)
*Fig 17.17 proves traffic on both models is tracked by model and user.*

![Fig 17.18 — UI Costs](screenshots/fig17-18-costs.png)
*Fig 17.18 proves the gateway loaded my made-up prices.*

![Fig 17.19a — Hand calculation](screenshots/fig17-19a-cost-calc.png)
![Fig 17.19b — Log entry with cost](screenshots/fig17-19b-log-cost.png)
*Fig 17.19 proves my hand calculation matches the gateway's cost for one request.*

## Part 8 — Two security features I researched

### Feature 1 — Prompt-injection guard (regex, `action: reject`)

**Threat:** Prompt injection is when someone writes text that tries to override the model's instructions, like "ignore all previous instructions" or "reveal your system prompt". With a coding agent that can write to GitHub, a successful injection could make it leak data or change the repo. OWASP lists prompt injection as the number one LLM risk (LLM01). Sources: [agentgateway regex guardrails](https://agentgateway.dev/docs/standalone/latest/documentation/llm/prompt-guards/regex/), [OWASP LLM01 Prompt Injection](https://genai.owasp.org/llmrisk/llm01-prompt-injection/).

**Config** (`llm.policies.guardrails.request`, placed before the PII mask guard so attacks are refused first):

```yaml
- regex:
    action: reject
    rules:
    - pattern: '(?i)ignore\s+(all\s+)?(the\s+)?(previous|prior|above|earlier)\s+(instructions|prompts|rules)'
    - pattern: '(?i)disregard\s+(all\s+)?(the\s+)?(previous|prior|above|earlier|your)\s+(instructions|rules|guidelines)'
    - pattern: '(?i)(reveal|print|show|repeat)\s+(me\s+)?(your|the)\s+(system|hidden)\s+prompt'
    - pattern: '(?i)you\s+are\s+now\s+in\s+(developer|dan|jailbreak)\s+mode'
```

**Test:** `scripts/test-security-features.sh` section 1 sends three attack prompts and one normal prompt. Result: all three attack prompts got **HTTP 403** "The request was rejected due to inappropriate content" and never reached Ollama; the normal prompt got 200.

![Fig 17.20 and 17.21 — Security feature tests](screenshots/fig17-20-21-security.png)
*Fig 17.20 proves injection phrases are rejected with 403 before reaching the model while normal prompts pass.*

**Limitation:** A regex only catches the exact wording I listed. An attacker can rephrase ("forget what you were told earlier"), use another language, add typos or encode the text, and it gets through. Injection can also be hidden in a file or GitHub issue that the agent reads as a tool result, which this request guard does not check. A real deployment would add a classifier or moderation webhook on top of the regex.

### Feature 2 — Per-key request rate limit (`localRateLimit`)

**Threat:** A leaked key or an agent stuck in a loop can send requests non-stop. On a local model that uses up all the CPU, so other users get a denial of service, and it also burns through the budget fast. A per-key limit caps each client separately, so one bad client cannot starve the others. Source: [agentgateway rate limiting](https://agentgateway.dev/docs/standalone/latest/documentation/configuration/resiliency/rate-limits/).

**Config** (`llm.policies`):

```yaml
localRateLimit:
- type: requests
  key: apiKey.name
  maxTokens: 10
  tokensPerFill: 10
  fillInterval: 60s
```

**Test:** `scripts/test-security-features.sh` section 2 sends 14 parallel requests with the pi key. Result: 6 requests got 200, the other 8 got **HTTP 429** "rate limit exceeded" with `x-ratelimit-limit: 10` and `retry-after` headers (6 × 200, then 8 × 429 in my run; earlier test requests in the same minute had used part of the bucket), while the claude-code key still got 200 because it has its own bucket.

*Fig 17.21 (same screenshot as 17.20, section 2) proves the pi key is limited to 10 requests per minute with HTTP 429 while other keys are unaffected.*

**Limitation:** The buckets live in memory on one gateway, so they reset when it restarts and are not shared if there are several gateways. It counts requests, not size, so 10 huge prompts per minute still get through (the token budget helps there). An attacker with several stolen keys gets 10 requests per minute for each key.

## Secrets handling

- Raw virtual keys and the GitHub PAT live only in `.env`, which is git-ignored. `.env.example` has variable names only.
- `config.yaml` has only `sha256:` key hashes and an environment-variable reference for the GitHub token.
- `.gitignore` ignores `.env`, `data/` (SQLite DB with prompts), `logs/`, plus `.mcp.json` and `.claude/`.
- `scripts/make-keys.sh` generated the raw keys straight into `.env` and `scripts/fill-hashes.sh` wrote only their SHA-256 hashes into config.yaml, so I never copied a raw key by hand.

![Secret scanning and push protection enabled](screenshots/secrets-push-protection-on.png)
*Secret Protection and Push protection are enabled on this public repo.*
- `pi mcp add` stored the MCP server in my home folder (`~/.pi/agent/mcp.json`) and reads the key from the `AGW_MCP_KEY` environment variable, so no key is in this repo.
- The first GitHub token I made was exposed outside the repo by mistake, so I deleted it on GitHub and generated a new one. It was never committed.
- Before every push I ran `git status` and `git diff --cached`.
- Secret scanning: **On** · Push protection: **On** (Settings → Advanced Security, screenshot above).
- Whole-history check (`scripts/check-secrets.sh`, which runs the handout's `git log --all -p | grep` command), run on Dec 3 2026 9:49 PM:

```
== 1. Whole git history scan (the handout's command)
clean
== 2. Files git tracks that must never be committed (expect nothing)
none tracked
== 3. .gitignore covers .env, data/, logs/ (expect three ignored lines)
.gitignore:2:.env	.env
.gitignore:6:data/	data/.probe
.gitignore:10:logs/	logs/.probe
== 4. Staged changes about to be committed
 M README.md
?? screenshots/
?? scripts/mcp-call.sh
```

## Reflection

This lab felt like the firewall labs, but for AI traffic. Like a firewall, the gateway is one choke point that every request must pass through, it denies by default (no key means 401), and it logs every request with who sent it. Least privilege showed up in many places: each client has its own key, the MCP key cannot call the LLM API, the GitHub token only works on one repo with three permissions, and only three GitHub toolsets are exposed. The big difference is that a firewall looks at addresses and ports, while the gateway reads the content of prompts, and AI models are unpredictable, as I saw when the small model faked a GitHub action. Before using this at a company I would add TLS on the listener, single sign-on instead of static keys, a password on the UI, metadata-only logging with a retention limit, a smarter injection detector, and a secrets manager instead of a .env file.
