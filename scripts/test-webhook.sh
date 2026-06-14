#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:5678/webhook/lead-intake}"
PAYLOAD_FILE="${1:-sample-data/valid-lead.json}"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$PROJECT_ROOT"

if [[ -z "${WEBHOOK_SECRET:-}" && -f .env ]]; then
  WEBHOOK_SECRET="$(grep -E '^WEBHOOK_SECRET=' .env | head -n1 | cut -d'=' -f2- | tr -d '"')"
fi

if [[ -z "${WEBHOOK_SECRET:-}" ]]; then
  echo "WEBHOOK_SECRET is required. Export it or set it in .env" >&2
  exit 1
fi

if [[ ! -f "$PAYLOAD_FILE" ]]; then
  echo "Payload file not found: $PAYLOAD_FILE" >&2
  exit 1
fi

echo "POST $BASE_URL"
echo "Payload: $PAYLOAD_FILE"

curl -sS -X POST "$BASE_URL" \
  -H "Content-Type: application/json" \
  -H "X-Webhook-Secret: $WEBHOOK_SECRET" \
  --data-binary "@$PAYLOAD_FILE" \
  -w "\nHTTP Status: %{http_code}\n"
