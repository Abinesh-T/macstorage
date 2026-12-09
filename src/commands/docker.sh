# shellcheck shell=bash
#===============================================================================
# docker — report only, never runs anything
#===============================================================================

# where Docker Desktop actually stores its VM disk image
docker_disk(){
  local s p
  for s in "$H/Library/Group Containers/group.com.docker/settings-store.json" \
           "$H/Library/Group Containers/group.com.docker/settings.json"; do
    [ -f "$s" ] || continue
    p=$(grep -o '"\(DiskPath\|dataFolder\|DataFolder\)"[[:space:]]*:[[:space:]]*"[^"]*"' "$s" 2>/dev/null \
        | head -1 | sed 's/.*:[[:space:]]*"//; s/"$//')
    [ -n "$p" ] && { printf '%s' "$p"; return 0; }
  done
  p="$H/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
  [ -e "$p" ] && printf '%s' "$p"
}

docker_report(){
hdr "DOCKER"
local dd; dd=$(docker_disk)
if [ -z "$dd" ]; then echo "  ${D}Docker Desktop not detected${N}"; return 0; fi

echo "  disk image   $dd"
echo "  size         $(human "$(size_of "$dd")")"
if on_internal "$dd"; then
  echo "  location     ${Y}INTERNAL disk${N} ($(dev_of "$dd"))"
  echo
  echo "  ${B}Pruning here frees space on the disk that's full.${N}"
  echo "  ${C}docker image prune -a${N}      ${D}unused images${N}"
  echo "  ${C}docker builder prune${N}       ${D}build cache — usually the biggest chunk${N}"
  echo "  ${C}docker container prune${N}     ${D}stopped containers${N}"
  echo
  echo "  ${B}Better: move it off the internal disk entirely.${N}"
  echo "  Docker Desktop > Settings > Resources > Disk image location"
else
  echo "  location     ${G}EXTERNAL${N} ($(dev_of "$dd"))"
  df -h "$dd" 2>/dev/null | awk 'NR==2{printf "  that volume  %s used, %s free\n",$3,$4}'
  echo
  echo "  ${B}Pruning would not help your internal disk.${N}"
  echo "  ${D}It only reclaims space on the volume above, which has room.${N}"
  echo "  ${D}Leave your images alone unless that drive fills up.${N}"
fi

if docker info >/dev/null 2>&1; then
  sub "current usage"
  docker system df 2>/dev/null | sed 's/^/  /'
else
  sub "Docker is not running — start it for a usage breakdown"
fi

sub "about --volumes"
echo "  ${R}Never run 'docker system prune --volumes' casually.${N} It deletes named"
echo "  volumes, which is where Postgres/MySQL containers keep their data."
echo "  Bind mounts (a real folder you chose) are unaffected; named volumes are gone."
echo "  ${D}List them first:  docker volume ls${N}"
}
