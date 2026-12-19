# macos-qemu-gl

QEMU for Macs with Apple silicon, with three things QEMU lacks there: **3D graphics, your camera and your microphone** inside a virtual machine.

| In the virtual machine | QEMU from Homebrew | This QEMU |
|---|---|---|
| OpenGL on the Mac's GPU | no, software only | yes, [through Metal](#how-it-works) |
| The Mac's camera | no | yes, [as a USB webcam](#the-camera) |
| The Mac's microphone | no, sound only plays | yes, [on the sound card](#the-microphone) |
| A device plugged into the Mac's USB | yes | yes, [handed over whole](#usb-devices) |

It is the latest stable QEMU with a small set of [patches](patches/), and takes the same options. The camera and the microphone need no special driver: a guest sees a standard USB webcam and an ordinary sound card. They are on only while a program in the guest uses them.

This is a fork of [Samu-K/macos-qemu-ql](https://github.com/Samu-K/macos-qemu-ql), which brings the 3D graphics together. The camera, the microphone and the passing of USB devices are this fork's additions to it, made for [air/OS](https://airos.works), a system based on [Haiku](https://www.haiku-os.org).

## Install

On a Mac with Apple silicon, macOS 15 or later and [Homebrew](https://brew.sh):

```sh
xcode-select --install
git clone https://github.com/sente-os/macos-qemu-gl
cd macos-qemu-gl
make
sudo make install
```

`make` takes a few minutes. QEMU is then `qemu-system-aarch64`, in `/usr/local/bin`, with its firmware in `/usr/local/lib/qemu-gl/share/qemu`. `sudo make uninstall` takes it away again.

Homebrew's own `qemu`, if you have it, comes first in your `PATH`: `brew unlink qemu` puts it aside.

There are no ready-made downloads of this fork. The [original project's releases](https://github.com/Samu-K/macos-qemu-ql/releases) have the 3D graphics alone.

## Use

Add what you want to a virtual machine's options, or start from the [whole command](#a-whole-command) below.

| For | Add |
|---|---|
| 3D graphics | `-device virtio-gpu-gl-pci -display cocoa,gl=es` |
| The camera | `-device qemu-xhci -device usb-video,source=camera` |
| Sound and the microphone | `-audiodev coreaudio,id=sound,out.frequency=48000,in.frequency=48000 -device intel-hda -device hda-duplex,audiodev=sound` |
| A USB device | `-device qemu-xhci -device usb-host,vendorid=0x0a12,productid=0x0001` |

One `-device qemu-xhci` is enough for the whole machine.

### The camera

macOS asks once whether the app QEMU runs from, such as Terminal, may use the camera.

| Option | What it does |
|---|---|
| `source=camera` | the Mac's default camera |
| `source=test` | colour bars, the default |
| `debug=on` | prints what is sent, each second |

The picture is 640x480 or 320x240, at up to 30 frames a second. There is no choice of camera.

**No picture?** Try `source=test`. If the colour bars show, the guest is fine and macOS is keeping the camera back: allow it in System Settings, Privacy & Security, Camera. QEMU says why on its standard error.

### The microphone

The guest records from the Mac's default microphone through its sound card's input. `hda-duplex` is the card with an input; `hda-output` only plays.

macOS asks once whether the app QEMU runs from may use the microphone.

**Only silence?** macOS gives silence to an app that was refused: allow it in System Settings, Privacy & Security, Microphone.

### USB devices

A device plugged into the Mac, such as a Bluetooth or Wi-Fi adapter, a sound card or a drive, is handed to the guest whole, and the guest's own driver runs it. Find its vendor and product IDs with `system_profiler SPUSBDataType` and put them in the option above.

- The guest holds the device until QEMU quits.
- A device macOS is using itself, such as a mouse, a keyboard or a mounted drive, is refused unless QEMU runs with `sudo`. Eject a drive first.
- The Mac's built-in Bluetooth and Wi-Fi are not USB devices and cannot be passed.

### 3D graphics

The guest needs Mesa's `virgl` driver, which mainstream Linux distributions ship; Windows and macOS guests have none. Only OpenGL and OpenGL ES are accelerated, not Vulkan. In a Linux guest, check with:

```sh
glxinfo -B | grep renderer      # expect: OpenGL renderer string: virgl (...)
```

### A whole command

Installing an arm64 Linux distribution from an ISO, with everything but a USB device:

```sh
FW=/usr/local/lib/qemu-gl/share/qemu
cp $FW/edk2-arm-vars.fd vars.fd           # the firmware's settings, once per machine
qemu-img create -f qcow2 disk.qcow2 64G   # its disk, once per machine

qemu-system-aarch64 \
    -M virt,accel=hvf -cpu host -smp 4 -m 8G \
    -drive if=pflash,format=raw,readonly=on,file=$FW/edk2-aarch64-code.fd \
    -drive if=pflash,format=raw,file=vars.fd \
    -device virtio-gpu-gl-pci -display cocoa,gl=es \
    -device qemu-xhci -device usb-kbd -device usb-tablet \
    -device usb-video,source=camera \
    -audiodev coreaudio,id=sound,out.frequency=48000,in.frequency=48000 \
    -device intel-hda -device hda-duplex,audiodev=sound \
    -nic user,model=virtio-net-pci \
    -drive if=virtio,format=qcow2,file=disk.qcow2 \
    -device virtio-scsi-pci -device scsi-cd,drive=cd \
    -drive if=none,id=cd,media=cdrom,readonly=on,file=installer.iso
```

After installing, drop the last two lines.

- `qemu-system-x86_64` is here too, but emulates the processor on Apple silicon, so it is slow.
- `-nic vmnet-shared` needs QEMU to run as root.

## How it works

The 3D graphics take the longest way round. QEMU's own window on a Mac has no OpenGL, and macOS lacks the EGL and OpenGL ES that virgl, the guest's 3D driver, needs; ANGLE supplies them on top of Metal.

```
 Guest (Mesa virgl driver)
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

The rest is shorter:

- **The camera** is a USB Video Class device added to QEMU, fed by AVFoundation (`patches/qemu/0004`). `0005` lets QEMU's USB 3 controller keep up with it.
- **The microphone** is recording added to QEMU's Core Audio backend, which only played (`patches/qemu/0006`).
- **USB devices** are QEMU's own `usb-host`, built in with libusb.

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

| | Tried in |
|---|---|
| The camera | air/OS on arm64, in CodyCam and Snap |
| The microphone | air/OS on arm64, recording through its Media Kit |
| USB devices | built in and checked by the tests; which devices work depends on the guest's drivers |
| 3D graphics | the firmware boots under `gl=es` and `gl=on`; a Linux guest's rendering has not been checked yet |

## Building every part

`make` takes ANGLE, the largest part, from a release of the original project. Building that too needs Apple silicon, macOS 15+, Homebrew, about 30 GB of disk, and full Xcode with its Metal toolchain (the Command Line Tools alone can't build ANGLE).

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

## Development

[`CONTRIBUTING.md`](CONTRIBUTING.md) describes the workflow (building, changing patches, bumping versions). The original project builds and tests new upstream releases each night, and this fork takes them from there; see [`docs/ci.md`](docs/ci.md).

Packaging, releases and the Homebrew tap are described in [`docs/packaging.md`](docs/packaging.md).

## Credits

The original project is [Samu-K/macos-qemu-ql](https://github.com/Samu-K/macos-qemu-ql). The macOS GL support in QEMU, virglrenderer, libepoxy and ANGLE is largely the work of **Akihiko Odaki**.

## License

This repository's own files (scripts, workflows, docs) are under the [MIT License](LICENSE).

The patches in [`patches/`](patches/) modify upstream code and are under the license of the project they apply to, as are the built binaries: QEMU GPL-2.0, virglrenderer and libepoxy MIT, ANGLE BSD-3-Clause. A binary distribution of QEMU must therefore follow GPL-2.0, including offering the corresponding source (the pinned upstream refs plus these patches).
