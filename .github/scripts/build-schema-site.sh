#!/bin/sh
set -eu

output=${1:?Provide a new output directory}
mkdir "$output"
tags=$(git for-each-ref --sort=version:refname --format='%(refname)' refs/tags)
latest=

while IFS= read -r ref; do
    tag=${ref#refs/tags/}
    if ! printf '%s\n' "$tag" | grep -Eq '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; then
        continue
    fi
    schema_tree=$(git ls-tree "$ref" -- schemas)
    if [ -z "$schema_tree" ]; then
        continue
    fi

    names=$(git ls-tree --name-only "$ref:schemas")
    while IFS= read -r name; do
        case "$name" in
            *[!a-z0-9.-]*) continue ;;
            *.schema.json)
                mkdir -p "$output/$tag"
                git show "$ref:schemas/$name" > "$output/$tag/$name"
                cp "$output/$tag/$name" "$output/$tag/${name%.schema.json}.json"
                latest=$tag
                ;;
        esac
    done <<SCHEMAS
$names
SCHEMAS
done <<TAGS
$tags
TAGS

if [ -z "$latest" ]; then
    printf '%s\n' 'No stable Shuttle tags contain schemas.' >&2
    exit 1
fi

cp -R "$output/$latest" "$output/latest"
{
    cat <<HTML
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Shuttle JSON Schemas</title>
<h1>Shuttle JSON Schemas</h1>
<p>Latest schema release: $latest. Use a versioned link to pin editor validation.</p>
<ul>
HTML
    for schema in "$output/latest/"*.schema.json; do
        name=${schema##*/}
        short=${name%.schema.json}.json
        printf '<li>%s (<a href="latest/%s">latest</a>, <a href="%s/%s">%s</a>)</li>\n' "$short" "$short" "$latest" "$short" "$latest"
    done
    printf '%s\n' '</ul>' '</html>'
} > "$output/index.html"
