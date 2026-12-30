# NitroUI 0.8 needs a newer Bun than 1.3. Source this file.
_nitro_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
if [ -x "$_nitro_root/.work/tools/node_modules/.bin/bun" ]; then
  export PATH="$_nitro_root/.work/tools/node_modules/.bin:$PATH"
fi
