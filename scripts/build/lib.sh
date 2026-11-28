# Common functions for building packages (as lfs or inside the chroot).
#   pkg  <name> <tarball> <function>  -> extracts into $LFS/sources, enters the dir and runs the function
#   step <name> <function>            -> step without a tarball (configs, cleanup, ...)
# Log in $LFS/sources/.logs/<name>.log, marks .done/<name> when it succeeds.
# Whatever is already done is skipped, so you can rerun it freely.
set -euo pipefail

SRC=$LFS/sources
LOGS=$SRC/.logs
DONE=$SRC/.done
mkdir -p "$LOGS" "$DONE"

# ninja and cargo use the same number of jobs as make (NX_JOBS, from chroot.sh)
ninja() { command ninja -j"${NX_JOBS:-$(nproc)}" "$@"; }
[ -n "${NX_JOBS:-}" ] && export CARGO_BUILD_JOBS=$NX_JOBS

_run() {
    local name=$1 fn=$2 t0=$SECONDS
    # do NOT use the subshell as an if condition: there bash ignores set -e inside it
    # and a step could fail halfway without anyone noticing.
    local rc=0
    set +e
    ( set -euo pipefail; $fn ) > "$LOGS/$name.log" 2>&1
    rc=$?
    set -e
    if [ $rc -eq 0 ]; then
        touch "$DONE/$name"
        echo "✔  $name ($(( (SECONDS - t0) / 60 ))m$(( (SECONDS - t0) % 60 ))s)"
    else
        echo "✘  $name FALHOU. Últimas linhas de $LOGS/$name.log:"
        tail -25 "$LOGS/$name.log"
        exit 1
    fi
}

pkg() {
    local name=$1 tarball=$2 fn=$3
    [ -e "$DONE/$name" ] && { echo "⏭  $name (já feito)"; return; }
    echo "🔨 $name ..."
    cd "$SRC"
    local dir
    dir=$(set +o pipefail; tar -tf "$tarball" | sed "s|^\./||" | grep -v "^$" | head -1 | cut -d/ -f1)
    [ -n "$dir" ] && [ "$dir" != "." ] || { echo "não percebi a pasta de $tarball"; exit 1; }
    rm -rf "$dir"
    tar -xf "$tarball"
    cd "$dir"
    _run "$name" "$fn"
    cd "$SRC"
    rm -rf "$dir"
}

step() {
    local name=$1 fn=$2
    [ -e "$DONE/$name" ] && { echo "⏭  $name (já feito)"; return; }
    echo "🔨 $name ..."
    cd "$SRC"
    _run "$name" "$fn"
}

# Tests: run, save the result in the log and never stop the build
# (the summary is in .logs/<name>.log; see it at the end with tests-summary)
t() {
    echo "=== TESTES: $* ==="
    "$@" || echo "=== TESTES COM FALHAS (exit $?) ==="
}
