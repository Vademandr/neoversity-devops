#!/usr/bin/env bash

# DevOps tools installer for Ubuntu and Debian
set -euo pipefail

SKIP_DOCKER=false

# Optional test mode
if [[ $# -gt 1 ]]; then
    echo "Usage: $0 [--skip-docker]"
    exit 1
fi

if [[ $# -eq 1 ]]; then
    if [[ "$1" == "--skip-docker" ]]; then
        SKIP_DOCKER=true
    else
        echo "Unknown argument: $1"
        exit 1
    fi
fi

# Check operating system
if [[ ! -f /etc/os-release ]]; then
    echo "Error: Cannot identify Linux distribution."
    exit 1
fi

. /etc/os-release

if [[ "$ID" != "ubuntu" && "$ID" != "debian" ]]; then
    echo "Error: Ubuntu or Debian is required."
    exit 1
fi

# Configure sudo
if [[ $EUID -eq 0 ]]; then
    SUDO=()
else
    SUDO=(sudo)
fi

echo "=== DevOps Tools Installer ==="

# Check if an APT package is installed
is_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null |
        grep -qx "install ok installed"
}

# Configure official Docker repository
setup_docker_repo() {
    echo "[SETUP] Docker repository"

    "${SUDO[@]}" apt-get update

    "${SUDO[@]}" apt-get install -y \
        ca-certificates curl

    "${SUDO[@]}" install -m 0755 \
        -d /etc/apt/keyrings

    "${SUDO[@]}" curl -fsSL \
        "https://download.docker.com/linux/$ID/gpg" \
        -o /etc/apt/keyrings/docker.asc

    "${SUDO[@]}" chmod a+r \
        /etc/apt/keyrings/docker.asc

    local arch
    arch=$(dpkg --print-architecture)

    echo "deb [arch=$arch signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$ID $VERSION_CODENAME stable" |
        "${SUDO[@]}" tee \
        /etc/apt/sources.list.d/docker.list >/dev/null

    "${SUDO[@]}" apt-get update
}

# Install Docker and Docker Compose
install_docker() {
    local packages=()
    local official_repo_needed=false

    if is_installed docker-ce; then
        echo "[OK] Docker Engine already installed."
    elif is_installed docker.io; then
        echo "[OK] Ubuntu/Debian Docker already installed."
    else
        echo "[INSTALL] Docker Engine"
        packages+=(docker-ce docker-ce-cli containerd.io)
        official_repo_needed=true
    fi

    if is_installed docker-compose-plugin ||
       is_installed docker-compose-v2; then
        echo "[OK] Docker Compose already installed."
    elif is_installed docker.io; then
        echo "[INSTALL] Docker Compose"
        packages+=(docker-compose-v2)
    else
        echo "[INSTALL] Docker Compose"
        packages+=(docker-compose-plugin)
        official_repo_needed=true
    fi

    if [[ ${#packages[@]} -gt 0 ]]; then
        if [[ "$official_repo_needed" == true &&
              ! -f /etc/apt/sources.list.d/docker.list ]]; then
            setup_docker_repo
        else
            "${SUDO[@]}" apt-get update
        fi

        "${SUDO[@]}" apt-get install -y \
            "${packages[@]}"
    fi
}

# Check Python version
python_ok() {
    python3 -c '
import sys
sys.exit(0 if sys.version_info >= (3, 9) else 1)
' 2>/dev/null
}

# Install Python, pip and venv
install_python() {
    local packages=()

    if python_ok; then
        echo "[OK] Python 3.9+ already installed."
    else
        echo "[INSTALL] Python"
        packages+=(python3)
    fi

    if ! is_installed python3-pip; then
        echo "[INSTALL] pip"
        packages+=(python3-pip)
    else
        echo "[OK] pip already installed."
    fi

    if ! is_installed python3-venv; then
        echo "[INSTALL] Python venv"
        packages+=(python3-venv)
    else
        echo "[OK] Python venv already installed."
    fi

    if [[ ${#packages[@]} -gt 0 ]]; then
        "${SUDO[@]}" apt-get update
        "${SUDO[@]}" apt-get install -y \
            "${packages[@]}"
    fi

    if ! python_ok; then
        echo "Error: Python 3.9+ is required."
        exit 1
    fi
}

# Install Django using pip
install_django() {
    VENV_DIR="$HOME/.dev-tools-venv"

    if python3 -m django --version &>/dev/null; then
        echo "[OK] Django already installed."
        DJANGO_PYTHON="python3"
        return
    fi

    if [[ ! -x "$VENV_DIR/bin/python" ]]; then
        echo "[CREATE] Python virtual environment"
        python3 -m venv "$VENV_DIR"
    fi

    DJANGO_PYTHON="$VENV_DIR/bin/python"

    if "$DJANGO_PYTHON" -m django --version &>/dev/null; then
        echo "[OK] Django already installed."
    else
        echo "[INSTALL] Django using pip"
        "$DJANGO_PYTHON" -m pip install Django
    fi
}

# Main execution
if [[ "$SKIP_DOCKER" == true ]]; then
    echo "[SKIP] Docker installation (test mode)"
else
    install_docker
fi

install_python
install_django

# Show installed versions
echo "=== Installation Summary ==="

if [[ "$SKIP_DOCKER" == false ]]; then
    docker --version
    docker compose version

    if docker info &>/dev/null; then
        echo "[OK] Docker Engine is accessible."
    else
        echo "[WARNING] Docker Engine is not accessible."
    fi
fi

python3 --version
"$DJANGO_PYTHON" -m django --version

echo "=== Installation completed ==="
