#!/bin/sh
# Run from any directory. Extra arguments are passed to Scoop dependency resolution.
set -eu
cd "$(dirname "$0")"
bin="$PWD/target/generators"
mkdir -p "$bin"
driver=scoop
suffix=
if [ "${OS:-}" = Windows_NT ]; then
    # The official Windows installer exposes sco to avoid the Scoop package manager.
    driver=sco
    suffix=.exe
    bin=$(cygpath -m "$bin")
fi

"$driver" fmt --check . fixtures/*.scoop examples/*.scoop
"$driver" check generator --release --tests "$@"
"$driver" test generator --release "$@"
for name in codec cli db; do
    "$driver" build "$name" --release -o "$bin/scoop-$name-generator$suffix" "$@"
done

# The toolchain also ships implementations of these names. Always select our executables.
set -- "$@" --release \
    --generator "scoop.codec=$bin/scoop-codec-generator$suffix" \
    --generator "scoop.cli=$bin/scoop-cli-generator$suffix" \
    --generator "scoop.db=$bin/scoop-db-generator$suffix"
"$driver" check . --workspace "$@"
"$driver" check integration --tests "$@"
"$driver" test integration "$@"

check_diagnostic() {
    fixture=$1
    expected=$2
    shift 2
    log="$bin/$fixture.log"
    if "$driver" check "fixtures/$fixture.scoop" "$@" > "$log" 2>&1; then
        echo "Expected $fixture to fail" >&2
        exit 1
    fi
    if ! grep -Fq "error[GENERATOR_DIAGNOSTIC]: $expected" "$log"; then
        cat "$log" >&2
        exit 1
    fi
    echo "Verified scoop.$fixture diagnostic"
}

check_diagnostic codec 'automatic encode has duplicate field name `count`' "$@"
check_diagnostic cli 'CliFlag requires exact Boolean' "$@"
check_diagnostic db 'omitted parameter `value` requires a default or Option' "$@"
