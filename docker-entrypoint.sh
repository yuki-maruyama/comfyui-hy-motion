#!/usr/bin/env bash
set -euo pipefail

COMFY_DIR="${COMFY_DIR:-/opt/ComfyUI}"

NGINX_PORT="${NGINX_PORT:-8188}"
COMFY_PORT="${COMFY_PORT:-8189}"
LISTEN="${LISTEN:-127.0.0.1}"

BASIC_AUTH_ENABLED="${BASIC_AUTH_ENABLED:-1}"
BASIC_AUTH_REALM="${BASIC_AUTH_REALM:-ComfyUI}"
BASIC_AUTH_USER="${BASIC_AUTH_USER:-}"
BASIC_AUTH_PASS="${BASIC_AUTH_PASS:-}"

# Sakura "artifact" dir (downloadable for a limited time)
ARTIFACT_DIR="${SAKURA_ARTIFACT_DIR:-}"

if [[ -n "${ARTIFACT_DIR}" ]]; then
  mkdir -p "${ARTIFACT_DIR}/output" "${ARTIFACT_DIR}/input"
  # Make ComfyUI output/input point to the artifact area so you can download results easily.
  for d in output input; do
    if [[ -e "${COMFY_DIR}/${d}" && ! -L "${COMFY_DIR}/${d}" ]]; then
      rm -rf "${COMFY_DIR:?}/${d}"
    fi
    ln -sfn "${ARTIFACT_DIR}/${d}" "${COMFY_DIR}/${d}"
  done
fi

# --- Configure nginx reverse proxy (with optional Basic Auth) ---
mkdir -p /etc/nginx/conf.d

AUTH_DIRECTIVES=""
if [[ "${BASIC_AUTH_ENABLED}" = "1" ]]; then
  if [[ -z "${BASIC_AUTH_USER}" || -z "${BASIC_AUTH_PASS}" ]]; then
    echo >&2 "[ERROR] BASIC_AUTH_ENABLED=1 but BASIC_AUTH_USER/BASIC_AUTH_PASS is missing."
    echo >&2 "Set BASIC_AUTH_USER and BASIC_AUTH_PASS env vars (plain text)."
    exit 1
  fi
  # Generate htpasswd file (hash stored; password remains only in env)
  htpasswd -bc /etc/nginx/.htpasswd "${BASIC_AUTH_USER}" "${BASIC_AUTH_PASS}" >/dev/null
  AUTH_DIRECTIVES=$'auth_basic "'"${BASIC_AUTH_REALM}"$'";\n        auth_basic_user_file /etc/nginx/.htpasswd;'
fi

cat > /etc/nginx/conf.d/comfyui.conf <<EOF
map \$http_upgrade \$connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen ${NGINX_PORT};
    server_name _;

    client_max_body_size 0;

    location / {
        proxy_pass http://127.0.0.1:${COMFY_PORT};
        proxy_http_version 1.1;

        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;

        proxy_read_timeout 3600;
        proxy_send_timeout 3600;

        ${AUTH_DIRECTIVES}
    }
}
EOF

# --- Launch ComfyUI in background (internal port), nginx in foreground ---
cd "${COMFY_DIR}"

python main.py --listen "${LISTEN}" --port "${COMFY_PORT}" ${COMFYUI_EXTRA_ARGS:-} &
COMFY_PID="$!"

# If comfyui dies, stop the container.
monitor() {
  while kill -0 "${COMFY_PID}" 2>/dev/null; do
    sleep 2
  done
  echo >&2 "[ERROR] ComfyUI process exited."
  exit 1
}
monitor &

exec nginx -g 'daemon off;'
