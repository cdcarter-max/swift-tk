#!/bin/sh
# Generates the HTML documentation.
#
#   Scripts/generate-docs.sh               writes to .build/docs
#   Scripts/generate-docs.sh --open        ... and shows it in a browser
#   Scripts/generate-docs.sh --base swift-tk
#                                          for hosting under a path, such as
#                                          https://example.github.io/swift-tk/
set -eu
cd "$(dirname "$0")/.."

output=.build/docs
base=
open=false
while [ $# -gt 0 ]; do
    case "$1" in
        --open) open=true ;;
        --base) base=${2:?--base needs a path}; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

# docc comes with the Swift toolchain, though Xcode hides it behind xcrun.
if command -v docc >/dev/null 2>&1; then docc=docc; else docc="xcrun docc"; fi

graphs=.build/doc-symbols
rm -rf "$graphs" "$output"
mkdir -p "$graphs"
# dump-symbol-graph reads every module, including the tests, but does not build those.
swift build --build-tests
swift package dump-symbol-graph --minimum-access-level public --skip-synthesized-members >/dev/null
cp "$(swift build --show-bin-path)"/../symbolgraph/SwiftTk*.symbols.json "$graphs"

set -- --fallback-display-name SwiftTk --fallback-bundle-identifier swift-tk \
    --additional-symbol-graph-dir "$graphs" --output-path "$output" \
    --transform-for-static-hosting --warnings-as-errors
if [ -n "$base" ]; then set -- "$@" --hosting-base-path "$base"; fi
$docc convert Sources/SwiftTk/SwiftTk.docc "$@"

echo "Documentation: $output"
if $open; then
    echo "Serving http://localhost:8000/documentation/swifttk (press Control-C to stop)"
    (sleep 1; python3 -m webbrowser http://localhost:8000/documentation/swifttk) &
    # `python3 -m http.server` queues only 5 connections, so pages sometimes fail to load.
    exec python3 -c '
import functools, http.server, sys
http.server.ThreadingHTTPServer.request_queue_size = 128
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=sys.argv[1])
http.server.ThreadingHTTPServer(("127.0.0.1", 8000), handler).serve_forever()
' "$output"
fi
