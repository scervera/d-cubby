> [!WARNING]
> **Public Beta · Not for production use**
> D-cubby is available for testing and feedback. Do not use it for mission-critical data or as the only copy of any file. Use sample files or copies of existing assets, keep the originals outside D-cubby, and verify that you can restore from a backup before upgrading.

## Install this version

```bash
curl -fsSL https://github.com/scervera/d-cubby/releases/download/v__VERSION__/get-dcubby.sh | bash
dcubby install
```

On Linux, `dcubby install` offers to install Docker if it's missing (`dcubby install --install-docker` does it without asking).

This installs exactly __VERSION__. Homebrew (`brew install scervera/tap/dcubby`) installs releases only, never pre-releases.

## Upgrade a server to this version

First check that you can restore from a backup (`dcubby backup list`; see [Backups](https://github.com/scervera/d-cubby#backups)). Then:

```bash
dcubby upgrade --version __VERSION__
```

