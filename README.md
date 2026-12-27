<img src="resources/icon.png" width="128" alt="">

# Lidproof

Shut your MacBook's lid and your coding agent keeps working. When the work is done, your Mac goes to sleep.

Lidproof is a small, free menu bar app for macOS 13 and later. It has no dependencies, makes no network requests and collects nothing.

## Install

1. Download `Lidproof.zip` from the [latest release](https://github.com/hxxi11/lidproof/releases/latest), unzip it and move Lidproof to Applications.
2. Open it. The app isn't notarized by Apple, so macOS blocks it the first time. Go to **System Settings > Privacy & Security** and choose **Open Anyway**.
3. Enter your password once when asked. [Why it needs this](#why-it-asks-for-your-password).
4. If you use Claude Code, choose **Connect**.

To build it yourself, install the Xcode command line tools, then run:

```sh
./scripts/build-app.sh && open build/Lidproof.app
```

## Use

| Mode | What it does |
| --- | --- |
| **Auto** | Stays awake while an agent is working, and for 3 minutes afterwards |
| **Stay Awake** | Stays awake for 1, 3 or 8 hours, or until you stop it |
| **Off** | Leaves your Mac alone |

The menu bar shows a bolt when Lidproof is keeping your Mac awake, and a moon when it isn't.

### Which agents work

- **Claude Code** reports when it starts and finishes, through [hooks](https://code.claude.com/docs/en/hooks) that Lidproof adds to `~/.claude/settings.json`.
- **Codex, Gemini CLI, Aider, OpenCode, Cursor CLI, Copilot CLI, Goose, Amp, Crush, Qwen Code and Droid** are detected by name, and count as working while they or their child processes use CPU. This is an estimate: an agent that waits silently for longer than 3 minutes can be missed.
- **Anything else** can be wrapped, which is exact:

```sh
~/.lidproof/bin/lidproof run ./my-long-job.sh
```

## Heat and battery

A closed Mac has less airflow. Leave it on a hard surface, and **don't put it in a bag while it's working**.

In every mode, Lidproof lets your Mac sleep when:

- it's unplugged and the battery is at 20% or lower (you can change this)
- macOS reports serious thermal pressure
- Lidproof quits, crashes or is force-quit (a small watchdog restores the setting within seconds)

If your Mac loses power or restarts while Lidproof is active, open Lidproof again and it restores normal sleep. To do that by hand, run `sudo pmset -a disablesleep 0`.

## Why it asks for your password

`caffeinate` and similar tools stop idle sleep, but not lid-close sleep. The setting that does is `pmset disablesleep`, which needs administrator rights and which Apple doesn't document.

Setup adds one file, `/etc/sudoers.d/lidproof`, that lets your account run exactly two commands without a password: `pmset -a disablesleep 1` and `pmset -a disablesleep 0`. To read the script before you allow it:

```sh
/Applications/Lidproof.app/Contents/MacOS/Lidproof --print-setup-script
```

## Good to know

- With the lid shut, the display turns off. Your Mac locks then only if you require a password after the display turns off, in **System Settings > Lock Screen**.
- Your agent still needs a network connection. Away from Wi-Fi, it will stop even though your Mac is awake.
- If you interrupt Claude Code with Esc, Lidproof may stay awake for up to 10 more minutes, plus the 3-minute wait.
- Connecting Claude Code rewrites `settings.json` with sorted keys. The original is saved beside it as `settings.json.lidproof-backup`.

## Uninstall

Choose **Remove Permissions and Hooks** from the menu, then move Lidproof to the Trash.

## Develop

```sh
swift test              # core logic, also runs on Linux
./scripts/test-cli.sh   # helper script
```

Pushing a tag such as `v1.0.0` builds a universal app and publishes a release. The promo video's source is in [`promo`](promo).

Lidproof isn't affiliated with Apple or Anthropic. [MIT license](LICENSE).
