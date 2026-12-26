#!/usr/bin/env bash
# Copyright 2025-2026 Esad Kopru, https://github.com/efkopru/aws-lambda-rasterio. Reuse only with credit: see LICENSE.md.
# Build the rasterio Lambda layer zip with Docker.
#
# Usage: ./build.sh [x86_64|arm64] [python-version]
#   ./build.sh                 # x86_64, Python 3.12
#   ./build.sh arm64 3.13
#
# Output: dist/layer-<arch>-py<version>.zip, verified by smoke_test.py
set -euo pipefail

ARCH="${1:-x86_64}"
PYTHON_VERSION="${2:-3.12}"

case "$ARCH" in
  x86_64) PLATFORM="linux/amd64" ;;
  arm64)  PLATFORM="linux/arm64" ;;
  *) echo "Unsupported architecture '$ARCH' (use x86_64 or arm64)" >&2; exit 1 ;;
esac

# rasterio's wheels need glibc 2.28+, so only the Amazon Linux 2023 runtimes
# (Python 3.12 and later) can load them.
if ! printf '%s\n' "$PYTHON_VERSION" | grep -Eq '^3\.(1[2-9]|[2-9][0-9])$'; then
  echo "Unsupported Python version '$PYTHON_VERSION' (use 3.12 or later)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TAG="rasterio-layer:py${PYTHON_VERSION}-${ARCH}"
OUT_DIR="$SCRIPT_DIR/dist"
OUT_ZIP="$OUT_DIR/layer-${ARCH}-py${PYTHON_VERSION}.zip"

mkdir -p "$OUT_DIR"

docker build \
  --platform "$PLATFORM" \
  --build-arg "PYTHON_VERSION=$PYTHON_VERSION" \
  -t "$TAG" \
  "$SCRIPT_DIR"

docker run --rm --platform "$PLATFORM" -v "$OUT_DIR:/out" "$TAG"
mv "$OUT_DIR/layer.zip" "$OUT_ZIP"

# Verify the layer inside a clean Lambda image of the same runtime and arch.
docker run --rm --platform "$PLATFORM" \
  -v "$OUT_DIR:/dist:ro" -v "$SCRIPT_DIR/smoke_test.py:/smoke_test.py:ro" \
  --entrypoint python3 \
  "public.ecr.aws/lambda/python:$PYTHON_VERSION" \
  /smoke_test.py "/dist/$(basename "$OUT_ZIP")"

echo "Built $OUT_ZIP ($(du -h "$OUT_ZIP" | cut -f1))"
echo
echo "Publish with:"
echo "  aws lambda publish-layer-version --layer-name rasterio \\"
echo "    --zip-file fileb://$OUT_ZIP \\"
echo "    --compatible-runtimes python${PYTHON_VERSION} \\"
echo "    --compatible-architectures $ARCH"
