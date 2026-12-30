# Shared image build/publish logic for the Flow CI entrypoints and the root justfile.

# Build, tag, and push an image (kind is "base" or "final"; output is "json" or "text")
_publish kind output:
    #!/usr/bin/env bash
    set -euo pipefail

    # just runs recipes from the justfile directory; this file lives in .flow/
    cd ..

    case "{{ kind }}" in
        base)
            repo=ghcr.io/seungjin/leloi-linux-base
            containerfile=Containerfile-base
            base_image=quay.io/fedora/fedora-bootc:45
            build_flags=(--format docker --layers --pull)
            ;;
        final)
            repo=ghcr.io/seungjin/leloi-linux
            containerfile=Containerfile
            base_image=ghcr.io/seungjin/leloi-linux-base:latest
            build_flags=(--format docker --layers --no-cache)
            ;;
        *)
            echo "Unknown image kind: {{ kind }}" >&2
            exit 1
            ;;
    esac

    tags=$(skopeo list-tags "docker://$repo")
    latest_tag=$(jq -r '.Tags[]?' <<< "$tags" \
        | grep -E '^[0-9]+(\.[0-9]+)*$' | sort -V | tail -1 || true)

    if [[ -z "$latest_tag" ]]; then
        new_tag=1
    else
        IFS='.' read -ra parts <<< "$latest_tag"
        last_index=$((${#parts[@]} - 1))
        parts[$last_index]=$((parts[$last_index] + 1))
        new_tag=$(IFS=.; echo "${parts[*]}")
    fi

    base_version=$(skopeo inspect "docker://$base_image" \
        | jq -r '.Labels["org.opencontainers.image.version"]')
    if [[ -z "$base_version" || "$base_version" == "null" ]]; then
        echo "Could not determine version label of $base_image" >&2
        exit 1
    fi

    temp_tag="localhost/${repo##*/}:${new_tag}-temp"
    buildah bud "${build_flags[@]}" \
        --build-arg "VERSION=${base_version}+${new_tag}" \
        -f "$containerfile" -t "$temp_tag" >&2

    if [[ -n "$latest_tag" ]]; then
        local_layers=$(skopeo inspect --format '{{{{.Layers}}' \
            "containers-storage:$temp_tag")
        remote_layers=$(skopeo inspect --format '{{{{.Layers}}' \
            "docker://$repo:$latest_tag")
        if [[ "$local_layers" == "$remote_layers" ]]; then
            buildah rmi "$temp_tag" >&2
            if [[ "{{ output }}" == "json" ]]; then
                echo '[{"result": "No image pushed"}]'
            else
                echo "No newer image created."
                echo "Current latest is $repo:$latest_tag."
            fi
            exit 0
        fi
    fi

    if [[ -n "${CONTAINER_REPO_PASSWORD:-}" ]]; then
        skopeo login "$CONTAINER_REPO" \
            -u "$CONTAINER_REPO_USERNAME" \
            -p "$CONTAINER_REPO_PASSWORD" >&2
    fi

    buildah tag "$temp_tag" "$repo:$new_tag"
    buildah rmi "$temp_tag" >&2
    buildah push "$repo:$new_tag" >&2
    skopeo copy "docker://$repo:$new_tag" "docker://$repo:latest" >&2

    if [[ "{{ output }}" == "json" ]]; then
        echo "[{\"result\": \"New image: $repo:$new_tag\"}]"
    else
        echo "$repo:$new_tag created"
    fi
