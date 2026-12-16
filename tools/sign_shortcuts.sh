#!/usr/bin/env bash
set -euo pipefail
python3 tools/make_shortcuts.py
mkdir -p build/shortcuts
for src in build/unsigned/*.shortcut; do
  plutil -lint "$src"
  python3 tools/test_shortcut.py "$src"
  dst="build/shortcuts/$(basename "$src")"
  if python3 -c 'import subprocess,sys;sys.exit(subprocess.run(["/usr/bin/shortcuts","sign","--mode","anyone","--input",sys.argv[1],"--output",sys.argv[2]],timeout=100).returncode)' "$src" "$dst"; then
    test -s "$dst"
    python3 -c 'import sys,pathlib; data=pathlib.Path(sys.argv[1]).read_bytes(); assert data[:4]==b"AEA1";print("Signed",len(data))' "$dst"
  else
    printf 'Failed to sign: %s\n' "$src"
  fi
done
if [[ -f 'build/shortcuts/Счет Мини.shortcut' && -f 'build/shortcuts/Счет Пульт.shortcut' ]]; then
 shasum -a 256 build/shortcuts/*.shortcut
 (cd build/shortcuts && zip -q ../Schet-Shortcuts.zip *.shortcut)
else
 echo 'No complete signed distribution; do not use unsigned files.'
 exit 1
fi
