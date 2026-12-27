# Pegel

Brightness and sound for all your displays, in the Mac menu bar.

![Pegel's menu bar panel and on-screen display in light and dark mode](docs/pegel.png)

Pegel (German for *level*) controls external monitors directly over DDC, the control channel in the display cable. This also covers monitor speakers, which macOS often cannot adjust over DisplayPort.

## Features

- **Brightness** for the built-in display and every external monitor. If a monitor does not answer over DDC, Pegel dims the picture in software.
- **Volume and mute** for monitor speakers and any audio device that allows it.
- **Input and output** selection. Pegel remembers your choice and switches back when the device reappears.
- **Keyboard keys** for brightness, volume and mute on external monitors, including F14 and F15. Volume moves in finer steps when it is quiet.
- **Closed lid:** Pegel switches from the disconnected MacBook microphone to another real one. It never picks your iPhone on its own.

## Install

You need a Mac with Apple Silicon, macOS 26 or later, and Apple's Command Line Tools (`xcode-select --install`). There is no ready-made download, you build it yourself:

```sh
git clone https://github.com/joelalexanderk/pegel.git
cd pegel
./build.sh
```

This runs the checks, builds the app, copies it to `/Applications` and opens it. To build without installing, run `./build.sh bauen`.

On first launch, Pegel adds itself to your login items. You can turn this off in *System Settings → General → Login Items*.

The keyboard keys need *System Settings → Privacy & Security → Accessibility*. If you rebuild the app, macOS may ask for this again. To avoid that, sign with your own certificate: `SIGNATUR="My Certificate" ./build.sh`.

## Status

Tested with one monitor, a Lenovo L27h-4A over DisplayPort. Others should work if they support DDC.

- With two identical monitors that report no serial number, Pegel may control the wrong one.
- Pegel mutes monitor speakers by setting their volume to 0, or to 1 if the monitor treats 0 as its default level.
- Pegel uses private macOS interfaces for DDC and the built-in display. A macOS update can break them.

The app's interface and the code comments are in German.

## How it works

- `DDC.swift` builds and checks the DDC packets. It is pure logic and covered by `./build.sh pruefen`.
- `Bildschirme.swift` finds the displays and matches each one to its DDC channel.
- `Ton.swift` handles audio devices through Core Audio, and `Tasten.swift` handles the keys.
- `Knopf.swift` is the rotary knob: turn it, scroll over it or click the scale. `Modell3D/knopf.py` renders it in Blender. The images are included, so you only need Blender to change the knob.

There are no dependencies and no Xcode project. Pegel makes no network connections and never opens the microphone.

If you need more settings or an Intel Mac, use [MonitorControl](https://github.com/MonitorControl/MonitorControl).

## License

[MIT](LICENSE). The bundled font Space Grotesk is under the [SIL Open Font License](Ressourcen/Schrift/OFL.txt).
