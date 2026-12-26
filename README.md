# MacDosEmu — X8A7 for macOS

MacDosEmu is the native macOS home for the X8A7-6432 project. It is a real AppKit application, not a browser window or Safari wrapper.

## First milestone

- Native macOS app bundle targeting macOS 10.15 Catalina and later.
- Rust static-library core, called directly by the AppKit front end through a small C ABI.
- A tiny interpreted X8A7 guest program that writes a boot message to the virtual text console and halts.
- Custom, locally drawn retro-computer app icon.
- Build script that creates `build/MacDosEmu.app`.

This is a foundation, not a claim that a complete PC or operating system can boot yet. The first guest program is deliberately small so the CPU execution path can be tested end to end.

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

Press **Power On**. The Rust CPU interpreter executes the built-in guest program one instruction at a time. Guest output appears in the app's console. **Reset** returns the virtual machine to its initial state.

## Project layout

- `Sources/MacDosEmu/main.swift` — native AppKit interface
- `Sources/MacDosEmu/x8a7.h` — C ABI shared with Rust
- `core-rust/` — X8A7 interpreter and guest bring-up program
- `scripts/build-macos.sh` — creates the .app bundle
- `scripts/make-icon.swift` — draws the app icon without external assets
- `docs/ISA.md` — current minimal instruction encoding

## Current limitations

The initial core supports a deliberately tiny bring-up instruction set (console character output and halt). RAM allocation, general registers, memory bus, disk controller, graphics, keyboard input, and compatibility modes are future milestones. The app must not present these unfinished devices as working.
