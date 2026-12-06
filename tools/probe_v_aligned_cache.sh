#!/bin/sh
# Check aligned value semantics with and without V's native bridge.
set -eu
case ${1-} in
    /*) vp=$1 ;;
    *) printf 'usage: sh %s /absolute/path/to/v\n' "$0" >&2; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] || { printf 'this probe needs macOS\n' >&2; exit 2; }
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cd "$root"
export VJOBS=1 V_MACOS_V3_NO_FALLBACK=1 V3_CACHE_TRACE=1 V3CACHE="$root/cache"
mkdir mathlite user src
cat > mathlite/cell.v <<'EOF'
module mathlite

@[aligned: 16]
pub struct Cell {
pub mut:
    x f32
}
pub fn from(x f32) Cell { return Cell{x: x} }
pub fn (a Cell) + (b Cell) Cell { return Cell{x: a.x + b.x} }
pub fn (a Cell) scale(f f32) Cell { return Cell{x: a.x * f} }
pub fn (mut a Cell) bump() { a.x += 1 }
pub fn verify_address(p &Cell) bool { return unsafe { usize(p) % 16 == 0 } }
EOF
cat > user/user.v <<'EOF'
module user
import mathlite

pub fn result(x f32, y f32) f32 {
    mut left := mathlite.from(x)
    right := mathlite.from(y)
    assert mathlite.verify_address(&left)
    assert mathlite.verify_address(&right)
    left.bump()
    assert left.scale(2).x == (x + 1) * 2
    return (left + right).scale(0.5).x
}
EOF
printf 'static void probe_noop(void) {}\n' > src/native.m
cat > src/main.v <<'EOF'
#include "@DIR/native.m"
import user
fn main() {
    assert user.result(2, 4) == 3.5
    println('aligned values OK')
}
EOF

check() {
    label=$1
    shift
    if ! "$vp" "$@" -show-timings -show-c-output -o probe src > "$label.log" 2>&1; then
        cat "$label.log" >&2
        return 1
    fi
    test "$(./probe)" = 'aligned values OK'
    printf '%s: aligned values OK\n' "$label"
}
check normal -nocache -cc clang
check cold -v3-internal-tcc-dylib -v3-internal-tcc-no-retry
check warm -v3-internal-tcc-dylib -v3-internal-tcc-no-retry
grep -q 'cgen (cached)' warm.log
