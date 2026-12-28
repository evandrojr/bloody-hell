# bloody-hell

Batch-select the agent, provider and model of many Orca bots and projects at once.
Written in [Blood](https://github.com/anomalyco/blood) 0.0.25.

- `bloody-hell`: CLI for agents and scripts (`--json`, stable exit codes, `--dry-run`).
- `bloody-hell-gui`: native window built with Blood's `ui` package (wgpu renderer). Tick bots and
  projects, pick agent, provider and model, then Preview or Apply.

## How Orca stores this

- **Bots**: `orca bot set --bot NAME [--agent A] [--model ID] [--effort E]` is the only writer.
  Orca keeps the result in its profile database; the CLI cannot read a bot's saved model back, so
  bloody-hell remembers what it set in its own state file and shows that.
- **Projects**: Orca has no per-project model setting. A project's choice is stored in bloody-hell's
  state file and used by `launch`, which runs `orca agent launch --agent A --model M --worktree path:<checkout>`.
- **kiro models**: Orca cannot list them (`orca agent models --agent kiro` is unsupported), so they come from
  `kiro-cli chat --list-models --format json` (`KIRO_CLI_COMMAND` overrides the program). They appear as
  provider `kiro`, ids `kiro/<model_id>`; the `kiro/` prefix is dropped when calling orca.
- **kiro auto**: `kiro/auto` is always listed (added by bloody-hell if kiro-cli cannot be asked) and
  `--provider kiro` without `--model` means `kiro/auto`. `orca bot set` receives the bare id `auto`;
  Orca lists kiro as a valid bot agent and validates the model on the bot's host. `orca agent launch`
  refuses `--model` for kiro, so `launch` omits it and kiro runs the model from its own config.
- **Orca command**: `BLOODY_HELL_ORCA`, else `ORCA_CLI_COMMAND` (may include arguments, split on spaces), else `orca`.
- **Providers**: a model id is `provider/model` (`alibaba/glm-5.1`). `orca agent models` lists ids for
  agents that support it (today `opencode`, `omp`). Bots on `opencode2` or `hermes` are validated against
  the `opencode` catalog and Orca's host does the final check.

## Install

Needs Blood 0.0.25 and Clang 16+ (GUI: Clang 19+, a Vulkan driver, wgpu-native v29 headers and
`libwgpu_native.so` on the default search paths, plus Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig dev libs).

```sh
sh tools/install-blood.sh   # optional: downloads the official installer, then runs it
make                        # bin/bloody-hell and bin/bloody-hell-gui
make install                # copies both to ~/.local/bin
```

`make cli` builds only the CLI, which has no GUI or GPU dependency.

## CLI

```sh
bloody-hell list bots|projects|agents|models|providers [--agent A] [--provider P] [--filter TEXT] [--json]
bloody-hell set bots     --bot Kirito,Eva --provider alibaba --model glm-5.1 --dry-run --json
bloody-hell set bots     --all --agent opencode2 --model alibaba/glm-5.1
bloody-hell set projects --project web,api --agent opencode --model alibaba/glm-5.1
bloody-hell launch --project web --prompt 'run the tests' --dry-run
```

Names match case-insensitively on name or id. `--model default` / `--effort default` reset a value.
`--no-validate` skips the catalog check. `--dry-run` prints the plan and the `orca` commands and changes nothing.
`--fixtures DIR` reads recorded `orca ... --json` output (`bots.json`, `projects.json`, `repos.json`, `agents.json`,
`models.json`) and is always read-only. `BLOODY_HELL_ORCA` overrides the `orca` program;
`--state`/`BLOODY_HELL_STATE` overrides `~/.config/bloody-hell/state.json`.

With `--json` every result has `"ok"`; failures print `{"ok":false,"error":{"code","message","exit"}}`.

| exit | meaning |
|---|---|
| 0 | ok |
| 1 | orca or I/O failure (all actions failed) |
| 2 | usage error |
| 3 | bot, project or model not found; the whole batch is refused before anything runs |
| 4 | some actions applied, some failed |

## GUI

```sh
bloody-hell-gui [--fixtures DIR] [--state FILE]
```

The filter box narrows the provider and model lists while you type (case-insensitive substring). Keyboard: Up/Down move the `>` cursor in the focused list, Left/Right or Tab/Shift+Tab change panel
(`[*]` marks it), Enter toggles a bot or project, picks an agent, provider or model, or presses the
action under the cursor. Tab reaches the filter box, which keeps taking text. Apply stays disabled (grey, with a "Apply disabled: ..." line saying what is missing) until an agent, provider, model or effort is chosen and at least one bot or project is ticked; Enter on it does nothing then. The GUI starts in REAL mode (Apply runs orca); the "Dry-run" switch turns it off, and a coloured badge at the top always says `MODE: REAL` or `MODE: DRY-RUN` (with `--fixtures` it is always dry-run).
Choosing the kiro provider or agent preselects `kiro/auto`.
The top bar and the action row have Minimize and Close. Close quits (`cmds.quit()`). `ui` has no minimize call, so Minimize
works by session: X11 uses `xdotool`; GNOME on Wayland binds `<Super>h` for about half a second, presses it through
`ydotool` (needs `ydotoold` and uinput access), then restores your original `minimize` binding; other sessions show a notice.
Bots and projects each have their own filter box (substring, case-insensitive) next to the provider/model filter; all three are in the
Tab/arrow order. "Copy output" (or Ctrl+C when no text box has a selection) copies the whole output box, "Copy error" only
when it holds an error, "Copy log path" copies the log file path, which is also shown at the bottom.

## What "applied" means

Each `orca bot set` runs to completion, one after the other. An action is `applied` only when orca exits 0 and the JSON it
prints shows the agent and model that were asked for. A nonzero exit is `failed` (with orca's stderr as the reason), a success
answer with another agent/model is `diverged` (counted as failed), and exit 0 without readable JSON is `unverified`. Every action is
logged with its command, exit code, duration, what orca confirmed and the first 300 bytes of its output, followed by a summary
(`N applied, M failed`). After a real run the GUI reloads `orca bot list` and flags any bot that shows a different agent.

## Mixed agents in one batch

Every bot or project is checked against the model catalog of its own agent (`opencode2` and `hermes` use the `opencode`
catalog, `kiro` its own) before anything runs. If some cannot take the model, the whole batch is refused with exit 3 and a message
naming each one (`model `kiro/auto` fits 1 of 3 targets; cannot be applied to: bot `Alfa` (agent opencode2), ... Nothing was
changed`). `--skip-incompatible` (GUI: the "Skip incompatible" switch) applies the compatible ones and reports the rest as
`skipped` with the reason (`"skipped": N` in `--json`; `--dry-run` shows the same). `--agent X` overrides every target's agent.
In the GUI the model is re-checked whenever the selection, agent or provider changes: a line under the actions says how many
selected targets can take it, and a model that none can take is dropped with a notice.

## Groups

Named groups of bots and of projects, stored in `$BLOODY_HELL_GROUPS`, else `$XDG_CONFIG_HOME/bloody-hell/groups.json`, else
`~/.config/bloody-hell/groups.json` (written atomically; `--groups FILE` overrides). Names are unique per kind (case-insensitive),
non-empty, at most 64 bytes. Bot members are stored by name (id also matches), project members by id (id, checkout path or name
are accepted when adding). A member that no longer exists is ignored with a warning when a group is used and stays in the file.
A corrupt file is never overwritten: commands fail with `groups_corrupt` (exit 1) until you fix it.

```sh
bloody-hell group list [--kind bots|projects] [--json]
bloody-hell group create Team --kind bots --member Kirito,Eva [--dry-run]
bloody-hell group show Team --kind bots           # also lists members that no longer exist
bloody-hell group add|remove Team --kind bots --member Gama
bloody-hell group rename Team Crew --kind bots
bloody-hell group delete Crew --kind bots
bloody-hell set bots --group Team --group Other --bot Eva --provider kiro      # groups + explicit names
bloody-hell set projects --group Web --agent opencode --model alibaba/glm-5.1
bloody-hell launch --group Web --prompt 'run tests'                            # the group must have one project
```

Unknown group: exit 3 (`no_such_group`); duplicate or empty name: exit 2. In the GUI the group panel sits under the lists:
the name box (creates/renames, and filters the group lists while you type), the bot and project group lists (Enter or click
adds the members to the selection, or removes them when all were ticked), and the buttons Create from selection, Rename, Delete,
Add/Remove selection, and Switch kind (which kind the buttons act on; moving the cursor inside a group list also picks that
list's kind). All of it is reachable with arrows, Tab and Enter.

## Log

Both programs append to `$BLOODY_HELL_LOG`, else `$XDG_STATE_HOME/bloody-hell/gui.log`, else `~/.local/state/bloody-hell/gui.log`
(`bloody-hell log-path` prints it). Lines are `timestamp LEVEL message`: GUI actions, the plan lines with the `orca` commands and
their errors, clipboard and minimize problems, CLI `set`/`launch` results and failures. Tokens, `--pairing-code`/`--token` values,
`orca://pair` codes and `key=`/`secret=`/`password=` pairs are redacted. At 256 KiB the file is copied to `gui.log.1` and restarted.
When the log holds an error, a "Copy error" button copies the full log text with wl-copy, xclip or xsel (first found on PATH); without any, a short notice says so. With it on, Apply only prints the plan.

## Tests

```sh
blood test          # unit tests (core and gui)
make e2e            # tests/cli.sh: CLI against fixtures and tests/fake-orca; never touches real Orca
blood check && blood lint
```

## Limits

- A bot's current model is unknown until it is set through this tool (Orca CLI limitation).
- Orca refuses `--model` at launch for `opencode2`, `hermes` and `kiro`; bot defaults may still be accepted by `orca bot set`.
- The GUI has no text input yet (effort is not editable there) and was only smoke-tested: it opens and runs, logic is unit-tested.
