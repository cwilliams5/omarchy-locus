#!/bin/bash
# Warmer than hyprsunset's 1000K floor. Sets a Hyprland screen shader that scales
# green and blue down by STEP tenths, so 10 leaves only red, and 0 takes it off.
# Usage: warm-shader.sh STEP
#
# Another screen shader that is already set, like a grayscale one, is kept: its
# main() is renamed and run first, then the warmth goes on top. A config reload
# drops the shader, and Locus runs this again on Hyprland's configreloaded event.
set -u
# A failed hyprctl inside a pipe must fail the pipe: without this, a failed
# read looked like "no shader of Locus's" and the deep red stayed.
set -o pipefail

step=${1:-0}
[[ $step =~ ^([0-9]|10)$ ]] || { echo "STEP must be 0 to 10" >&2; exit 2; }

# Only the session's own runtime folder: never a shared one like /tmp, where
# someone else could leave a "base" file for us to read. Locus makes and
# checks it at every start too (its note and claim live there).
[[ -n ${XDG_RUNTIME_DIR:-} ]] || { echo "XDG_RUNTIME_DIR isn't set" >&2; exit 1; }
dir="$XDG_RUNTIME_DIR/locus"
mkdir -p -m 700 "$dir" || exit 1
[[ -d $dir && ! -L $dir && -O $dir ]] || { echo "$dir isn't ours" >&2; exit 1; }
chmod 700 "$dir"

# One run at a time, Locus's teardown included: a lock on that folder (not on
# this script, whose file an update replaces, so an old teardown and a new
# instance's run would each hold "the lock" on a different file). Nothing is
# created for it. A bounded wait: Locus runs this under a deadline too.
exec 9<"$dir" && flock -w 5 9 || exit 1

current=$(hyprctl getoption decoration:screen_shader -j 2>/dev/null | jq -r '.str // ""') || exit 1
[[ $current == "[[EMPTY]]" ]] && current=""

# Taking it off while the shader on screen isn't Locus's (the start-up check
# after every shell start, usually): nothing to do, and nothing to create.
if ((step == 0)) && [[ $current != "$dir/"* ]]; then
  exit 0
fi

# The shader that was there before ours, remembered across runs, one file per
# Hyprland session (two at once would otherwise give back each other's). The
# single file an older version kept is read when there's no session's own.
# Read only as a regular file of ours, and at most 4 KB (a path), never
# following a link; written through a new file renamed into place.
read_base() { [[ -f $1 && ! -L $1 && -O $1 ]] && head -c 4096 -- "$1"; }
base_file="$dir/base"
[[ ${HYPRLAND_INSTANCE_SIGNATURE:-} =~ ^[A-Za-z0-9_]+$ ]] && base_file="$dir/base-$HYPRLAND_INSTANCE_SIGNATURE"
if [[ $current == "$dir/"* ]]; then
  base=$(read_base "$base_file" || read_base "$dir/base")
else
  base=$current
  # hyprctl sends a request containing one of these to something other than
  # Hyprland (main.cpp's routing), so the eval that would put this shader
  # back couldn't: never wrap it.
  case $base in *"/hyprsunset"* | *"/hyprpaper"* | *"/--batch"* | *"/instances"*)
    echo "refusing a shader path hyprctl would send elsewhere" >&2; exit 1 ;;
  esac
  { printf '%s' "$base" >"$base_file.$$" && mv -f "$base_file.$$" "$base_file"; } || exit 1
fi

set_shader() {
  [[ $1 == "$current" ]] && return 0
  # The path goes inside a Lua long string: refuse anything that could end it
  # (a path ending in "]" does too: [[/x/y]]]).
  case $1 in *']]'* | *']' | *$'\n'*) echo "refusing an unusual shader path" >&2; return 1 ;; esac
  hyprctl eval "hl.config({ decoration = { screen_shader = [[$1]] } })" >/dev/null || return 1
  # hyprctl exits 0 even when Hyprland refuses: read it back.
  local now
  now=$(hyprctl getoption decoration:screen_shader -j 2>/dev/null | jq -r '.str // ""') || return 1
  [[ $now == "[[EMPTY]]" ]] && now=""
  [[ $now == "$1" ]] || { echo "Hyprland didn't take the shader" >&2; return 1; }
}

if ((step == 0)); then
  # A remembered shader whose path can't go in the Lua string safely: none is
  # put back, rather than leave the deep red on (as Locus's teardown does).
  case $base in *']]'* | *']' | *$'\n'*) base="" ;; esac
  set_shader "$base"
  exit
fi

keep=$(awk -v s="$step" 'BEGIN { printf "%.2f", 1 - s / 10 }')
out="$dir/warm-$step-$(printf '%s' "$base" | cksum | cut -d' ' -f1).frag"

# Hyprland can read the file at any moment, so it is never rewritten in place:
# a new version is built beside it and swapped in whole, and only if it changed.
tmp=$(mktemp "$dir/.warm-XXXXXX") || exit 1
trap 'rm -f "$tmp"' EXIT

if [[ -z $base ]]; then
  cat >"$tmp" <<GLSL
#version 300 es
// Made by Locus's warm-shader.sh: hyprsunset at 1000K, then less green and blue.
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
  vec4 pixel = texture(tex, v_texcoord);
  fragColor = vec4(pixel.r, pixel.gb * $keep, pixel.a);
}
GLSL
else
  # Wrap the other shader: only a regular file (a FIFO would hang the read)
  # of at most 64 KB, read once into a copy of ours. One we can't make sense
  # of is left alone.
  [[ -f $base && -r $base ]] || exit 1
  src=$(mktemp "$dir/.base-XXXXXX") || exit 1
  trap 'rm -f "$tmp" "$src"' EXIT
  head -c 65537 -- "$base" >"$src" || exit 1
  (( $(stat -c %s -- "$src") <= 65536 )) || exit 1
  # Its output: `out vec4 name;`, with or without a layout(...) qualifier
  # (`layout(location = 0) out vec4 fragColor;` once got gl_FragColor, which
  # doesn't compile in GLSL ES 3.00). gl_FragColor only without #version 300.
  color=$(grep -oP '^\s*(layout\s*\([^)]*\)\s*)?out\s+(highp\s+|mediump\s+|lowp\s+)?vec4\s+\K\w+' -- "$src" | head -1)
  if [[ -z $color ]]; then
    grep -qE '^[[:space:]]*#version[[:space:]]+3' -- "$src" && exit 1
    color=gl_FragColor
  fi
  grep -qE 'void[[:space:]]+main[[:space:]]*\([[:space:]]*(void)?[[:space:]]*\)' -- "$src" || exit 1
  {
    sed -E 's/void[[:space:]]+main[[:space:]]*\([[:space:]]*(void)?[[:space:]]*\)/void locusBase()/' -- "$src"
    cat <<GLSL

// Added by Locus's warm-shader.sh: the shader above, then less green and blue.
void main() {
  locusBase();
  $color.gb *= $keep;
}
GLSL
  } >"$tmp"
fi

cmp -s "$tmp" "$out" || mv -f "$tmp" "$out"

set_shader "$out" || exit 1
# Its files pile up, one per step and base shader: those of Locus's unused for
# a day go (another session's still in use is made again at its next run).
find "$dir" -maxdepth 1 -type f -name 'warm-*.frag' ! -name "${out##*/}" -mtime +0 -delete 2>/dev/null
exit 0
