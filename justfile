set shell := ["bash", "-euo", "pipefail", "-c"]

# Image build/publish logic lives in .flow/ and is shared with the Flow CI
mod flow-base ".flow/build-base.just"
mod flow-final ".flow/build.just"

# List available recipes
default:
    @just --list

# List local LeLoi images (base and final)
list *args:
    #!/usr/bin/env python3
    import datetime
    import json
    import subprocess
    import sys

    args = "{{ args }}".split()
    if args and args[0] != "image":
        sys.exit(f"Unknown command: {args[0]}")

    repos = (
        "ghcr.io/seungjin/leloi-linux",
        "ghcr.io/seungjin/leloi-linux-base",
    )
    images = []
    for repo in repos:
        result = subprocess.run(
            ["podman", "image", "list", "--format", "json", repo],
            capture_output=True,
            text=True,
        )
        if result.returncode == 0 and result.stdout.strip():
            images.extend(json.loads(result.stdout))

    if not images:
        print("No local LeLoi images found.")
        sys.exit(0)

    print(f"{'REPOSITORY':<36} {'TAG':<12} {'IMAGE ID':<14} {'CREATED':<16} {'SIZE'}")
    for info in images:
        names = info.get("Names") or []
        if not names:
            continue
        repository, tag = names[0].rsplit(":", 1)
        image_id = info["Id"][:12]
        created_ago = (
            datetime.datetime.now(datetime.timezone.utc)
            - datetime.datetime.fromtimestamp(info["Created"], datetime.timezone.utc)
        )
        if created_ago.days == 0:
            created_str = f"{int(created_ago.total_seconds() // 3600)} hours ago"
        else:
            created_str = f"{created_ago.days} days ago"
        size = f"{info['Size'] / 1_000_000_000:.2f} GB"
        print(
            f"{repository:<36} {tag:<12} {image_id:<14} {created_str:<16} {size}"
        )

# Refresh prebuilt binaries in rootfs/usr/local/bin from PATH
pre:
    #!/usr/bin/env python3
    import os
    import shutil
    import sys
    from pathlib import Path

    binaries = [
        "bandwhich",
        "coreutils",
        "eza",
        "fish",
        "hx",
        "mouseless",
        "niri",
        "nu",
        "rg",
        "tuigreet",
    ]

    dst_dir = Path("{{ justfile_directory() }}") / "rootfs/usr/local/bin"
    dst_dir.mkdir(parents=True, exist_ok=True)

    missing = []
    for name in binaries:
        src = shutil.which(name)
        if src is None:
            missing.append(name)
            continue
        dst = dst_dir / name
        src = Path(src)
        if dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime:
            print(f"up to date: {name}")
            continue
        tmp = dst_dir / f".{name}.tmp"
        shutil.copyfile(src, tmp)
        tmp.chmod(0o755)
        os.replace(tmp, dst)
        print(f"copied {name}")

    if missing:
        print("not found in PATH: " + ", ".join(missing), file=sys.stderr)
        sys.exit(1)

# Build an installation ISO from an image with bootc-image-builder
_iso image rootfs:
    mkdir -p "{{ justfile_directory() }}/output"
    sudo podman run --rm -it --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "{{ justfile_directory() }}/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        -v "{{ justfile_directory() }}/config.toml:/config.toml:ro" \
        quay.io/centos-bootc/bootc-image-builder:latest \
        --type iso \
        --chown 1000:1000 \
        --rootfs "{{ rootfs }}" \
        "{{ image }}"

# Build bootable media from the base image (usage: just build iso)
build *args:
    #!/usr/bin/env bash
    set -euo pipefail
    case "${1:-}" in
        iso)
            just --justfile "{{ justfile_directory() }}/justfile" \
                _iso "ghcr.io/seungjin/leloi-linux-base:latest" btrfs
            ;;
        *)
            echo "Usage: just build iso" >&2
            exit 1
            ;;
    esac

# Build the base image locally as leloi-linux-base:daily (no push)
build-foo:
    podman build -f Containerfile-base -t leloi-linux-base:daily .

# Build the final image locally and generate an ISO
build2: _build-local && (_iso "localhost/leloi-linux" "overlay")

# Build the final image locally
_build-local:
    sudo podman build -t leloi-linux .

# Reset the generated output directory
clean:
    rm -rf "{{ justfile_directory() }}/output"
    mkdir -p "{{ justfile_directory() }}/output"

# Build, tag, and push the base image (ghcr.io/seungjin/leloi-linux-base)
build-base: (flow-base::base-image "text")

# Build, tag, and push the final image (ghcr.io/seungjin/leloi-linux)
build-final: (flow-final::base-image "text")

# Apply the latest local image to the running system (bootc switch)
apply:
    #!/usr/bin/env bash
    set -euo pipefail

    ver=$(podman image ls ghcr.io/seungjin/leloi-linux --format '{{{{.Tag}}' \
        | grep -E '^[0-9]+$' | sort -n | tail -1 || true)
    if [[ -z "$ver" ]]; then
        echo "No numeric ghcr.io/seungjin/leloi-linux tag found locally." >&2
        exit 1
    fi

    sudo skopeo copy "docker://ghcr.io/seungjin/leloi-linux:${ver}" \
        "containers-storage:ghcr.io/seungjin/leloi-linux:${ver}"
    sudo bootc switch --transport containers-storage \
        "ghcr.io/seungjin/leloi-linux:${ver}"

# Render standalone kickstart from template (requires gomplate and .secrets)
render-ks:
    gomplate -d secrets=.secrets?type=application/x-env -f ks.cfg.template -o ks.cfg
