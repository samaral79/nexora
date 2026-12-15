#!/bin/bash
# The Nexora package repository: what `pacman -Syu` reads on installed systems. It lives in the
# assets of one GitHub release (tag "packages"), signed with the Nexora Linux Releases key.
# Usage: ./cachy/repo.sh build      builds the packages and prepares the signed repository in cachy-repo/
#        ./cachy/repo.sh publish    uploads cachy-repo/ (users get it on their next update)
#
# A published package never changes: if its sources changed, raise pkgver or pkgrel ("build" stops
# and says which). The signing key stays on this machine, outside the build container.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=$(cd "$HERE/.." && pwd)
REPO=samaral79/nexora
TAG=packages
KEY=B4EAABDE4EA23E6670F74DE7A6BFF4B29A99114D
export GNUPGHOME=${NEXORA_GNUPGHOME:-$HOME/.local/share/nexora-release/gnupg}
IMAGE=docker.io/cachyos/cachyos:latest
OLD=$PROJ/cachy-repo/published   # what is online now
NEW=$PROJ/cachy-repo/new         # what will be online
BUILT=$PROJ/cachy-out/pkgs

msg() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }
sign() { gpg --batch --yes --local-user $KEY --detach-sign --output "$1.sig" "$1"; }
verify() {
    local st
    st=$(gpg --batch --status-fd 1 --verify "$1.sig" "$1" 2>/dev/null) && [[ $st == *"VALIDSIG $KEY"* ]] || die "bad signature: $1"
}
pkgname() { local n=${1##*/}; n=${n%-*}; n=${n%-*}; echo "${n%-*}"; }     # name-version-rel-arch
pkgversion() { local n=${1##*/} a; n=${n%-*}; a=${n%-*}; echo "${a##*-}-${n##*-}"; }
online() { gh release view $TAG -R $REPO --json assets --jq '.assets[].name' 2>/dev/null; }

fetch_published() {
    rm -rf "$OLD" && mkdir -p "$OLD"
    local err
    if err=$(gh api "repos/$REPO/releases/tags/$TAG" --silent 2>&1); then
        gh release download $TAG -R $REPO -D "$OLD"
        for f in "$OLD"/*.pkg.tar.zst "$OLD/nexora.db"; do verify "$f"; done
    elif grep -q 'HTTP 404' <<< "$err"; then
        echo "nothing published yet"
    else
        die "cannot reach the published repository: $err"
    fi
}

build() {
    gpg --list-secret-keys $KEY >/dev/null 2>&1 || die "the signing key is not in $GNUPGHOME"
    rm -rf "$NEW"   # a build that fails leaves nothing to publish
    msg "published packages"
    fetch_published

    msg "building the packages"
    mkdir -p "$PROJ/cachy-cache/pkg" "$PROJ/cachy-out"
    docker pull -q $IMAGE >/dev/null
    docker run --rm -v "$PROJ":/proj:ro -v "$PROJ/cachy-cache/pkg":/var/cache/pacman/pkg -v "$PROJ/cachy-out":/out \
        -e ONLY_PKGS=1 -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" $IMAGE /bin/bash /proj/cachy/container-build.sh

    msg "comparing with what is published"
    mkdir -p "$NEW"
    local hash f old name stale=() compare=()
    while read -r hash f; do
        name=$(pkgname "$f")
        if [ -f "$OLD/$f" ]; then
            if grep -qxF "$hash  $f" "$OLD/sources.txt"; then
                cp "$OLD/$f" "$OLD/$f.sig" "$NEW/"
                echo "   same  $f"
            else
                stale+=("$name")
            fi
            continue
        fi
        for old in "$OLD"/*.pkg.tar.zst; do
            [ -f "$old" ] && [ "$(pkgname "$old")" = "$name" ] && compare+=("$name" "$(pkgversion "$f")" "$(pkgversion "$old")")
        done
        cp "$BUILT/$f" "$NEW/"
        sign "$NEW/$f"
        echo "   new   $f"
    done < "$BUILT/sources.txt"
    [ ${#stale[@]} = 0 ] || die "changed without a new version (raise pkgver or pkgrel): ${stale[*]}"
    cp "$BUILT/sources.txt" "$NEW/"

    # the database; the container gets neither the key nor the network
    docker run --rm --network none -v "$NEW":/repo $IMAGE /bin/bash -euc '
        owner=$1; shift
        while [ $# -gt 0 ]; do
            [ "$(vercmp "$2" "$3")" -gt 0 ] || { echo "error: $1 $2 is not newer than the published $3" >&2; exit 1; }
            shift 3
        done
        cd /repo
        repo-add -q nexora.db.tar.gz *.pkg.tar.zst
        for x in db files; do rm nexora.$x; mv nexora.$x.tar.gz nexora.$x; done   # release assets cannot be links
        chown "$owner" nexora.db nexora.files' _ "$(id -u):$(id -g)" ${compare[@]+"${compare[@]}"}
    sign "$NEW/nexora.db"
    sign "$NEW/nexora.files"
    check_new
    msg "ready in $NEW ($(du -sh "$NEW" | cut -f1)); nothing was published"
}

check_new() {
    [ -f "$NEW/nexora.db.sig" ] || die "run '$0 build' first"
    local f
    for f in "$NEW"/*.pkg.tar.zst "$NEW/nexora.db" "$NEW/nexora.files"; do verify "$f"; done
}

publish() {
    check_new
    local have f up=()
    have=$(online || true)
    if [ -z "$have" ]; then
        gh release view $TAG -R $REPO >/dev/null 2>&1 ||
            gh release create $TAG -R $REPO --prerelease --latest=false --title "Package repository" \
                --notes "Packages for installed Nexora systems; \`pacman -Syu\` reads them from here. To install Nexora, download the ISO from the [latest release](https://github.com/$REPO/releases/latest)."
    fi
    # packages first and the database last, so the database never names a file that is not there
    for f in "$NEW"/*.pkg.tar.zst "$NEW"/*.pkg.tar.zst.sig; do
        grep -qxF "$(basename "$f")" <<< "$have" || up+=("$f")
    done
    [ ${#up[@]} = 0 ] || gh release upload $TAG -R $REPO "${up[@]}"
    gh release upload $TAG -R $REPO --clobber "$NEW"/nexora.{files,files.sig,db,db.sig} "$NEW/sources.txt"
    # versions that were replaced
    for f in $have; do
        [ -f "$NEW/$f" ] || gh release delete-asset $TAG "$f" -R $REPO --yes
    done
    msg "published: https://github.com/$REPO/releases/tag/$TAG"
}

case "${1:-}" in
    build) build ;;
    publish) publish ;;
    *) sed -n '2,9p' "$0" | sed 's/^# \?//'; exit 1 ;;
esac
