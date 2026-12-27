# Fedor's Home NixOS Configuration

Hello!

## Disabling Ryoku's LazyVim

`hosts/desktop/system/system.nix` enables Ryoku, which ships its own LazyVim-based
Neovim config under `~/.config/nvim`. Home Manager also manages `~/.config/nvim`
from `dotfiles/nvim` (plain `lazy.nvim`, no LazyVim). Ryoku's files land beside the
Home Manager symlinks, so `lua/plugins/ryoku.lua` declares `LazyVim/LazyVim` after
our own `lua/plugins/*`, `lua/plugins/ryoku-dashboard.lua` calls `LazyVim.pick`,
and lazy.nvim prints the "order of your `lazy.nvim` imports is incorrect"
notification. Setting `vim.g.lazyvim_check_order = false` only silences the
warning; it does not remove LazyVim.

### Why placeholders instead of deleting files

`ryoku materialize` (run on every `ryoku update` and NixOS activation) treats
the entire `nvim/` tree as a **seed**: `isSeed` in Ryoku's
`cli/internal/updater/materialize.go` returns true for every `nvim/...` path, so
each shipped file is copied **only when that exact path is absent** and never
overwritten afterward. The `~/.config/ryoku/user_edits` overlay does **not**
work here: `IsLiveOwnedConfig` in `cli/internal/sys/useredits.go` returns true
for `nvim/...`, so `overlayUserEdits` deliberately skips it.

So the durable fix is to occupy the shipped paths in `~/.config/nvim` with inert
user-owned files. Ryoku sees them present and leaves them alone on every update.
Keep `~/.config/nvim/init.lua` as the Home Manager symlink: `isSeed` uses
`PathPresent` (lstat), so a symlink counts as present and is never replaced.

### Apply / re-apply (also after a fresh install)

```bash
set -e
root=~/.config/nvim

# Do NOT remove or overwrite $root/init.lua (Home Manager symlink).
for f in lua/config/autocmds.lua lua/config/keymaps.lua \
         lua/config/lazy.lua lua/config/options.lua \
         lua/plugins/99-ryoku-user.lua lua/plugins/ryoku-dashboard.lua \
         lua/plugins/ryoku.lua; do
  if [ -e "$root/$f" ]; then chmod u+w "$root/$f"; fi
  mkdir -p "$root/$(dirname "$f")"
  printf 'return {}\n' > "$root/$f"
done
: > "$root/.ryoku-lazyvim"
rm -f "$root/lazyvim.json"
rm -rf ~/.local/share/nvim/lazy/LazyVim
```

`lua/config/*` is never loaded by our `init.lua`, and `lua/plugins/*` is scanned
by lazy.nvim, where `return {}` declares zero plugins. `.ryoku-lazyvim` is an
inert shipped marker; keeping it empty stops materialize from re-seeding it.

### Verify

```bash
nvim --headless +q                 # no import-order warning, exit 0
ryoku owner ~/.config/nvim/lua/plugins/ryoku.lua   # class: seed
```

`ryoku materialize` (and `ryoku update`) must leave the `return {}` placeholders
untouched. If LazyVim ever comes back, the seed paths were deleted — re-run the
block above.
