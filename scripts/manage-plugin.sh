#!/bin/bash
set -e

GIT_DEFAULT_BRANCH="main"
GIT_REPO="https://github.com/mattermost/mattermost-plugin-calls"
PLUGIN_ID="com.mattermost.calls"
RTCD_ROOT="/Users/billg/mattermost/rtcd"

# Detect architecture
if [[ $(uname -m) == "arm64" ]]; then
    ARCH="arm64"
else
    ARCH="amd64"
fi

get_container_name() {
    if docker ps | grep -q "docker-mattermost-1"; then
        echo "docker-mattermost-1"
    elif docker ps | grep -q "mmserver-server-1"; then
        echo "mmserver-server-1"
    else
        echo ""
    fi
}

check_server() {
    if ! curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "❌ Mattermost server is not running or not ready"
        echo "Run: ./scripts/test-server.sh start"
        exit 1
    fi
}

case "$1" in
  build)
    echo "Building Calls plugin with rtcd integration..."

    # Get current branch
    cd "$RTCD_ROOT"
    GIT_BRANCH=$(git rev-parse --abbrev-ref HEAD)

    if ! git ls-remote --exit-code --heads ${GIT_REPO} ${GIT_BRANCH} > /dev/null 2>&1; then
      echo "Remote branch ${GIT_BRANCH} not found, using ${GIT_DEFAULT_BRANCH}"
      GIT_BRANCH=${GIT_DEFAULT_BRANCH}
    fi

    # Clean up existing plugin directory
    rm -rf /Users/billg/mattermost/mattermost-plugin-calls

    # Clone and build
    cd /Users/billg/mattermost
    echo "Cloning calls plugin (branch: ${GIT_BRANCH})..."
    git clone -b ${GIT_BRANCH} https://github.com/mattermost/mattermost-plugin-calls

    cd mattermost-plugin-calls
    git fetch --tags

    echo "Installing dependencies..."
    cd standalone && npm ci --silent && cd ..
    cd webapp && npm ci --silent && cd ..

    echo "Adding rtcd integration..."
    echo "replace github.com/mattermost/rtcd => ../rtcd" >> go.mod
    go mod tidy

    echo "Building plugin for Docker containers (Linux ${ARCH})..."
    # Force Linux build even in developer mode since we're running in Docker containers
    make dist MM_SERVICESETTINGS_ENABLEDEVELOPER=false

    echo "✅ Plugin built successfully!"
    ls -la dist/
    ;;

  install)
    echo "Installing Calls plugin..."
    check_server

    CONTAINER_NAME=$(get_container_name)
    if [ -z "$CONTAINER_NAME" ]; then
        echo "❌ Could not find Mattermost container"
        exit 1
    fi

    # Check if plugin was built
    if [ ! -d "/Users/billg/mattermost/mattermost-plugin-calls/dist" ]; then
        echo "❌ Plugin not built. Run: $0 build"
        exit 1
    fi

    cd /Users/billg/mattermost/mattermost-plugin-calls
    PLUGIN_BUILD_PATH=$(realpath dist/*.tar.gz)
    PLUGIN_FILE_NAME=$(basename ${PLUGIN_BUILD_PATH})

    echo "Using container: ${CONTAINER_NAME}"
    echo "Installing: ${PLUGIN_FILE_NAME}"

    # Copy config patch
    docker cp "$RTCD_ROOT/build/test/config_patch.json" ${CONTAINER_NAME}:/mattermost

    # Apply configuration
    echo "Applying configuration..."
    docker exec ${CONTAINER_NAME} bin/mmctl --local config patch config_patch.json

    # Install plugin
    echo "Copying plugin..."
    docker cp ${PLUGIN_BUILD_PATH} ${CONTAINER_NAME}:/mattermost

    echo "Removing old plugin..."
    docker exec ${CONTAINER_NAME} bin/mmctl --local plugin delete ${PLUGIN_ID} || echo "Plugin not found, continuing..."

    echo "Installing new plugin..."
    docker exec ${CONTAINER_NAME} bin/mmctl --local plugin add ${PLUGIN_FILE_NAME}

    echo "Enabling plugin..."
    docker exec ${CONTAINER_NAME} bin/mmctl --local plugin enable ${PLUGIN_ID}

    echo "Waiting for plugin to initialize..."
    sleep 5

    echo "Verifying plugin installation..."
    HTTP_STATUS=$(curl -s -w "%{http_code}" -o /tmp/plugin_response http://localhost:8065/plugins/com.mattermost.calls/version)

    if [ "$HTTP_STATUS" = "200" ]; then
        echo "Plugin version: $(cat /tmp/plugin_response)"
        echo "✅ Plugin installed and responding successfully!"
        rm -f /tmp/plugin_response
    else
        echo "❌ Plugin installation failed (HTTP $HTTP_STATUS)"
        if [ -f /tmp/plugin_response ]; then
            echo "Response: $(cat /tmp/plugin_response)"
            rm -f /tmp/plugin_response
        fi
        echo "📋 Checking plugin list:"
        docker exec ${CONTAINER_NAME} bin/mmctl --local plugin list
        echo "📋 Recent container logs:"
        docker logs ${CONTAINER_NAME} --tail 20
        exit 1
    fi
    ;;

  status)
    echo "Checking plugin status..."
    check_server

    echo "🔍 Plugin version:"
    HTTP_STATUS=$(curl -s -w "%{http_code}" -o /tmp/plugin_response http://localhost:8065/plugins/com.mattermost.calls/version)

    if [ "$HTTP_STATUS" = "200" ]; then
        echo "Response: $(cat /tmp/plugin_response)"
        echo "✅ Plugin is responding"
        rm -f /tmp/plugin_response
    else
        echo "❌ Plugin not responding (HTTP $HTTP_STATUS)"
        if [ -f /tmp/plugin_response ]; then
            echo "Response: $(cat /tmp/plugin_response)"
            rm -f /tmp/plugin_response
        fi

        CONTAINER_NAME=$(get_container_name)
        if [ -n "$CONTAINER_NAME" ]; then
            echo "📋 Plugin list:"
            docker exec ${CONTAINER_NAME} bin/mmctl --local plugin list
        fi
        exit 1
    fi
    ;;

  rebuild)
    echo "Rebuilding and reinstalling plugin..."
    $0 build
    $0 install
    ;;

  *)
    echo "Usage: $0 {build|install|status|rebuild}"
    echo ""
    echo "Commands:"
    echo "  build   - Build calls plugin with rtcd integration"
    echo "  install - Install built plugin to running server"
    echo "  status  - Check plugin status"
    echo "  rebuild - Build and install in one command"
    exit 1
    ;;
esac