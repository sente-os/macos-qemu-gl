# macos-qemu-gl

Builds the latest stable QEMU for Apple Silicon with `virtio-gpu-gl` (virgl) support, so Linux guests get OpenGL rendered on the host GPU through Metal.

## This fork: a webcam and a microphone

This is [Samu-K/macos-qemu-ql](https://github.com/Samu-K/macos-qemu-ql) with a USB webcam added. `-device usb-video,source=camera` gives the guest a USB Video Class webcam whose picture is the Mac's camera; any guest with a driver for standard webcams sees it. It was made for [air/OS](https://airos.works), a system based on [Haiku](https://www.haiku-os.org), and works there in CodyCam and Snap. Two patches add it: `patches/qemu/0004` and `0005`. A third, `0006`, lets `-audiodev coreaudio` record from the Mac's microphone, where QEMU's own only plays.

## Install

On a Mac with Apple silicon and [Homebrew](https://brew.sh):

```sh
xcode-select --install
git clone https://github.com/sente-os/macos-qemu-gl
cd macos-qemu-gl
make
sudo make install
```

`make` takes a few minutes. QEMU is then `qemu-system-aarch64`, in
`/usr/local/bin`, with its firmware in `/usr/local/lib/qemu-gl/share/qemu`.
`sudo make uninstall` takes it away again. Homebrew's own `qemu`, if you
have it, comes first in your `PATH`: `brew unlink qemu` puts it aside.

To build every part yourself, ANGLE too, see [Building](#building).

## The webcam

Add `-device qemu-xhci -device usb-video,source=camera` to a virtual machine's options; leave out `-device qemu-xhci` if it has one already. The camera is on only while a program in the guest uses it, and macOS asks once whether the app QEMU runs from, such as Terminal, may use it.

| Option | What it does |
|---|---|
| `source=camera` | the Mac's default camera |
| `source=test` | colour bars, the default |
| `debug=on` | prints what is sent, each second |

The picture is 640x480 or 320x240 at up to 30 frames a second, with no sound and no choice of camera. If there is none, try `source=test`: colour bars mean the guest is fine and macOS is keeping the camera back (System Settings, Privacy & Security, Camera). QEMU says why on its standard error.

## The microphone

Give the sound card an input: `-audiodev coreaudio,id=sound,in.frequency=48000 -device intel-hda -device hda-duplex,audiodev=sound`. The guest hears the Mac's default microphone, which is on only while a program there records. macOS asks once whether the app QEMU runs from may use it; refused, the guest records silence (System Settings, Privacy & Security, Microphone).

## USB devices

A USB device plugged into the Mac can be handed to the guest whole, so that the guest's own driver runs it: a Bluetooth or Wi-Fi adapter, a sound card, a drive. Find its vendor and product IDs with `system_profiler SPUSBDataType`, then add, for a device with IDs `0x0a12` and `0x0001`:

```sh
-device qemu-xhci -device usb-host,vendorid=0x0a12,productid=0x0001
```

Leave out `-device qemu-xhci` if the machine has one already. The guest holds the device until QEMU quits. A device macOS is using itself, such as a mouse, a keyboard or a mounted drive, is refused unless QEMU runs with `sudo`; eject a drive first. The Mac's built-in Bluetooth and Wi-Fi are not USB devices and cannot be passed.

This fork has no releases or Homebrew tap: the rest of this README is upstream's, and its releases are upstream's, without the webcam and the microphone.

## Why

Official QEMU builds, including Homebrew's, have no OpenGL in the Cocoa display, and macOS lacks the EGL and OpenGL ES that virgl needs. Guests fall back to a software framebuffer.

The patches exist, mostly Akihiko Odaki's macOS virgl work, but aren't upstream yet. This repo applies them to the latest stable release of every component.

## How it works

```
 Linux guest (Mesa virgl driver)
        │ OpenGL commands over virtio-gpu
        ▼
 QEMU ──► virglrenderer ──► libepoxy ──┬─► gl=es: ANGLE (OpenGL ES) ──► Metal ──► GPU
                                       └─► gl=on: Apple OpenGL.framework ───────► GPU
        │
        ▼
 QEMU Cocoa window
```

| Display mode | Host API | Notes |
|---|---|---|
| `-display cocoa,gl=es` | OpenGL ES 3.0 via [ANGLE](https://chromium.googlesource.com/angle/angle) on Metal | Recommended. Uses the maintained Metal driver. |
| `-display cocoa,gl=on` | OpenGL 4.1 Core via Apple's `OpenGL.framework` | No extra libraries, but Apple's OpenGL is deprecated and frozen at 4.1. |

### What's built

<!-- versions:start -->
| Component | Version |
|---|---|
| [QEMU](https://www.qemu.org) | 11.1.4 (`qemu-system-aarch64`, `qemu-system-x86_64`, `qemu-img`) |
| [virglrenderer](https://gitlab.freedesktop.org/virgl/virglrenderer) | 1.3.0 |
| [libepoxy](https://github.com/anholt/libepoxy) | 1.5.10 |
| [ANGLE](https://chromium.googlesource.com/angle/angle) | Chrome 159 stable branch (`chromium/8154`), Metal backend only |
<!-- versions:end -->

Each component is the upstream release plus the patches in [`patches/`](patches/); exact refs are in [`versions.env`](versions.env). The only other runtime libraries are Homebrew's glib, pixman, libslirp, zstd and libusb.

## Status

The stack builds, and QEMU boots UEFI firmware with HVF under both `gl=es` and `gl=on`. Accelerated rendering inside a Linux guest hasn't been verified yet, so the guest-side `glxinfo` check under [Usage](#usage) is the open test.

Releases are signed and notarized binaries, also installable with Homebrew. The latest is [v11.1.3-1](https://github.com/Samu-K/macos-qemu-ql/releases/latest), with QEMU 11.1.3. New upstream releases are picked up automatically by a nightly workflow.

## Installing

With Homebrew:

```sh
brew unlink qemu              # only if Homebrew's qemu is installed; the two conflict
brew trust samu-k/tap         # lets Homebrew load (and `brew upgrade`) formulae from this tap
brew install samu-k/tap/qemu-gl
```

Firmware is in `$(brew --prefix qemu-gl)/libexec/share/qemu`. Without Homebrew, download `macos-qemu-gl-<version>-macos-arm64.tar.xz` (for example `macos-qemu-gl-11.1.3-1-macos-arm64.tar.xz`) from [Releases](https://github.com/Samu-K/macos-qemu-ql/releases) and unpack it anywhere; it is self-contained.

The examples below use a build from source, in `prefix/`.

## Building

Requirements: Apple Silicon, macOS 15+, Homebrew, about 30 GB of disk, and full Xcode with its Metal toolchain (the Command Line Tools alone can't build ANGLE).

One-time Xcode setup:

```sh
X=/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild
sudo $X -license accept
sudo $X -runFirstLaunch
$X -downloadComponent MetalToolchain
```

Build:

```sh
brew install meson ninja pkgconf glib pixman libslirp zstd libusb python
scripts/fetch.sh    # download pinned sources and apply patches (large ANGLE download)
scripts/build.sh    # build and install into prefix/
```

Binaries end up in `prefix/bin`, firmware in `prefix/share/qemu`.

To make a self-contained tarball that runs anywhere without Homebrew, run `scripts/package.sh`. See [`docs/packaging.md`](docs/packaging.md).

## Usage

Acceleration needs `-device virtio-gpu-gl-pci` and `-display cocoa,gl=es`. Example: installing an aarch64 Linux distribution from an ISO:

```sh
cp prefix/share/qemu/edk2-arm-vars.fd vars.fd        # writable UEFI variable store, once per VM
prefix/bin/qemu-img create -f qcow2 disk.qcow2 64G   # once per VM

prefix/bin/qemu-system-aarch64 \
    -M virt,accel=hvf -cpu host -smp 4 -m 8G \
    -drive if=pflash,format=raw,readonly=on,file=prefix/share/qemu/edk2-aarch64-code.fd \
    -drive if=pflash,format=raw,file=vars.fd \
    -device virtio-gpu-gl-pci -display cocoa,gl=es \
    -device qemu-xhci -device usb-kbd -device usb-tablet \
    -nic user,model=virtio-net-pci \
    -drive if=virtio,format=qcow2,file=disk.qcow2 \
    -device virtio-scsi-pci -device scsi-cd,drive=cd \
    -drive if=none,id=cd,media=cdrom,readonly=on,file=installer.iso
```

After installation, drop the last two lines. Inside the guest, check with:

```sh
glxinfo -B | grep renderer      # expect: OpenGL renderer string: virgl (...)
```

Notes:
- The guest needs Mesa's `virgl` driver, which mainstream Linux distributions ship. Windows and macOS guests have none.
- `qemu-system-x86_64` uses TCG on Apple Silicon, so it's slow; the GPU path is the same.
- Only OpenGL and OpenGL ES are accelerated, not Vulkan.
- `-nic vmnet-shared` requires running QEMU as root.

## Development

[`CONTRIBUTING.md`](CONTRIBUTING.md) describes the workflow (building, changing patches, bumping versions). A nightly GitHub Actions job builds and tests new upstream releases; see [`docs/ci.md`](docs/ci.md).

Packaging, releases and the Homebrew tap are described in [`docs/packaging.md`](docs/packaging.md).

## Credits

The macOS GL support in QEMU, virglrenderer, libepoxy and ANGLE is largely the work of **Akihiko Odaki**.

## License

This repository's own files (scripts, workflows, docs) are under the [MIT License](LICENSE).

The patches in [`patches/`](patches/) modify upstream code and are under the license of the project they apply to, as are the built binaries: QEMU GPL-2.0, virglrenderer and libepoxy MIT, ANGLE BSD-3-Clause. A binary distribution of QEMU must therefore follow GPL-2.0, including offering the corresponding source (the pinned upstream refs plus these patches).
