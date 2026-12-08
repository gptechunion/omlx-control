![oMLX Control — Start and stop your oMLX service. See what your Mac is using.](docs/images/cover.svg)

# oMLX Control

A native macOS menu-bar companion for running **oMLX as your own LaunchAgent**. Start or stop that job without opening Terminal, see whether weights are loaded, and check what your Mac is using. If you already use the official oMLX app to manage your server and don't need a separate LaunchAgent, keep using it.

- **Start and stop one user job.** No administrator access or automatic service installation.
- **Check inference status at a glance.** Shows LaunchAgent state and reads the local health endpoint for model status. The health check does not verify that the responder belongs to the selected job. During startup, a running job may show the API as unavailable until it becomes healthy.
- **See whole-Mac resource readings.** Approximate RAM usage (including system cache), memory pressure, swap, CPU and GPU, SSD free space, and thermal state. GPU utilization is shown when macOS reports it. Model memory is a separate estimate from oMLX.

## Build locally

Use an Apple Silicon Mac with Xcode or Command Line Tools. Built and tested with Swift 6.4.2 on macOS 27.0.1; Swift 5.9 is the minimum for the source syntax, not a verified toolchain baseline. The controller targets macOS 13+; older versions have not been tested. The separately installed oMLX version has its own requirements.

From this repository:

```sh
make
open 'build/oMLX Control.app'
```

That builds and ad-hoc signs a local app; it does not install or start oMLX. The app appears in the menu bar, not the Dock. To opt in to Start/Stop, [configure your LaunchAgent](docs/launchagent.md). If another app already serves on port 8000, do not start a second server there. Quitting the controller does not stop inference.

## Interface language

Open oMLX Control from the menu bar, then choose **Language**. **System Default** uses the first supported match in your macOS preferred language list and falls back to English if none match. You can also choose a language just for oMLX Control. The app remembers your choice and updates its menu without a restart. It does not change the macOS language or restart oMLX.

Available languages: English (`en`), Russian (`ru`), German (`de`), French (`fr`), Spanish (`es`), Italian (`it`), Portuguese (`pt`), Dutch (`nl`), Polish (`pl`), Ukrainian (`uk`), Czech (`cs`), Swedish (`sv`), Turkish (`tr`), Simplified Chinese (`zh-Hans`), Traditional Chinese (`zh-Hant`), Japanese (`ja`), and Korean (`ko`).

## Verify locally

```sh
make test              # offline checks for launchctl command selection and parsing
make smoke             # verify the bundle and print live system readings
```

These commands don't change LaunchAgent state. You can report a bug with the macOS version, Mac chip, oMLX version, and steps to reproduce. Remove account names, tokens, and private paths from logs.

## License and credits

Published by GP TECH UNION LLC under the [MIT License](LICENSE).

This is an independent companion, not an official [oMLX](https://github.com/jundot/omlx) app or an inference engine. Install oMLX separately from its [upstream releases](https://github.com/jundot/omlx/releases). No upstream binaries or model weights are bundled here.
