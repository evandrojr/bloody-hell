#!/bin/sh
# End-to-end checks for the CLI against fixtures and a fake orca. Usage: tests/cli.sh [PATH/TO/bloody-hell]
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
bh=${1:-$root/bin/bloody-hell}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name expected-exit actual-exit
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (exit $3, want $2)"; fail=1; fi
}
has() { # name needle haystack
  case "$3" in *"$2"*) echo "ok   $1" ;; *) echo "FAIL $1: missing '$2' in: $3"; fail=1 ;; esac
}
export KIRO_CLI_COMMAND="$root/tests/fake-kiro"
export BLOODY_HELL_LOG="$tmp/gui.log"
fx="--fixtures $root/core/fixtures --state $tmp/state.json"

out=$("$bh" $fx --json list bots); check "list bots" 0 $?; has "list bots json" '"count":3' "$out"
out=$("$bh" $fx --json list providers); has "providers" '"name":"alibaba","models":2' "$out"
out=$("$bh" $fx --json list models --provider deepseek); has "models filter" '"count":1' "$out"
out=$("$bh" $fx --json list models --agent kiro); has "kiro models" '"id":"kiro/claude-opus-5"' "$out"
out=$("$bh" $fx --json list models --filter OPUS); has "filter" '"count":1' "$out"
out=$("$bh" $fx --json list providers); has "kiro provider" '"name":"kiro","models":3' "$out"
out=$(ORCA_CLI_COMMAND="$root/tests/fake-orca" "$bh" --state $tmp/s.json --json list bots); has "ORCA_CLI_COMMAND" '"count":3' "$out"
out=$(BLOODY_HELL_ORCA=/nonexistent/orca "$bh" --state $tmp/s.json --json list bots); check "missing orca" 1 $?
has "real error shown" 'could not run' "$out"
out=$(BLOODY_HELL_ORCA=/bin/echo "$bh" --state $tmp/s.json --json list bots); check "garbage output" 1 $?
has "garbage shown" 'unexpected output' "$out"
out=$("$bh" $fx --json set bots --bot Alfa,Beta --provider alibaba --model glm-5.1 --dry-run); check "dry-run" 0 $?
has "dry-run plan" '"status":"planned"' "$out"
[ ! -e "$tmp/state.json" ] && echo "ok   dry-run writes nothing" || { echo "FAIL dry-run wrote state"; fail=1; }
out=$("$bh" $fx --json set bots --bot Alfa --model nope/x --dry-run); check "unknown model" 3 $?
has "unknown model json" '"code":"unknown_model"' "$out"
out=$("$bh" $fx --json set bots --bot Ghost --model alibaba/glm-5.1 --dry-run); check "unknown bot" 3 $?
out=$("$bh" $fx --json set bots --model alibaba/glm-5.1 --dry-run); check "no selection" 2 $?
out=$("$bh" $fx --json set bots --all --model alibaba/glm-5.1); check "fixtures need dry-run" 2 $?
out=$("$bh" --bogus 2>&1); check "bad option" 2 $?

# real apply path, with a fake orca on the other end
export KIRO_CLI_COMMAND="$root/tests/fake-kiro"
export BLOODY_HELL_ORCA="$root/tests/fake-orca" FAKE_ORCA_LOG="$tmp/orca.log"
st="--state $tmp/apply.json"
out=$("$bh" $st --json set bots --bot Alfa,Gama --model deepseek/deepseek-chat); check "apply" 0 $?
has "apply logged" "bot set --bot Alfa --model deepseek/deepseek-chat" "$(cat "$tmp/orca.log")"
out=$("$bh" $st --json list bots); has "state overlay" '"model":"deepseek/deepseek-chat"' "$out"
out=$("$bh" $st --json set bots --bot Beta --agent kiro --model kiro/claude-opus-5); check "kiro set" 0 $?
has "kiro native id" "bot set --bot Beta --agent kiro --model claude-opus-5" "$(cat "$tmp/orca.log")"
out=$("$bh" $st --json set bots --bot Gama --agent kiro --provider kiro); check "kiro auto default" 0 $?
has "kiro auto sent" "bot set --bot Gama --agent kiro --model auto" "$(cat "$tmp/orca.log")"
out=$("$bh" $fx --json list models --agent kiro --filter auto); has "kiro auto listed" '"id":"kiro/auto"' "$out"
out=$("$bh" $st --json set projects --project web --agent opencode --model alibaba/glm-5.1); check "project set" 0 $?
out=$("$bh" $st --json launch --project web --prompt hi --dry-run); check "launch dry-run" 0 $?
has "launch worktree" 'path:/work/web' "$out"
out=$("$bh" $st --json launch --project web --prompt hi); check "launch" 0 $?
has "launch logged" "agent launch --agent opencode --model alibaba/glm-5.1" "$(cat "$tmp/orca.log")"
FAKE_ORCA_FAIL=1 "$bh" $st --json set bots --bot Alfa --effort high >/dev/null; check "orca failure" 1 $?
out=$(FAKE_ORCA_FAIL=1 "$bh" $st --json set bots --all --model default); check "all failed" 1 $?

out=$("$bh" log-path); check "log-path" 0 $?; has "log-path value" "$tmp/gui.log" "$out"
out=$("$bh" --json log-path); has "log-path json" '"path":"'"$tmp"'/gui.log"' "$out"
has "log has cli set" "INFO cli set bots bot Alfa applied" "$(cat "$tmp/gui.log")"
has "log has failure" "ERROR cli set bots bot Alfa failed" "$(cat "$tmp/gui.log")"
has "log timestamp" "T" "$(head -1 "$tmp/gui.log")"
out=$(XDG_STATE_HOME="$tmp/xdg" BLOODY_HELL_LOG= "$bh" log-path); has "xdg state" "$tmp/xdg/bloody-hell/gui.log" "$out"

[ $fail = 0 ] && echo "all passed"
exit $fail
