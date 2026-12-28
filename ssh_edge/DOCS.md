# Home Assistant App: Terminal & SSH

## Installation

Follow these steps to get the app installed on your system:

1. In Home Assistant, go to **Settings** > **Apps** > **Install app**.
2. Select **Terminal & SSH**.
3. Select **Install**.

## How to use

This app adds two main features to your Home Assistant installation:

- a web terminal that you can use from your browser, and
- enable connecting to your system using an SSH client.

Regardless of how you connect (using the web terminal or using an SSH client), you end up in this app's container. The Home Assistant configuration
directory is located on the path `/config`.

This app comes bundled with [The Home Assistant CLI](https://www.home-assistant.io/common-tasks/os#home-assistant-via-the-command-line). Try it out using:

```bash
ha help
```

### The Web Terminal

You can access the web terminal by clicking the "Open Web UI" button on this app's Info tab. If you set the "Show in sidebar" setting (found on the same Info tab) to "on", a shortcut is added to the sidebar allowing you to access the web terminal quickly.

To copy text from the Web UI:

1. Hold down the SHIFT key.
2. Select the text you want to copy using your mouse.
3. On releasing the left mouse button, the text gets copied to your system clipboard.

To paste text into the Web UI:

1. Press SHIFT + INSERT.

The web terminal has screen reader support turned on. Screen readers read the text you type and new output as it appears. The visible rows of the terminal are also available as a list that you can read line by line with your screen reader's reading cursor. When a command prints a lot of output, the terminal stops reading it out after about 20 lines; use the reading cursor to read the rest.

### SSH Server Connection

Remote SSH access from the network is disabled by default (See Network below). To connect using an SSH client, such as PuTTY or Linux terminal, you need to supply additional configuration for this app. To enable SSH connectivity, you need to:

- Provide authentication credentials - a password or SSH key(s)
- Specify which TCP port to bind to, on the Home Assistant host

You can then connect to the port specified, using the username `root`. Please note that enabling the SSH Server potentially makes your Home Assistant system less secure, as it might enable anyone on the internet to try to access your system. The security of your system also depends on your network set up, router settings, use of firewalls, etc. As a general recommendation, you should not activate this part of the app unless you understand the ramifications.

If you enable connecting to the SSH Server using an SSH client, you are strongly recommended to use private/public keys to log in. As long as you keep the private part of your key safe, this makes your system much harder to break into. Using passwords is, therefore, generally considered a less secure mechanism. To generate private/public SSH keys, follow the [instructions for Windows][keygen-windows] and [these for other platforms][keygen].

**Note**: While following the instructions above, select ECDSA as `Type of key to generate` instead of RSA. RSA is no longer supported.

Enabling login via password will disable key-based login. You can not run both variants at the same time.

## Configuration

App configuration:

```yaml
authorized_keys:
  - "ssh-rsa AKDJD3839...== my-key"
password: ""
apks: []
server:
  tcp_forwarding: false
git_sync_enabled: true
git_sync_schedule: "30 3 * * *"
aicommit_enabled: false
ack_enabled: false
herdr_core_enabled: false
```

### Option: `apks`

Additional software packages to install in the app container.

### Option: `authorized_keys`

Your **public keys** that you wish to accept for login. You can authorize multiple keys by adding multiple public keys to the list.

If you get errors when adding your key, it is likely that the public key you're trying to add, contains characters that intervene with YAML syntax. Try enclosing your key in double quotes to avoid this issue.

### Option: `password`

Set a password for login. **We do NOT recommend this variant**.

### Option group `server`

Some SSH server options.

#### Option `tcp_forwarding`

Specifies whether TCP port forwarding (-L -R etc.) is permitted or not.

**Note**: _Enabling this option lowers the security of your SSH server! Nevertheless, this warning is debatable._

### Options `git_sync_enabled` and `git_sync_schedule`

Commits and pushes changes in `/config` to its git remote on a schedule, so the repository never falls far behind the running system. For a step-by-step setup guide, see the [README](https://github.com/tvup/ha-app-ssh-edge#git-sync-of-config). Runs `/usr/local/bin/ha-git-sync` from `crond`; you can also run it by hand.

If `/config` is not a git repository, the sync does nothing, so the option can stay on. To use it:

- `/config` is a git repository with an upstream branch, and a `.gitignore` that keeps secrets, the database and `.storage` (apart from what you want tracked) out.
- An SSH key with push access in `/root/.ssh` (persisted in `/data/.ssh`), e.g. a GitHub deploy key with write access, and `user.name`/`user.email` set in `/config/.git/config`.

Each run commits all changes and pushes them. It never pulls: `/config` is the source of truth, so if the remote has commits `/config` lacks, it pushes nothing and notifies you to merge by hand. It commits nothing and creates a persistent notification in Home Assistant if new lines look like plaintext secrets (passwords, API keys, tokens, private keys) not using `!secret`, if a file is over 10 MB, or if the fetch or push fails. Output goes to the app log.

#### Option `git_sync_enabled`

Turn the scheduled sync on or off. Optional; default on.

#### Option `git_sync_schedule`

Cron expression (five fields) in the app's time zone. Optional; default every night at 03:30.

### Option: `aicommit_enabled`

Installs Node.js and [aicommit](https://github.com/negoziator/ai-commit), which writes git commit messages with AI. Optional; default off.

They are downloaded in the background at every start, about 60 MB. SSH does not wait for it. The app log says when aicommit is ready; without internet access it tries again every 5 minutes.

Add your API key once. It is stored in `/data/.aicommit`, so it survives restarts and updates, but it is also included in backups of this app. If aicommit is already set up on your own computer, copy its settings:

```bash
ssh root@<home-assistant> 'cat > /data/.aicommit' < ~/.aicommit
```

Otherwise, run `nano /data/.aicommit` in the terminal and add a line such as `OPENAI_KEY=<your key>`. See the aicommit documentation for other providers.

Then use it on your staged changes:

```bash
cd /config
git add <files>
aicommit
```

**Note**: _aicommit sends the staged changes to the AI provider. Check that they contain no secrets._

### Option: `ack_enabled`

Installs [ack](https://beyondgrep.com), a search tool like grep, made for searching source code. Optional; default off.

It is downloaded in the background at every start, about 40 MB. SSH does not wait for it. The app log says when ack is ready; without internet access it tries again every 5 minutes.

```bash
cd /config
ack --yaml 'binary_sensor.front_door'
```

### Option: `herdr_core_enabled`

Installs [herdr-core](https://herdr.dev), so the Herdr app on your own computer can run terminals and agents in this app over SSH. Optional; default off.

It is downloaded in the background at every start, about 9 MB, and its checksum is checked against the release manifest. SSH does not wait for it. The app log says when herdr-core is ready; without internet access it tries again every 5 minutes.

Add Home Assistant as a machine in Herdr with `root@<home-assistant>` and a key from `authorized_keys`. Herdr runs `herdr-core connect` over SSH; it is installed in `/usr/local/bin`, with `hc` beside it.

Its state, including the core's identity that Herdr checks, is kept in `/data/herdr-core`, so it survives restarts and updates and is included in backups of this app.

**Note**: _Terminals run inside this app's container. Restarting or updating the app ends them._

## Network

This section is only relevant if you want to connect to Home Assistant using an SSH client, such as PuTTY or Linux terminal. To enable SSH remote access from the Network, specify the desired SSH TCP server port in the Network configuration input box. The number you enter will be used to map that port from the host into the running **Terminal & SSH** app. The standard port used for the SSH protocol is `22`.

Remote SSH access can be disabled again, by clearing the input box, saving the configuration and restarting the app.

## Known issues and limitations

- This app will not enable you to install packages or do anything as root.
  This is not working with Home Assistant.

## Support

Got questions?

You have several options to get them answered:

- The [Home Assistant Discord Chat Server][discord].
- The Home Assistant [Community Forum][forum].
- Join the [Reddit subreddit][reddit] in [/r/homeassistant][reddit]

In case you've found a bug, please [open an issue on our GitHub][issue].

[discord]: https://www.home-assistant.io/join-chat
[forum]: https://community.home-assistant.io
[issue]: https://github.com/home-assistant/app-ssh/issues
[keygen-windows]: https://www.digitalocean.com/community/tutorials/how-to-create-ssh-keys-with-putty-to-connect-to-a-vps
[keygen]: https://docs.github.com/en/authentication/connecting-to-github-with-ssh/generating-a-new-ssh-key-and-adding-it-to-the-ssh-agent
[reddit]: https://reddit.com/r/homeassistant
