# shellcheck shell=bash
section "python environments"
fixture
PROJ="$SANDBOX/Documents/shop"
make_venv(){ # <dir> <version> <python target>
  mkdir -p "$1/bin" "$1/lib/python${2%.*}/site-packages/requests-2.32.3.dist-info" \
           "$1/lib/python${2%.*}/site-packages/pip-24.0.dist-info" "$1/lib/python${2%.*}/site-packages/shop-0.1.dist-info"
  printf 'home = /nowhere/bin\nversion = %s\nprompt = shop\n' "$2" > "$1/pyvenv.cfg"
  printf 'Metadata-Version: 2.1\nName: requests\nVersion: 2.32.3\n' > "$1/lib/python${2%.*}/site-packages/requests-2.32.3.dist-info/METADATA"
  printf 'Metadata-Version: 2.1\nName: pip\nVersion: 24.0\n' > "$1/lib/python${2%.*}/site-packages/pip-24.0.dist-info/METADATA"
  printf 'Metadata-Version: 2.1\nName: shop\nVersion: 0.1\n' > "$1/lib/python${2%.*}/site-packages/shop-0.1.dist-info/METADATA"
  printf '{"url": "file://%s", "dir_info": {"editable": true}}' "$PROJ" > "$1/lib/python${2%.*}/site-packages/shop-0.1.dist-info/direct_url.json"
  ln -s "$3" "$1/bin/python"
  head -c 300000 /dev/urandom > "$1/lib/blob"
}
make_venv "$PROJ/.venv" 3.11.7 "/nowhere/python3.11"
make_venv "$SANDBOX/Documents/tool/.venv" 3.9.6 "/usr/bin/true"
mkdir -p "$SANDBOX/Documents/app/node_modules/x"; make_venv "$SANDBOX/Documents/app/node_modules/x/.venv" 3.9.6 /usr/bin/true
mkdir -p "$SANDBOX/brew/Cellar/awscli/2.0/libexec"; make_venv "$SANDBOX/brew/Cellar/awscli/2.0/libexec" 3.13.0 /usr/bin/true

out=$(run --venvs --json)
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null
  check "--venvs --json parses" $? "$out"
fi
row=${out#*\"p\":\"$PROJ/.venv\"}; row=${row%%\}*}
has "$row" '"state":"broken"';            check "a venv whose Python is gone is broken" $? "$row"
has "$row" '"py":"3.11.7"';               check "its Python version is read from pyvenv.cfg" $? "$row"
row=${out#*\"p\":\"$SANDBOX/Documents/tool/.venv\"}; row=${row%%\}*}
has "$row" '"state":"ok"';                check "a venv whose Python runs is ok" $? "$row"
hasnt "$out" "node_modules";              check "venvs inside node_modules are not listed" $?
hasnt "$out" "Cellar";                    check "Homebrew's own venvs are not listed" $?

out=$(run --venvs --rebuild --only "$PROJ/.venv")
has "$out" "Python 3.11, 2 packages";     check "a rebuild dry run counts the packages, pip left out" $? "$out"
req=$(ls "$SANDBOX"/.config/macstorage/venvs/*.txt 2>/dev/null | head -1)
reqs=$(cat "$req" 2>/dev/null)
has "$reqs" "requests==2.32.3";           check "pinned versions are kept" $? "$reqs"
has "$reqs" "-e $PROJ";                   check "an editable install is kept editable" $? "$reqs"
[ -L "$PROJ/.venv/bin/python" ];          check "a dry run changes nothing" $?

out=$(PATH="/usr/bin:/bin:/usr/sbin:/sbin" run --venvs --rebuild --only "$PROJ/.venv" --apply); rc=$?
[ "$rc" != 0 ] && [ -f "$PROJ/.venv/pyvenv.cfg" ] && [ -f "$PROJ/.venv/lib/blob" ]
check "a rebuild with no matching Python leaves the venv as it was" $? "$out"
[ ! -e "$PROJ/.venv.macstorage-old" ];    check "and leaves nothing set aside" $?

# A stand-in Python 3.11: "-m venv <dir>" makes a venv whose python accepts
# "-m pip install" (exiting with $FAKE_PIP) and "--version".
FAKEBIN="$SANDBOX/fakebin"; mkdir -p "$FAKEBIN"
cat > "$FAKEBIN/python3.11" <<'PYEOF'
#!/bin/bash
[ "$1 $2" = "-m venv" ] || exit 1
eval "dir=\${$#}"
mkdir -p "$dir/bin"; printf 'version = 3.11.9\n' > "$dir/pyvenv.cfg"
printf '#!/bin/bash\n[ "$1" = --version ] && { echo "Python 3.11.9"; exit 0; }\nexit ${FAKE_PIP:-0}\n' > "$dir/bin/python"
chmod +x "$dir/bin/python"
PYEOF
chmod +x "$FAKEBIN/python3.11"
out=$(FAKE_PIP=1 PATH="$FAKEBIN:/usr/bin:/bin:/usr/sbin:/sbin" run --venvs --rebuild --only "$PROJ/.venv" --apply); rc=$?
[ "$rc" != 0 ] && [ -L "$PROJ/.venv/bin/python" ] && [ -f "$PROJ/.venv/lib/blob" ]
check "when installing packages fails, the old venv comes back" $? "$out"
has "$out" "rebuild failed";              check "and the failure is reported" $? "$out"
out=$(PATH="$FAKEBIN:/usr/bin:/bin:/usr/sbin:/sbin" run --venvs --rebuild --only "$PROJ/.venv" --apply); rc=$?
[ "$rc" = 0 ] && [ -x "$PROJ/.venv/bin/python" ] && [ ! -L "$PROJ/.venv/bin/python" ]
check "a rebuild replaces the venv with a working one" $? "$out"
has "$out" "rebuilt with Python 3.11.9";  check "and names the Python it used" $? "$out"
[ -d "$SANDBOX/.Trash/.venv.macstorage-old" ]; check "the broken venv goes to the Trash" $?
out=$(run --venvs --remove --only "$SANDBOX/Documents" --apply); rc=$?
[ "$rc" != 0 ] && [ -d "$SANDBOX/Documents" ]; check "--only refuses a folder that is not an environment" $? "$out"
run --venvs --remove --only "$PROJ/.venv" --apply > /dev/null
[ ! -e "$PROJ/.venv" ] && [ -f "$SANDBOX/.Trash/.venv/pyvenv.cfg" ]; check "--remove moves the environment to the Trash" $?
[ -d "$PROJ" ];                           check "the project itself stays" $?

section "conda"
fixture
CB="$SANDBOX/miniconda3"
mkdir -p "$CB/conda-meta" "$CB/bin" "$CB/pkgs/numpy-2.0" "$CB/envs/lab/conda-meta"
head -c 400000 /dev/urandom > "$CB/pkgs/numpy-2.0.conda"
head -c 200000 /dev/urandom > "$CB/pkgs/old-1.0.tar.bz2"
head -c 100000 /dev/urandom > "$CB/pkgs/numpy-2.0/lib"
head -c 300000 /dev/urandom > "$CB/envs/lab/lib"
printf '#!/bin/sh\nexit 0\n' > "$CB/bin/conda"; chmod +x "$CB/bin/conda"
out=$(CONDA_BASE="$CB" run --json)
has "$out" "\"a\":\"$CB/pkgs\"";          check "conda's package downloads are offered" $? "$out"
has "$out" "files — conda package downloads"; check "with the number of files" $?
out=$(CONDA_BASE="$CB" run --venvs --json)
has "$out" "\"p\":\"$CB/envs/lab\",\"name\":\"lab\",\"kind\":\"conda\""; check "conda environments are listed" $? "$out"
out=$(CONDA_BASE="$CB" run --links --json)
has "$out" "\"p\":\"$CB/envs\"";          check "conda environments can move to a drive" $? "$out"
CONDA_BASE="$CB" run --safe --apply --no-report > /dev/null
[ ! -e "$CB/pkgs/numpy-2.0.conda" ] && [ ! -e "$CB/pkgs/old-1.0.tar.bz2" ]; check "--safe removes conda's downloads" $?
[ -f "$CB/pkgs/numpy-2.0/lib" ] && [ -f "$CB/envs/lab/lib" ]; check "unpacked packages and environments stay" $?
