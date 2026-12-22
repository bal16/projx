#!/bin/sh
# Install projx (pjx) from GitHub releases.
#
# Usage:
#   curl -fsSL https://github.com/bal16/projx/releases/latest/download/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --with-plugins
#
# Options:
#   --version <tag>   Release tag to install (default: latest release)
#   --dir <path>      Binary install directory (default: ~/.local/bin)
#   --with-plugins    Also install Noctalia and DMS plugins
#   -h, --help        Show help

set -eu

REPO="bal16/projx"
RELEASE_BASE_URL="${PROJX_RELEASE_BASE_URL:-https://github.com/${REPO}/releases/download}"
LATEST_URL="https://github.com/${REPO}/releases/latest"
VERSION=""
INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
WITH_PLUGINS=0

usage() {
  cat <<'EOF'
Install projx (pjx) from GitHub releases.

Usage:
  install.sh [options]

Options:
  --version <tag>   Release tag to install (default: latest release)
  --dir <path>      Binary install directory (default: ~/.local/bin)
  --with-plugins    Also install Noctalia and DMS plugins
  -h, --help        Show this help

Environment:
  INSTALL_DIR       Same as --dir
  PLUGIN_DIR        Plugin install directory
                    (default: ${XDG_DATA_HOME:-$HOME/.local/share}/projx/plugins)

Examples:
  curl -fsSL https://github.com/bal16/projx/releases/latest/download/install.sh | sh
  curl -fsSL https://github.com/bal16/projx/releases/latest/download/install.sh | sh -s -- --with-plugins
EOF
}

log() {
  printf '%s\n' "$*"
}

error() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version)
      [ "$#" -ge 2 ] || error "--version requires a value"
      VERSION="$2"
      shift 2
      ;;
    --version=*)
      VERSION="${1#*=}"
      shift
      ;;
    --dir)
      [ "$#" -ge 2 ] || error "--dir requires a value"
      INSTALL_DIR="$2"
      shift 2
      ;;
    --dir=*)
      INSTALL_DIR="${1#*=}"
      shift
      ;;
    --with-plugins)
      WITH_PLUGINS=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      error "unknown option: $1 (use --help)"
      ;;
  esac
done

command -v curl >/dev/null 2>&1 || error "curl is required"
command -v tar >/dev/null 2>&1 || error "tar is required"

OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
case "$OS" in
  linux|darwin) ;;
  *) error "unsupported operating system: $OS (supported: Linux, macOS)" ;;
esac

ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *) error "unsupported architecture: $ARCH (supported: amd64, arm64)" ;;
esac

if [ -z "$VERSION" ]; then
  latest_url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$LATEST_URL")" \
    || error "failed to resolve latest release"
  VERSION="${latest_url##*/}"
  [ -n "$VERSION" ] || error "failed to determine latest release tag"
fi

case "$VERSION" in
  v*) TAG="$VERSION" ;;
  *) TAG="v${VERSION}" ;;
esac
VERSION_NUM="${TAG#v}"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/projx-install.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

ARCHIVE="pjx-${VERSION_NUM}-${OS}-${ARCH}.tar.gz"
PLUGINS_ARCHIVE="pjx-${VERSION_NUM}-plugins.tar.gz"
CHECKSUMS="SHA256SUMS.txt"

download() {
  name="$1"
  url="${RELEASE_BASE_URL}/${TAG}/${name}"
  log "Downloading ${url}"
  curl -fsSL "$url" -o "${TMP_DIR}/${name}" || error "failed to download ${name}"
}

verify_checksum() {
  file="$1"
  expected="$(awk -v f="$file" '$2 == f {print $1}' "${TMP_DIR}/${CHECKSUMS}")"
  [ -n "$expected" ] || error "checksum for ${file} not found in ${CHECKSUMS}"
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "${TMP_DIR}/${file}" | awk '{print $1}')"
  else
    actual="$(shasum -a 256 "${TMP_DIR}/${file}" | awk '{print $1}')"
  fi
  [ "$actual" = "$expected" ] || error "checksum mismatch for ${file}"
  log "Verified ${file}"
}

download "$CHECKSUMS"
download "$ARCHIVE"
verify_checksum "$ARCHIVE"

EXTRACT_DIR="${TMP_DIR}/extract"
mkdir -p "$EXTRACT_DIR"
tar -xzf "${TMP_DIR}/${ARCHIVE}" -C "$EXTRACT_DIR"
[ -f "${EXTRACT_DIR}/pjx" ] || error "archive did not contain pjx binary"

mkdir -p "$INSTALL_DIR"
install -m 755 "${EXTRACT_DIR}/pjx" "${INSTALL_DIR}/pjx"
log "Installed ${INSTALL_DIR}/pjx"
"${INSTALL_DIR}/pjx" --version

case ":${PATH}:" in
  *":${INSTALL_DIR}:"*) ;;
  *)
    log "Note: ${INSTALL_DIR} is not on your PATH; add it with:"
    log "  export PATH=\"${INSTALL_DIR}:\$PATH\""
    ;;
esac

if [ "$WITH_PLUGINS" -eq 1 ]; then
  download "$PLUGINS_ARCHIVE"
  verify_checksum "$PLUGINS_ARCHIVE"

  PLUGIN_DIR="${PLUGIN_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/projx/plugins}"
  PLUGIN_EXTRACT="${TMP_DIR}/plugins"
  mkdir -p "$PLUGIN_EXTRACT" "$PLUGIN_DIR"
  tar -xzf "${TMP_DIR}/${PLUGINS_ARCHIVE}" -C "$PLUGIN_EXTRACT"
  [ -d "${PLUGIN_EXTRACT}/plugins" ] || error "plugins archive did not contain plugins/"

  rm -rf "${PLUGIN_DIR}/project-manager" "${PLUGIN_DIR}/dms" "${PLUGIN_DIR}/dms-widget"
  cp -R "${PLUGIN_EXTRACT}/plugins/." "${PLUGIN_DIR}/"
  log "Installed plugins to ${PLUGIN_DIR}"

  if command -v noctalia >/dev/null 2>&1; then
    noctalia msg plugins source add dev path "$PLUGIN_DIR" >/dev/null 2>&1 || true
    noctalia msg plugins enable projx/project-manager >/dev/null 2>&1 || true
    log "Registered Noctalia plugin from ${PLUGIN_DIR}"
  else
    log "Noctalia CLI not found; register the plugin manually:"
    log "  noctalia msg plugins source add dev path \"${PLUGIN_DIR}\""
    log "  noctalia msg plugins enable projx/project-manager"
  fi

  DMS_DIR="${DMS_PLUGINS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins}"
  DANK_DIR="${DANK_PLUGINS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/DankMaterialShell/plugins}"
  for target in "$DMS_DIR" "$DANK_DIR"; do
    if [ "$target" = "$DMS_DIR" ] || [ -d "$target" ]; then
      mkdir -p "$target"
      rm -rf "${target}/projxLauncher" "${target}/projxCurrentProject"
      cp -R "${PLUGIN_DIR}/dms" "${target}/projxLauncher"
      cp -R "${PLUGIN_DIR}/dms-widget" "${target}/projxCurrentProject"
      log "Installed DMS plugins to ${target}"
    fi
  done
  log "Restart DMS to load updated plugins: dms restart"
fi

log "Done."
