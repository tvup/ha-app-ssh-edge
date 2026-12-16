#!/usr/bin/env bash
# ==============================================================================
# Hold tilføjelsen opdateret:
#   1. Hent base-image og HA CLI-version fra upstream home-assistant/app-ssh
#   2. Byg imaget (nyeste OpenSSH fra edge + nyeste stable-pakker)
#   3. Skriv alle pakkeversioner til ssh_edge/packages.lock
#   4. Er noget ændret: hæv version i config.yaml, så Home Assistant ser en
#      ny version. Selve commit og push sker i workflowen.
# Skriver en commit-besked til $COMMIT_MSG_FILE, hvis der er ændringer.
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

# --- 1. Upstream base-image og CLI ---------------------------------------------
upstream=$(curl -fsSL "${UPSTREAM}")
up_from=$(grep -m1 '^ARG BUILD_FROM=' <<<"${upstream}")
up_cli=$(grep -m1 '^ARG CLI_VERSION=' <<<"${upstream}")
[[ -n "${up_from}" && -n "${up_cli}" ]] || { echo "Kunne ikke læse upstream Dockerfile" >&2; exit 1; }

cur_from=$(grep -m1 '^ARG BUILD_FROM=' "${DOCKERFILE}")
cur_cli=$(grep -m1 '^ARG CLI_VERSION=' "${DOCKERFILE}")

if [[ "${up_from}" != "${cur_from}" ]]; then
    sed -i "s|^ARG BUILD_FROM=.*|${up_from}|" "${DOCKERFILE}"
    changes+=("Base-image: ${cur_from#*base:} -> ${up_from#*base:}")
fi
if [[ "${up_cli}" != "${cur_cli}" ]]; then
    sed -i "s|^ARG CLI_VERSION=.*|${up_cli}|" "${DOCKERFILE}"
    changes+=("HA CLI: ${cur_cli#*=} -> ${up_cli#*=}")
fi

# --- 2. Byg ----------------------------------------------------------------------
docker build --pull --no-cache -t "${IMAGE}" "${APP}"

# --- 3. Pakkeliste -----------------------------------------------------------------
had_lock=false
[[ -f "${LOCK}" ]] && had_lock=true
docker run --rm --entrypoint /bin/sh "${IMAGE}" -c 'apk info -v' | LC_ALL=C sort > "${LOCK}.new"
[[ -s "${LOCK}.new" ]] || { echo "Tom pakkeliste" >&2; exit 1; }

if ${had_lock}; then
    # Sammenlign som mængder (uafhængigt af sorteringsrækkefølge):
    # "< " = kun i gammel liste, "> " = kun i ny
    pkg_diff=$(LC_ALL=C comm -3 <(LC_ALL=C sort "${LOCK}") "${LOCK}.new" \
        | sed -e 's/^\t/> /' -e t -e 's/^/< /')
    if [[ -n "${pkg_diff}" ]]; then
        # Vis som "navn: gammel -> ny" ud fra de fjernede/tilføjede linjer
        summary=$(awk '
            function split_pkg(s,   m) { if (match(s, /-[0-9][^-]*-r[0-9]+$/)) { name=substr(s,1,RSTART-1); ver=substr(s,RSTART+1) } else { name=s; ver="" } }
            /^< / { split_pkg(substr($0,3)); old[name]=ver }
            /^> / { split_pkg(substr($0,3)); new[name]=ver }
            END {
                for (n in new) if (!(n in old) || old[n] != new[n]) print "  " n ": " ((n in old) ? old[n] : "(ny)") " -> " new[n]
                for (n in old) if (!(n in new)) print "  " n ": " old[n] " -> (fjernet)"
            }' <<<"${pkg_diff}" | sort)
        changes+=("Pakker:"$'\n'"${summary}")
    fi
fi
mv "${LOCK}.new" "${LOCK}"

if ! ${had_lock}; then
    printf 'Tilføj packages.lock (pakkeversioner i imaget)\n' > "${COMMIT_MSG_FILE}"
    echo "Første pakkeliste oprettet; ingen versionsændring."
    exit 0
fi

if [[ ${#changes[@]} -eq 0 ]]; then
    echo "Ingen ændringer."
    rm -f "${COMMIT_MSG_FILE}"
    exit 0
fi

# --- 4. Ny version ----------------------------------------------------------------
# Format: <OpenSSH major.minor>.0-edge.<n>; n nulstilles, når OpenSSH skifter.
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
    echo "Automatisk opdatering til ${new_version}"
    echo
    printf '%s\n' "${changes[@]}"
} > "${COMMIT_MSG_FILE}"
cat "${COMMIT_MSG_FILE}"
