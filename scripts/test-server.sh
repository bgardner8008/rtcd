#!/bin/bash
set -e

DOCKER_DIR="/Users/billg/mattermost/docker"

case "$1" in
  start)
    echo "Starting Mattermost test server..."
    cd "$DOCKER_DIR"
    docker-compose up -d
    echo "Waiting for server to be ready..."
    timeout=60
    while [ $timeout -gt 0 ]; do
      if curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "✅ Server is ready!"
        exit 0
      fi
      echo "Waiting... ($timeout seconds remaining)"
      sleep 2
      timeout=$((timeout-2))
    done
    echo "❌ Server failed to start within 60 seconds"
    exit 1
    ;;

  stop)
    echo "Stopping Mattermost test server..."
    cd "$DOCKER_DIR"
    docker-compose down
    echo "✅ Server stopped"
    ;;

  restart)
    echo "Restarting Mattermost test server..."
    cd "$DOCKER_DIR"
    docker-compose restart
    echo "Waiting for server to be ready..."
    timeout=60
    while [ $timeout -gt 0 ]; do
      if curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "✅ Server is ready!"
        exit 0
      fi
      echo "Waiting... ($timeout seconds remaining)"
      sleep 2
      timeout=$((timeout-2))
    done
    echo "❌ Server failed to restart within 60 seconds"
    exit 1
    ;;

  reset)
    echo "Resetting Mattermost test server (fresh database)..."
    cd "$DOCKER_DIR"
    docker-compose down -v
    echo "Starting fresh server..."
    docker-compose up -d
    echo "Waiting for server to be ready..."
    timeout=90
    while [ $timeout -gt 0 ]; do
      if curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "✅ Fresh server is ready!"
        exit 0
      fi
      echo "Waiting... ($timeout seconds remaining)"
      sleep 2
      timeout=$((timeout-2))
    done
    echo "❌ Server failed to start within 90 seconds"
    exit 1
    ;;

  status)
    echo "Checking server status..."
    cd "$DOCKER_DIR"
    if docker-compose ps | grep -q "Up"; then
      if curl -s http://localhost:8065/api/v4/system/ping > /dev/null 2>&1; then
        echo "✅ Server is running and responding"
        echo "🌐 Available at: http://localhost:8065"
      else
        echo "⚠️  Containers running but server not responding"
        docker-compose ps
      fi
    else
      echo "❌ Server is not running"
      docker-compose ps
    fi
    ;;

  logs)
    echo "Showing server logs..."
    cd "$DOCKER_DIR"
    docker-compose logs -f --tail=50
    ;;

  *)
    echo "Usage: $0 {start|stop|restart|reset|status|logs}"
    echo ""
    echo "Commands:"
    echo "  start   - Start the server"
    echo "  stop    - Stop the server"
    echo "  restart - Restart the server"
    echo "  reset   - Reset with fresh database"
    echo "  status  - Check if server is running"
    echo "  logs    - Show server logs"
    exit 1
    ;;
esac