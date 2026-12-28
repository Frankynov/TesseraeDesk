# Tesserae Desk

A native macOS app for running a fleet of e-ink panels on a [Tesserae](https://github.com/dmellok/tesserae) server: what each panel shows, what comes next, and changing it without touching anything live until you say so.

Tesserae Desk is an independent companion app, not part of the Tesserae project.

![Fleet overview with a 24-hour schedule for every panel](docs/overview.jpg)

## Download

**[Download the latest release](https://github.com/Frankynov/TesseraeDesk/releases/latest)** (notarized by Apple).

You need macOS 26 or later, a Mac with an Apple chip, and a Tesserae server.

Unzip, drag **Tesserae Desk** to Applications and open it. It updates itself; **Check for Updates…** is in the Tesserae Desk menu.

## Features

- **Fleet overview:** live status for every panel and a 24-hour timeline, with quiet hours and staged changes.
- **Panel detail:** hardware preview, sync state, next update, firmware version and battery history.
- **Staged editing:** lineups, rotations and schedules stay local until **Deploy** (⌘⇧D), with a diff and conflict checks.
- **Rules:** conditions on Home Assistant entities, time windows and the sun, testable against the server.
- **Presets and activity log.**

| Lineups | Dashboards | One panel |
|---|---|---|
| ![Lineups](docs/lineups.jpg) | ![Dashboards](docs/dashboards.jpg) | ![Panel detail](docs/panel.jpg) |

The screenshots show invented data. To look around without a server, open the demo from the sign-in screen.

## Connecting

1. Enter your server's address (for example `http://tesserae.local:8765`), or click **Scan LAN**.
2. Sign in with your Tesserae admin password, kept in the macOS Keychain.
3. Optional: add an MCP token in Settings (⌘,) to edit the fallback page and see hardware capabilities.

The app talks only to your Tesserae server, and to the download site to look for updates.

## Building from source

```bash
./build.sh
```

This builds `build/Tesserae Desk.app`, signed with your Developer ID if you have one. A copy you build yourself doesn't check for updates.

```bash
swift test
```

The iPhone and iPad app is in `iPad/`: open the Xcode project and choose your own development team.

## License

[MIT](LICENSE)
