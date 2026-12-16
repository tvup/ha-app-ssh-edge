#!/usr/bin/env bash
export PS1="\[\e[0;32m\][\h \W]\$ \[\e[m\]"
{{ if .supervisor_socket -}}
export SUPERVISOR_SOCKET={{ .supervisor_socket }}
{{ end -}}
{{ if .supervisor_token -}}
export SUPERVISOR_TOKEN={{ .supervisor_token }}
{{ end }}
ha banner
# shellcheck disable=SC1090
source <(ha completion bash)
