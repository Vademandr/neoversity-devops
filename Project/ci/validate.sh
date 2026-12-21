#!/bin/sh
set -eu
validate() {
    case "$1" in
        *[!A-Za-z0-9._:/-]*) return 1 ;;
    esac
    printf '%s\n' "$1" | grep -Eq "$2"
}
validate "${ECR_REPO:?}" '^[0-9]{12}\.dkr\.ecr\.us-west-2\.amazonaws\.com/neoversity-final-project-ecr$'
validate "${IMAGE_TAG:?}" '^[a-f0-9]{12}-[0-9]+$'
validate "${GITOPS_URL:?}" '^https://github\.com/[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+\.git$'
