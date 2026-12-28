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
export BLOODY_HELL_GROUPS="$tmp/groups.json"
fx="--fixtures $root/core/fixtures --state $tmp/state.json"

out=$("$bh" $fx --json list bots); check "list bots" 0 $?; has "list bots json" '"count":4' "$out"
out=$("$bh" $fx --json list providers); has "providers" '"name":"alibaba","models":2' "$out"
out=$("$bh" $fx --json list models --provider deepseek); has "models filter" '"count":1' "$out"
out=$("$bh" $fx --json list models --agent kiro); has "kiro models" '"id":"kiro/claude-opus-5"' "$out"
out=$("$bh" $fx --json list models --filter OPUS); has "filter" '"count":1' "$out"
out=$("$bh" $fx --json list providers); has "kiro provider" '"name":"kiro","models":3' "$out"
out=$(ORCA_CLI_COMMAND="$root/tests/fake-orca" "$bh" --state $tmp/s.json --json list bots); has "ORCA_CLI_COMMAND" '"count":4' "$out"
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

# mixed agents: validate each bot against its own agent's catalog before applying anything
out=$("$bh" $fx --json set bots --all --model deepseek/deepseek-chat --dry-run); check "mixed agents refused" 3 $?
has "mixed refusal names the bot and agent" '`Delta` (agent kiro)' "$out"
has "mixed refusal says nothing changed" 'Nothing was changed' "$out"
out=$("$bh" $fx --json set bots --all --model deepseek/deepseek-chat --skip-incompatible --dry-run); check "mixed skip" 0 $?
has "skipped counted" '"skipped":1' "$out"
has "skipped action" '"name":"Delta","agent":"kiro","model":"deepseek/deepseek-chat","effort":"","command":[],"local":false,"status":"skipped"' "$out"
out=$("$bh" $fx --json set bots --bot Alfa --model kiro/auto --skip-incompatible --dry-run); check "nothing fits even with skip" 3 $?
has "single bot message" 'bot `Alfa` (agent opencode2)' "$out"
out=$("$bh" $fx set bots --all --model kiro/auto --skip-incompatible --dry-run); has "text report" "1 would run, 3 skipped" "$out"
out=$("$bh" $fx --json set bots --all --agent kiro --model kiro/auto --dry-run); check "agent override fits all" 0 $?

# real apply path, with a fake orca on the other end
export KIRO_CLI_COMMAND="$root/tests/fake-kiro"
export BLOODY_HELL_ORCA="$root/tests/fake-orca" FAKE_ORCA_LOG="$tmp/orca.log" FAKE_ORCA_STATE="$tmp/fake-orca-state.json"
st="--state $tmp/apply.json"
out=$("$bh" $st --json set bots --bot Alfa,Gama --model deepseek/deepseek-chat); check "apply" 0 $?
has "apply logged" "bot set --bot Alfa --model deepseek/deepseek-chat" "$(cat "$tmp/orca.log")"
out=$("$bh" $st --json list bots); has "state overlay" '"model":"deepseek/deepseek-chat"' "$out"
: > "$tmp/orca.log"
out=$("$bh" $st --json set bots --all --model alibaba/glm-5.1); check "mixed apply refused" 3 $?
[ ! -s "$tmp/orca.log" ] && echo "ok   refused batch ran nothing" || { echo "FAIL refused batch ran orca"; fail=1; }
out=$("$bh" $st --json set bots --all --model alibaba/glm-5.1 --skip-incompatible); check "mixed apply with skip" 0 $?
has "skip applied Alfa" "bot set --bot Alfa --model alibaba/glm-5.1" "$(cat "$tmp/orca.log")"
case "$(cat "$tmp/orca.log")" in *"--bot Delta"*) echo "FAIL skipped Delta was applied"; fail=1 ;; *) echo "ok   skipped bot was not applied" ;; esac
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

: > "$tmp/orca.log"
out=$("$bh" --state $tmp/r0.json --json set bots --bot Alfa); check "nothing to set" 2 $?
out=$("$bh" --state $tmp/r0.json --json set bots --model deepseek/deepseek-chat); check "no targets" 2 $?
[ ! -s "$tmp/orca.log" ] && echo "ok   nothing-to-apply runs no orca command" || { echo "FAIL orca ran with nothing to apply"; fail=1; }

# real runs: each command is awaited; status comes from the exit code and orca's JSON answer
export FAKE_ORCA_STATE="$tmp/fake-orca-state2.json"
out=$("$bh" --state $tmp/r.json --json set bots --bot Alfa --model deepseek/deepseek-chat); check "real apply" 0 $?
has "real apply exit recorded" '"status":"applied","message":"validated against the `opencode` catalog","exit":"0"' "$out"
has "real apply verified" 'model `deepseek/deepseek-chat` confirmed' "$out"
has "real apply counts" '"applied":1' "$out"
has "log has exit and ms" "INFO cli set bots bot Alfa applied exit=0 ms=" "$(cat "$tmp/gui.log")"
has "log has out" 'out="{' "$(cat "$tmp/gui.log")"
out=$("$bh" --state $tmp/r.json set bots --bot Alfa,Gama --model deepseek/deepseek-chat); has "text summary" "=> 2 applied, 0 failed" "$out"
out=$(FAKE_ORCA_FAIL=1 "$bh" --state $tmp/r.json --json set bots --bot Alfa --model deepseek/deepseek-chat); check "real failure" 1 $?
has "failure reason" '"status":"failed","message":"boom","exit":"1"' "$out"
case "$out" in *'"status":"applied"'*) echo "FAIL failed run shown as applied"; fail=1 ;; *) echo "ok   failed run never shown as applied" ;; esac
out=$(FAKE_ORCA_NOOP=1 "$bh" --state $tmp/r.json --json set bots --bot Beta --model alibaba/glm-5.1); check "lying orca" 1 $?
has "diverged status" '"status":"diverged"' "$out"
has "diverged reason" 'model is `default`, expected `alibaba/glm-5.1`' "$out"
out=$("$bh" --state $tmp/r.json --json set bots --bot Gama --model nope/zzz --no-validate); check "no-validate passes the model to orca" 0 $?
out=$("$bh" --state $tmp/r.json --json set bots --bot Gama --agent kiro --model kiro/auto); check "agent switch" 0 $?
out=$("$bh" --state $tmp/r.json --json list bots); has "bot list reflects set" '"name":"Gama","agent":"kiro"' "$out"

# groups (own file; fixtures catalog; nothing touches Orca)
out=$("$bh" $fx --json group list); check "group list empty" 0 $?; has "group list empty json" '"groups":[]' "$out"
out=$("$bh" $fx --json group create Team --kind bots --member alfa,bot-bbbb --dry-run); check "group create dry-run" 0 $?
has "group create dry-run shows members" '"members":["Alfa","Beta"]' "$out"
[ ! -e "$tmp/groups.json" ] && echo "ok   group dry-run writes nothing" || { echo "FAIL group dry-run wrote"; fail=1; }
out=$("$bh" $fx --json group create Team --kind bots --member alfa,bot-bbbb); check "group create" 0 $?
[ -e "$tmp/groups.json" ] && echo "ok   groups file written" || { echo "FAIL no groups file"; fail=1; }
out=$("$bh" $fx --json group create team --kind bots); check "group duplicate" 2 $?
out=$("$bh" $fx --json group create "  " --kind bots); check "group empty name" 2 $?
out=$("$bh" $fx --json group create Web --kind projects --member /work/web,api); check "project group" 0 $?
has "project group stores ids" '"members":["github:acme/web","git:acme/api"]' "$out"
out=$("$bh" $fx --json group create Bad --kind bots --member ghost); check "group unknown member" 3 $?
out=$("$bh" $fx --json group add Team --kind bots --member Gama); check "group add" 0 $?
out=$("$bh" $fx --json group show Team --kind bots); has "group show" '"resolved":["Alfa","Beta","Gama"]' "$out"
out=$("$bh" $fx --json group remove Team --kind bots --member beta); check "group remove" 0 $?
out=$("$bh" $fx --json group rename Team Crew --kind bots); check "group rename" 0 $?
out=$("$bh" $fx --json group show Team --kind bots); check "old name gone" 3 $?
out=$("$bh" $fx --json group list --kind projects); has "group list kind" '"name":"Web"' "$out"
# a member that disappeared is ignored with a warning, not deleted
printf '%s' '{"groups":[{"name":"Old","kind":"bots","members":["Alfa","Vanished"]}]}' > "$tmp/groups.json"
out=$("$bh" $fx --json set bots --group Old --model alibaba/glm-5.1 --dry-run); check "set --group" 0 $?
has "set --group plan" '"name":"Alfa"' "$out"
has "set --group warning" 'member `Vanished` not found' "$out"
has "member kept in file" 'Vanished' "$(cat "$tmp/groups.json")"
out=$("$bh" $fx --json set bots --group Old --bot Gama --model alibaba/glm-5.1 --dry-run); has "group + explicit" '"name":"Gama"' "$out"
out=$("$bh" $fx --json set bots --group Nope --model alibaba/glm-5.1 --dry-run); check "unknown group" 3 $?
printf '%s' '{"groups":[{"name":"P","kind":"projects","members":["/work/web"]}]}' > "$tmp/groups.json"
out=$("$bh" $fx --json set projects --group P --agent kiro --dry-run); check "project --group" 0 $?; has "project group plan" '"name":"web"' "$out"
printf '%s' '{"groups":[{"name":"One","kind":"projects","members":["/work/web"]}]}' > "$tmp/groups.json"
out=$("$bh" $st --json set projects --group One --agent opencode --model alibaba/glm-5.1); check "project group apply local" 0 $?
out=$("$bh" $st --json launch --group One --dry-run); check "launch --group" 0 $?; has "launch group worktree" 'path:/work/web' "$out"
printf '%s' '{broken' > "$tmp/groups.json"
out=$("$bh" $fx --json group list); check "corrupt groups file" 1 $?; has "corrupt not overwritten" '{broken' "$(cat "$tmp/groups.json")"
has "group log" "INFO cli group create bots Team" "$(cat "$tmp/gui.log")"

# the one-line command the GUI shows and copies: quoting of group names with spaces and accents
printf '%s' '{"groups":[{"name":"Equipe ação","kind":"bots","members":["Alfa","Gama"]}]}' > "$tmp/groups.json"
export FAKE_ORCA_STATE="$tmp/fake-orca-state3.json"
line="$bh --groups $tmp/groups.json --state $tmp/one.json set bots --group 'Equipe ação' --bot Beta --model deepseek/deepseek-chat --skip-incompatible --json"
: > "$tmp/orca.log"
out=$(sh -c "$line"); check "copied command runs" 0 $?
has "copied command applies group and extra bot" '"applied":3' "$out"
[ "$(wc -l < "$tmp/orca.log")" -eq 3 ] && echo "ok   one CLI call, three orca bot set" || { echo "FAIL expected 3 orca calls"; fail=1; }

[ $fail = 0 ] && echo "all passed"
exit $fail
