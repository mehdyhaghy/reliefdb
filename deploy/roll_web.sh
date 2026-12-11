#!/bin/sh
# Replaces the web container without downtime, so visitors never see a proxy error page.
# Pingap sends traffic to two fixed addresses, web and web_standby (deploy/pingap/production.toml),
# and skips whichever one fails its health check. During a deploy:
#   1. web_standby starts on the new image (running migrations) and joins once healthy;
#   2. web reports "draining" on /up until Pingap stops using it, then is recreated on the new image;
#   3. web_standby drains the same way and is removed.
# If a step fails, whichever container is still healthy keeps serving.
# Usage: sh deploy/roll_web.sh <docker compose arguments>, e.g. --env-file .env.production -f deploy/docker-compose.prod.yml
set -eu
# Pingap runs its health checks every 10 seconds, whatever check_frequency in production.toml says
# (tested 2026-12-05: a draining backend left after 15 s, a recovered one joined after 10 s). A backend
# joins after 1 good check and leaves after 3 bad ones, so leaving can take 30 s; shorter waits sent
# visitors to a removed container and they got 504s. LEAVE_SECONDS also lets requests in flight finish.
JOIN_SECONDS=${JOIN_SECONDS:-15}
LEAVE_SECONDS=${LEAVE_SECONDS:-45}
HEALTH_TIMEOUT=${HEALTH_TIMEOUT:-300}

wait_healthy() {
  service=$1
  shift
  waited=0
  while :; do
    id=$(docker compose "$@" ps -q "$service" 2>/dev/null || true)
    [ -n "$id" ] && [ "$(docker inspect -f '{{.State.Health.Status}}' "$id" 2>/dev/null)" = healthy ] && return 0
    if [ "$waited" -ge "$HEALTH_TIMEOUT" ]; then
      [ -n "$id" ] && docker logs --tail 40 "$id" >&2 || true
      return 1
    fi
    sleep 3
    waited=$((waited + 3))
  done
}

drain() {
  service=$1
  shift
  docker compose "$@" exec -T "$service" touch /tmp/draining || true
}

if [ -z "$(docker compose "$@" ps -q web)" ]; then
  echo "No running web container; starting one."
  docker compose "$@" up -d --no-deps --wait web
  exit 0
fi

echo "Starting the standby web container on the new image."
docker compose "$@" up -d --no-deps --force-recreate web_standby
if ! wait_healthy web_standby "$@"; then
  echo "The standby container is not healthy; the current site keeps running unchanged." >&2
  docker compose "$@" rm -sf web_standby
  exit 1
fi
sleep "$JOIN_SECONDS"

echo "Draining and replacing the web container."
drain web "$@"
sleep "$LEAVE_SECONDS"
docker compose "$@" up -d --no-deps --force-recreate web
if ! wait_healthy web "$@"; then
  echo "The new web container is not healthy; the standby keeps serving. Fix and redeploy." >&2
  exit 1
fi
sleep "$JOIN_SECONDS"

echo "Draining and removing the standby container."
drain web_standby "$@"
sleep "$LEAVE_SECONDS"
docker compose "$@" rm -sf web_standby
echo "Web container replaced."
