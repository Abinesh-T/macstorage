# shellcheck shell=bash
#===============================================================================
# python — conda, Poetry and Pipenv folders, and virtual environments:
#          --venvs lists them; --rebuild and --remove act on one with --only
#===============================================================================

# The conda install the user owns, if any. MACSTORAGE_CONDA_BASE, when set
# (even empty), stands in for the search, so tests never touch a real conda.
conda_base(){
  local b
  if [ -n "${MACSTORAGE_CONDA_BASE+x}" ]; then
    [ -n "$MACSTORAGE_CONDA_BASE" ] && [ -d "$MACSTORAGE_CONDA_BASE/conda-meta" ] && echo "$MACSTORAGE_CONDA_BASE"
    return
  fi
  for b in /opt/miniconda3 /opt/anaconda3 /opt/miniforge3 "$H/miniconda3" "$H/anaconda3" \
           "$H/miniforge3" "$H/opt/miniconda3" "$H/opt/anaconda3"; do
    [ -d "$b/conda-meta" ] && [ -O "$b" ] && { echo "$b"; return 0; }
  done
  return 1
}
CONDA_BASE=""

# Conda's package downloads go at the safe level: conda fetches them again if
# an install needs one. The unpacked packages beside them are hard-linked into
# environments, so only `conda clean --packages` (in reclaim) may judge those.
# Conda environments, Poetry and Pipenv environments can move to the drive.
add_python(){
  CONDA_BASE=$(conda_base) || CONDA_BASE=""
  if [ -n "$CONDA_BASE" ]; then
    PURGEABLE+=("2|python|$CONDA_BASE/pkgs|conda package downloads, fetched again when needed|files:*.conda"
                "2|python|$CONDA_BASE/pkgs|conda package downloads (older format)|files:*.tar.bz2")
    RELOCATABLE+=("$CONDA_BASE/envs|conda-envs|Conda environments|$CONDA_BASE/envs/"
                  "$CONDA_BASE/pkgs|conda-pkgs|Conda package cache|$CONDA_BASE/bin/conda")
  fi
  RELOCATABLE+=("$H/Library/Caches/pypoetry|pypoetry|Poetry cache and environments|"
                "$H/.local/share/virtualenvs|pipenv|Pipenv environments|")
}

#--- virtual environments -------------------------------------------------------

# Where to look for project virtual environments: home and the external disks.
venv_roots(){
  if [ -n "${MACSTORAGE_VENV_ROOTS+x}" ]; then
    printf '%s\n' "$MACSTORAGE_VENV_ROOTS" | tr ':' '\n' | sed '/^$/d'; return
  fi
  printf '%s\n' "$H"
  local i; for ((i=0;i<EXT_COUNT;i++)); do printf '%s\n' "${EXT_VOLUMES[i]}"; done
}

# Every venv (a folder holding pyvenv.cfg) under the roots, one path a line.
# Homebrew's Cellar is left out: its formulae carry venvs of their own.
venv_paths(){
  local root
  venv_roots | while IFS= read -r root; do
    [ -d "$root" ] || continue
    find -x "$root" \( -name node_modules -o -name .git -o -name Library -o -name .Trash -o -name .Trashes \
         -o -name .Spotlight-V100 -o -name .fseventsd -o -name site-packages -o -name .cache -o -name Cellar -o -name Caskroom \) -prune \
         -o -name pyvenv.cfg -type f -user "$(id -u)" -print 2>/dev/null
  done | sed 's#/pyvenv.cfg$##' | sort -u
}

# A value from pyvenv.cfg ("key = value").
venv_cfg(){ awk -F' *= *' -v k="$2" '$1==k{print $2; exit}' "$1/pyvenv.cfg" 2>/dev/null | tr -d '\r'; }

# Full Python version a venv was made with, e.g. 3.13.2.
venv_version(){
  local v; v=$(venv_cfg "$1" version_info); [ -n "$v" ] || v=$(venv_cfg "$1" version)
  printf '%s' "$v"
}

# A venv works while its python still resolves; a link to a removed Python does not.
venv_works(){ [ -x "$1/bin/python" ]; }

# Days since anything in the venv's project folder changed (the venv,
# node_modules and .git left out: tools touch those on their own).
venv_idle(){
  local newest
  newest=$(find "$(dirname "$1")" -maxdepth 2 \( -name node_modules -o -name .git -o -name .venv -o -name venv \
           -o -name "$(basename "$1")" \) -prune -o -type f -print0 2>/dev/null \
           | xargs -0 stat -f %m 2>/dev/null | sort -n | tail -1)
  [ -n "$newest" ] || { echo 0; return; }
  echo $(( ($(date +%s) - newest) / 86400 ))
}

# Conda environments other than base, one path a line.
conda_envs(){
  local d
  [ -n "$CONDA_BASE" ] || return 0
  for d in "$CONDA_BASE"/envs/* "$H"/.conda/envs/*; do [ -d "$d/conda-meta" ] && printf '%s\n' "$d"; done
}

# The installed packages of a venv as requirement lines, read from its
# .dist-info folders, so even a venv whose Python is gone can be rebuilt.
# pip is left out: a new venv brings its own.
#
# The values come from files inside the environment, and a requirements file
# also takes options: a "Name: --index-url=…" would send every package of the
# rebuild to another index. A line is written only when each value looks like
# what it claims to be; anything else is skipped and named on stderr.
venv_requirements(){
  local d name ver url
  for d in "$1"/lib/python*/site-packages/*.dist-info; do
    [ -f "$d/METADATA" ] || continue
    name=$(awk -F': ' '$1=="Name"{print $2; exit}' "$d/METADATA" | tr -d '\r')
    ver=$(awk -F': ' '$1=="Version"{print $2; exit}' "$d/METADATA" | tr -d '\r')
    case "$(printf '%s' "$name" | tr 'A-Z_' 'a-z-')" in ''|pip) continue ;; esac
    url=""
    [ -f "$d/direct_url.json" ] && url=$(sed -n 's/.*"url": *"\([^"]*\)".*/\1/p' "$d/direct_url.json" | head -1)
    if ! requirement_ok "$name" "$ver" "$url"; then
      warn "skipped $(safe_name "$(basename "$d")"): its name, version or source is not a usable requirement" >&2
      continue
    fi
    if [ -n "$url" ] && grep -q '"editable": *true' "$d/direct_url.json"; then
      printf -- '-e %s\n' "${url#file://}"
    elif [ -n "$url" ]; then printf '%s @ %s\n' "$name" "$url"
    else printf '%s==%s\n' "$name" "$ver"; fi
  done
}

# <name> <version> <url> -> success when they form a plain requirement line:
# a PEP 508 name, a PEP 440 version, and a source that is https, git over
# https or a local file. Nothing may start with "-" or hold a space.
requirement_ok(){
  case "$1" in ''|-*|*[!A-Za-z0-9._-]*) return 1 ;; esac
  if [ -n "$3" ]; then
    case "$3" in *[[:space:]]*) return 1 ;; https://*|git+https://*|file:///*) return 0 ;; *) return 1 ;; esac
  fi
  case "$2" in ''|-*|*[!A-Za-z0-9.+!_-]*) return 1 ;; esac
}

# A Python of this major.minor version installed on the Mac, if there is one.
python_for(){ # <X.Y>
  local p
  for p in "$(command -v "python$1" 2>/dev/null)" "/opt/homebrew/opt/python@$1/bin/python$1" \
           "/usr/local/opt/python@$1/bin/python$1" "/Library/Frameworks/Python.framework/Versions/$1/bin/python$1"; do
    [ -n "$p" ] && [ -x "$p" ] && { echo "$p"; return 0; }
  done
  return 1
}

# True while a program runs from inside this environment.
env_busy(){ in_use "$1/bin/"; }

# --venvs --json
#   {"conda","items":[{"p","name","kind":"venv|conda","py","state":"ok|broken","s","idle","busy"}]}
venvs_json(){
  local v sep="" state busy
  printf '{"conda":%s,"items":[' "$(json_str "$CONDA_BASE")"
  while IFS= read -r v; do
    [ -n "$v" ] || continue
    state=broken; venv_works "$v" && state=ok
    busy=false; env_busy "$v" && busy=true
    printf '%s{"p":%s,"name":%s,"kind":"venv","py":%s,"state":"%s","s":%s,"idle":%s,"busy":%s}' "$sep" \
      "$(json_str "$v")" "$(json_str "$(basename "$(dirname "$v")")")" "$(json_str "$(venv_version "$v")")" \
      "$state" "$(size_own "$v")" "$(venv_idle "$v")" "$busy"; sep=","
  done <<EOF
$(venv_paths)
EOF
  while IFS= read -r v; do
    [ -n "$v" ] || continue
    busy=false; env_busy "$v" && busy=true
    printf '%s{"p":%s,"name":%s,"kind":"conda","py":"","state":"ok","s":%s,"idle":%s,"busy":%s}' "$sep" \
      "$(json_str "$v")" "$(json_str "$(basename "$v")")" "$(size_own "$v")" \
      $(( ($(date +%s) - $(stat -f %m "$v/conda-meta")) / 86400 )) "$busy"; sep=","
  done <<EOF
$(conda_envs)
EOF
  printf ']}\n'
}

# --venvs: the same list for a person.
venvs_list(){
  hdr "PYTHON ENVIRONMENTS"
  local v n=0
  while IFS= read -r v; do
    [ -n "$v" ] || continue; n=$((n+1))
    if venv_works "$v"; then printf '  %sok%s      ' "$G" "$N"; else printf '  %sbroken%s  ' "$R" "$N"; fi
    printf '%-9s %-8s %4sd idle  %s\n' "$(human "$(size_own "$v")")" "$(venv_version "$v")" "$(venv_idle "$v")" "$(tilde "$v")"
  done <<EOF
$(venv_paths)
EOF
  while IFS= read -r v; do
    [ -n "$v" ] || continue; n=$((n+1))
    printf '  conda   %-9s %-8s            %s\n' "$(human "$(size_own "$v")")" "" "$(tilde "$v")"
  done <<EOF
$(conda_envs)
EOF
  [ "$n" = 0 ] && echo "  ${D}none found${N}"
  echo
  echo "  ${D}broken: the Python it was made with is gone — rebuild it with the same packages:${N}"
  echo "  ${C}macstorage --venvs --rebuild --only <path> --apply${N}"
  echo "  ${C}macstorage --venvs --remove --only <path> --apply${N}   ${D}to the Trash${N}"
  return 0
}

# Recreates a venv with a Python of the same minor version and installs the
# packages it had. The old one is set aside until the new one is complete,
# and comes back if anything fails.
venv_rebuild(){ # <venv>
  local v="$1" full xy req aside prompt out py
  full=$(venv_version "$v"); xy=$(printf '%s' "$full" | cut -d. -f1-2)
  [ -n "$xy" ] || { err "$(tilde "$v"): no Python version in pyvenv.cfg"; return 1; }
  mkdir -p "$CFG_DIR/venvs"
  req="$CFG_DIR/venvs/$(printf '%s' "$v" | tr '/ ' '__')-$(date +%Y%m%d-%H%M%S).txt"
  venv_requirements "$v" > "$req"
  prompt=$(venv_cfg "$v" prompt)
  printf '  %srebuild%s %s  Python %s, %d packages\n' "$Y" "$N" "$(tilde "$v")" "$xy" "$(grep -c . "$req")"
  if [ "$APPLY" != 1 ]; then echo "  ${D}requirements: $req${N}"; return 0; fi
  if ! command -v uv >/dev/null 2>&1; then
    py=$(python_for "$xy") || { err "Python $xy is not installed — install it (brew install python@$xy) and try again"; return 1; }
  fi
  aside="$v.macstorage-old"
  rm -rf "$aside"; mv "$v" "$aside" || { err "could not set $(tilde "$v") aside"; return 1; }
  # uv finds or downloads the Python itself; otherwise the one found above.
  if command -v uv >/dev/null 2>&1; then
    out=$( { uv venv --quiet --python "$xy" ${prompt:+--prompt "$prompt"} "$v" &&
             uv pip install --quiet --python "$v/bin/python" -r "$req"; } 2>&1 )
  else
    out=$( { "$py" -m venv ${prompt:+--prompt "$prompt"} "$v" &&
             "$v/bin/python" -m pip install --quiet -r "$req"; } 2>&1 )
  fi
  # shellcheck disable=SC2181  # the status of the block above
  if [ $? = 0 ]; then
    remove_to_trash "$aside" || rm -rf "$aside"
    ok "rebuilt with $("$v/bin/python" --version 2>&1)"
    return 0
  fi
  rm -rf "$v"; mv "$aside" "$v"
  err "rebuild failed — the old environment is back as it was"
  printf '%s\n' "$out" | tail -12 | sed 's/^/  /'
  echo "  ${D}requirements: $req${N}"
  return 1
}

# The environments --only may name: a venv found by the search, or a conda env.
known_env(){ # <path>
  local v
  while IFS= read -r v; do [ "$v" = "$1" ] && return 0; done <<EOF
$(venv_paths; conda_envs)
EOF
  return 1
}

# --venvs with --rebuild or --remove: act on the --only environments.
venvs_act(){
  local i failed=0 p
  for ((i=0;i<ONLY_COUNT;i++)); do
    known_env "${ONLY[i]}" || { err "not a Python environment macstorage found, refusing: ${ONLY[i]}"; echo "  nothing was changed"; return 2; }
  done
  for ((i=0;i<ONLY_COUNT;i++)); do
    p="${ONLY[i]}"
    if env_busy "$p"; then err "$(tilde "$p") is in use — stop the program running from it first"; failed=$((failed+1)); continue; fi
    if [ "$VENV_ACTION" = rebuild ]; then
      [ -f "$p/pyvenv.cfg" ] || { err "$(tilde "$p") is a conda environment — rebuild it with conda"; failed=$((failed+1)); continue; }
      venv_rebuild "$p" || failed=$((failed+1))
    else
      printf '  %strash%s   %-9s %s\n' "$Y" "$N" "$(human "$(size_own "$p")")" "$(tilde "$p")"
      [ "$APPLY" = 1 ] || continue
      if remove_to_trash "$p"; then ok "moved to the Trash"; else err "could not move $(tilde "$p") to the Trash"; failed=$((failed+1)); fi
    fi
  done
  [ "$failed" = 0 ]
}

do_venvs(){
  if [ -n "$VENV_ACTION" ]; then
    [ "$ONLY_COUNT" -gt 0 ] || { err "--$VENV_ACTION needs --only <environment>"; return 2; }
    venvs_act; return
  fi
  if [ "$JSON" = 1 ]; then venvs_json; else venvs_list; fi
}
