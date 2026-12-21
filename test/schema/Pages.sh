#!/bin/sh
set -eu

repo=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd)
publisher="$repo/.github/scripts/build-schema-site.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

git init -q "$work/repo"
cd "$work/repo"
git config user.name "Shuttle Test"
git config user.email shuttle@example.invalid
git config commit.gpgsign false
git config tag.gpgSign false

git commit -qm "Start project" --allow-empty
git tag v0.1.0
mkdir schemas
printf '%s\n' '{"title":"Old workspace"}' > schemas/workspace-v2.schema.json
cat > schemas/registry-v2.schema.json <<'SCHEMA'
{"$ref":"workspace-v2.schema.json"}
SCHEMA
git add schemas
git commit -qm "Add schemas"
git tag -a v0.9.0 -m v0.9.0
sh "$publisher" "$work/first"
cmp schemas/workspace-v2.schema.json "$work/first/latest/workspace-v2.json"

printf '%s\n' '{"title":"New workspace"}' > schemas/workspace-v2.schema.json
git commit -qam "Update workspace schema"
git tag v0.10.0
printf '%s\n' '{"title":"Upcoming workspace"}' > schemas/workspace-v2.schema.json
git commit -qam "Prepare prerelease"
git tag v1.0.0-rc.1
git branch v0.10.0

sh "$publisher" "$work/next"
cmp "$work/first/v0.9.0/workspace-v2.json" "$work/next/v0.9.0/workspace-v2.json"
git show refs/tags/v0.10.0:schemas/workspace-v2.schema.json > "$work/expected.json"
cmp "$work/expected.json" "$work/next/v0.10.0/workspace-v2.json"
cmp "$work/expected.json" "$work/next/latest/workspace-v2.json"
cmp "$work/expected.json" "$work/next/latest/workspace-v2.schema.json"
cmp schemas/registry-v2.schema.json "$work/next/latest/registry-v2.json"
test ! -e "$work/next/v0.1.0"
test ! -e "$work/next/v1.0.0-rc.1"
