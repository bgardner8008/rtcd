#!/bin/bash
set -e

RTCD_ROOT="/Users/billg/mattermost/rtcd"

check_server() {
    if ! curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "❌ Mattermost server is not running or not ready"
        echo "Run: ./scripts/test-server.sh start"
        exit 1
    fi
}

check_plugin() {
    if ! curl -s http://localhost:8065/plugins/com.mattermost.calls/version > /dev/null 2>&1; then
        echo "❌ Calls plugin is not responding"
        echo "Run: ./scripts/manage-plugin.sh rebuild"
        exit 1
    fi
}

case "$1" in
  all)
    echo "Running all rtcd tests..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -v -count=1
    ;;

  quick)
    echo "Running rtcd tests (cached modules)..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -v
    ;;

  client)
    echo "Running client tests..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./client -v -count=1
    ;;

  service)
    echo "Running service tests..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./service/... -v -count=1
    ;;

  single)
    if [ -z "$2" ]; then
        echo "Usage: $0 single <test_name>"
        echo "Example: $0 single TestAPIGetConfig"
        exit 1
    fi

    echo "Running single test: $2"
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -run "$2" -v -count=1
    ;;

  coverage)
    echo "Running tests with coverage..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -v -cover -coverprofile=coverage.out
    go tool cover -html=coverage.out -o coverage.html
    echo "✅ Coverage report generated: coverage.html"
    ;;

  bench)
    echo "Running benchmarks..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -bench=. -benchmem
    ;;

  race)
    echo "Running tests with race detection..."
    check_server
    check_plugin

    cd "$RTCD_ROOT"
    go test ./... -v -race -count=1
    ;;

  setup)
    echo "Setting up complete test environment..."
    echo "1. Starting server..."
    ./scripts/test-server.sh reset

    echo "2. Building plugin..."
    ./scripts/manage-plugin.sh build

    echo "3. Installing plugin..."
    ./scripts/manage-plugin.sh install

    echo "4. Verifying setup..."
    ./scripts/manage-plugin.sh status

    echo "✅ Test environment ready!"
    echo "Run tests with: $0 all"
    ;;

  *)
    echo "Usage: $0 {all|quick|client|service|single|coverage|bench|race|setup}"
    echo ""
    echo "Commands:"
    echo "  all      - Run all tests with fresh cache"
    echo "  quick    - Run all tests (use cached modules)"
    echo "  client   - Run only client tests"
    echo "  service  - Run only service tests"
    echo "  single   - Run a specific test by name"
    echo "  coverage - Run tests with coverage report"
    echo "  bench    - Run benchmarks"
    echo "  race     - Run tests with race detection"
    echo "  setup    - Complete setup (server + plugin + verification)"
    echo ""
    echo "Prerequisites:"
    echo "  - Server must be running (./scripts/test-server.sh start)"
    echo "  - Plugin must be installed (./scripts/manage-plugin.sh rebuild)"
    exit 1
    ;;
esac