# AGENTS.md - infijar (container image repo)

This repo builds the infijar offensive-security container image. The mindset
here is **image assembly and policy**: what goes into the image, how it is
parameterized at build time, and how the built image supports installing more
tools at runtime. The actual tool installation logic lives in the companion
collection repo `../infijar-ansible` (namespace `infijar.offsec`) - this repo
consumes it.

## Files and their roles

- `Containerfile` - the image build. Installs ansible-core, fetches the
  collection pinned in `requirements.yml`, runs `playbook.yml`, embeds the
  `infijar-install` CLI, writes `/etc/infijar/install.conf` with the pinned
  collection commit, and purges build leftovers. Keep `ansible-core`,
  `python3-apt` and `git` as manual packages that survive the purge; the CLI
  depends on them.
- `Containerfile.dev` - persistent development container; bind-mounts the
  local collection over the installed one for playbook iteration.
- `playbook.yml` - build-time entry: common role always, wordlists/cracking
  always, netsec/appsec/forensics gated by `build_netsec`/`build_appsec`/
  `build_forensics`, desktop gated by `desktop`, then the history rebuild
  (common role `tasks_from: history`).
- `requirements.yml` - the collection source pin (`type: git`, `version:`
  commit). THE PIN MUST BE BUMPED whenever the collection is pushed; the
  Containerfile resolves it once and records the same commit into
  `/etc/infijar/install.conf` so runtime installs match the tested image.
- `bin/infijar-install` - POSIX sh CLI embedded at `/usr/local/bin/` in the
  image. At runtime it clones the pinned collection commit to `/tmp`, runs
  the collection's `playbooks/install_tools.yml` with the requested tools,
  then removes the clone. Flags: `--repo`, `--ref`, `--latest`, `--list`,
  `--keep-sources`; env `INFIJAR_REPO`, `INFIJAR_REF`; config
  `/etc/infijar/install.conf`.
- `.github/workflows/build.yml` - manual-dispatch build; tags the image `:full`
  and passes `DESKTOP=true` by default.
- `README.md` - build/run/CLI documentation; keep examples in sync with the
  workflow tag (`:full`) and the CLI flags.

## Build arguments

`NETSEC`, `APPSEC`, `FORENSICS`, `BURP_COMMUNITY`, `BURP_PRO`, `DESKTOP` - all
default sensibly for a full image (`DESKTOP=true` keeps the desktop; set
`DESKTOP=false` for the lean variant). Wire any new role through the same
path: `ARG` in the Containerfile, `-e` extra var in the playbook invocation,
`when:` gate in the collection playbook.

## Conventions

- The image keeps `ansible-core`/`python3-apt`/`git` but NEVER the collection
  itself; the collection is fetched on demand at runtime by the CLI.
- Committed files use spaces (2 for YAML), no tabs; no em dashes in any
  content.
- The workflow pushes `:full` (all tools + desktop). Separate lighter image
  workflows are a future track.
- Verification: `sh -n`/`bash -n` on `bin/infijar-install` after edits; a
  real `podman build` is the authoritative test and runs operator-side.

## Verification quickstart (operator side)

1. Bump `requirements.yml` `version:` to the pushed collection commit.
2. `podman build -t infijar .` (add `--build-arg DESKTOP=false` for lean).
3. In the running container: `infijar-install nmap` twice - the second run
   must report nothing changed; `infijar-install --list` shows the supported
   tools; an unknown tool name fails cleanly.

## Cross-repo discipline

- Interface vars shared with the collection (`target_user`,
   `target_user_home`, `desktop`, `burp_community`, `burp_pro`,
   `build_netsec`, `build_appsec`, `build_forensics`) are intentionally
   unprefixed - they are the contract between these repos. Do not rename
   them without updating both repos in the same change.
- When the collection gains a tool: no change needed here unless a new role
  is added (then add the `ARG` + gate + workflow flag).
- When pushing this repo, ensure `requirements.yml` points at a collection
  commit that is already pushed.
