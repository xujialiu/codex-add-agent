# Set up the model router on Linux

Run the installer as the user who runs Codex, in their usual login environment. It requires Bash, curl, Node.js with Zstandard and `import.meta.main` support, a systemd user manager, and a Codex CLI signed in with file-backed credentials. The router listens on loopback and sends inference requests to the selected provider.

The default catalog adds GLM 5.3 Flash (`glm-5.3-flash`) and GLM 5.4 (`glm-5.4`) using one BigModel Coding Plan key. Both models are available to the picker and as native subagents. [Default model catalog](../router/bigmodel.json)

Tested on Ubuntu 22.04.5 LTS (x86-64) with systemd 249, Node.js 24.19.0, Codex CLI 0.175.0, and ChatGPT sign-in. Both GLM models passed the same-session recall and native delegation checks with `gpt-6.2-sol`.

## Install

Check which CLI and account the shell selects. An SSH command and an interactive login shell can resolve different installations.

```bash
command -v codex
codex --version
codex login status
node --version
systemctl --user show-environment >/dev/null
```

Save your BigModel Coding Plan API key in a regular file you own, outside the checkout, with mode `0600` or `0400`. Run the installer from the checkout. If using an HTTP proxy, include `127.0.0.1` and `localhost` in its bypass list in the environment you use to launch Codex.

```bash
bash scripts/install-linux.sh --provider-key-file "$HOME/.config/codex-provider-keys/zai.key"
```

Use `--codex-exe PATH` to select a particular executable, `--port PORT` if another process uses port 60069, and `--gpt-model ID` to select a GPT model for the trial. See `--help` for provider overrides. [Installer](../scripts/install-linux.sh)

The installer tests the router, starts a user service, and checks GPT → GLM → GPT recall and GPT delegation for each provider model in a separate Codex home. It then verifies the model picker, updates the configuration source, and runs `codex app-server daemon restart`. The restart can interrupt active Codex tasks. For a standalone CLI this is `config.toml` in `${CODEX_HOME:-$HOME/.codex}`. The router directory there holds the previous configuration in `config.before.toml` if one existed. The service reads the provider key file on each third-party request.

## Verify and manage the service

Set `unit` to the full service name printed by the installer. Adjust the health URL if you selected another port.

```bash
unit='codex-model-router-<suffix>.service'
systemctl --user is-enabled "$unit"
systemctl --user is-active "$unit"
curl --noproxy '*' --fail --silent --show-error http://127.0.0.1:60069/health
journalctl --user -u "$unit" -n 20
```

Health returns `"ok":true` and the provider model IDs in `models`. Open a fresh Codex session and select a model with `/model`. The user manager starts the enabled unit and restarts a failed router process. Login lingering determines whether the user manager can keep running after the last logout. [Same-session check](reference-router.md#check-same-session-switching) · [Native delegation check](reference-router.md#check-native-delegation)

If a trial fails, inspect `service.jsonl` in the diagnostics directory printed by the installer. A provider may return HTTP 200 with an authentication error in the body. The live trial requires a streamed model reply.

If the router is healthy but a fresh terminal's `/model` menu still shows only GPT, try `codex --no-daemon`. If both GLMs appear there, the shared Codex app-server daemon is using its earlier catalog. If the automatic restart failed, retry `codex app-server daemon restart` from the same login environment and open Codex again. To verify the actual menu from your usual directory, run the following with the path to your checkout. The check uses a separate tmux session.

```bash
bash /path/to/codex-add-agent/scripts/check-linux-picker.sh
```

## Roll back

1. Remove the top-level settings shown in `model-router/codex-routing.toml` from the configuration source. Use `config.before.toml` to identify earlier settings and preserve subsequent edits.
2. Open a fresh Codex session and confirm GPT responds.
3. Run `systemctl --user disable --now "$unit"`. Move the unit file printed during installation out of the user unit directory and run `systemctl --user daemon-reload`. Move the private `model-router` directory aside before reinstalling.
