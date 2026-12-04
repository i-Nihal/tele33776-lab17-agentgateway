#!/usr/bin/env bash
# Minimal MCP client (curl) that calls ONE GitHub MCP tool through agentgateway's /mcp endpoint.
# It authenticates with the MCP virtual key only; the gateway adds the GitHub token.
# Usage: scripts/mcp-call.sh <tool_name> '<json arguments>'
#        scripts/mcp-call.sh list            (lists the tool names the gateway exposes)
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a
GW=http://localhost:4000/mcp
H=(-H "Authorization: Bearer $AGW_MCP_KEY" -H 'content-type: application/json' -H 'accept: application/json, text/event-stream')
hdr=$(mktemp)
curl -s -D "$hdr" -o /dev/null "${H[@]}" "$GW" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"lab17-curl-mcp","version":"1.0"}}}'
SID=$(grep -i '^mcp-session-id:' "$hdr" | cut -d' ' -f2 | tr -d '\r'); rm -f "$hdr"
[ -n "$SID" ] || { echo "No MCP session id: is the gateway running and AGW_MCP_KEY correct?"; exit 1; }
S=(-H "Mcp-Session-Id: $SID")
curl -s -o /dev/null "${H[@]}" "${S[@]}" "$GW" -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'
if [ "${1:-}" = "list" ]; then
  curl -s "${H[@]}" "${S[@]}" "$GW" -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
    | sed -n 's/^data: //p; /^{/p' | python3 -c 'import sys,json
for l in sys.stdin:
  l=l.strip()
  if l: [print(t["name"]) for t in json.loads(l).get("result",{}).get("tools",[])]'
  exit 0
fi
TOOL="$1"; ARGS="$2"
echo "MCP tools/call $TOOL via $GW (session $SID)"
curl -s -w '\n[HTTP %{http_code}]\n' "${H[@]}" "${S[@]}" "$GW" \
  -d "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"$TOOL\",\"arguments\":$ARGS}}" \
  | sed 's/^data: //' | cut -c1-1500
