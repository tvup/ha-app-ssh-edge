# Terminal & SSH (OpenSSH edge)

A Home Assistant app (add-on) based on the official
[Terminal & SSH](https://github.com/home-assistant/app-ssh) app (upstream commit `5296b43`),
with five additions:

1. **Latest OpenSSH.** OpenSSH is upgraded to the newest version in Alpine **edge**
   (currently OpenSSH 10.6p2), instead of the older version in Alpine stable.
2. **Scheduled git sync of `/config`** (optional). Commits and pushes your Home Assistant
   configuration to a git remote every night, so your repository stays in step with what
   is actually running.
3. **Automatic updates.** A nightly GitHub Action follows upstream, rebuilds the image and
   publishes a new version whenever a package changes, including security fixes in Alpine stable.
4. **aicommit** (optional, off by default). Turn on `aicommit_enabled` to get
   [aicommit](https://github.com/negoziator/ai-commit), which writes git commit messages with AI.
   See [`ssh_edge/DOCS.md`](ssh_edge/DOCS.md#option-aicommit_enabled).
5. **ack** (optional, off by default). Turn on `ack_enabled` to get the search tool
   [ack](https://beyondgrep.com).
6. **herdr-core** (optional, off by default). Turn on `herdr_core_enabled` so the
   [Herdr](https://herdr.dev) app can run terminals and agents here over SSH.
   See [`ssh_edge/DOCS.md`](ssh_edge/DOCS.md#option-herdr_core_enabled).

Everything else behaves exactly like the official app. For general usage, such as the web
terminal, SSH keys and the `ha` CLI, see [`ssh_edge/DOCS.md`](ssh_edge/DOCS.md).

The image is built locally on your Home Assistant host; there is no prebuilt image.
Supported architectures: `aarch64` and `amd64`.

## Installation

1. In Home Assistant, go to **Settings → Apps → Install app → ⋮ → Repositories** and add
   `https://github.com/tvup/ha-app-ssh-edge`.
2. Install **Terminal & SSH (OpenSSH edge)**.
3. Configure `authorized_keys` (or a password) as described in [`ssh_edge/DOCS.md`](ssh_edge/DOCS.md),
   then start the app.

It cannot run at the same time as the official Terminal & SSH app, because both use port 22.
Stop or uninstall the official app first.

> [!IMPORTANT]
> On every start, the app rewrites `/root/.ssh/authorized_keys` from the **Authorized Keys**
> option. Keys added directly to the file are lost on the next restart or update.
> Always add keys in the app's configuration.

## Git sync of `/config`

If `/config` is a git repository, the app commits all changes and pushes them every night
at 03:30. If `/config` is not a git repository, nothing happens, so you can leave the
option on without setting anything up.

### How it works

- **`/config` is the source of truth.** The sync only pushes; it never pulls. A commit made
  elsewhere can therefore never change your running configuration. If the remote has commits
  that `/config` lacks, the sync stops and asks you to merge by hand.
- **Safety checks.** Before committing, it scans the new lines for things that look like
  plaintext secrets (passwords, API keys, tokens, private keys) that don't use `!secret`, and
  it rejects files over 10 MB. If anything matches, nothing is committed.
- **Notifications.** Any failure (suspected secret, large file, remote ahead, push error)
  creates a persistent notification in Home Assistant. Details are in the app log.

### Setup

Run these in the app's terminal.

1. **Create the repository** (skip if `/config` already is one):

   ```bash
   cd /config
   git init -b main
   ```

2. **Add a `.gitignore` before the first commit.** Secrets, the database and most of
   `.storage` must stay out of git. A good starting point:

   ```gitignore
   # Secrets
   secrets.yaml
   ip_bans.yaml
   SERVICE_ACCOUNT.json

   # Database, logs, runtime
   home-assistant_v2.db*
   *.log
   *.log.*
   .HA_VERSION
   .ha_run.lock
   deps/
   tts/
   .cache/
   .cloud/
   __pycache__/
   *.pyc

   # .storage: track only dashboards and helpers (no secrets); ignore the rest
   .storage/*
   !.storage/lovelace
   !.storage/lovelace.*
   !.storage/lovelace_dashboards
   !.storage/lovelace_resources
   !.storage/input_*

   # Third-party code, reinstallable from its source
   custom_components/*
   www/community/

   # Backups
   *.bak*
   backups/
   ```

   Some integrations keep credentials in their own files, outside `secrets.yaml`
   (for example `go2rtc.yaml`). Check `git status` and add such files to `.gitignore`.

   To keep a custom component you wrote yourself, add an exception such as
   `!custom_components/my_component/`.

3. **Create a key the app can push with.** For GitHub, a *deploy key* with write access
   limits the key to this one repository:

   ```bash
   ssh-keygen -t ed25519 -N "" -f /root/.ssh/ha_deploy_key -C "home-assistant"
   cat /root/.ssh/ha_deploy_key.pub
   cat >> /root/.ssh/config <<'EOF'
   Host github.com
     IdentityFile ~/.ssh/ha_deploy_key
     User git
   EOF
   ```

   Add the public key under the repository's **Settings → Deploy keys** and tick
   **Allow write access**. `/root/.ssh` is persistent, so the key survives restarts and updates.
   Keep the repository **private**: your configuration reveals a lot about your home.

4. **Connect the remote and push the first commit.** Review what will be committed
   before you push:

   ```bash
   cd /config
   git config user.name "Your Name"
   git config user.email "you@example.com"
   git remote add origin git@github.com:<you>/<repo>.git
   git add -A
   git status          # review before committing
   git commit -m "Initial commit"
   git push -u origin main
   ```

5. **Done.** From now on the sync runs every night. To test it right away, run
   `ha-git-sync` in the terminal.

### Options

| Option | Default | Description |
|---|---|---|
| `git_sync_enabled` | `true` | Turn the scheduled sync on or off. |
| `git_sync_schedule` | `30 3 * * *` | When to run, as a five-field cron expression in the host's time zone. |

Both options are optional. If you edit them in YAML mode, add them at the top level.

### Working with the repository

- Make configuration changes in Home Assistant as usual. They reach the remote by the next morning.
- Treat other clones of the repository as read-only, and update them with `git pull`.
- If you do commit elsewhere, for example to add documentation, run `git pull --ff-only` in
  `/config` afterwards. Otherwise the next sync stops and notifies you.

## Automatic updates

The workflow [`.github/workflows/auto-update.yaml`](.github/workflows/auto-update.yaml) runs every night. It:

1. Copies the base image and HA CLI version from upstream
   [`home-assistant/app-ssh`](https://github.com/home-assistant/app-ssh), and the newest
   aicommit version from npm, and the newest herdr-core release.
2. Builds the image on `aarch64` with the newest OpenSSH from edge and the newest Alpine stable packages.
3. Writes every package version to [`ssh_edge/packages.lock`](ssh_edge/packages.lock).
4. If anything changed, raises `version` in `ssh_edge/config.yaml` and commits. The commit
   message lists the changes, for example `libssl3: 3.5.10-r0 -> 3.5.11-r0`.

If the build fails, nothing is committed, so Home Assistant is never offered a version that
does not build.

Home Assistant shows the new version as an available update. To install updates automatically,
turn on **Auto update** on the app's page. Updating restarts the app, so SSH and the web
terminal are briefly unavailable.

**Version format:** `<OpenSSH major.minor>.0-edge.<n>`, for example `10.6.0-edge.5`.
`n` starts over at 1 when OpenSSH itself changes version.

### Running your own fork

1. Fork the repository and change `url` in `repository.yaml` and in `ssh_edge/config.yaml`.
2. Enable GitHub Actions on the fork (**Actions** tab).
3. If your Home Assistant host is `amd64`, change `runs-on` in the workflow to `ubuntu-24.04`,
   so the test build matches your architecture.
4. When you change the app's own files (for example `rootfs/` or `config.yaml`), raise `version`
   in `ssh_edge/config.yaml` yourself. The workflow only raises it for package and upstream
   changes, and Home Assistant only rebuilds when the version changes.
5. Run the workflow once by hand (**Actions → Auto update → Run workflow**).
   The first run creates `packages.lock` without changing the version.

GitHub disables scheduled workflows in repositories with no activity for 60 days. The
workflow's own commits usually keep it active. If GitHub emails you that it has been
disabled, re-enable it in the **Actions** tab.

## License

Apache 2.0, as upstream.
