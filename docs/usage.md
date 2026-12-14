# Usage Guide

Race Voice runs `sendspin-service` in one of three ways:

- **Local-only (recommended default):** the `.deb` service on the same Raspberry Pi OS machine as RotorHazard. Listen through the plugin's `/player` page or WindowsSpin on another LAN device.
- **Local + relay:** the same local primary, plus a [Docker Compose cloud instance](#docker-image) it relays audio to, so the same callouts also reach remote listeners. Each destination has its own queue: a slow or unavailable relay never blocks local playback.
- **Cloud-direct:** no local service at all — RotorHazard's own **Sendspin service URL** points straight at a [Docker Compose cloud instance](#docker-image) acting as an ordinary primary.

The plugin and services can be updated independently while each service supports the API required by the plugin.

## Setup

Follow the [Quick Start](../README.md#quick-start) for the complete plugin setup. Service installation, updates, and cloud setup are covered below.

## Sendspin Service

### Install

On the **RotorHazard machine**, running 64-bit Raspberry Pi OS or Debian with systemd (`arm64` or `amd64`), run:

```shell
curl -fL https://github.com/dutchdronesquad/rh-race-voice/releases/latest/download/install-sendspin-service.sh -o install-sendspin-service.sh &&
  bash install-sendspin-service.sh
```

Choose a stable service release and confirm. The installer selects the package, verifies its checksum, and starts the service at installation and boot. Python and service dependencies are bundled.

If Sendspin already runs in Docker on this machine, [stop that container first](#port-conflicts).

<details>
<summary>Prerequisites and manual installation</summary>

- If `curl` is missing, run `sudo apt update && sudo apt install -y curl`.
- The release menu needs Python 3.9+. Use `--latest` or an exact release tag to skip the menu without Python.
- 32-bit systems (`armhf`) are not supported by the release packages.
- For manual installation, run `dpkg --print-architecture`, download the matching `.deb` from the selected service [release](https://github.com/dutchdronesquad/rh-race-voice/releases), and run `sudo apt install ./<filename>` with the downloaded filename.

</details>

### Connect and test

1. In RotorHazard, enable **Settings → Race Voice → Plugin audio**. Keep **Sendspin service URL** at `http://127.0.0.1:8766`.
2. Connect a player:
   - **Browser:** open `<RotorHazard UI base URL>/player`, set **Server URL** to `http://<Pi LAN address>:8927`, and press **Connect**.
   - **WindowsSpin (2.2.6 recommended):** connect to the Pi's LAN address on port `8927`.
3. Click **Play audio check** in RotorHazard.

The service stays on the Pi; players can run on other LAN devices. Keep port `8766` local and allow clients to reach port `8927`. Use the Pi's LAN address in remote players, not `127.0.0.1`.

### Update or choose a version

Run the downloaded script again:

```shell
bash install-sendspin-service.sh
```

It shows the installed version and asks you to select and confirm the target release. Updates preserve `/etc/default/sendspin-service` and restart the service. The same version makes no changes; an older version is labelled **Downgrade**.

| Command | Action |
|---|---|
| `bash install-sendspin-service.sh --latest` | Install or update to the latest stable release |
| `bash install-sendspin-service.sh v1.2.3` | Select an exact release tag; replace `v1.2.3` with yours |
| `bash install-sendspin-service.sh --help` | Show all options |

Add `--yes` to confirm without prompting, including downgrades. Unattended runs also require sudo without a password prompt. Download the script again to get installer updates.

A plugin update does not by itself require a service update. Keep the existing service when it supports the API required by the plugin; update it for relevant fixes or new service features. If a future plugin feature requires a newer service, its release notes must explain the requirement and upgrade path.

After updating either component, connect a player and run **Play audio check**.

### Configuration and checks

Settings are in `/etc/default/sendspin-service`. Defaults: local HTTP API on `127.0.0.1:8766`, Sendspin player endpoint on `0.0.0.0:8927`. After editing, run `sudo systemctl restart sendspin-service`.

### Service commands on Raspberry Pi

Running `sendspin-service` without arguments shows help. It never starts a second server. Use these commands to inspect and maintain the installed service:

```sh
sendspin-service status
sendspin-service --version
sendspin-service update
```

`status` queries the running service and shows its version, its `aiosendspin` version and the number of connected players. It reads the local API address from `/etc/default/sendspin-service`, with environment variables taking precedence. Use `status --url https://audio.example.com` for another service or `status --json` for scripts. An unreachable or unhealthy API returns exit code 1; it does not start or restart anything. The installed executable's version is shown separately from the running process version. `--version` (also `version`) works even when the service is stopped and includes the locally installed dependency and Python versions.

`update` uses the bundled Debian installer to select the latest stable release, show the installed and target versions, verify the package checksum, preserve configuration and restart the service. It asks for confirmation and uses `sudo` when installation needs root privileges. Use `update v2.1.0` to select an exact release, or `update --yes` to confirm an unattended update. Exact older releases are clearly labelled as downgrades by the installer. This updater supports the `.deb` installation on 64-bit Raspberry Pi OS or Debian; Docker installations should pull and recreate their container instead.

To run a foreground server manually, use `sendspin-service serve` (or `python -m sendspin_service serve` from a checkout). Server flags follow `serve`, for example `sendspin-service serve --port 8767`. For existing custom scripts or service units, add `serve` to the old startup command. The bundled systemd unit and Docker image already include it. Use `serve --help` for server options.

```shell
systemctl status sendspin-service --no-pager
curl --fail http://127.0.0.1:8766/health
journalctl -u sendspin-service -n 80 --no-pager
```

Expect `active (running)` and a JSON health response containing the service version.

To set up or change a [relay](#docker-image) to a cloud instance, use the CLI instead of editing the file directly. `enable` and `disable` write to the service's env file, which is root-owned, so run those two with `sudo`; `status` only reads it and needs no elevated privileges:

```shell
sudo sendspin-service relay enable --url https://cloud.example.com   # generates and prints a token
sendspin-service relay status
sudo sendspin-service relay disable
```

| Command | Action |
|---|---|
| `sudo sendspin-service relay enable --url <url>` | Turn the relay on, or point an already-enabled one at a new URL. The URL must include `http://` or `https://`. Reuses the existing token unless `--token <value>` sets one explicitly or `--rotate-token` generates a fresh one — either way, the token is printed so you can copy it into the cloud instance's `.env` as `SENDSPIN_RELAY_TOKEN`. |
| `sendspin-service relay status` | Show whether the relay is enabled, its URL, and a masked token. |
| `sudo sendspin-service relay disable` | Turn the relay off. The token is kept, so a later `enable` doesn't require re-pairing both sides again. |

Add `--no-restart` to `enable`/`disable` to write the config without restarting the service — apply it yourself later with `sudo systemctl restart sendspin-service`. Add `--env-file <path>` to any subcommand to edit a different env file, for testing or a non-standard install location; defaults to `/etc/default/sendspin-service`.

## Docker Image

Use Docker Compose to run `sendspin-service` in the cloud. Run these commands on the cloud server from a checkout of this repository:

```shell
cp .env.example .env
sed -i "s/change-this-token/$(openssl rand -hex 32)/" .env
docker compose up -d
```

The Compose file builds from source. To use the published image, replace its `build:` block with `image: ghcr.io/dutchdronesquad/sendspin-service:latest`. Runtime settings are in `.env`.

This same image supports two different roles — pick one.

#### Cloud-direct (no local primary, no relay)

1. Deploy the cloud instance as above (`cp .env.example .env`, generate a token, `docker compose up -d`).
2. In RotorHazard, set **Sendspin service URL** to the cloud instance's HTTP(S) API base URL, for example `https://audio.example.com` behind an HTTPS reverse proxy (direct HTTP uses port `8766` by default). This must be the Race Voice `sendspin-service` API, not a player WebSocket URL or an arbitrary Sendspin server.
3. Enter the cloud instance's `SENDSPIN_API_TOKEN` wherever a token field is required, without the `Bearer` prefix.
4. Open the cloud player (`/`) or connect WindowsSpin (2.2.6 recommended) to that server's Sendspin endpoint (port `8927` by default).
5. Run **Play audio check** in RotorHazard.

#### Local + relay (keep the local primary, also stream to the cloud)

1. Deploy the cloud instance as above, with `SENDSPIN_RELAY_RECEIVER_ENABLED=true` set in its `.env`.
2. On the local primary, run `sudo sendspin-service relay enable --url <cloud-url>`.
3. Copy the printed token into the cloud instance's `.env` as `SENDSPIN_RELAY_TOKEN`, then restart it (`docker compose up -d` again).
4. Keep RotorHazard's **Sendspin service URL** pointed at the local primary (`http://127.0.0.1:8766`) — the relay hop happens entirely between the two services, the plugin is unaware of it.
5. Run **Play audio check** in RotorHazard; audio should now reach both the local and cloud players.

**Stop audio** clears every destination's queue, local and relayed. Each queue retains its own audio priorities, expiry and scheduled playback; a slow or unreachable relay target never blocks local playback. The two players synchronize independently; exact synchronization between local and relayed listeners is not guaranteed.

### Content-hash reuse over the relay

The relay only uploads a WAV segment once per content hash — `sendspin-service relay enable` and the cloud instance both keep a bounded memory cache (up to 64 MiB and 2,048 entries) keyed by SHA-256, plus the bundled audio-check track and race tones shipped in every image and `.deb`. Repeated segments (cached pilot names, lap numbers, the audio check) are referenced by hash instead of re-uploaded. Cache eviction or a restart on either side triggers re-upload only after an explicit cache-miss response, before any audio was queued. A relay timeout never automatically retries.

`SENDSPIN_API_TOKEN` is required for any Docker deployment, local or public: the service always binds `0.0.0.0` internally so Docker's port publishing can reach it, and it refuses to start without a token once bound to a non-loopback address. Producers must send it as `Authorization: Bearer <token>` for the `/v2/*` race-event routes. The `.env.example` quick start already generates one; there is no supported way to run the container without it.

The container includes its own player; install the RotorHazard plugin separately. Local and cloud servers on separate machines can use the same ports. If testing Docker on the Pi, avoid [port conflicts](#port-conflicts) with the `.deb` service.

## Package Build

For local development, build and install the service from your checkout with:

```shell
bash tools/install-sendspin-service.sh --dev
```

This requires a supported systemd host, `python3` (3.11+), `uv`, and `nfpm`. Run the script from the checkout, not a standalone downloaded copy. It asks for confirmation, builds the local source for the host architecture, copies the resulting package to `/tmp`, and installs it while preserving configuration. The build tool downloads its runtime and dependencies as needed; only installation requires sudo.

Local builds use `0.0.0+dev`. Running `--dev` again rebuilds and reinstalls even when that version is already installed, so local code changes take effect. A failed build stops installation. Switching from a stable version is labelled **Downgrade**. Return to the latest stable service with `bash tools/install-sendspin-service.sh --latest`, then run **Play audio check**.

For building a package without installing it, use the commands below.

Maintainer build requirements: `uv`, `nfpm`, and a local Python 3.11+ interpreter for the build script.

```shell
python -m tools.build_sendspin_service_deb
```

Build for a specific architecture on a matching runner:

```shell
python -m tools.build_sendspin_service_deb --architecture arm64
```

For local install testing, copy the `.deb` to `/tmp` first so `apt` can read it through its `_apt` sandbox user:

```shell
rm -f /tmp/sendspin-service_*.deb
cp dist/sendspin-service_*_amd64.deb /tmp/
sudo apt install /tmp/sendspin-service_*_amd64.deb
```

Reinstall the same local version:

```shell
sudo apt install --reinstall /tmp/sendspin-service_*_amd64.deb
```

Package CI:

- Pull requests that touch service/package files build the `amd64` `.deb` through `.github/workflows/build.yaml`.
- Published GitHub Releases build and upload both `amd64` and `arm64` `.deb` assets through `.github/workflows/release.yaml`.
- The shared build logic lives in `.github/actions/build-sendspin-deb/action.yaml`.

## Callouts

Race Voice hooks into two RotorHazard filter events and generates the following callouts automatically while plugin audio is enabled:

| Event | Callout | Priority |
|---|---|---|
| Pilot completes a lap | `"{callsign}, Lap {n}, {m:ss.f}"` | Normal |
| Race winner announced | `"Winner is {callsign}!"` (or localized equivalent) | High |
| Race clock callout | `"1 minute"` / `"30 seconds"` / `"10 seconds"`; final `5` to `1` uses `stage.wav`, `0` uses `buzzer.wav` | High |
| Scheduled race countdown | `"Race begin in 60 seconds"` / `"30"` / `"10"` / `"5"` | High |
| Race staging tone | Bundled `stage.wav` | High |
| Race start | Bundled `buzzer.wav` | High |

Lap 0 (first crossing without a completed lap) does not produce a callout. Winner callouts are generated from the RotorHazard phonetic text filter, which fires when RotorHazard determines the race winner.

A normal race finish lets the winner and remaining final callouts complete. The Sendspin stream returns to idle after its queued audio finishes. **Stop audio**, a race abort, a heat change or staging the next race clears old audio immediately; staging also does this when the same heat is raced again. Race Voice uses RotorHazard's winner decision and does not generate a winner announcement for a tie, an undecided result or a race format that does not declare a winner.

Lap announcements below RotorHazard's **Minimum Lap Time** (`MinLapSec`) are suppressed before they reach the service or its synthesis/playback queues. Race Voice compares the unrounded lap time, so a lap exactly at the minimum is still announced. A minimum of `0` disables this check. Changes to the minimum apply on the next passage. This only suppresses the spoken lap announcement; RotorHazard's own minimum-lap behavior still determines how the crossing affects race results.

Countdown callouts are generated when a race is scheduled via the RotorHazard schedule panel. They are cancelled automatically if the schedule is replaced or cancelled before the race starts.

Lap callouts prefer the pilot's **callsign**, falling back to the **phonetic name** when the callsign is empty. Pre-cache preparation uses the same preference. Whitespace-only names count as empty.

## Browser Player

The Sendspin browser player connects to `sendspin-service` and plays synchronized audio. Open it at `<RotorHazard UI base URL>/player` on the playback device, or at `http://<container-host>:8766/` when using the Docker image.

Multiple devices can connect simultaneously and will receive the same audio in sync.

### Connecting

1. Open the player URL on the playback device.
2. Confirm the **Server URL** in the player points to the `sendspin-service` HTTP endpoint (default `http://<timingserver>:8927`).
3. Press **Connect**. The status badge shows **Ready** when the player is connected.

The player stores the server URL in the browser's local storage and reconnects automatically if the connection drops.

Race Voice checks each configured Sendspin service's health and installed `aiosendspin` version automatically in the background when RotorHazard starts. Successful checks are logged; problems produce warnings. **Play audio check** queues the test audio directly. The bundled browser player uses Sendspin JS 6 and requires `aiosendspin` 10.0.0 or newer for the Sendspin 1.0.0-rc1 protocol; the plugin and service release numbers do not need to match. Passing the minimum-version check does not verify browser connectivity or audio output.

An older service may not report its `aiosendspin` version. In that case the plugin warns that browser compatibility cannot be verified. A startup warning does not disable later playback attempts. Update the separate `sendspin-service` installation to address a backend version mismatch: updating RotorHazard's venv does not update the service's bundled Python environment. If an update prevents the service from starting, check `journalctl -u sendspin-service` for dependency or startup errors.

The service supports `aiosendspin` 10.x and stores its server identity and pairing data in systemd's state directory (`/var/lib/sendspin-service` for the `.deb`). Standalone runs default to `~/.local/share/sendspin-service`; `SENDSPIN_STATE_DIR` overrides the location. Docker Compose keeps this directory in the `sendspin-state` volume. Preserve these files across updates so the server retains its identity. Playback remains open to clients that can reach port `8927`: encrypted browser players are admitted automatically, and legacy unencrypted players remain supported.

Each service advances its own audio programme even when no players are connected. A first listener joining during the audio check hears the remaining track at its current position. Audio that has already ended is not replayed, and **Stop audio** or a race-context change cancels unattended playback too. For a cloud relay, update the cloud service to receive this behavior; updating only the local primary does not update the relay receiver.

For Sendspin for Windows, **2.2.6 is currently recommended**. The bundled browser player is also available.

### Sync modes

| Mode | Description | Best for |
|---|---|---|
| **Sync** | Sample-level correction via small buffer resets | Local wired or fast Wi-Fi networks |
| **Quality** | Gradual playback-rate adjustment | Tolerates network jitter; avoids audible resets |
| **Quality local** | Uses device clock as reference | Offline or unreliable connections |

Use **Sync** for most race-day setups. Switch to **Quality** if playback resets are audible on the local network.

### Controls

- **Volume / Mute**: adjusts local playback volume and mutes the output. Settings are stored per device.
- **Share**: shows a QR code and URL for the player page. Useful for distributing the player link to spectators at the event.
- **Diagnostics**: expands a panel with stream format, time-sync state, sync error, output latency, correction method, and playback rate. Useful for debugging sync issues.

### WindowsSpin

[Sendspin for Windows 2.2.6](https://github.com/chrisuthe/windowsSpin/releases/tag/v2.2.6) is currently recommended. Configure it with the `sendspin-service` host and port (`8927` by default). It will receive the same synchronized audio as the browser player.

## Settings

### Options

- **Enable plugin audio**: Turns Race Voice callout generation on or off.
- **Sendspin service URL**: HTTP API endpoint for `sendspin-service` — the local primary by default (`http://127.0.0.1:8766`), or a cloud instance's address for a [cloud-direct](#docker-image) deployment. A [relay](#docker-image) to a second, cloud destination is configured on the service itself, not here.
- **Voice model**: Medium-quality Piper voice model. Models are downloaded once and reused. High-quality models are no longer supported for race callouts. Saved Cori High, Lessac High and Thorsten High selections are replaced by the matching Medium voice, preserving the voice and language choice. The setting is saved and the operator is notified. Update the plugin and primary service together, then run **Prepare pre-cache** before racing to download and warm the replacement model if needed. Existing High model files and caches are retained on disk.
- **Speech speed**: Speaking rate. `1.0` is Piper default. Range: `0.5`–`2.0`.
- **Noise scale**: Voice variation. `0.0` is monotone, `1.0` is expressive. Default: `0.667`.
- **Phoneme width noise**: Duration variation between phonemes. `0.0` is uniform, `1.0` is varied. Default: `0.8`.
- **Test phrase**: Phrase generated by the **Generate test phrase** button.

### Quick buttons

- **Generate test phrase**: Synthesizes the test phrase with the current voice settings and sends it to the Sendspin service. Use this to verify end-to-end audio before race day.
- **Play audio check**: Plays a bundled demo WAV without synthesizing TTS. Confirms `sendspin-service` is reachable and clients receive audio even if no voice model is loaded yet.
- **Stop audio**: Immediately stops all queued and active audio on the Sendspin service. Useful when a callout needs to be cut mid-playback.
- **Clear TTS cache**: Removes all generated WAV files. Use after a voice model change to avoid stale audio from the previous model.
- **Prepare pre-cache**: Warms the selected Piper model and fills missing or invalid race-clock, current-heat pilot, lap-number, and schedule segments. Valid files are reused and reusable WAV bytes are retained within a bounded RAM cache. Warming the model also happens when all WAV files already exist, so the first new lap time does not have to load the model after preparation completes. Startup never prepares audio automatically. To regenerate everything, use **Clear TTS cache**, wait for the **TTS cache cleared** completion message, then use **Prepare pre-cache**.

Cache operations show notifications when queued, started and completed. Preparation finishes with **Pre-cache is ready** and the preparation totals. Only one cache operation runs at a time; pressing another cache button while one is active shows its current operation and progress. Failures, cancellation and an unconfirmed result produce separate alerts.

## Cache Layout

Generated files live under the Sendspin service's own cache directory (`race-voice-cache` under `/var/lib/sendspin-service` by default; see `SENDSPIN_RACE_CACHE_DIR`), not the RotorHazard data directory:

```text
race-voice-cache/
  models/                 downloaded Piper ONNX models
  tts/<model>/            cached phrases
  tts/<model>/precache/pilots/
                           pre-generated pilot-name segments
  tts/<model>/precache/laps/
                           pre-generated "Lap [n]" segments
  tts/<model>/precache/clock/
                           race-clock callout phrases
  tts/<model>/precache/schedule/
                           scheduled-race countdown phrases
  tts/<model>/tmp/        ephemeral lap-time phrases
  tts/<model>/test/       generated test phrases
```

Cache behavior:

- `tmp/` is cleared whenever a heat is selected.
- `precache/` keeps existing reusable phrases. Use **Prepare pre-cache** to generate race-clock callout phrases, schedule phrases, current-heat pilot-name segments, and lap-number segments on demand.
- `tmp/` and `precache/` are cleared on RotorHazard data reset.
- **Clear TTS cache** removes all WAV files for the selected model.

## Operational Notes

- Race Voice does not disable RotorHazard's built-in browser speech or tone playback. Set Voice Volume and Tone Volume to `0` on regular RotorHazard browser clients to avoid duplicate callouts, staging tones, and start sounds.
- The first use of a voice model requires internet access to download model files. Racing can run offline after the selected model has been cached.
- Callouts are generated server-side; browser-specific RotorHazard voice settings do not affect Race Voice output.
- Staging tones and the race-start buzzer are static WAV files played through Sendspin. They require a RotorHazard build that provides `Evt.RACE_STAGE_TONE`.
- Race-clock callouts require a RotorHazard build that provides `Evt.RACE_CLOCK_CALLOUT`. During the final five seconds of a running countdown heat, Race Voice uses static stage tones and a buzzer instead of spoken TTS.
- Scheduled race sounds are sent to `sendspin-service` with a relative playback delay, so the service can run on the RotorHazard host or another reachable machine without sharing a monotonic clock.
- Race Voice schedules race sounds against RotorHazard's server-side tone time. If RotorHazard browser Tone Volume is still enabled during comparison, its browser-generated tones may sound slightly later because they depend on browser timer and audio scheduling.
- If no Sendspin browser player is connected, generated audio is dropped and logged.

## Troubleshooting

### Delayed lap announcements

Select the heat and voice settings, then use **Prepare pre-cache** and wait for its completion message before racing. This warms the voice model and prepares reusable callsigns and lap numbers. When those segments are resident in RAM, local playback can start them while the new lap time is still being generated. The time is appended in the same callout slot, so another pilot cannot speak between the callsign and its time. Without resident prepared segments, the service prepares the complete announcement first. Cloud relay always receives the complete announcement. Repeat preparation after a restart, for newly selected pilots or changed voice settings. Clearing the TTS cache removes this preparation.

Queued announcements and player buffering also add delay. In the browser player's **Diagnostics**, check output latency and time-sync state. To investigate persistent delays, record the approximate time from a gate crossing to the start of speech, whether the delay occurs on the first lap or every lap, and service logs from the same period (`journalctl -u sendspin-service --since "5 minutes ago" --no-pager`). See [latency telemetry](latency-validation.md) for event and synthesis timing details.

### Port conflicts

The `.deb` service and Docker variant both use TCP ports `8766` (HTTP API) and `8927` (Sendspin) by default. If you start both on the same machine, the second deployment can fail with `Address already in use` or `port is already allocated`.

This conflict applies only to overlapping ports on the same host. A `.deb` service on the RotorHazard Pi and a Docker service on a separate cloud host can both run — the primary's relay URL and the cloud instance's own address are independent, so neither needs to share a port with the other.

If both deployments occupy the same host, choose which one should use the default ports:

- **Keep the `.deb` service on your Raspberry Pi:** run `docker compose down` from the directory of the Sendspin Compose project, then run `sudo systemctl restart sendspin-service`. For a container started with `docker run`, find it with `docker ps` and remove that Sendspin container with `docker rm -f <container-name>` (replace the placeholder with its actual name).
- **Keep Docker for your cloud deployment:** run `sudo systemctl disable --now sendspin-service`, then run `docker compose up -d` from the Sendspin Compose directory. Disabling the systemd service also prevents it from starting at the next boot.

Check `systemctl status sendspin-service --no-pager` and `docker ps` to confirm which deployment is running. If a port is still occupied, `sudo ss -ltnp '( sport = :8766 or sport = :8927 )'` shows the listeners. Verify the retained service with **Play audio check**.

Running both on the same host requires separate host ports for each deployment. Point the relay URL and RotorHazard's own service URL at the respective API ports, and connect each player to its intended service.

### Cloudflare blocks uploads (403 / error code 1010)

[Cloudflare error 1010](https://developers.cloudflare.com/support/troubleshooting/http-status-codes/cloudflare-1xxx-errors/error-1010/) means Cloudflare rejected the client's browser signature before the request reached Sendspin. Changing the API token or timeout does not resolve this block.

The plugin identifies its requests with a `RaceVoice/1.0` User-Agent. This does not guarantee admission through Cloudflare. If the block persists, configure a [Browser Integrity Check exception](https://developers.cloudflare.com/waf/tools/browser-integrity-check/#disable-selectively) limited to your cloud API hostname and the `/health` and `/v2/*` paths. Keep the service's API token enabled. Then retry **Play audio check**.

### Other issues

- **No audio in `/player`**: confirm `sendspin-service` is running, the player Server URL points at the same service RotorHazard sends to, and the player is connected.
- **Service unreachable**: confirm `curl http://127.0.0.1:8766/health` works from the RotorHazard host.
- **Playback fails after an update**: check service health, RotorHazard logs, and service logs for the actual failure. Record the plugin release and the service `version` from `curl http://127.0.0.1:8766/health` for diagnosis; different release numbers alone do not indicate incompatibility. Check release notes for any service requirement before upgrading, then retry **Play audio check**.
- **Player page unreachable**: confirm `<RotorHazard UI base URL>/player` works from the playback device.
- **Some players hear different or duplicate audio**: verify that each player connects to the intended primary or cloud service. Avoid playing both streams on the same device. If multiple services run on the same host, give them distinct host ports. Check both `systemctl status sendspin-service` and `docker ps` on hosts where you have tested container deployments.
- **Duplicate voice callouts or tones**: set RotorHazard Voice Volume and Tone Volume to `0` in regular RotorHazard browser clients.
- **First phrase is slow**: the selected Piper model may still be downloading or loading.
- **Browser playback stutters**: test Safari or Chrome incognito with extensions disabled, then validate on the race network.

### Temporary JSON security mitigation

The Sendspin service uses `meteorjson[orjson]` while aiosendspin still depends on orjson. The development environment, Docker image and Debian bundle exclude the vulnerable upstream package. The Debian launcher processes the bundled site configuration before loading the service so the compatibility import hook also runs outside a virtual environment. Update or rebuild the separate service to apply the fix; updating the RotorHazard plugin alone does not update that runtime.

This is a temporary measure: Trail of Bits guarantees meteorjson security maintenance only through May 31, 2027. Replace this compatibility dependency with an aiosendspin release that uses a maintained JSON backend before that date. See the [security advisory](https://blog.trailofbits.com/2026/12/10/unpatched-critical-vulnerabilities-in-orjson/).
