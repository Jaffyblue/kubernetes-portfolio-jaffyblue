#!/usr/bin/env bash
# Delete Kind lab clusters and free all Docker resources.
#
# Usage: ./teardown.sh [cluster-name]
#   No argument: deletes both k8s-lab and k8s-lab-full
#   With argument: deletes only the named cluster

set -euo pipefail

if [ $# -ge 1 ]; then
  echo "Deleting Kind cluster: $1"
  kind delete cluster --name "$1"
else
  echo "Deleting all lab clusters..."
  kind delete cluster --name k8s-lab 2>/dev/null || true
  kind delete cluster --name k8s-lab-full 2>/dev/null || true
fi

echo "Done. Remaining clusters:"
kind get clusters 2>/dev/null || echo "  (none)"
