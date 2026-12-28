#!/usr/bin/env bash
# ==============================================================================
# Keep the app up to date:
#   1. Take the base image and HA CLI version from upstream home-assistant/app-ssh,
#      and the newest aicommit version from npm
#   2. Build the image (newest OpenSSH from edge + newest stable packages)
#   3. Write every package version to ssh_edge/packages.lock
#   4. If anything changed: raise version in config.yaml so Home Assistant sees
#      a new version. The workflow does the commit and push.
# Writes a commit message to $COMMIT_MSG_FILE if there are changes.
# ==============================================================================
set -euo pipefail

readonly APP=ssh_edge
readonly DOCKERFILE="${APP}/Dockerfile"
readonly CONFIG="${APP}/config.yaml"
readonly LOCK="${APP}/packages.lock"
readonly UPSTREAM="https://raw.githubusercontent.com/home-assistant/app-ssh/main/ssh/Dockerfile"
readonly IMAGE=ssh-edge-auto-update
: "${COMMIT_MSG_FILE:=/tmp/commit-msg}"

changes=()

# --- 1. Upstream base image and CLI --------------------------------------------
upstream=$(curl -fsSL "${UPSTREAM}")
up_from=$(grep -m1 '^ARG BUILD_FROM=' <<<"${upstream}")
up_cli=$(grep -m1 '^ARG CLI_VERSION=' <<<"${upstream}")
[[ -n "${up_from}" && -n "${up_cli}" ]] || { echo "Could not read upstream Dockerfile" >&2; exit 1; }

cur_from=$(grep -m1 '^ARG BUILD_FROM=' "${DOCKERFILE}")
cur_cli=$(grep -m1 '^ARG CLI_VERSION=' "${DOCKERFILE}")

if [[ "${up_from}" != "${cur_from}" ]]; then
    sed -i "s|^ARG BUILD_FROM=.*|${up_from}|" "${DOCKERFILE}"
    changes+=("Base image: ${cur_from#*base:} -> ${up_from#*base:}")
fi
if [[ "${up_cli}" != "${cur_cli}" ]]; then
    sed -i "s|^ARG CLI_VERSION=.*|${up_cli}|" "${DOCKERFILE}"
    changes+=("HA CLI: ${cur_cli#*=} -> ${up_cli#*=}")
fi

# The optional aicommit must never stop the other updates: skip it if npm is unreachable
cur_aic=$(grep -m1 '^ARG AICOMMIT_VERSION=' "${DOCKERFILE}" | cut -d= -f2)
up_aic=$(curl -fsSL https://registry.npmjs.org/@negoziator/ai-commit/latest | jq -r '.version') || up_aic=""
if [[ "${up_aic}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "${up_aic}" != "${cur_aic}" ]]; then
    sed -i "s|^ARG AICOMMIT_VERSION=.*|ARG AICOMMIT_VERSION=${up_aic}|" "${DOCKERFILE}"
    changes+=("aicommit: ${cur_aic} -> ${up_aic}")
fi

# Likewise herdr-core: skip it if its release server is unreachable
cur_hc=$(grep -m1 '^ARG HC_VERSION=' "${DOCKERFILE}" | cut -d= -f2)
up_hc=$(curl -fsSL https://releases.herdr.dev/core/latest.json | jq -r '.version') || up_hc=""
if [[ "${up_hc}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "${up_hc}" != "${cur_hc}" ]]; then
    sed -i "s|^ARG HC_VERSION=.*|ARG HC_VERSION=${up_hc}|" "${DOCKERFILE}"
    changes+=("herdr-core: ${cur_hc} -> ${up_hc}")
fi

# --- 2. Build --------------------------------------------------------------------
docker build --pull --no-cache -t "${IMAGE}" "${APP}"

# --- 3. Package list --------------------------------------------------------------
had_lock=false
[[ -f "${LOCK}" ]] && had_lock=true
docker run --rm --entrypoint /bin/sh "${IMAGE}" -c 'apk info -v' | LC_ALL=C sort > "${LOCK}.new"
[[ -s "${LOCK}.new" ]] || { echo "Empty package list" >&2; exit 1; }

if ${had_lock}; then
    # Compare as sets (independent of sort order):
    # "< " = only in the old list, "> " = only in the new one
    pkg_diff=$(LC_ALL=C comm -3 <(LC_ALL=C sort "${LOCK}") "${LOCK}.new" \
        | sed -e 's/^\t/> /' -e t -e 's/^/< /')
    if [[ -n "${pkg_diff}" ]]; then
        # Show as "name: old -> new" from the removed/added lines
        summary=$(awk '
            function split_pkg(s,   m) { if (match(s, /-[0-9][^-]*-r[0-9]+$/)) { name=substr(s,1,RSTART-1); ver=substr(s,RSTART+1) } else { name=s; ver="" } }
            /^< / { split_pkg(substr($0,3)); old[name]=ver }
            /^> / { split_pkg(substr($0,3)); new[name]=ver }
            END {
                for (n in new) if (!(n in old) || old[n] != new[n]) print "  " n ": " ((n in old) ? old[n] : "(new)") " -> " new[n]
                for (n in old) if (!(n in new)) print "  " n ": " old[n] " -> (removed)"
            }' <<<"${pkg_diff}" | sort)
        changes+=("Packages:"$'\n'"${summary}")
    fi
fi
mv "${LOCK}.new" "${LOCK}"

if ! ${had_lock}; then
    printf 'Add packages.lock (package versions in the image)\n' > "${COMMIT_MSG_FILE}"
    echo "First package list created; version unchanged."
    exit 0
fi

if [[ ${#changes[@]} -eq 0 ]]; then
    echo "No changes."
    rm -f "${COMMIT_MSG_FILE}"
    exit 0
fi

# --- 4. New version --------------------------------------------------------------
# Format: <OpenSSH major.minor>.0-edge.<n>; n resets when OpenSSH changes.
ssh_ver=$(grep -m1 -oE '^openssh-[0-9]+\.[0-9]+' "${LOCK}" | sed 's/^openssh-//')
cur_version=$(grep -m1 '^version:' "${CONFIG}" | awk '{print $2}')
if [[ "${cur_version}" == "${ssh_ver}.0-edge."* ]]; then
    n=${cur_version##*-edge.}
    new_version="${ssh_ver}.0-edge.$((n + 1))"
else
    new_version="${ssh_ver}.0-edge.1"
fi
sed -i "s|^version: .*|version: ${new_version}|" "${CONFIG}"

{
    echo "Automatic update to ${new_version}"
    echo
    printf '%s\n' "${changes[@]}"
} > "${COMMIT_MSG_FILE}"
cat "${COMMIT_MSG_FILE}"
