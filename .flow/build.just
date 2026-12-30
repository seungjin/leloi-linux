# Thin wrapper: the root justfile is the single source of truth.
default: base-image

base-image:
    #!/usr/bin/env bash
    set -euo pipefail
    export LELOI_BUILD_OUTPUT=json
    exec just --justfile "{{ justfile_directory() }}/../justfile" build-final
