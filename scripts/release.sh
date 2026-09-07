#!/usr/bin/env bash
#
# Cut a release and publish it to the Homebrew tap.
#
#   ./scripts/release.sh 0.2.0
#
# 1. tags v<version> and pushes it
# 2. creates a GitHub release (GitHub builds the source tarball)
# 3. computes the tarball's SHA256 and writes Formula/p10k-anim.rb into
#    github.com/SoccerGee/homebrew-tap, so `brew install soccergee/tap/p10k-anim`
#    picks up the new version.
#
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OWNER="SoccerGee"; REPO="p10k-anim"; TAP_REPO="homebrew-tap"

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$1" >&2; exit 1; }

VERSION="${1:-}"; [[ -n $VERSION ]] || die "usage: $0 <version>   e.g. $0 0.1.0"
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.2.3"
command -v gh >/dev/null || die "GitHub CLI not found: brew install gh && gh auth login"
gh auth status >/dev/null 2>&1 || die "not logged in: gh auth login"
[[ -z "$(git -C "$REPO_DIR" status --porcelain)" ]] || die "working tree not clean"

TAG="v$VERSION"
TARBALL="https://github.com/$OWNER/$REPO/archive/refs/tags/$TAG.tar.gz"

if ! git -C "$REPO_DIR" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  info "Tagging $TAG"
  git -C "$REPO_DIR" tag -a "$TAG" -m "$REPO $VERSION"
fi
git -C "$REPO_DIR" push -q origin HEAD "$TAG"

if ! gh release view "$TAG" --repo "$OWNER/$REPO" >/dev/null 2>&1; then
  info "Creating GitHub release $TAG"
  gh release create "$TAG" --repo "$OWNER/$REPO" --title "$REPO $VERSION" --generate-notes
fi

info "Computing checksum of $TARBALL"
# Retry briefly: GitHub generates the tag tarball on first request.
for _ in 1 2 3 4 5; do
  SHA="$(curl -fsSL "$TARBALL" | shasum -a 256 | awk '{print $1}')" && [[ -n $SHA ]] && break
  sleep 3
done
[[ -n ${SHA:-} ]] || die "could not download $TARBALL"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
info "Updating $OWNER/$TAP_REPO"
gh repo clone "$OWNER/$TAP_REPO" "$WORK/tap" -- --quiet
mkdir -p "$WORK/tap/Formula"
sed -e "s/@VERSION@/$VERSION/g" -e "s/@SHA256@/$SHA/g" \
  "$REPO_DIR/packaging/homebrew/p10k-anim.rb.in" > "$WORK/tap/Formula/p10k-anim.rb"
cd "$WORK/tap"
git add -A
if git commit -qm "$REPO $VERSION"; then
  git push -q origin HEAD
  info "Tap updated"
else
  info "Formula already current"
fi

cat <<MSG

Released $REPO $VERSION. Install with:

  brew install soccergee/tap/p10k-anim
MSG
