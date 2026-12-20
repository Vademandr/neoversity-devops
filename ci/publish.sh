#!/bin/sh
set -eu
export GIT_ASKPASS="$PWD/ci/askpass.sh" GIT_TERMINAL_PROMPT=0
cd gitops
file=charts/django-app/values.yaml
echo "$ECR_REPO" | grep -Eq '^[0-9]{12}\.dkr\.ecr\.us-west-2\.amazonaws\.com/lesson-8-9-ecr$'
echo "$IMAGE_TAG" | grep -Eq '^[a-f0-9]{12}-[0-9]+$'
for key in repository tag; do
    test "$(grep -c "^  $key:" "$file")" -eq 1
done
sed -i "s|^  repository:.*|  repository: \"$ECR_REPO\"|;s|^  tag:.*|  tag: \"$IMAGE_TAG\"|" "$file"
git add -- "$file"
git -c user.name=Jenkins -c user.email=jenkins@example.invalid commit -m "Deploy Django $IMAGE_TAG"
git push origin HEAD:main
