#!/bin/sh
# After a release is published: puts its image on GitHub Pages and checks it is
# there, whole and readable by Down To The Wire's page.
#
#     tools/pages.sh v3.0.0-rk3566            run the workflow, then check
#     tools/pages.sh --check v3.0.0-rk3566    only check
#
# The workflow (.github/workflows/pages.yml) starts by itself when a release is
# published, but for 3.0.0 it didn't. Running it again does no harm: the site
# is replaced with the same files. Needs gh, signed in.
set -eu
REPO=SergeShack/TortikOS
SITE=https://sergeshack.github.io/TortikOS
run=1
if [ "$1" = --check ]; then run=; shift; fi
TAG=$1

if [ -n "$run" ]; then
	latest=$(gh api "repos/$REPO/releases/latest" --jq .tag_name)
	[ "$latest" = "$TAG" ] || { echo "pages: the latest release is $latest, not $TAG" >&2; exit 1; }
	gh workflow run pages.yml --repo "$REPO" --ref "$TAG"
fi

want=$(gh api "repos/$REPO/releases/tags/$TAG" \
	--jq '.assets[] | select(.name | endswith(".img.xz")) | .digest + " " + .name')
[ -n "$want" ] || { echo "pages: $TAG has no image" >&2; exit 1; }
sum=${want%% *}; sum=${sum#sha256:}; name=${want#* }

n=0
until [ "$(curl -sf "$SITE/$name" | sha256sum | cut -d' ' -f1)" = "$sum" ]; do
	n=$((n + 1))
	[ -n "$run" ] && [ $n -lt 20 ] || { echo "pages: $SITE/$name isn't the release's" >&2; exit 1; }
	sleep 10
done
curl -sfI -H "Origin: http://10.42.0.1" "$SITE/$name" | grep -qi '^access-control-allow-origin: \*' ||
	{ echo "pages: a web page can't read $SITE/$name" >&2; exit 1; }
echo "ok: $SITE/$name"
