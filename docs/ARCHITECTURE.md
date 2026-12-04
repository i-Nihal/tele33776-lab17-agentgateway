# Architecture

Claude Code and Pi send model traffic to agentgateway on :4000 with their own virtual keys. The gateway checks the key hash, applies budgets, rate limits, the prompt-injection guard and PII masking, logs and prices each request, then forwards it to Ollama (fast = qwen3:1.7b, smart = llama3.2:3b).

MCP clients call http://localhost:4000/mcp with the MCP virtual key. The gateway adds the repo-scoped fine-grained GitHub token and exposes only the repos, issues and pull_requests toolsets of the GitHub remote MCP server.
