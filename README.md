# Vitals

A macOS menu bar app that shows how hot your Mac is running, plus load, memory, storage, fans, power and battery.

Requires an Apple silicon Mac on macOS 14 or later. Sensor names have only been checked on an M5 Pro.

## Install

1. Download the ZIP from [the latest release](https://github.com/MattModeCode/vitals/releases/latest), unzip it and move Vitals to your Applications folder.
2. Open Vitals. It is signed locally and not notarized by Apple, so macOS blocks it the first time.
3. Go to System Settings > Privacy & Security, scroll down and choose **Open Anyway**.

## Build from source

This needs Xcode 16 or later.

```bash
./build.sh && ditto Vitals.app /Applications/Vitals.app && open /Applications/Vitals.app
```

## Test

```bash
swift test
```

## Where the numbers come from

- CPU, GPU, SSD and battery temperature, fan speed and system power come from the System Management Controller. CPU and GPU show the hottest sensor on that part of the chip. Apple does not document these sensors, so a new chip may need new key prefixes in `Sources/Vitals/Sensors.swift`.
- The heat status in the header is the thermal state macOS itself reports.
- Everything else comes from public system calls. Vitals needs no administrator password and sends nothing over the network.
