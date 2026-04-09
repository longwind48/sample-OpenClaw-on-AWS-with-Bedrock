#!/bin/bash
# leaderboard.sh — Read-only leaderboard query
# Usage: bash /tmp/leaderboard.sh
#
# Reads all quiz scores from SSM and outputs sorted top-10 leaderboard as JSON.
# Handles both JSON values {"score":N,...} and plain integer values.
set -euo pipefail

STACK_NAME="${STACK_NAME:-openclaw-quiz}"
REGION="${AWS_REGION:-us-east-1}"

PARAMS=$(aws ssm get-parameters-by-path \
  --path "/openclaw/${STACK_NAME}/quiz/" \
  --region "$REGION" \
  --query 'Parameters[*].[Name,Value]' \
  --output text 2>/dev/null || echo "")

if [ -z "$PARAMS" ]; then
  echo '{"leaderboard":[],"total_players":0}'
  exit 0
fi

echo "$PARAMS" | python3 -c "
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
total = len(entries)
# Compute total points across all players
total_points = sum(e['score'] for e in entries)
print(json.dumps({'leaderboard': result, 'total_players': total, 'total_points': total_points}))
"
