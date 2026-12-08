#!/usr/bin/env bash
# Build the reviewed public Git commit; smoke the exact single image to be pushed.
set -euo pipefail

source_dir=$1
release_dir=$2
image=$3
test "$(git -C "$source_dir" rev-parse HEAD)" = "$SOURCE_SHA"
ctx=$(mktemp -d)
cid=
cleanup() {
  if [[ -n "$cid" ]]; then docker rm -f "$cid" >/dev/null || true; fi
  rm -rf -- "$ctx"
}
trap cleanup EXIT
git -C "$source_dir" archive "$SOURCE_SHA" src pyproject.toml uv.lock | tar -x -C "$ctx"
cp "$release_dir/Dockerfile" "$release_dir/build-constraints.txt" "$ctx/"
epoch=$(git -C "$source_dir" show -s --format=%ct "$SOURCE_SHA")
docker buildx build --platform linux/amd64 --load --provenance=false --sbom=false \
  --build-arg "SOURCE_DATE_EPOCH=$epoch" \
  --label "org.opencontainers.image.revision=$SOURCE_SHA" \
  --tag "$image" "$ctx"
test "$(docker image inspect --format '{{.Os}}/{{.Architecture}} {{.Config.User}}' "$image")" = 'linux/amd64 appuser'
cid=$(docker run --detach --network none --read-only --cap-drop ALL \
  --security-opt no-new-privileges:true \
  --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777 \
  --env DO_NOT_TRACK=1 --env SESSION_DIR=/tmp --env HOME=/tmp \
  "$image")
for _ in {1..30}; do
  if body=$(docker exec "$cid" curl -fsS --max-time 2 http://127.0.0.1:8000/health 2>/dev/null) &&
     jq -e '.status == "healthy" and .session_files == 0' <<<"$body" >/dev/null; then
    test "$(docker exec "$cid" id -u)" = 1000
    exit 0
  fi
  sleep 1
done
docker logs --tail 80 "$cid" >&2
exit 1
