#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
cd "$fixture"
git init -q -b main
git config user.name 'Fork workflow test'
git config user.email 'fork-test@example.invalid'
git config commit.gpgsign false
git config core.autocrlf false
mkdir -p docker spec doc .husky/_
printf 'doc/fork-divergences.txt\nignored.txt\n.husky/_/\n' > .gitignore
cp "$root"/.husky/pre-* .husky/
printf '%s: example\n' FORK > docker/Dockerfile
git add .
git update-index --chmod=+x .husky/pre-commit .husky/pre-push
chmod +x .husky/pre-commit .husky/pre-push
git commit -qm base
base="$(git rev-parse HEAD)"
git commit --allow-empty -qm upstream
target="$(git rev-parse HEAD)"
for path in .env.example spec/example.rb ignored.txt README.md doc/example.txt; do
  sed 's/$/\r/' docker/Dockerfile > "$path"
done
bash "$root/bin/fork-inventory"
for path in .env.example docker/Dockerfile spec/example.rb; do
  printf '%s:1:%s\n' "$path" "$(cat docker/Dockerfile)"
done | diff -u - <(tail -n +5 doc/fork-divergences.txt)
rm .env.example spec/example.rb README.md doc/example.txt

# Simulate transport locally. The fixture has no configured remotes.
git update-ref refs/remotes/origin/main "$target"
git update-ref refs/remotes/origin/develop "$base"
git update-ref refs/remotes/upstream/develop "$target"
git config core.hooksPath .husky
git() {
  case "$*" in
    'remote get-url origin'|'remote get-url --push origin') echo https://github.com/cesar-carlos/chatwoot.git ;;
    'remote get-url upstream') echo https://github.com/chatwoot/chatwoot.git ;;
    'fetch origin main develop'|'fetch upstream develop') return 0 ;;
    "push origin $target:refs/heads/develop")
      echo "$target $target refs/heads/develop $base" |
        sh "$root/bin/validate_push" origin https://github.com/cesar-carlos/chatwoot.git ;;
    'ls-remote --exit-code origin refs/heads/develop') printf '%s\trefs/heads/develop\n' "$published" ;;
    push|push\ *|fetch|fetch\ *|ls-remote|ls-remote\ *) return 1 ;;
    *) command git "$@" ;;
  esac
}

expect_failure() {
  local output
  if output="$(source "$root/bin/fork-sync-upstream" 2>&1)"; then
    echo "Expected failure: $1" >&2
    exit 1
  fi
  grep -Fq "$1" <<< "$output"
}

published="$base"
expect_failure 'install the fork hooks'
echo '# local fixture' > .husky/_/husky.sh
expect_failure 'published develop does not match'
test -z "$(git branch --list develop)"
published="$target"
(source "$root/bin/fork-sync-upstream")
test "$(git rev-parse develop)" = "$target"
test "$(git rev-parse main)" = "$target"
