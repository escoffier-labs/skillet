# Updates, Launchers, and Local Automation

Use this reference when T3 shows an update banner, a wrapper launches the wrong build, or desktop and headless components drift apart.

## Official sources and release channels

Use these upstream locations:

- Product website: <https://t3.codes>
- Official desktop download and release landing page: <https://t3.codes/download>
- Source repository: <https://github.com/pingdotgg/t3code>
- Latest stable GitHub release: <https://github.com/pingdotgg/t3code/releases/latest>
- Stable and nightly desktop releases: <https://github.com/pingdotgg/t3code/releases>
- Published CLI package: <https://www.npmjs.com/package/t3>

The official download page links the current Windows, macOS, and Linux desktop installers. If it sends the user to GitHub Releases, select the newest non-pre-release asset for the operating system and architecture. The GitHub releases page also contains development builds. Nightly release titles begin with `T3 Code Nightly` and are marked `Pre-release`.

Do not hardcode a nightly tag in a reusable launcher or runbook. Inspect the current npm channels at runtime:

```bash
npm view t3 dist-tags --json
```

Use the stable CLI without installing it globally:

```bash
npx t3@latest --version
npx t3@latest
```

For an unattended stable headless server, make the server subcommand explicit:

```bash
npx --yes t3@latest serve --host 127.0.0.1
```

Replace loopback only after choosing and reviewing the direct Tailnet or Tailscale Serve transport in `remote-tailscale.md`.

Use the current nightly only when the user explicitly chooses the development channel:

```bash
npx t3@nightly --version
npx t3@nightly
```

The development-channel equivalent for a headless server is:

```bash
npx --yes t3@nightly serve --host 127.0.0.1
```

Do not put the nightly command into an existing stable service until the user accepts the development-channel risk and a rollback path exists.

With GitHub CLI installed, print the newest GitHub pre-release without relying on a hardcoded nightly tag:

```bash
gh api repos/pingdotgg/t3code/releases \
  --jq 'map(select(.prerelease))[0] | {name, tag_name, html_url}'
```

For a specific client and server version match, use the exact version shown by the client:

```bash
npx "t3@<client-version>" --version
```

On the GitHub releases page, verify the release title, tag, pre-release status, operating system, and architecture before downloading an asset. Nightly builds can break compatibility or state. Keep the controller and remote servers on matching versions and retain the previous working artifact when rollback matters.

### Official desktop package commands

The upstream repository documents these package-manager commands:

```powershell
winget install T3Tools.T3Code
```

```bash
brew install --cask t3-code
yay -S t3code-bin
```

The website download page remains the source for the Windows installer, macOS disk images, and Linux AppImage when a package manager is not used.

Nightly 20261109.4399 sets up the `t3` command on fresh desktop installs,
and `npx t3` can offer to install it. Treat that offer as an installation
change: confirm the intended channel and existing command path before
accepting. Recheck command resolution afterward. An older desktop install
may still need its existing setup procedure.
See [the nightly release](https://github.com/pingdotgg/t3code/releases/tag/v0.1.8-nightly.20261109.4399).

## Identify the install source

Before updating, record:

```bash
command -v t3
t3 --version
readlink -f "$(command -v t3)"
```

For the desktop application, inspect the launcher or desktop entry to determine whether it runs an AppImage, package-manager installation, source checkout, or another channel.

Do not run an npm, package-manager, or AppImage update command until the current source and channel are known. Two installations can coexist and make an update appear ineffective.

## Separate components

Check these independently:

- Desktop application build.
- T3 CLI used in the shell.
- Headless server executable used by a service.
- Wrapper or symlink that selects a version.

An update banner may refer to one component while another is already current.

## Refresh tools discovered by the server

Nightly 20261112.4580 lets Environment Rescan discover tools installed after
the server started. After an authorized tool install, rescan the selected
environment and verify its detected executable and version. Check the live
catalog for the supported operation before constructing a tool call.

T3-managed OpenCode updates also restart the OpenCode background service on
the new version. Verify the running service and a fresh provider read after
the update. An external CLI update still needs its own runtime verification.
These changes do not authorize an update or a restart during active work.

See [the nightly release](https://github.com/pingdotgg/t3code/releases/tag/v0.1.10-nightly.20261112.4580).

## Stable v0.1.18 and recent runtime behavior

Account for these runtime changes when troubleshooting providers, MCP startup, or connectivity:

- **GitHub Copilot provider (stable `v0.1.18`):** GitHub Copilot is a built-in provider and discovers MCP config from `~/.copilot/mcp-config.json` (or `COPILOT_HOME`).
- **Always-on MCP gateway and on-demand command servers (stable `v0.1.18`):** The MCP gateway is always on when a thread exists. Command servers start on demand by default: the first session starts the server and saves its tool list for later sessions in the same project (including other worktrees). After 15 minutes (or longer if requested), the next session refreshes the list in the background; empty lists or lists older than four hours restart the server to refresh. A server stops soon after disconnect, or after about ten minutes if T3 cannot detect disconnect. Changing or disabling a server stops it in open sessions. Multi-page servers and servers set to `eager: true` (**Start with every session**) start with every session. OpenCode 2 configured by URL starts command servers itself with every session, Codex does so when an administrator manages its settings, and Claude does so under admin-managed MCP, allow/deny rules, project `env`, or custom server/settings launch flags.
- **Keep running in tray (stable `v0.1.18`):** On Windows and Linux, **Settings -> Labs -> Keep running in tray** keeps the desktop server running after the last window closes until Quit is chosen from the tray icon. On Linux, this requires a desktop environment with a system tray.
- **Direct LAN/Tailscale routing with T3 Connect (stable `v0.1.18`):** Signed-in desktop and mobile apps connect directly over LAN or Tailscale when reachable and fall back to T3 Connect otherwise. Linux VMs auto-open Tailscale only; run `t3 up --lan` (or `t3 up --no-lan`) to pair over a trusted LAN without T3 Connect, or set `T3CODE_HOST=127.0.0.1` in `service.env` to force all traffic through T3 Connect.
- **Nightly `t3 thread start --local` (`v0.1.19-nightly.20261226.6820` only):** Starts a thread in the project folder even when the project default is a new worktree. Do not assume this flag exists on stable `v0.1.18`.

## Durable local layout

Keep local integration outside release artifacts:

- Versioned application files: `~/.local/opt/t3-code/` or another user-owned application directory.
- Stable launcher or symlink: `~/.local/bin/`.
- Local assets: `~/.local/share/t3-code/`.
- User services and timers: `~/.config/systemd/user/`.

A launcher should select one explicit installation and fail clearly when it is missing. Avoid scanning arbitrary downloads on every launch.

## Update sequence

1. Record the current version and executable target.
2. Download or install through the same trusted channel.
3. Verify the new artifact before changing the stable launcher.
4. Switch the wrapper or symlink atomically.
5. Relaunch the desktop application or restart the user service.
6. Confirm the reported version and the executable path after restart.
7. Keep or remove the previous artifact according to the user's rollback policy.

Do not modify a generated bundle to make a durable fix. Put compatibility flags, environment variables, and path selection in the local wrapper.

## User timer pattern

Automated updates are optional. If the user asks for them, use a user service and timer that call a reviewed local updater. Do not embed credentials in the unit. Use randomized delay and retain logs for diagnosis.

After changing units:

```bash
systemctl --user daemon-reload
systemctl --user enable --now t3-update.timer
systemctl --user list-timers --all | grep t3
journalctl --user -u t3-update.service -n 100 --no-pager
```

## Verification

- `command -v t3` and `readlink -f` point to the intended installation.
- `t3 --version` reports the expected build.
- The desktop launcher starts the intended desktop artifact.
- The headless service uses the intended executable.
- Project state remains under the intended base directory.
- A failed update leaves the previous working version available when rollback was requested.
