# AGENTS.md

Instructions for AI agents working in this repository. Read this fully before editing.

## Maintaining this file

This file is living documentation for the repository's conventions:

- When the owner states a standing requirement (for example, "every time we do X,
  also do Y") and AGENTS.md does not mention it or contradicts it, record it here
  instead of only applying it to the current task.
- The same applies to outdated content: when something in AGENTS.md no longer
  matches the repository or the owner's stated practice, fix AGENTS.md.

## What this repo is

A NixOS configuration flake for personal machines, using flake-parts, a strict
directory = option-path module convention, and a custom switch system for
enabling features across NixOS / home-manager / nix-on-droid scopes.

## Glossary (owner shorthand)

| Term | Meaning |
| --- | --- |
| `dscs` | Discourse |
| `c10y` | Continuwuity |
| `mk` | Misskey |
| `mtx` | Matrix |
| `dsv41f` | DeepSeek V4.1 Flash latest (`deepseek/deepseek-v4.1-flash` on Command Code) |

## Discourse stickers (`dscs`)

A **sticker** is not a Discourse plugin feature; it is a rendering rule for
custom emoji:

- Only a member of a configured custom emoji set
  (`liuxu.nixos.discourse.emoji.groups`, cooked as `img.emoji.emoji-custom`)
  can become a sticker. Unicode/system emoji never can.
- A custom emoji is a sticker only when it is the **sole content of its
  paragraph** (core then adds `only-emoji`). It renders at 100px in posts, in
  both composer modes (rich text editor and Markdown preview), and 64px in
  chat.
- Custom emoji mixed into a sentence stay inline at text size.
- In the emoji picker, sticker-capable custom emoji are shown enlarged (64px)
  so the image can be recognised before it is chosen; unicode emoji stay small.

The rules live in
`packages/discourse-liuxu/assets/stylesheets/common.scss`. Do not extend
sticker sizing to non-custom emoji or to paragraphs that contain anything
besides the emoji.

## Git workflow (HARD RULES)

1. **Never commit on `main`.** `main` is protected by policy.
2. **Always create a new branch** for any change: `git switch -c <type>/<short-name>`.
3. Integrate only **after explicit approval**, by **squashing** the branch into `main`.
4. **Regular merge commits and rebase are forbidden.** The only allowed integration is a squash:

   ```sh
   git switch main
   git merge --squash <branch>   # stages the combined diff, no merge commit
   git commit -m "<message>"
   git branch -D <branch>
   ```

5. **Delete integrated feature branches.** After a successful squash, do not leave the
   old branch behind. Do not delete unmerged branches unless the user asks.
6. **`^lgtm` is the integration trigger.** When the user replies `^lgtm` as the whole
   message, treat it as explicit approval to:
   - commit any remaining branch changes,
   - squash the current feature branch into `main`,
   - push `main`,
   - delete the integrated branch locally (and on `origin` if it was pushed).

   Outside `^lgtm`, do not push, delete branches, or rewrite history unless the user
   explicitly asks.
7. Keep commits focused; one logical change per commit on the branch.
8. **Every change updates all flake inputs.** Run `nix flake update` as part of
   the change so `flake.lock` moves together with it, then re-run the verification
   below.

## Accessibility (hard requirement)

The repository owner is also the owner of every host configured here, and is
low-vision and hard of hearing:

- Vision is below the measurable limit of a standard acuity chart, and color
  vision is >90% deficient. Hearing cannot filter background noise.
- The owner still cares about how the desktop looks (the Rosé Pine Dawn beige
  palette is intentional), but **accessibility always outranks aesthetics**.
  When the two conflict, choose the accessible option and say why. `opencode`,
  for example, deliberately keeps its default light theme (dark text on a light
  background) instead of the prettier dark/rose theme.
- Reading requires light backgrounds with dark text. Do not force a dark theme,
  a low-contrast "subtle" palette, or thin font weights.
- Never convey information by color alone (status dots, diffs, charts, form
  errors). Pair color with text, an icon, or position; assume rose, pink, and
  salmon tones are indistinguishable.
- Do not add sound-only notifications, autoplaying audio, or alerts that differ
  only by pitch. Every audio cue needs a visual equivalent.
- Text size must be adjustable through `liuxu.home.gui.a11y.textScale`. GTK,
  Qt, fcitx5, kitty, Noctalia, and XWayland already derive their sizes from it;
  new modules that render text must do the same instead of hard-coding point
  sizes. The per-host value lives in the device layer (currently 1.2 on
  `devices/thinkbook-14-g4p-iap`, equivalent to the GNOME
  `text-scaling-factor=1.2` that the previous Fedora setup in `/mnt/fedora`
  used). Firefox-family browsers follow the GTK text scale automatically and
  VSCode has its own `window.zoomLevel`; do not double-scale either.
- Prefer large hit targets and visible focus rings; avoid hover-only controls.

## Passwords for humans

Every password or passphrase that a human may have to type, remember, or recover
(keyring passwords, fallbacks used when TPM/mediator unlock fails, values quoted
in docs or commit messages) is **six lowercase words joined by `-`**, e.g.
`word-word-word-word-word-word`. Do not hand the owner base64, hex, or
mixed-case gibberish for those; machine-only material (hashes, keys, encrypted
blobs) is exempt.

Never commit the value. Hand it over once so it can go into the password
manager, and never print secrets from `secrets/` either.

## Repo map

| Path | Purpose |
| --- | --- |
| `flake.nix` | flake inputs, `nixConfig`, and the flake-parts entry (`liuxu.fp.nixos.hosts` lists hosts). |
| `parts/` | flake-parts modules (outputs wiring). `parts/default.nix` imports them all. |
| `scopes/` | **Data**: this repo's namespace and per-scope roots/deps. Schema/evaluation come from `nix-tree-modules`. |
| `lib/` | Extended `lib`, exposed as `lib.kdl`, `lib.liuxu`, `lib.hm`, `lib.nix-tree-modules`. |
| `lib/liuxu/` | Pure utilities: combinators + `<name>Desc` helpers. No settings. |
| `nix-tree-modules` (input) | External flake [`LiAlH4qwq/nix-tree-modules`](https://github.com/LiAlH4qwq/nix-tree-modules): the `here` DSL and scope registry schema. Exposed as `lib.nix-tree-modules`. |
| `system/` | OS-agnostic config shared by NixOS and nix-on-droid (WIP). |
| `nixos/` | Generic NixOS config, decoupled from devices. |
| `home/` | Generic home-manager config, decoupled from users. |
| `devices/` | Per-device config (`devices/<host>/`), including `devices/<host>/users/`. |
| `ids/` | Identity data (`liuxu.id.<name>`). |
| `packages/` | This repo's own packages; attached to the flake by `parts/packages`. |
| `nix-on-droid/` | nix-on-droid configuration. |
| `secrets/` | vaultix-encrypted secrets and per-host cache. Never print secret values. |

Flake outputs are assembled from `parts/`: `nixosConfigurations`, `nixosModules`,
`homeModules`, `nixOnDroidConfigurations`, `overlays`, `packages`, `checks`,
`lib`, `nixConfig`.

## Module layout: strict tree

Every module is a directory module at `a/b/.../z/default.nix`:

- Only a file named `default.nix` is a module. Any other `*.nix` in a module tree is an error.
- A directory may be **both** a module (`default.nix`) and a parent of child modules.
- Names starting with `_` are skipped by the walker.
- The option path equals the directory path under the scope root. Example:
  `home/modules/gui/niri/default.nix` → `liuxu.home.gui.niri.*`.

The walker is `lib.nix-tree-modules.mkTree { scopes; scopeName; dir; base ? [ ]; }` and is applied
by the parent module (see `nixos/default.nix`, `home/default.nix`, `home/modules/default.nix`,
`system/default.nix`).

## The `here` DSL

The `here` DSL (strict-tree walker + switch translation) lives in its own flake,
[`LiAlH4qwq/nix-tree-modules`](https://github.com/LiAlH4qwq/nix-tree-modules),
consumed here as the `nix-tree-modules` input and exposed as `lib.nix-tree-modules`.

Its [README](https://github.com/LiAlH4qwq/nix-tree-modules#readme) documents the
module shape (`here.switch` / `here.options` / `here.option` / `here.apply`), the
switch gating semantics (`generate`, `premise`, `internal.final`), the premise
boolean algebra, and the strict-tree rules. That repo also owns the regression
tests (`checks.<system>.switch`).

Local walker rules for this repo:

- Do not add local `imports = [ ./child ]` inside a walked tree — the walker collects children.
- Delete import-only umbrella `default.nix` files when converting a tree to a walker.
- If a module lives at a different path than its options, either move the file (preferred) or
  give the walker a matching `base`.

## Scope registry (`scopes/`)

The registry **schema and evaluator** live upstream in `nix-tree-modules`
(`scopeModule`, `mkScopes`); this repo keeps only the **data** in
`scopes/default.nix` (`namespace` plus each scope's `root`/`deps`/`switches`).
`parts/scopes/default.nix` calls `lib.nix-tree-modules.mkScopes` and injects the
result as the flake-parts module arg `scopes`. It is forwarded into NixOS
(`specialArgs`), home-manager (`extraSpecialArgs`), docs, and nix-on-droid.

- `namespace` — global option namespace (set here to `[ "liuxu" ]`).
- `scopes.<name>.root` — option path; `scopes.<name>.deps.<to>` — allowed premise edges
  with `cardinality` (`one`/`many`), `defaultQuant` (`any`/`all`), optional `prefix`,
  and `instances` (`args -> [ instanceConfig ]`, required for `many`).
- Scopes: `fp`, `nixos`, `nix-on-droid`, `home`, `id`, `system`, `device`.
- `lib.liuxu` must stay settings-free; do **not** put scope data back into `lib/`.

## Library

`lib.liuxu` (all available as `lib.liuxu.*` everywhere):

- `lib.nix-tree-modules` (the [`here` DSL](https://github.com/LiAlH4qwq/nix-tree-modules)):
  `mkTree`, `translateModule`, `evalPremise`, `mkSwitchRefType`, `mkPremiseType`,
  `mkSwitchOptionType`, `scopeModule`, `mkScopes`.
- Switches (legacy helpers still used outside `here`): `mkSwitchOnOption` (opt-in),
  `mkSwitchOffOption` (opt-out), `mkComputedOption` / `mkComputedSwitchOption`,
  `mkIfElse`, and the `mkOs*/mkHome*/mkFp*/mkId*` wrappers.
- Combinators: `I K C B o oo on on2 compose*`.
- `lib.kdl` (from `github:Lhcfl/nix-kdl`), `lib.hm` (home-manager lib).

## Commands

Local verification is **eval-only** — it evaluates every output but builds
nothing. CI (declared in `parts/gh-workflows`, rendered to
`.github/workflows/ci.yml`) is the authoritative check and does build:

```sh
nix flake check --no-build --all-systems   # local: eval only
nix fmt                                    # format (nixfmt, rfc style) — run before committing

nix flake check --repair --all-systems     # CI: the authoritative check (builds)
nix build .#doc                            # CI also builds the option docs
```

Do not treat an ad-hoc `nix eval` of a single option as a substitute for the
local `--no-build` check; it can pass while evaluation fails. Only build locally
when you need to exercise something that requires a derivation (tests, ISO,
toplevel). Other useful commands:

```sh
nix build .#checks.x86_64-linux.nix-tree-modules-switch   # library regression test
nix eval .#nixosConfigurations.<host>.config.<path>   # inspect an option
nix build .#nixosConfigurations.<host>.config.system.build.toplevel
nix build .#packages.x86_64-linux.live-cd      # live ISO
```

To inspect evaluated config across hosts, prefer `nix eval` on specific options; forcing
`config.system.build.toplevel.drvPath` triggers IFD (`references.nix`) and may fail in the
sandbox even when the config is valid.

## Deployment

Deploy with **`nh`**, never `nixos-rebuild`. `nixos-rebuild` is deliberately
removed from every host (`nixos/nt/python-less` sets
`system.tools.nixos-rebuild.enable = false`): the implementation shipped by
nixpkgs is Python-based and has been replaced by `nh`
(`nixos/nix/nixos/nh`, `programs.nh`). Do not suggest or script
`nixos-rebuild` anywhere.

```sh
# Local machine: build locally, copy the closure and activate on a remote host.
nh os switch --hostname LiAlH4-Server --target-host 'root@[fd00::10]' .

# The current host itself.
nh os switch --hostname LiAlH4-Laptop .

# Build on the target instead of locally.
nh os switch --hostname LiAlH4-Server --target-host 'root@[fd00::10]' --build-host 'root@[fd00::10]' .
```

An IPv6 literal in `--target-host` / `--build-host` must be bracketed
(`root@[fd00::10]`); a bare address is rejected as `Invalid hostname`.

The flake installable is the repository root (`.`) and is read through
`git+file`, so **changes must be committed** (or at least staged) before
deploying — untracked files are invisible to the evaluation. `--hostname`
selects `nixosConfigurations.<name>`; `--target-host` only adds the SSH
copy/activate step, so a dry run (`--dry`) still shows the full build plan.
If activation reports an unrelated unit as failed (e.g. a flapping service),
`switch-to-configuration` exits non-zero and the generation is not added to the
bootloader; re-run the switch, or pass `--continue-on-activation-failure` when
the failure is known to be unrelated.

## Style rules (enforced)

- Format with `nixfmt` (rfc style) via `nix fmt`.
- **Do not use `rec`.** Use `let` with the smallest necessary scope.
- **Do not copy nixpkgs module style by hoisting `let` to the module top.** Bind
  names at the smallest scope that consumes them, and inline them into the
  consuming attribute when that is the only use. A module-level `let` is only
  acceptable when the binding is genuinely shared by disjoint top-level
  sections. Even a one-line script should bind locally:
  `script = let x = y; in "${x}";`.
- **Do not add a module-level `cfg = config.liuxu...` binding by default.**
  Under nix-tree-modules the module already has a scoped handle (`here.config`)
  and options are already namespaced, so a module-wide `cfg` is usually
  unnecessary. Bind it only inside the small expression that repeats it (e.g.
  `here.apply = let cfg = ...; in { ... };`).
- Unused function argument → `_:`, not `{ ... }:`.
- **Module defaults, examples, and constants must be independent of the device
  layer.** Anything tied to a specific machine or device (host name, device port,
  disk, network interface, DRM connector, …) belongs in `devices/<host>/` or the
  `device` scope, never as a default, example, or constant in `nixos/`, `home/`,
  or `system/`. Prefer `null` (let the underlying tool fall back), a neutral
  constant, or a required option over a real device value.
- **Option descriptions use the scope's `mk*Desc` helper**, never a hand-written
  `Liuxu (...)` prefix: `lib.liuxu.mkOsDesc` (nixos), `lib.liuxu.mkHomeDesc`
  (home), `lib.liuxu.mkFpDesc` (fp), `lib.liuxu.mkIdDesc` (id),
  `lib.liuxu.mkDroidDesc` (nix-on-droid). Bind it once as
  `desc` at the smallest scope that covers the descriptions and wrap every
  `description`.
- **The flake enables Lix `coerce-integers`.** Do not wrap a value in `toString`
  just to interpolate it: write `"${port}"`, not `"${toString port}"`.
  `toString` is still fine when a function genuinely requires a string.
- **The device layer is a registry, not a config dump.** `devices/<host>/`
  should ultimately contain only `liuxu.*` entries. To introduce a setting, add
  a generic module under `nixos/`, `home/`, or `system/`, then configure it (or
  default-enable it) from the device layer. Do not fill the device layer with
  raw upstream options (`services.*`, `programs.*`, `nixpkgs.*`, ...).
- **Service configuration is declarative-first.** Configure services (including
  Discourse site settings and plugin policy) in Nix under the owning module or
  device, not only through an admin UI or imperative CLI. When a service lacks
  a declarative knob for a required behaviour, add a module option or plugin so
  it is reconciled at start-up instead of documenting a manual step. Database
  overrides for site settings declared in Nix are removed at start-up so the
  Nix value wins; data-bearing rows such as categories and custom user fields
  are adopted or reconciled rather than deleted.
- **Vaultix host-independent settings live under `nixos/`.** The persisted host
  key path (`hostKeys`) is shared by regular hosts and belongs in
  `nixos/vaultix`; only the host-specific `hostPubkey` stays in `devices/<host>/`.
- **`liuxu.nixos.vaultix.localMachine` mirrors vaultix's native shape.** Use
  native `secrets` / `templates` / `beforeUserborn`; do not reintroduce sops-nix
  keys such as `neededForUsers`, `restartUnits`, or `sopsFile`.
- **Declare non-local-machine secrets in the module/user-support module that
  consumes them.** This keeps them gated by the module switch and removes them
  together when the module is retired. Do not centralize them in the vaultix
  backend module.
- **Keep `devices/` scopes alphabetically ordered.** Attributes directly under
  `liuxu.nixos`, `liuxu.system`, and `liuxu.home` are sorted by name.
- Hyphenated attribute names are valid identifiers; do not quote them:
  `ai-coding-agent.opencode`, `nix-on-droid`, not `."ai-coding-agent"`.
  (Quotes are still required for names with `/`, `.`, `+`, spaces, or leading digits.)
- Prefer `lib`/`builtins` helpers and the existing combinators over ad-hoc code.

## Shell environment

- User fish is configured by Home Manager (`programs.fish.enable` in `home/`),
  together with nushell, so both source `hm-session-vars*.{sh,fish}` normally.
- `home.sessionVariables` values are written to `hm-session-vars.sh` inside
  double quotes. Use `$HOME` (escaped as `\${HOME}` in Nix), never `~`, for path
  values: a quoted `~` is not expanded.
- Nushell sources Home Manager session variables only when
  `programs.nushell.loadSessionVariables` is true. `home.stateVersion = "25.11"`
  makes the default false, so set it explicitly.

## Rejected patterns (sucks)

- Do not add per-shell fallbacks for environment variables when the Home
  Manager `programs.nushell` and `programs.fish` modules can carry
  `home.sessionVariables` directly. Configure the Home Manager shell modules
  first; add a fish `conf.d` fragment, nushell `extraEnv`, systemd override, or
  similar second layer only after that has been shown not to work.
- Do not put one-off application data migrations or recovery steps in the Nix
  configuration. Configuration describes the steady state; perform a one-time
  migration or repair by hand, then let the app's own persisted database be the
  source of truth.

## Environment rules

- **Never** install software imperatively (`nix profile`, `nix-env`, `pip install`).
  Use `nix run`, or add a package to the repo.
- Use `uv` for Python; never global `python`/`pip`.
- Prefer TS/JS over Python. `node`, `deno`, `bun`, `pnpm` are available; TS runs directly
  under node 26/deno/bun. `tsc` exists but is not required.
- Prefer the modern CLI tools already installed: `nu`/`fish`, `rg` (grep), `fd` (find),
  `eza` (ls), `bat` (cat), `zoxide`, `starship`, `fzf`.
- Prefer the NixOS MCP tool over querying the nix store directly.
- Never print secret values from `secrets/` or `~/.config/vaultix/identity.txt`.
- Do not encode workarounds for external rate limits (for example, pinning a revision in a
  flake input URL to dodge a GitHub API limit) into committed files. Always keep the
  canonical form on disk. If an API token is needed to update the lock, ask the user for one
  (e.g. `GH_TOKEN` or `access-tokens`) instead of changing the source.

## Known issues

- Sable Next's `Cargo.lock` pins `audiofox` to a Codeberg git revision, and
  `codeberg.org` returns HTTP 504 for git fetches, which breaks
  `cargo-deps-vendor` in CI. `parts/overlays` patches the source to use the
  crates.io `audiofox` 1.1.0 release instead; drop that patch once upstream
  no longer points at Codeberg.
- The server's public IPv6 address is blocked long-term. Do not publish TURN or
  MatrixRTC media on direct AAAA records or direct UDP/TCP ports from
  `LiAlH4-Server`. The whole RTC stack runs on `LiAlH4-Bastion`
  (`89.124.4.90`): LiveKit (UDP 50100-50200, TCP 7881), coturn TURN/TLS 5349
  (relay range 50201-50301 on `89.124.4.90`), and `lk-jwt-service` on
  `127.0.0.1:8081`. `livekit.lialh4.cyou` and `turn.lialh4.cyou` are direct
  grey A records to the bastion (no Cloudflare proxy or tunnel for RTC). On
  the bastion nginx stream listens on 443 with `ssl_preread`: SNI
  `livekit.lialh4.cyou` goes to nginx's local TLS server on `127.0.0.1:8443`
  (Let's Encrypt cert, webroot renewal on port 80), while the default goes to
  sing-box's AnyTLS inbound moved to `127.0.0.1:4443` so
  `speedtest.lialh4.cyou:443` keeps working. The livekit TLS server routes
  `/sfu/get`, `/get_token`, `/healthz`, `/delegate_delayed_leave` to
  lk-jwt-service and everything else to LiveKit. There is no `wg-turn` link,
  home-side LiveKit/lk-jwt, or `cloudflared-livekit` anymore.
- Continuwuity 26.11.1 lacks MSC4140 delayed events, so the module builds
  Continuwuity from git main. Continuwuity does not implement MSC4195 token
  issuance or the `url` transport field yet; the Caddy matrix vhost serves
  `/rtc/transports` (with both `url` and `livekit_service_url`) and proxies
  `/rtc/livekit/get_token` to the local `rtc-token-shim`, which exchanges the
  caller's access token for an OpenID token and calls the bastion's
  `lk-jwt-service` via `https://livekit.lialh4.cyou/get_token`. The old
  in-house coturn/Caddy-L4/tunnel-ingress path is gone; do not reintroduce it.
- `nixos/uutils` sets `system.replaceDependencies.replacements`, so evaluating
  `config.system.build.toplevel` runs the `references.nix` IFD and needs the new
  toplevel to exist. After a change that alters a host's system derivation,
  `nix flake check --no-build` can fail with
  `path '...-references.nix.drv' did not exist in the store during evaluation`
  until that host has been built; warm it with
  `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`
  or rely on CI. Do not mistake this for an evaluation error in the change.
- Some eval paths are lazy: a host may evaluate for selected options while forcing
  `config.system.build.toplevel` still triggers IFD.
- `https://cache.xinux.uz` returned 502 Bad Gateway (nginx) and is commented out in
  `flake.nix` (both the substituter and its public key). A flaky substituter can still
  make builds fail; retry or pass `--fallback`. The authoritative verification stays
  the CI command: `nix flake check --repair --all-systems`.
- A `git+` flake input with `?rev=` only resolves if that revision is reachable from
  `refs/heads/main`, because `fetchGit` does not fetch pull-request heads. Pinning a PR
  head that later gets updated or rebased breaks CI (fresh store) with `Cannot find Git
  revision ... in ref 'refs/heads/main'` while a warm local store still evaluates fine.
  Pin only revisions that are on the branch, or follow the branch.
