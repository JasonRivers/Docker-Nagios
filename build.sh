#!/bin/bash
# Build the image and run the smoke test against it (the same steps as the CI workflow)
set -e

DOCKER_RUN_IMAGE=${DOCKER_RUN_IMAGE:-nagios:test}

docker build -t "${DOCKER_RUN_IMAGE}" .
"$(dirname "$0")/tests/smoke-test.sh" "${DOCKER_RUN_IMAGE}"
