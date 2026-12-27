# MacDosEmu — X8A7 for macOS

MacDosEmu is the native macOS home for the X8A7-6432 project. It is a real AppKit application, not a browser window or Safari wrapper.

## Current foundation

- Native macOS AppKit application targeting macOS 10.15 Catalina and later.
- Rust machine core called directly by the AppKit front end through a C ABI.
- 512 MiB guest RAM allocation with bounds-checked byte reads/writes and reset clearing.
- A Rust hardware registry that reports CPU, RAM, and virtual-disk readiness to the native UI.
- Native RAM inspector for reading 16 guest bytes at a hexadecimal address.
- Tiny interpreted guest bring-up program that writes to the virtual console and halts.
- File-backed virtual disk image controller with real 512-byte sector-0 reads and writes.
- Native disk controls to create a 16 MiB image or attach an existing image.
- Disk monitor counters report bytes actually read and written by the Rust backend.
- Custom, locally drawn retro-computer app icon.

This remains an emulator foundation, not a claim that a complete PC or operating system can boot. The instruction set is deliberately small; disk I/O is currently exercised through the native test controls rather than guest CPU instructions.

## Requirements

- macOS 10.15 or later
- Xcode Command Line Tools (Swift compiler, Apple SDK, and `sips`)
- Rust toolchain with the `x86_64-apple-darwin` target

No Homebrew, browser runtime, or third-party UI framework is required.

## Build

From the repository root:

```sh
rustup target add x86_64-apple-darwin
bash scripts/build-macos.sh
open build/MacDosEmu.app
```

The app is built for Intel Macs. The Rust core can also be tested independently:

```sh
cargo test --manifest-path core-rust/Cargo.toml
```

## First-run behavior

Press **Power On** to execute the built-in guest program. Guest output appears in the console. **Single Step** executes one guest instruction, and **Reset** clears guest RAM and restarts the CPU state while leaving an attached disk image intact.

Under **Storage Device**, choose **Create / Attach Disk…**. A new image is created as a 16 MiB file; an existing image can be attached for read/write access. **Write Test Sector** writes a recognizable marker to sector 0, and **Read Sector** reads the same 512-byte sector back and displays a preview. The read/written byte counters are updated only after successful backend I/O.

The disk image is an ordinary file selected by the user. The emulator does not scan or modify unrelated host disks.

## Project layout

- `Sources/MacDosEmu/main.swift` — native AppKit interface and disk controls
- `Sources/MacDosEmu/x8a7.h` — C ABI shared with Rust
- `core-rust/` — X8A7 interpreter, guest RAM, and virtual disk backend
- `scripts/build-macos.sh` — creates the .app bundle
- `Sources/MacDosEmu/make-icon.swift` — draws the app icon without external assets
- `docs/ISA.md` — current minimal instruction encoding

## Current limitations

The current guest instruction set supports console character output and halt only. Guest-addressable disk commands, general registers, guest-addressable device bus operations, graphics, keyboard input, and compatibility modes are not implemented yet. The disk monitor measures actual virtual-image I/O initiated through the app's storage controls; it does not claim to monitor arbitrary host-drive activity.
