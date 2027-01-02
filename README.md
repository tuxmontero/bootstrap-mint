# Linux Mint Workstation Bootstrap

A personal, idempotent bootstrap script for Linux Mint (and Ubuntu-based) desktops. It sets up a fresh workstation for development work by installing the applications I use every day, configuring Nerd Fonts, and copying my dotfiles into the home directory as independent files.

The goal is simple: reinstall Linux Mint, clone this repository, run `./install.sh`, and be ready to work.

## Requirements

- Linux Mint or Ubuntu (Ubuntu-based, not LMDE), `x86_64`
- Run as your regular user, **not** with `sudo`; the script asks for `sudo` only when needed
- `git` and `curl` if you are cloning the repo (the script installs `curl`, `gpg`, and `jq` as base packages)

## Usage

```bash
git clone https://github.com/tuxmontero/bootstrap-mint.git ~/Documents/bootstrap-mint
cd ~/Documents/bootstrap-mint
./install.sh
```

Common options:

```bash
./install.sh --list                 # list all available tools and dotfiles/fonts
./install.sh --dry-run              # show what is missing without changing anything
./install.sh brave vscode           # install/update only selected tools
./install.sh dotfiles nerdfonts     # only copy dotfiles and install Nerd Fonts
./install.sh --update               # force updating/reinstalling installed tools
./install.sh --help                 # show help
```

The script is idempotent and can be re-run safely. On each run it evaluates every selected tool: missing tools are installed, already-installed tools are checked and updated where an updater exists (APT-managed packages, NVM/Node LTS, Cargo/Rust, Deno, Terraform, yt-dlp, Flatpak apps), and the dotfiles task validates every destination and copies any missing or changed file from the repo defaults. Use `--update` to force re-downloading/reinstalling the tools that do not have a built-in update check. If one tool fails, it continues with the rest and prints a summary at the end, including the command to retry the failed items.

Each real run writes a detailed timestamped log to:

```text
~/bootstrapmint.log
```

The log includes the evaluated state of each tool, whether it was installed, updated, skipped, or failed, the dotfile copies/backups created, and the final summary.

## What it installs

- **Desktop base:** OhMyDebn (runs before dotfiles so the repo's `.bashrc` stays in control)
- **APT packages:** `git`, `vim`, `terminator`, `flameshot`, `remmina`, `vlc`, `mpv`, `bash-completion`, `fastfetch`, `openssh-server`
- **Official repositories / `.deb` packages:** Google Chrome, Brave, VS Code, Docker Desktop
- **Vendor `.deb` downloads:** Zoom, Tixati, Hex, Darkline
- **Latest GitHub releases:** Obsidian, MarkText, Detour, Anki, LocalSend
- **Flatpak:** Telegram, Discord, Android Studio
- **Development toolchains:** NVM + Node.js LTS/npm, Rust/Cargo via rustup, Deno, Java 21 Temurin, Android SDK, Terraform binary, AWS CLI v2, k9s, kubectl, yt-dlp (latest official self-updating script)
- **Official installers:** OhMyDebn, OpenCode, ZapFast, OpenMouse, Starship
- **Nerd Fonts:** AnonymousPro, CodeNewRoman, FiraCode, Hack, Inconsolata, JetBrainsMono, UbuntuMono
- **Dotfiles:** `.bashrc`, `.vimrc`, `.gitconfig`, Starship config, Terminator config, and MPV config with the ModernZ script and font

## Development toolchains

- **Bash completion:** installed from APT as `bash-completion`, providing programmable completion for common commands.
- **NVM / Node.js / npm:** installs the latest NVM release into `~/.nvm` and the current Node.js LTS release, which includes `npm`. It also sets the default alias to `lts/*`.
- **Cargo / Rust:** installed with the official `rustup` installer into `~/.cargo` (`cargo`, `rustc`, and the default Rust components).
- **Deno:** installed with the official installer into `~/.deno`, with its environment file and Bash completion generated locally.
- **Java 21 (Temurin):** latest Adoptium Temurin 21 JDK unpacked into `~/.local/opt/jdk-21`, matching `JAVA_HOME` in `.bashrc`.
- **Android SDK:** Android command line tools installed into `~/Android/Sdk`, plus `platform-tools`, `emulator`, and the latest stable `build-tools`, accepting SDK licenses non-interactively.
- **Android Studio:** Flathub package `com.google.AndroidStudio` plus the `~/.local/bin/android-studio` wrapper expected by `CAPACITOR_ANDROID_STUDIO_PATH`.
- **OhMyDebn:** runs the official OhMyDebn installer before dotfiles are copied, since OhMyDebn is the desktop base expected by the `.bashrc` PATH entry.
- **Terraform:** latest official binary downloaded from HashiCorp releases and installed to `/usr/local/bin/terraform`.
- **AWS CLI v2:** official installer downloaded from AWS and installed under `~/.local/share/aws-cli`, with the `aws` executable linked into `~/.local/bin/aws`.
- **k9s:** latest official Linux amd64 release tarball downloaded from the `derailed/k9s` GitHub releases and installed to `/usr/local/bin/k9s`.
- **kubectl:** latest stable official binary downloaded from `dl.k8s.io`, verified against the published SHA-256 checksum, and installed to `/usr/local/bin/kubectl`.
- **yt-dlp:** latest official self-updating script from the yt-dlp GitHub releases installed at `~/.local/bin/yt-dlp` (not the APT package), so `yt-dlp -U` works to update it in place. `~/.local/bin` is already first in the `.bashrc` PATH.
- **OpenSSH Server:** installed from APT as `openssh-server`, enabling SSH access to the workstation if needed.

The `.bashrc` dotfile already loads NVM, Cargo, Deno, Java, the Android SDK, `~/.local/bin`, and Terraform completion, so these tools are available in new interactive shells.

## Nerd Fonts

The `nerdfonts` task downloads the latest Nerd Fonts release from the [Nerd Fonts repository](https://github.com/ryanoasis/nerd-fonts) and installs each font family under:

```text
~/.local/share/fonts/NerdFonts/<FontName>/
```

It also runs `fc-cache` so terminals and applications can use the fonts immediately. The Terminator config uses `CodeNewRoman Nerd Font Mono`, and Alacritty/Terminator can use `JetBrainsMono Nerd Font` for icons.

## MPV and ModernZ

Linux Mint ships **Celluloid** as its default media player. Celluloid depends on `libmpv2` and uses it as a backend, but it does **not** install the `mpv` package or the `mpv` command-line binary. Therefore this bootstrap installs `mpv` from APT explicitly.

The repo also keeps the MPV configuration and add-ons under `dotfiles/.config/mpv/`:

- `mpv.conf` — video output, hardware decoding, Spanish/English audio and subtitle preferences, subtitle styling, screenshots, and watch-later behavior.
- `scripts/modernz.lua` — ModernZ on-screen controller script.
- `script-opts/modernz.conf` — ModernZ appearance and mouse/keybind options.
- `fonts/modernz-icons.ttf` — icon font bundled with ModernZ.

The `dotfiles` task copies these files into `~/.config/mpv/` so the MPV config and add-ons are available on a fresh install.

## Dotfiles

The `dotfiles` task installs independent copies of the files in the [`dotfiles/`](dotfiles) directory of this repository into your home directory. It does **not** create symlinks, so `$HOME` never points back to the repository:

```text
dotfiles/.bashrc                          -> ~/.bashrc
dotfiles/.vimrc                           -> ~/.vimrc
dotfiles/.gitconfig                       -> ~/.gitconfig
dotfiles/.config/starship.toml            -> ~/.config/starship.toml
dotfiles/.config/terminator/config        -> ~/.config/terminator/config
dotfiles/.config/mpv/mpv.conf             -> ~/.config/mpv/mpv.conf
dotfiles/.config/mpv/script-opts/modernz.conf -> ~/.config/mpv/script-opts/modernz.conf
dotfiles/.config/mpv/scripts/modernz.lua  -> ~/.config/mpv/scripts/modernz.lua
dotfiles/.config/mpv/fonts/modernz-icons.ttf -> ~/.config/mpv/fonts/modernz-icons.ttf
```

The `dotfiles` task validates all destinations on every run:

- If `~/.config/...` already exists as a regular file identical to the repo version, it is left untouched.
- If the destination is missing, differs from the repo version, or is an old symlink, the existing entry is first renamed with a timestamp:

```text
~/.bashrc.backup.20261228-223000
```

  and then the default file from the repository is copied as an independent regular file.

Because the files are copies, editing `~/.bashrc`, `~/.config/starship.toml`, or another installed dotfile only changes your local home copy; it does not modify the repository. Re-running the installer restores the repository defaults for any file that is missing or changed, keeping a timestamped backup of the previous local copy.

The `.bashrc` includes the prompt configuration for Starship, Oh My Debn, NVM, OpenCode, local binaries, Terraform completion, Java 21, the Android SDK, Cargo, and Deno. Missing tools are guarded so a fresh install still starts cleanly. The Starship prompt theme is configured in `.config/starship.toml`.

The `.gitconfig` uses a GitHub `users.noreply.github.com` address so a real email is not exposed in commits. Keep `git config --global user.email` aligned with that address, and enable "Keep my email addresses private" and "Block command line pushes that expose my email" in GitHub's email settings. Work-specific `includeIf` entries belong in `~/.gitconfig.local` (loaded by the included file) rather than in the public repository. Never commit SSH private keys, cloud credentials, tokens, or `.env` files; the `.gitignore` blocks common secret and backup patterns.

To add another dotfile, place it under `dotfiles/` using the same relative path as in your home directory and add that path to the `DOTFILES` array in `install.sh`.

## Project structure

```text
.
├── install.sh          # main bootstrap script
├── dotfiles/           # default config files copied into ~
│   ├── .bashrc
│   ├── .vimrc
│   ├── .gitconfig
│   └── .config/
│       ├── starship.toml
│       ├── terminator/config
│       └── mpv/
│           ├── mpv.conf
│           ├── fonts/modernz-icons.ttf
│           ├── script-opts/modernz.conf
│           └── scripts/modernz.lua
├── .gitignore
└── README.md
```

## Notes

- Closing and reopening your session (or logging out and back in) is recommended after the first run so group changes and `PATH` updates take effect.
- Docker Desktop requires `/dev/kvm`; enable virtualization in your BIOS/UEFI if it is missing.
- The script is designed for a fresh Linux Mint/Ubuntu installation. Review `install.sh` before running it, especially if you use a different desktop environment or distro.
