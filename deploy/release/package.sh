#!/usr/bin/env bash
# Run with a fresh checkout of the release SHA as the working directory.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sha=$(git rev-parse HEAD)
[[ $sha == "$EXPECTED_SHA" ]]
image="union-link:$sha"
temp=$(mktemp -d)
out=$temp/bundle
context=$temp/context
mkdir -p "$context" "$out"
container=
cleanup() {
  if [[ -n "$container" ]]; then docker rm -f "$container" >/dev/null || true; fi
  rm -rf -- "$temp"
}
trap cleanup EXIT

# Stage only tracked build inputs. No checkout credentials, local .env or signing keys.
git archive "$sha" -- package.json package-lock.json next.config.ts tsconfig.json \
  postcss.config.mjs prisma.config.ts prisma src public scripts | tar -x -C "$context"
if git cat-file -e "$sha:rules" 2>/dev/null; then
  git archive "$sha" rules | tar -x -C "$context"
fi
if find "$context" \( -name '.env*' -o -name '*.pem' -o -name '*.key' -o -name '*.p12' \) -print -quit | grep -q .; then
  echo "Unexpected secret file in build inputs" >&2
  exit 1
fi
docker build --platform linux/amd64 --label "org.opencontainers.image.revision=$sha" \
  -f "$here/Dockerfile" -t "$image" "$context"

# Test the real entrypoint and a static asset without making any database changes.
container=$(docker run -d --network none "$image")
if ! docker exec "$container" node -e '
  (async () => {
    for(let i = 0; i < 45; i++) {
      const response = await fetch("http://127.0.0.1:3001/file.svg").catch(() => null);
      if (response?.ok && response.headers.get("content-type")?.includes("image/svg")) return;
      await new Promise(resolve => setTimeout(resolve,1000));
    }
    process.exitCode = 1;
  })()'; then
  docker logs "$container"
  exit 1
fi
docker rm -f "$container" >/dev/null
container=

sed "s/BUILD_SHA/$sha/g" "$here/compose.yaml" > "$out/compose.yaml"
cp "$here/README.md" "$out/README.md"
cp README.md "$out/BRANCH.md"
if [[ -f .env.example ]]; then
  # Web gets no migration, administrator or worker credentials.
  grep -Ev '^(DATABASE_(WORKER|MIGRATION|ADMIN)_URL|SIGNING_PRIVATE_KEY_PATH|SANDBOX_[A-Z_]+)=' .env.example > "$out/web.env.example"
else
  cat deploy/common.env.example deploy/web.env.example | grep -Ev '^(SIGNING_PRIVATE_KEY_PATH|TMPDIR)=' > "$out/web.env.example"
fi
for key in APP_ORIGIN DATABASE_URL DATABASE_AUTH_URL DATABASE_PUBLIC_URL; do
  grep -q "^$key=" "$out/web.env.example"
done
printf 'branch=%s\ncommit=%s\nimage=%s\nplatform=linux/amd64\n' "$BRANCH" "$sha" "$image" > "$out/BUILD.txt"
(
  cd "$out"
  cp web.env.example web.env
  docker compose config --quiet
  rm web.env
  docker image save -o union-link.tar "$image"
  sha256sum union-link.tar compose.yaml web.env.example BUILD.txt BRANCH.md README.md > SHA256SUMS
)
mv "$out" "$OUTPUT_DIR"
