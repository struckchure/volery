#!/bin/sh
# macOS-only regression probe for V's internal native bridge. Run with a
# pinned or private compiler path. --expect-stale is the pinned negative control.
set -eu

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || { [ "$#" -eq 2 ] && [ "$2" != --expect-stale ]; }; then
    printf 'usage: sh %s /absolute/path/to/v [--expect-stale]\n' "$0" >&2
    exit 2
fi
case $1 in
    /*) vp=$1 ;;
    *) printf 'pass an absolute compiler path\n' >&2; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] || { printf 'this probe needs macOS\n' >&2; exit 2; }
expected_header=30
[ "${2-}" != --expect-stale ] || expected_header=20
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cd "$root"
export VJOBS=1 V_MACOS_V3_NO_FALLBACK=1 V3_CACHE_TRACE=1 V3CACHE="$root/cache"

build() {
    "$vp" -v3-internal-tcc-dylib -v3-internal-tcc-no-retry -show-timings "$@" -o probe
}

check() {
    label=$1 expected=$2
    shift 2
    if ! build "$@" > "$label.log" 2>&1; then
        cat "$label.log" >&2
        return 1
    fi
    actual=$(./probe)
    printf '%s: %s (expected %s)\n' "$label" "$actual" "$expected"
    test "$actual" = "$expected"
}

mkdir -p src helper
cat > helper/value.h <<'EOF'
int value(void);
int add_bonus(int);
EOF
cat > helper/glue.c <<'EOF'
#include "value.h"
#include "detail.h"
int add_bonus(int n) { return n + FIXTURE_BONUS; }
EOF
cat > helper/helper.v <<'EOF'
module helper
#flag -I @DIR
#flag @DIR/value.o
#flag @DIR/glue.c
#include "value.h"
fn C.value() int
fn C.add_bonus(int) int
pub fn with_generic[T](x T) int { return C.add_bonus(C.value()) + x.amount() }
EOF
cat > src/main.v <<'EOF'
import helper
struct Player {}
fn (x Player) amount() int { return 1 }
fn main() { println(helper.with_generic(Player{})) }
EOF
set_header() {
    printf '#ifndef FIXTURE_BONUS\n#define FIXTURE_BONUS %s\n#endif\n' "$1" > helper/detail.h
}
set_object() {
    printf 'int value(void) { return %s; }\n' "$1" > helper/value.c
    /usr/bin/clang -c helper/value.c -o helper/next.o
    mv helper/next.o helper/value.o
}
set_header 10
set_object 7
check cold 18 src
check warm 18 src
grep -q 'monomorphize (cached)' warm.log
set_object 9
check object_change 20 src
grep -q 'monomorphize (cached)' object_change.log
set_header 20
check nested_header_change "$expected_header" src
check flag_change 40 -cflags '-DFIXTURE_BONUS=30' src
check flag_revert 30 src

cat > point.h <<'EOF'
#ifndef V_PROBE_POINT_H
#define V_PROBE_POINT_H
typedef struct probe_point { int x; } probe_point;
int probe_x(probe_point p);
#endif
EOF
cat > point.m <<'EOF'
#include "point.h"
int probe_x(probe_point p) { return p.x; }
EOF
cat > point.v <<'EOF'
#include "@DIR/point.m"
@[typedef]
struct C.probe_point {
    x int
}
struct Holder {
    point C.probe_point
}
fn C.probe_x(p C.probe_point) int
fn main() {
    h := Holder{point: C.probe_point{x: 7}}
    println(C.probe_x(h.point))
}
EOF
if build -show-c-output point.v > implicit.log 2>&1; then
    printf 'expected an error when the native type is not declared directly\n' >&2
    exit 1
fi
grep -q "unknown type name 'probe_point'" implicit.log || { cat implicit.log >&2; exit 1; }
{ printf '#include "@DIR/point.h"\n'; cat point.v; } > explicit.v
check explicit_cold 7 explicit.v
check explicit_warm 7 explicit.v
grep -q 'cgen (cached)' explicit_warm.log
