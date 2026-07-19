#!/usr/bin/env bash
#
# fooocus-lambda.sh — bootstrap Fooocus on a fresh Lambda A10 instance,
# then run it with console output attached and an SSH tunnel for the UI.
#
# Created by AI Sloperator (http://www.aisloperator.com/) and Claude Fable 5 High
# on 2026-07-19. Currently UNTESTED — review before relying on it.
#
# Usage:  ./fooocus-lambda.sh <instance-ip>
#
# After it starts, open http://localhost:7865 in your local browser.
# Ctrl-C in this terminal stops Fooocus and closes the tunnel.

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <instance-ip>" >&2
    exit 1
fi

IP="$1"
SSH_USER="ubuntu"
PORT=7865
SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30)

echo "==> Waiting for SSH on ${IP}..."
until ssh "${SSH_OPTS[@]}" -o ConnectTimeout=5 "${SSH_USER}@${IP}" true 2>/dev/null; do
    sleep 5
    echo "    still waiting..."
done

echo "==> Installing Fooocus on ${IP} (this takes a few minutes)..."
ssh "${SSH_OPTS[@]}" "${SSH_USER}@${IP}" 'bash -s' <<'REMOTE'
set -euo pipefail

# --- Clone (skip if already present, so the script is re-runnable) ---
if [[ ! -d ~/Fooocus ]]; then
    git clone https://github.com/lllyasviel/Fooocus.git ~/Fooocus
fi
cd ~/Fooocus

# --- Virtualenv + base requirements ---
if [[ ! -d fooocus_env ]]; then
    python3 -m venv fooocus_env
fi
source fooocus_env/bin/activate
pip install --upgrade pip -q
pip install -r requirements_versions.txt -q

# --- Pin the deps that drift too new for gradio 3.41 ---
pip install -q \
    "fastapi==0.104.1" \
    "starlette==0.27.0" \
    "pydantic==2.4.2" \
    "pydantic_core==2.10.1"

# --- Disable gradio's flaky localhost self-check (url_ok -> always True) ---
NETWORKING_FILE=$(python - <<'PY'
import gradio.networking, inspect
print(inspect.getsourcefile(gradio.networking))
PY
)
if ! grep -q 'return True  # patched: self-check disabled' "$NETWORKING_FILE"; then
    # Insert "return True" as the first statement of url_ok()
    sed -i '/^def url_ok(/a\    return True  # patched: self-check disabled' "$NETWORKING_FILE"
    echo "Patched url_ok() in $NETWORKING_FILE"
else
    echo "url_ok() already patched"
fi

echo "Setup complete."
REMOTE

echo "==> Setup done. Starting Fooocus with tunnel on localhost:${PORT}..."
echo "    Open http://localhost:${PORT} in your browser once the model finishes loading."
echo "    (First run downloads ~7 GB of models — watch the console below.)"
echo

# Final session: tunnel + foreground launch. -t gives us a TTY so Ctrl-C
# propagates and kills Fooocus on the remote end, not just the ssh client.
exec ssh "${SSH_OPTS[@]}" -t \
    -L "${PORT}:localhost:${PORT}" \
    "${SSH_USER}@${IP}" \
    "cd ~/Fooocus && source fooocus_env/bin/activate && python launch.py --port ${PORT}"
