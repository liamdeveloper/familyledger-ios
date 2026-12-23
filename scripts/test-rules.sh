#!/usr/bin/env bash
# Starts the Firestore emulator, runs every test in firebase/tests against firebase/firestore.rules,
# then stops the emulator. Exits with an error if a test fails.
#
# The "demo-" project ID makes the Firebase tools stay offline: nothing here can reach a real project.
set -euo pipefail

cd "$(dirname "$0")/../firebase"

PROJECT_ID="demo-family-ledger"
MIN_NODE=24 # @firebase/rules-unit-testing
MIN_JAVA=25 # firebase-tools

fail() {
  echo "error: $1" >&2
  exit 1
}

node_major() { node --version 2>/dev/null | sed -E 's/^v([0-9]+).*/\1/'; }
java_major() { "$1/java" -version 2>&1 | sed -nE 's/.*version "([0-9]+).*/\1/p' | head -1; }

# A shell can still have an old Node selected: try the nvm default before giving up.
if (( $(node_major || true) + 0 < MIN_NODE )) && [[ -s "${NVM_DIR:-$HOME/.nvm}/nvm.sh" ]]; then
  default_node=$(bash -c '. "$1" --no-use && nvm which default' _ "${NVM_DIR:-$HOME/.nvm}/nvm.sh" 2>/dev/null | tail -1) || true
  if [[ -x "$default_node" ]]; then PATH="$(dirname "$default_node"):$PATH"; fi
fi
(( $(node_major || true) + 0 >= MIN_NODE )) || fail "Node $MIN_NODE or newer is needed (nvm install --lts)"
command -v firebase >/dev/null || fail "the Firebase CLI is missing (npm install --global firebase-tools)"

# The emulator needs a recent Java, which is often installed but not the default one.
java_bin=""
for candidate in \
  ${JAVA_HOME:+"$JAVA_HOME/bin"} \
  "$(dirname "$(command -v java || echo /none/java)")" \
  /opt/homebrew/opt/openjdk@25/bin /opt/homebrew/opt/openjdk/bin \
  /usr/local/opt/openjdk@25/bin /usr/local/opt/openjdk/bin; do
  if [[ -x "$candidate/java" ]] && (( $(java_major "$candidate") + 0 >= MIN_JAVA )); then
    java_bin="$candidate"
    break
  fi
done
[[ -n "$java_bin" ]] || fail "Java $MIN_JAVA or newer is needed (brew install openjdk@25)"
export JAVA_HOME="${java_bin%/bin}"
export PATH="$java_bin:$PATH"

# Install only when the lockfile is newer than what is installed.
if [[ ! -e tests/node_modules/.package-lock.json || tests/package-lock.json -nt tests/node_modules/.package-lock.json ]]; then
  npm ci --prefix tests --no-fund --no-audit
fi

firebase emulators:exec --only firestore --project "$PROJECT_ID" "npm test --prefix tests"
