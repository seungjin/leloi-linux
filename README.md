# LeLoi Linux

**LeLoi Linux** is a custom, container-native [bootc](https://containers.github.io/bootc/)-based Linux distribution tailored for the **ThinkPad P14s Gen 6 AMD** (code-named *LeLoi*). It provides a developer-centric, immutable, and fully reproducible environment based on Fedora 45.

## 🚀 Overview

LeLoi Linux leverages the power of `bootc` to manage the operating system as a container image. This allows for transactional updates, easy rollbacks, and a consistent environment across multiple machines or reinstalls.

- **Base OS:** Fedora 45 (via `quay.io/fedora/fedora-bootc:45`)
- **Desktop:** [niri](https://github.com/YaLTeR/niri), a scrollable-tiling Wayland compositor
- **Philosophy:** Immutable core, containerized workloads, and hardware-optimized defaults.

## ✨ Key Features

- **Immutable & Atomic:** OS updates are delivered as container images, ensuring atomicity and easy rollbacks via `bootc`.
- **Advanced Storage:** Btrfs with the subvolumes `/` (`root`), `/var` (`var`) and `/var/home` (`var_home`) on a LUKS2-encrypted partition, configured by the kickstart in `config.toml`.
- **Hardware-optimized Keymap:** US Colemak on the virtual console (`vconsole.keymap` karg, `vconsole.conf`), under Xorg, and via `XKBOPTIONS=ctrl:nocaps`.
- **Developer First:** Pre-loaded with essential tools like Emacs, Zsh, Podman/Buildah, KVM/QEMU/libvirt, git, and a set of prebuilt binaries (`niri`, `fish`, `nu`, `hx`, `rg`, `eza`, `bandwhich`, `tuigreet`, …) shipped in `rootfs/usr/local/bin`.
- **Security Hardened:**
  - Uses `sudo-rs` for privilege escalation, with a narrow `NOPASSWD` allowlist in `rootfs/etc/sudoers.d/seungjin`.
  - Root account locked by the installer kickstart (`rootpw --lock`).
  - Firewalld enabled.
  - PackageKit and its offline-update service are masked; `systemd-remount-fs` is disabled (bootc manages the root filesystem).
- **Tuned for Daily Use:** Daily `bootc update` via a timer, lid-close hibernate via `logind.conf.d`, and lid wakeup disabled at boot.
- **Modern Stack:** `dnf5` with `fastestmirror=1`, and `systemd-sysusers` for declarative user management.

## 💻 Hardware Specifications

Designed and optimized for the [ThinkPad P14s Gen 6 AMD](https://psref.lenovo.com/Product/ThinkPad/ThinkPad_P14s_Gen_6_AMD):

- **CPU:** AMD Ryzen™ AI 9 HX PRO 370
- **Display:** 14" WUXGA (1920 × 1200) IPS, 400nits, 60Hz
- **Memory:** 64GB LPDDR5x-7500
- **Keymap:** US Colemak (Software-level optimization)

## 🏗️ Project Architecture

The project uses a two-layer build strategy to optimize build times and separation of concerns:

1.  **Base Image (`ghcr.io/seungjin/leloi-linux-base`):** `Containerfile-base` on top of `fedora-bootc:45`. Installs the desktop stack, `NetworkManager`, `linux-firmware` and `initial-setup`, masks PackageKit, and ships `rootfs/usr/lib/os-release`.
2.  **Final Image (`ghcr.io/seungjin/leloi-linux`):** `Containerfile` on top of the base image. Applies the package lists and the `rootfs/` overlay described below.

### Package lists

`rootfs/usr/local/share/bootc/` holds the package lists for the final image:

- `packages-core` — base system utilities.
- `packages-desktop` — desktop, Wayland, and XDG portal packages.
- `packages-dev-virt` — development and virtualization tooling.
- `packages-extra` — optional extras (currently empty).
- `packages-removed` — packages removed from the base image.

`Containerfile` installs each list in its own `RUN` layer, so editing one category only invalidates the layers after it.

### Overlay (`rootfs/`)

`rootfs/` is copied verbatim onto `/` in the final image (`COPY ./rootfs/ /`). It contains:

**Configuration (`etc/`)**

- `etc/X11/xorg.conf.d/00-keyboard.conf` — US Colemak Xorg keymap.
- `etc/default/keyboard` — `XKBOPTIONS="ctrl:nocaps"`.
- `etc/skel/leloi-bootc` — shell prompt snippet for new users.
- `etc/sudoers.d/seungjin` — narrow `NOPASSWD` allowlist for `seungjin` (`vpn-seungjin`, `tuned-adm`, LED brightness).
- `etc/systemd/logind.conf.d/lid-switch.conf` — lid-close hibernate policy.
- `etc/systemd/system/disable-lid-wake.service` — disables lid wakeup at boot.
- `etc/systemd/user/niri.service`, `etc/systemd/user/niri-shutdown.target` — user-level niri session units.
- `etc/sysusers.d/clevis.conf`, `etc/sysusers.d/vnstat.conf` — declarative system users.
- `etc/vconsole.conf` — virtual console keymap and font (`us-colemak`, `eurlatgr.psfu`).
- `etc/vnstat.conf`, `etc/vnstat.conf-sample` — vnstat configuration.
- `etc/xdg/autostart/kime.desktop` — KIME input method autostart.
- `etc/yum.repos.d/librewolf.repo` — LibreWolf package repository.

**System integration (`usr/lib/`)**

- `usr/lib/bootc/kargs.d/20-colemak.toml` — kernel arguments (`vconsole.keymap=us-colemak`).
- `usr/lib/os-release` — LeLoi bootc release metadata.
- `usr/lib/ostree/auth.json` — registry auth placeholder for `ghcr.io/seungjin/leloi-linux`.
- `usr/lib/systemd/system-preset/99-my-systemd.preset` — systemd preset hook.
- `usr/lib/systemd/system/bootc-fetch.service`, `bootc-fetch.timer` — daily `bootc update` (`12:30`, persistent).
- `usr/lib/systemd/system/firstboot-setup.service` — first-boot setup invoking `/usr/local/bin/firstboot-setup`.
- `usr/lib/systemd/system/set-colemak-keymap.service` — forces `us-colemak` on the virtual console.

**Prebuilt binaries and scripts (`usr/local/bin/`)**

- `bandwhich` (0.23.1) — terminal bandwidth monitor.
- `coreutils` (uutils 0.13.0, multi-call) — Rust coreutils.
- `eza` — modern `ls` replacement.
- `fish` (4.8.1) — shell.
- `hx` (Helix 25.07.1) — modal text editor.
- `mouseless` (0.4.0) — keyboard-driven mouse control.
- `niri` (26.12) — scrollable-tiling Wayland compositor.
- `nu` (0.118.0) — Nushell.
- `rg` (ripgrep 15.2.0) — recursive search.
- `tuigreet` — greetd TUI login greeter.
- `niri-session` — POSIX shell wrapper that launches niri via the systemd user session.
- `firstboot-setup` — shell script stub invoked by `firstboot-setup.service`.

Refresh the prebuilt binaries from the local `PATH` with `just pre`.

**Package lists and desktop integration (`usr/local/share/`)**

- `usr/local/share/bootc/packages-{core,desktop,dev-virt,extra,removed}` — dnf package lists consumed by `Containerfile`.
- `usr/local/share/applications/rs.bxt.niri.desktop` — hidden niri application entry for desktop integration.
- `usr/local/share/icons/hicolor/{256x256,scalable}/apps/niri.{png,svg}` — niri application icons.
- `usr/local/share/wayland-sessions/niri.desktop` — niri Wayland session entry.
- `usr/local/share/xdg-desktop-portal/niri-portals.conf` — XDG desktop portal backend preferences.

## 🛠️ Getting Started

This project uses `just` as a command runner.

### Prerequisites
- `podman`
- `buildah`
- `just`
- `bootc-image-builder` (run via podman)
- `skopeo` and `jq` (used by `just build-base` and `just build-final` to find the latest tag)
- `gomplate` (only for the legacy `render-ks` recipe)

### 1. Build the Images

You can build and push the images to GHCR using the following shortcuts:

- **Build Base Image:**
  ```bash
  just build-base  # Increments version, builds, and pushes ghcr.io/seungjin/leloi-linux-base
  ```
- **Build Final Image:**
  ```bash
  just build-final  # Increments version, builds, and pushes ghcr.io/seungjin/leloi-linux
  ```
- **Build the base locally, without pushing:**
  ```bash
  just build-foo  # Tags the result as leloi-linux-base:daily
  ```

### 2. Generate Bootable Media (ISO)

To generate a bare-metal installation ISO:

- **From the final image (local build):**
  ```bash
  just build2  # Builds final image and then generates ISO
  ```
- **ISO Only (using base image):**
  ```bash
  just build iso
  ```
The output ISO will be placed in the `./output` directory.

### 3. Apply Updates to a Running System

If you are already running LeLoi Linux, you can "push" your local changes to your system:
```bash
just apply  # Saves local image, loads it into system storage, and performs 'bootc switch'
```

### 4. Utilities

```bash
just list image  # List local base and final images
just pre         # Refresh prebuilt binaries in rootfs/usr/local/bin from PATH
just clean       # Reset the ./output directory
just render-ks   # Render the standalone kickstart from ks.cfg.template
```

## 📁 Project Structure

- `Containerfile-base`: The Fedora 45 bootc + niri foundation.
- `Containerfile`: The final layer with extra packages and personal tweaks.
- `rootfs/`: Overlay files (systemd units, configs, static binaries) copied into the image.
- `config.toml`: `bootc-image-builder` customizations. Contains the actual installer kickstart (btrfs subvolumes, LUKS2, locked root) and disables Anaconda's Users module.
- `ks.cfg.template`: A standalone kickstart template, rendered with `just render-ks` via `gomplate` and an untracked `.secrets` file (LUKS passphrase).
- `justfile`: Automation logic for the entire lifecycle.
- `scripts/`: Helper snippets for authselect and user configuration.
- `.flow/`: Image build/publish logic shared by the self-hosted CI and root `justfile`.
- `output/`: Generated ISOs and manifests (gitignored).
- `LICENSE-MIT`, `LICENSE-APACHE`: Dual-license texts.

## 🔁 CI

There are no GitHub Actions. Builds are run by a self-hosted CI named `.flow`, which invokes `.flow/build.just` and `.flow/build-base.just`. Both import the shared `.flow/publish.just` logic, and the root `justfile` loads them as `flow-final` / `flow-base` modules for `just build-final` and `just build-base`, so local and CI builds share one buildah/skopeo implementation. A push to GHCR only happens when the image layers actually changed.

## 📝 License

This project is dual-licensed under either of the following, at your option:

- **MIT License** — see [`LICENSE-MIT`](LICENSE-MIT)
- **Apache License, Version 2.0** — see [`LICENSE-APACHE`](LICENSE-APACHE)

SPDX-License-Identifier: `MIT OR Apache-2.0`

---
*Last Updated: December 2026*
