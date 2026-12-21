#!/bin/sh
set -eu
ci=$(cd "$(dirname "$0")" && pwd)
sh "$ci/validate.sh"
export GIT_ASKPASS="$ci/askpass.sh" GIT_TERMINAL_PROMPT=0
cd gitops
test "$(git remote get-url origin)" = "$GITOPS_URL"
test "$(git remote get-url --push origin)" = "$GITOPS_URL"
test "$(git branch --show-current)" = main
test -z "$(git status --porcelain)"

# Only the final project's chart is managed by this pipeline.
chart=final-project/charts/django-app
for dir in final-project final-project/charts "$chart"; do
    test ! -L "$dir"
done
test ! -d "$chart" || test -z "$(find "$chart" -type l -print)"
mkdir -p "$chart"
cp -R "$ci/../charts/django-app/." "$chart/"
file="$chart/values.yaml"
for key in repository tag; do
    test "$(grep -c "^  $key:" "$file")" -eq 1
done
sed -i "s|^  repository:.*|  repository: \"$ECR_REPO\"|;s|^  tag:.*|  tag: \"$IMAGE_TAG\"|" "$file"
git add -- "$chart"
if git diff --cached --quiet -- "$chart"; then
    echo "GitOps chart already up to date"
    exit 0
fi
git -c user.name=Jenkins -c user.email=jenkins@example.invalid commit -m "Deploy Django $IMAGE_TAG" -- "$chart"
git push origin HEAD:main
