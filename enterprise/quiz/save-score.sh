#!/bin/bash
# save-score.sh — Hardened quiz score saver
# Usage: bash /tmp/save-score.sh <username> <correct_count> <email> <title>
#
# Security:
#   - Username: alphanumeric + underscore only, max 20 chars
#   - correct_count: integer 0-5 only
#   - Email: must contain @, no spaces, max 100 chars
#   - Title: max 100 chars, sanitized
#   - Score derived from correct_count (not user-supplied)
#   - Writes JSON to SSM, then outputs sorted leaderboard
set -euo pipefail

STACK_NAME="${STACK_NAME:-openclaw-quiz}"
REGION="${AWS_REGION:-us-east-1}"

# --- Validate arguments ---
if [ $# -ne 4 ]; then
  echo '{"error":"Usage: save-score.sh <username> <correct_count> <email> <title>"}'
  exit 1
fi

USERNAME="$1"
CORRECT="$2"
EMAIL="$3"
TITLE="$4"

# Validate username: alphanumeric + underscore, 1-20 chars
if ! echo "$USERNAME" | grep -qE '^[A-Za-z0-9_]{1,20}$'; then
  echo '{"error":"Invalid username. Use 1-20 alphanumeric characters or underscores."}'
  exit 1
fi

# Validate correct_count: integer 0-5
if ! echo "$CORRECT" | grep -qE '^[0-5]$'; then
  echo '{"error":"Invalid correct_count. Must be 0, 1, 2, 3, 4, or 5."}'
  exit 1
fi

# Validate email: contains @, no spaces, max 100 chars
if ! echo "$EMAIL" | grep -qE '^[^ ]{1,100}$' || ! echo "$EMAIL" | grep -qF '@'; then
  echo '{"error":"Invalid email address."}'
  exit 1
fi

# Validate title: max 100 chars, strip dangerous characters
TITLE=$(echo "$TITLE" | tr -cd 'A-Za-z0-9 _.,-/' | head -c 100)
if [ -z "$TITLE" ]; then
  TITLE="N/A"
fi

# --- Calculate score ---
SCORE=$(( CORRECT * 100 ))

# --- Build JSON value ---
VALUE=$(python3 -c "
import json
print(json.dumps({
    'score': $SCORE,
    'email': '''$EMAIL''',
    'title': '''$TITLE'''
}))
")

# --- Save to SSM ---
aws ssm put-parameter \
  --name "/openclaw/${STACK_NAME}/quiz/${USERNAME}" \
  --value "$VALUE" \
  --type String \
  --overwrite \
  --region "$REGION" > /dev/null 2>&1

# --- Read all scores and output leaderboard ---
PARAMS=$(aws ssm get-parameters-by-path \
  --path "/openclaw/${STACK_NAME}/quiz/" \
  --region "$REGION" \
  --query 'Parameters[*].[Name,Value]' \
  --output text 2>/dev/null || echo "")

if [ -z "$PARAMS" ]; then
  echo '{"saved":true,"username":"'"$USERNAME"'","score":'"$SCORE"',"leaderboard":[]}'
  exit 0
fi

# Parse JSON values and build leaderboard
LEADERBOARD=$(echo "$PARAMS" | python3 -c "
import sys, json
entries = []
for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    parts = line.split('\t', 1)
    if len(parts) != 2:
        continue
    name = parts[0].split('/')[-1]
    val = parts[1]
    try:
        data = json.loads(val)
        score = data['score']
    except (json.JSONDecodeError, KeyError, TypeError):
        try:
            score = int(val)
        except ValueError:
            continue
    entries.append({'username': name, 'score': score})
entries.sort(key=lambda x: x['score'], reverse=True)
result = []
for i, e in enumerate(entries[:10], 1):
    result.append({'rank': i, 'username': e['username'], 'score': e['score']})
print(json.dumps(result))
")

echo '{"saved":true,"username":"'"$USERNAME"'","score":'"$SCORE"',"leaderboard":'"$LEADERBOARD"'}'
