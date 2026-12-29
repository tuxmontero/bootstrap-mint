#!/usr/bin/env bash
#
# Bootstrap de escritorio para Linux Mint / Ubuntu (x86_64).
#
#   ./install.sh                  instala todo lo que falte
#   ./install.sh brave vscode     instala solo esas herramientas
#   ./install.sh --dry-run        muestra qué falta, sin tocar nada
#   ./install.sh --list           lista las herramientas disponibles
#
# Es idempotente: lo que ya está instalado se salta. Si una herramienta falla,
# sigue con las demás y al final muestra un resumen.

set -uo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# ---------------------------------------------------------------------------
# Qué se instala. Para quitar algo, bórralo de esta lista.
# ---------------------------------------------------------------------------
TOOLS=(
  ohmydebn                                          # escritorio OhMyDebn (antes de dotfiles)
  git vim terminator flameshot remmina vlc mpv bash_completion fastfetch openssh_server   # apt
  chrome brave vscode docker_desktop                # repositorio o .deb oficial
  zoom tixati hex darkline                          # .deb directo del proveedor
  obsidian marktext detour anki                     # última versión en GitHub
  telegram                                          # Flathub
  dotfiles nerdfonts                                # dotfiles del repo y Nerd Fonts
  nvm cargo deno java android_sdk android_studio terraform aws yt_dlp   # toolchains y binarios
  opencode zapfast openmouse starship               # instalador oficial
)

# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------
log()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

has_cmd() { command -v "$1" >/dev/null 2>&1; }
has_pkg() { [[ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" == installed ]]; }

apt_install() { sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"; }
fetch()       { curl -fsSL --retry 3 --connect-timeout 15 "$@"; }

# Descarga un .deb y lo instala con apt, que resuelve las dependencias.
install_deb_url() {
  local url="$1" deb
  deb="$(mktemp "$WORKDIR/pkg-XXXXXX.deb")"
  fetch -o "$deb" "$url"
  dpkg-deb --info "$deb" >/dev/null   # falla si no es un .deb válido
  chmod 644 "$deb"
  apt_install "$deb"
}

# URL del primer archivo de la última release cuyo nombre cumple el regex.
github_asset() {
  local repo="$1" regex="$2" url
  url="$(fetch "https://api.github.com/repos/$repo/releases/latest" |
    jq -r --arg re "$regex" \
      'first(.assets[] | select(.name | test($re; "i")) | .browser_download_url) // empty')"
  [[ -n "$url" ]] || { warn "$repo: ningún archivo coincide con $regex"; return 1; }
  printf '%s\n' "$url"
}

install_deb_github() {
  local url
  url="$(github_asset "$1" "$2")"
  install_deb_url "$url"
}

# Descarga un instalador completo antes de ejecutarlo (evita correrlo a medias).
run_installer() {
  local shell="$1" url="$2" script
  shift 2
  script="$(mktemp "$WORKDIR/installer-XXXXXX.sh")"
  fetch -o "$script" "$url"
  "$shell" "$script" "$@"
}

# ---------------------------------------------------------------------------
# Herramientas: check_X dice si ya está; install_X la instala.
# ---------------------------------------------------------------------------

# --- apt
check_git()          { has_pkg git; }
install_git()        { apt_install git; }
check_vim()          { has_pkg vim; }
install_vim()        { apt_install vim; }
check_terminator()   { has_pkg terminator; }
install_terminator() { apt_install terminator; }
check_flameshot()    { has_pkg flameshot; }
install_flameshot()  { apt_install flameshot; }
check_remmina()      { has_pkg remmina; }
install_remmina()    { apt_install remmina remmina-plugin-rdp remmina-plugin-vnc; }
check_vlc()          { has_pkg vlc; }
install_vlc()        { apt_install vlc; }
check_mpv()          { has_pkg mpv; }
install_mpv()        { apt_install mpv; }
check_bash_completion()   { has_pkg bash-completion; }
install_bash_completion() { apt_install bash-completion; }
check_fastfetch()        { has_pkg fastfetch; }
install_fastfetch()      { apt_install fastfetch; }
check_openssh_server()   { has_pkg openssh-server; }
install_openssh_server() { apt_install openssh-server; }

# --- repositorio o .deb oficial
check_chrome() { has_pkg google-chrome-stable; }
install_chrome() {
  # El .deb agrega el repositorio de Google, así que se actualiza con apt.
  install_deb_url https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
}

check_brave() { has_pkg brave-browser; }
install_brave() {
  local base=https://brave-browser-apt-release.s3.brave.com
  fetch "$base/brave-browser-archive-keyring.gpg" |
    sudo tee /usr/share/keyrings/brave-browser-archive-keyring.gpg >/dev/null
  fetch "$base/brave-browser.sources" |
    sudo tee /etc/apt/sources.list.d/brave-browser-release.sources >/dev/null
  sudo apt-get update
  apt_install brave-browser
}

check_vscode() { has_pkg code; }
install_vscode() {
  fetch https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor |
    sudo tee /usr/share/keyrings/microsoft.gpg >/dev/null
  sudo tee /etc/apt/sources.list.d/vscode.sources >/dev/null <<'EOF'
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF
  sudo apt-get update
  apt_install code
}

check_docker_desktop() { has_pkg docker-desktop; }
install_docker_desktop() {
  [[ -e /dev/kvm ]] || warn "No existe /dev/kvm: activa la virtualización en la BIOS/UEFI."
  # Mint usa la base de Ubuntu: hace falta el codename de Ubuntu, no el de Mint.
  sudo install -m 0755 -d /etc/apt/keyrings
  fetch https://download.docker.com/linux/ubuntu/gpg |
    sudo tee /etc/apt/keyrings/docker.asc >/dev/null
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $UBUNTU_BASE
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  sudo apt-get update
  apt_install gnome-terminal
  install_deb_url https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb
  if getent group kvm >/dev/null; then sudo usermod -aG kvm "$USER"; fi
}

# --- .deb directo del proveedor
check_zoom()   { has_pkg zoom; }
install_zoom() { install_deb_url https://zoom.us/client/latest/zoom_amd64.deb; }

check_tixati() { has_pkg tixati; }
install_tixati() {
  # Tixati no tiene URL "latest": se lee la versión en su página de descargas.
  local page version
  page="$(fetch https://www.tixati.com/linux)"
  version="$(grep -oP 'tixati_\K[0-9.]+-[0-9]+(?=_amd64)' <<<"$page" | sort -V | tail -n1)"
  [[ -n "$version" ]] || { warn "No encontré la versión de Tixati"; return 1; }
  install_deb_url "https://download.tixati.com/tixati_${version}_amd64.deb"
}

check_hex()        { has_cmd hex; }
install_hex()      { install_deb_url https://anoma.ly/hex/download/linux-x64-deb; }
check_darkline()   { has_cmd darkline; }
install_darkline() { install_deb_url https://anoma.ly/release/darkline/desktop/stable/linux-x64-deb; }

# --- última versión en GitHub
check_obsidian()   { has_cmd obsidian; }
install_obsidian() { install_deb_github obsidianmd/obsidian-releases '^obsidian_.*_amd64\.deb$'; }
check_marktext()   { has_cmd marktext; }
install_marktext() { install_deb_github marktext/marktext '^marktext.*\.deb$'; }
check_detour()     { has_cmd detour; }
install_detour()   { install_deb_github INotSleep/Detour '^detour.*(amd64|x86_64|x64)\.deb$'; }

check_anki() { has_cmd anki; }
install_anki() {
  local url dir
  apt_install zstd libxcb-xinerama0 libxcb-cursor0 libnss3 libxcb-icccm4 libxcb-keysyms1
  url="$(github_asset ankitects/anki '^anki-.*linux-x86_64\.tar\.zst$')"
  dir="$(mktemp -d "$WORKDIR/anki-XXXXXX")"
  fetch -o "$dir/anki.tar.zst" "$url"
  tar --zstd -xf "$dir/anki.tar.zst" -C "$dir" --strip-components=1
  (cd "$dir" && sudo ./install.sh)
}

# --- Flathub
check_telegram() { has_cmd flatpak && flatpak info org.telegram.desktop >/dev/null 2>&1; }
install_telegram() {
  apt_install flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  sudo flatpak install -y --noninteractive flathub org.telegram.desktop
}

# --- instalador oficial
check_ohmydebn()    { [[ -x /usr/share/ohmydebn/bin/ohmydebn-update ]]; }
install_ohmydebn()  { run_installer bash https://ohmydebn.org/install.sh --yes; }
check_opencode()    { has_cmd opencode || [[ -x "$HOME/.opencode/bin/opencode" ]]; }
install_opencode()  { run_installer bash https://opencode.ai/v2/install; }
check_zapfast()     { has_cmd zapfast; }
install_zapfast()   { run_installer sh https://zapfast.rocks/install; }
check_openmouse()   { has_cmd openmouse-desktop || [[ -x "$HOME/.local/bin/openmouse-desktop" ]]; }
install_openmouse() {
  run_installer bash https://raw.githubusercontent.com/OpenMouse-Project/Desktop/main/install-linux.sh
}

# Nerd Fonts: se instalan en ~/.local/share/fonts/NerdFonts/<Fuente>.
NERD_FONT_ROOT="$HOME/.local/share/fonts/NerdFonts"
NERD_FONTS=(AnonymousPro CodeNewRoman FiraCode Hack Inconsolata JetBrainsMono UbuntuMono)
nerdfont_installed() {
  local font="$1"
  compgen -G "$NERD_FONT_ROOT/$font/*.[to]tf" >/dev/null ||
    compgen -G "$HOME/.local/share/fonts/${font}NerdFont/*.[to]tf" >/dev/null
}
check_nerdfonts() {
  local font
  for font in "${NERD_FONTS[@]}"; do
    nerdfont_installed "$font" || return 1
  done
}
install_nerd_font() {
  local font="$1" archive="$WORKDIR/$font.tar.xz"
  nerdfont_installed "$font" && return 0
  mkdir -p "$NERD_FONT_ROOT/$font"
  fetch -o "$archive" \
    "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font}.tar.xz"
  tar -xJf "$archive" -C "$NERD_FONT_ROOT/$font"
}
install_nerdfonts() {
  apt_install fontconfig xz-utils
  local font
  for font in "${NERD_FONTS[@]}"; do
    log "Nerd Font: $font"
    install_nerd_font "$font"
  done
  fc-cache -f "$NERD_FONT_ROOT"
}

# Dotfiles: enlaces simbólicos de dotfiles/ del repo a ~, con backup de lo existente.
DOTFILES_DIR="$REPO_DIR/dotfiles"
DOTFILES=(
  ".bashrc"
  ".vimrc"
  ".gitconfig"
  ".config/terminator/config"
  ".config/mpv/mpv.conf"
  ".config/mpv/script-opts/modernz.conf"
  ".config/mpv/scripts/modernz.lua"
  ".config/mpv/fonts/modernz-icons.ttf"
)
dotfile_linked() {
  local rel="$1"
  [[ -L "$HOME/$rel" && "$(readlink -f "$HOME/$rel")" == "$DOTFILES_DIR/$rel" ]]
}
check_dotfiles() {
  local rel
  for rel in "${DOTFILES[@]}"; do
    dotfile_linked "$rel" || return 1
  done
}
install_dotfiles() {
  local rel src dst backup
  for rel in "${DOTFILES[@]}"; do
    src="$DOTFILES_DIR/$rel"
    dst="$HOME/$rel"
    [[ -e "$src" ]] || { warn "Falta el dotfile $src"; return 1; }
    dotfile_linked "$rel" && continue
    if [[ -e "$dst" || -L "$dst" ]]; then
      backup="$dst.backup.$(date +%Y%m%d-%H%M%S)"
      mv "$dst" "$backup"
      warn "Backup de $rel en $backup"
    fi
    mkdir -p "$(dirname -- "$dst")"
    ln -s "$src" "$dst"
  done
}

# NVM: instala nvm y la última versión LTS de Node.js (que incluye npm).
NVM_DIR="$HOME/.nvm"
nvm_in_bashrc()    { grep -qs 'NVM_DIR=.*\.nvm' "$HOME/.bashrc" 2>/dev/null; }
nvm_has_node()     { compgen -G "$NVM_DIR/versions/node/*/bin/node" >/dev/null; }
check_nvm()        { [[ -s "$NVM_DIR/nvm.sh" ]] && nvm_has_node && nvm_in_bashrc; }
install_nvm() {
  if [[ ! -s "$NVM_DIR/nvm.sh" ]]; then
    local tag script
    tag="$(fetch https://api.github.com/repos/nvm-sh/nvm/releases/latest |
      jq -r '.tag_name // empty' 2>/dev/null || true)"
    [[ -n "$tag" ]] || tag="v0.40.3"
    script="$(mktemp "$WORKDIR/nvm-install-XXXXXX.sh")"
    fetch -o "$script" "https://raw.githubusercontent.com/nvm-sh/nvm/$tag/install.sh"
    # PROFILE=/dev/null evita que el instalador duplique líneas en ~/.bashrc.
    PROFILE=/dev/null bash "$script"
  fi
  export NVM_DIR="$HOME/.nvm"
  # shellcheck source=/dev/null
  . "$NVM_DIR/nvm.sh"
  if ! nvm_has_node; then
    nvm install --lts
  fi
  nvm alias default 'lts/*' >/dev/null
  if ! nvm_in_bashrc; then
    cat >>"$HOME/.bashrc" <<'EOF'

# NVM (Node.js)
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
EOF
  fi
}

# Cargo / Rust: se instala con rustup en ~/.cargo.
cargo_in_bashrc()  { grep -qs '\.cargo/env' "$HOME/.bashrc" 2>/dev/null; }
check_cargo()      { { has_cmd cargo || [[ -x "$HOME/.cargo/bin/cargo" ]]; } && cargo_in_bashrc; }
install_cargo() {
  if ! has_cmd cargo && [[ ! -x "$HOME/.cargo/bin/cargo" ]]; then
    run_installer sh https://sh.rustup.rs -y --no-modify-path
  fi
  if ! cargo_in_bashrc; then
    cat >>"$HOME/.bashrc" <<'EOF'

# Cargo / Rust
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
EOF
  fi
}

# Deno: instalador oficial en ~/.deno, sin tocar los rc del usuario.
DENO_DIR="$HOME/.deno"
deno_in_bashrc() { [[ -f "$DENO_DIR/env" ]]; }
check_deno() {
  { has_cmd deno || [[ -x "$DENO_DIR/bin/deno" ]]; } &&
    deno_in_bashrc &&
    [[ -f "$HOME/.local/share/bash-completion/completions/deno.bash" ]]
}
install_deno() {
  apt_install unzip
  if [[ ! -x "$DENO_DIR/bin/deno" ]]; then
    local script
    script="$(mktemp "$WORKDIR/deno-install-XXXXXX.sh")"
    fetch -o "$script" https://deno.land/install.sh
    # CI=1 evita que el instalador modifique ~/.bashrc o ~/.profile.
    CI=1 DENO_INSTALL="$DENO_DIR" sh "$script" --no-modify-path
  fi
  if ! deno_in_bashrc; then
    cat >"$DENO_DIR/env" <<'EOF'
#!/bin/sh
case ":$PATH:" in
  *:"$HOME/.deno/bin":*) ;;
  *) export PATH="$HOME/.deno/bin:$PATH" ;;
esac
EOF
  fi
  mkdir -p "$HOME/.local/share/bash-completion/completions"
  "$DENO_DIR/bin/deno" completions bash \
    >"$HOME/.local/share/bash-completion/completions/deno.bash"
}

# Java 21 Temurin (Adoptium) en ~/.local/opt/jdk-21, como espera ~/.bashrc.
check_java() { [[ -x "$HOME/.local/opt/jdk-21/bin/java" ]]; }
install_java() {
  local json link checksum dir extracted
  json="$(fetch 'https://api.adoptium.net/v3/assets/latest/21/hotspot?architecture=x64&image_type=jdk&os=linux&vendor=eclipse')"
  link="$(jq -r '.[0].binary.package.link // empty' <<<"$json")"
  checksum="$(jq -r '.[0].binary.package.checksum // empty' <<<"$json")"
  [[ -n "$link" ]] || { warn "No pude obtener el enlace de Temurin 21"; return 1; }
  dir="$(mktemp -d "$WORKDIR/jdk-XXXXXX")"
  fetch -o "$dir/jdk.tar.gz" "$link"
  if [[ -n "$checksum" ]]; then
    printf '%s  %s\n' "$checksum" "$dir/jdk.tar.gz" | sha256sum -c - >/dev/null
  fi
  tar -xzf "$dir/jdk.tar.gz" -C "$dir"
  extracted="$(find "$dir" -maxdepth 1 -mindepth 1 -type d | head -n1)"
  mkdir -p "$HOME/.local/opt"
  rm -rf "$HOME/.local/opt/jdk-21"
  mv "$extracted" "$HOME/.local/opt/jdk-21"
}

# Android SDK: cmdline-tools + platform-tools + emulator + build-tools en ~/Android/Sdk.
ANDROID_HOME="$HOME/Android/Sdk"
check_android_sdk() {
  [[ -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]] &&
    [[ -x "$ANDROID_HOME/platform-tools/adb" ]] &&
    [[ -x "$ANDROID_HOME/emulator/emulator" ]] &&
    compgen -G "$ANDROID_HOME/build-tools/*/aapt2" >/dev/null
}
install_android_sdk() {
  local cmdline_zip url dir sdkmanager build_tools
  local -a packages
  if [[ -x "$HOME/.local/opt/jdk-21/bin/java" ]]; then
    export JAVA_HOME="$HOME/.local/opt/jdk-21"
    export PATH="$JAVA_HOME/bin:$PATH"
  fi
  has_cmd java || { warn "Android SDK necesita Java: instala primero la tarea java."; return 1; }
  apt_install unzip
  cmdline_zip="$(fetch https://dl.google.com/android/repository/repository2-3.xml |
    grep -oE 'commandlinetools-linux-[0-9]+_latest\.zip' | sort -uV | tail -n1 || true)"
  [[ -n "$cmdline_zip" ]] || { warn "No encontré los Android command line tools"; return 1; }
  url="https://dl.google.com/android/repository/$cmdline_zip"
  dir="$(mktemp -d "$WORKDIR/android-sdk-XXXXXX")"
  fetch -o "$dir/cmdline-tools.zip" "$url"
  unzip -q "$dir/cmdline-tools.zip" -d "$dir"
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  rm -rf "$ANDROID_HOME/cmdline-tools/latest"
  mv "$dir/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
  yes | "$sdkmanager" --sdk_root="$ANDROID_HOME" --licenses >/dev/null || true
  build_tools="$("$sdkmanager" --sdk_root="$ANDROID_HOME" --list 2>/dev/null |
    awk -F'|' '/^  build-tools;/ {gsub(/[[:space:]]/, "", $1); print $1}' |
    sort -V | tail -n1 || true)"
  packages=(platform-tools emulator)
  [[ -n "$build_tools" ]] && packages+=("$build_tools")
  "$sdkmanager" --sdk_root="$ANDROID_HOME" --install "${packages[@]}" >/dev/null
}

# Android Studio: Flatpak de Flathub + wrapper para CAPACITOR_ANDROID_STUDIO_PATH.
check_android_studio() {
  has_cmd flatpak && flatpak info com.google.AndroidStudio >/dev/null 2>&1 &&
    [[ -x "$HOME/.local/bin/android-studio" ]]
}
install_android_studio() {
  apt_install flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  sudo flatpak install -y --noninteractive flathub com.google.AndroidStudio
  mkdir -p "$HOME/.local/bin"
  cat >"$HOME/.local/bin/android-studio" <<'EOF'
#!/usr/bin/env bash
exec flatpak run com.google.AndroidStudio "$@"
EOF
  chmod +x "$HOME/.local/bin/android-studio"
}

# Terraform: binario oficial en /usr/local/bin.
check_terraform() { has_cmd terraform; }
install_terraform() {
  local version dir
  apt_install unzip
  version="$(fetch https://checkpoint-api.hashicorp.com/v1/check/terraform |
    jq -r '.current_version // empty')"
  [[ -n "$version" ]] || { warn "No pude detectar la última versión de Terraform"; return 1; }
  dir="$(mktemp -d "$WORKDIR/terraform-XXXXXX")"
  fetch -o "$dir/terraform.zip" \
    "https://releases.hashicorp.com/terraform/${version}/terraform_${version}_linux_amd64.zip"
  unzip -q "$dir/terraform.zip" -d "$dir"
  sudo install -m 0755 "$dir/terraform" /usr/local/bin/terraform
}

# yt-dlp: script oficial autoejecutable (no el paquete APT) para permitir `yt-dlp -U`.
check_yt_dlp() { [[ -x "$HOME/.local/bin/yt-dlp" ]]; }
install_yt_dlp() {
  local bin="$HOME/.local/bin/yt-dlp" tmp
  mkdir -p "$HOME/.local/bin"
  tmp="$(mktemp "$WORKDIR/yt-dlp-XXXXXX")"
  fetch -o "$tmp" https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp
  chmod 755 "$tmp"
  "$tmp" --version >/dev/null
  install -m 0755 "$tmp" "$bin"
}

# AWS CLI v2: instalador oficial en ~/.local/share/aws-cli y ~/.local/bin/aws.
check_aws()      { has_cmd aws || [[ -x "$HOME/.local/bin/aws" ]]; }
install_aws() {
  local dir
  local -a args
  apt_install unzip
  dir="$(mktemp -d "$WORKDIR/awscli-XXXXXX")"
  fetch -o "$dir/awscli.zip" https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
  unzip -q "$dir/awscli.zip" -d "$dir"
  args=(--install-dir "$HOME/.local/share/aws-cli" --bin-dir "$HOME/.local/bin")
  [[ -e "$HOME/.local/share/aws-cli/v2/current" ]] && args+=(--update)
  "$dir/aws/install" "${args[@]}"
}

# Starship: el binario, una Nerd Font (la piden sus iconos) y la línea en ~/.bashrc.
starship_in_bashrc() { grep -qs '^[^#]*starship init bash' "$HOME/.bashrc"; }
starship_has_font()  { nerdfont_installed FiraCode; }
check_starship()     { has_cmd starship && starship_in_bashrc && starship_has_font; }
install_starship() {
  if ! has_cmd starship; then
    run_installer sh https://starship.rs/install.sh --yes
  fi
  if ! starship_has_font; then
    apt_install fontconfig xz-utils
    install_nerd_font FiraCode
    fc-cache -f "$NERD_FONT_ROOT"
  fi
  if ! starship_in_bashrc; then
    # shellcheck disable=SC2016  # debe quedar literal en ~/.bashrc
    printf '\n# Prompt Starship\neval "$(starship init bash)"\n' >>"$HOME/.bashrc"
  fi
}

# ---------------------------------------------------------------------------
# Programa principal
# ---------------------------------------------------------------------------
DRY_RUN=false
SELECTED=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    --list)    printf '%s\n' "${TOOLS[@]}"; exit 0 ;;
    -h|--help) sed -n '3,11s/^# \{0,1\}//p' "$0"; exit 0 ;;
    -*)        die "Opción desconocida: $arg" ;;
    *)         declare -F "install_$arg" >/dev/null && declare -F "check_$arg" >/dev/null ||
                 die "No conozco '$arg'. Usa --list."
               SELECTED+=("$arg") ;;
  esac
done
((${#SELECTED[@]})) || SELECTED=("${TOOLS[@]}")

((EUID != 0)) || die "Ejecútalo con tu usuario, sin sudo. El script pide sudo cuando lo necesita."
[[ "$(uname -m)" == x86_64 ]] || die "Este script es solo para x86_64."
# shellcheck source=/dev/null
UBUNTU_BASE="$(. /etc/os-release && printf '%s' "${UBUNTU_CODENAME:-}")"
[[ -n "$UBUNTU_BASE" ]] || die "Solo soporta Ubuntu y Linux Mint basado en Ubuntu (no LMDE)."

if $DRY_RUN; then
  for t in "${SELECTED[@]}"; do
    if "check_$t"; then echo "ya está   $t"; else echo "falta     $t"; fi
  done
  exit 0
fi

WORKDIR="$(mktemp -d)"
chmod 755 "$WORKDIR"   # apt descarga como usuario _apt y necesita leerlo
SUDO_LOOP=""
cleanup() {
  [[ -z "$SUDO_LOOP" ]] || kill "$SUDO_LOOP" 2>/dev/null
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

sudo -v || die "Necesito sudo."
while sleep 50; do sudo -n true || exit; done 2>/dev/null &   # mantiene sudo activo
SUDO_LOOP=$!

log "Paquetes base (Ubuntu $UBUNTU_BASE)"
sudo apt-get update || warn "apt-get update dio errores; sigo."
apt_install curl ca-certificates gpg jq || die "No pude instalar los paquetes base."

OK=() SKIPPED=() FAILED=()
for t in "${SELECTED[@]}"; do
  if "check_$t"; then SKIPPED+=("$t"); continue; fi
  log "Instalando $t"
  # Subshell con -e: un error corta esta herramienta, no el script completo.
  # No lo metas dentro de un if: bash desactivaría el -e.
  (set -e; "install_$t")
  rc=$?
  if ((rc == 0)); then OK+=("$t"); else FAILED+=("$t"); warn "$t falló (código $rc)"; fi
done

log "Resumen"
echo "Instaladas:  ${OK[*]:-ninguna}"
echo "Ya estaban:  ${SKIPPED[*]:-ninguna}"
echo "Fallaron:    ${FAILED[*]:-ninguna}"
if ((${#FAILED[@]})); then
  echo "Para reintentar: $0 ${FAILED[*]}"
  exit 1
fi
echo "Cierra sesión y vuelve a entrar para aplicar los cambios de grupos y PATH."
