#!/bin/bash
# export-users.sh — Admin-only user data export
# Usage: bash /tmp/export-users.sh
#
# Reads all quiz entries from SSM and outputs username, email, title, score.
set -euo pipefail

STACK_NAME="${STACK_NAME:-openclaw-quiz}"
REGION="${AWS_REGION:-us-east-1}"

PARAMS=$(aws ssm get-parameters-by-path \
  --path "/openclaw/${STACK_NAME}/quiz/" \
  --region "$REGION" \
  --query 'Parameters[*].[Name,Value]' \
  --output text 2>/dev/null || echo "")

if [ -z "$PARAMS" ]; then
  echo '{"users":[],"total":0}'
  exit 0
fi

echo "$PARAMS" | python3 -c "
import sys, json
users = []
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
        if isinstance(data, dict):
            users.append({
                'username': name,
                'email': data.get('email', ''),
                'title': data.get('title', ''),
                'score': data.get('score', 0)
            })
        else:
            users.append({'username': name, 'email': '', 'title': '', 'score': int(data)})
    except (json.JSONDecodeError, TypeError, ValueError):
        try:
            users.append({'username': name, 'email': '', 'title': '', 'score': int(val)})
        except ValueError:
            continue
users.sort(key=lambda x: x['score'], reverse=True)
print(json.dumps({'users': users, 'total': len(users)}))
"
