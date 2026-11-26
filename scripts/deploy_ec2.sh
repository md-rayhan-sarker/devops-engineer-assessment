#!/usr/bin/env bash
set -euo pipefail

: "${NEW_IMAGE:?NEW_IMAGE is required}"

old_image=$(docker inspect --format '{{.Config.Image}}' devops-task 2>/dev/null || true)

docker pull "$NEW_IMAGE"
docker rm -f devops-task 2>/dev/null || true

docker run -d \
  --name devops-task \
  --restart unless-stopped \
  --read-only \
  --tmpfs /tmp \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  -p 8080:8080 \
  -e ENVIRONMENT=production \
  -e APP_VERSION="$NEW_IMAGE" \
  "$NEW_IMAGE"

for attempt in $(seq 1 12); do
  if curl -fsS http://127.0.0.1:8080/health >/dev/null; then
    echo "Deployment of ${NEW_IMAGE} passed smoke test on attempt ${attempt}."
    exit 0
  fi
  sleep 5
done

if [[ -n "$old_image" ]]; then
  echo "Smoke test failed; restoring ${old_image}" >&2
  docker rm -f devops-task 2>/dev/null || true
  docker run -d \
    --name devops-task \
    --restart unless-stopped \
    --read-only \
    --tmpfs /tmp \
    --cap-drop=ALL \
    --security-opt=no-new-privileges:true \
    -p 8080:8080 \
    -e ENVIRONMENT=production \
    "$old_image"
fi

exit 1
