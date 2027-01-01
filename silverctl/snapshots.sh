# shellcheck shell=bash
# snapshots: copies of the Windows folder and settings from before an update

# 게임이나 Wine이 업데이트되기 전에 Windows 폴더, 레지스트리, 런처 설정, 게임 설정 파일을 떠 두고, 업데이트 뒤에 안 켜지면 되돌려요.
# 게임 파일은 넣지 않아요 (서버가 최신 판을 요구해요). APFS에서는 복제라 바뀐 만큼만 자리를 써요 (맥 12/22: 2.2GB를 0.7초에).
#   snapshots/<때>-<종류>/  windows/ reg/ state/ game/ meta(맨 끝에 써요: 없으면 만들다 만 것)
#   종류: patch(공식 실행기를 켜기 전), wine(Wine을 바꾸기 전), manual(직접), undo(되돌리기 직전 상태)
# 되돌리는 중에 끊기면 SNAP_JOURNAL이 남고, 다음 명령이 파일 바꾸기를 처음부터 다시 해서 끝내요 (몇 번을 다시 해도 결과가 같아요).
SNAP_DIR="$APP_HOME/snapshots"
SNAP_JOURNAL="$APP_HOME/.snapshot-restoring"   # "<pid> <id>"
SNAP_REGS="system.reg user.reg userdef.reg .silver-applied"
# 설정과 짝인 표시 파일들: settings.conf만 되돌리면 짝이 안 맞아서 같이 떠 둬요
SNAP_STATE="settings.conf low-spec.saved low-spec.fsrmark .fsr-fg-applied .web-gpu-applied .dx-applied .dx-chosen .preset-battery .engine-auto .rec-fps"
SNAP_DAY=86400
snap_load() { # <id>  meta를 SM_* 변수로 (상태 확인이 자주 불러서 프로그램을 안 띄워요)
  local k v
  SM_kind="" SM_when=0 SM_game="" SM_wine="" SM_arch="" SM_ok=0
  while IFS='=' read -r k v || [ -n "$k" ]; do
    case "$k" in kind) SM_kind="$v" ;; when) SM_when="$v" ;; game) SM_game="$v" ;; wine) SM_wine="$v" ;; arch) SM_arch="$v" ;; ok) SM_ok="$v" ;; esac
  done 2>/dev/null < "$SNAP_DIR/$1/meta" || return 1
  [[ "$SM_when" =~ ^[0-9]+$ ]] || SM_when=0
  SM_key="$SM_game|$SM_wine"
}
snap_ids() { # [종류]  다 만들어진 것만, 새것부터 (이름이 날짜라서 이름순의 거꾸로예요)
  local d n i ids=()
  for d in "$SNAP_DIR"/[0-9]*/; do
    [ -f "$d/meta" ] || continue
    n="${d%/}"; n="${n##*/}"
    [ -z "${1:-}" ] || [ "${n##*-}" = "$1" ] || continue
    ids+=("$n")
  done
  for ((i = ${#ids[@]} - 1; i >= 0; i--)); do echo "${ids[i]}"; done
}
runtime_arch_read() { if runtime_arm64; then REPLY=arm64; else REPLY=x86_64; fi; }
runtime_arch() { local REPLY; runtime_arch_read; echo "$REPLY"; }
snap_usable() { # <id> <지금 Wine의 종류>  snap_load 뒤에. arm64와 기본 Wine은 시스템 DLL이 달라서 섞을 수 없어요
  [ "$SM_ok" = 1 ] && [ "$SM_arch" = "$2" ] && [ -s "$SNAP_DIR/$1/windows/system32/kernel32.dll" ]
}
snap_key_read() { local k; game_version_read; k="$REPLY"; runtime_active_read; REPLY="$k|$REPLY"; }
snap_key() { local REPLY; snap_key_read; echo "$REPLY"; }
snap_make() { # <종류>  Wine이 꺼져 있을 때만 불러요. 만든 id를 찍어요 (2: 공간 부족)
  local kind="$1" id tmp ok=0 fb i arch=x86_64
  [ -d "$DRIVE_C/windows" ] || return 1
  if prefix_ok; then ok=1; elif [ "$kind" != undo ]; then return 1; fi   # 망가진 환경은 되돌리기 직전 것만 떠요
  if prefix_arm64; then arch=arm64; fi
  fb="$(free_bytes "$APP_HOME" 2>/dev/null || echo 0)"; [[ "$fb" =~ ^[0-9]+$ ]] || fb=0
  [ "$fb" -gt 2147483648 ] || return 2
  mkdir -p "$SNAP_DIR" 2>/dev/null || return 1
  for i in 1 2 3 4 5; do   # 같은 초에 두 번이면 1초 기다려요
    id="$(date +%Y%m%d-%H%M%S)-$kind"; tmp="$SNAP_DIR/.part-$id"
    if [ ! -e "$SNAP_DIR/$id" ] && mkdir "$tmp" 2>/dev/null; then break; fi
    [ "$i" -lt 5 ] || return 1
    sleep 1
  done
  echo "$$" > "$tmp/pid"
  if snap_finish "$id" "kind=$kind"$'\n'"when=$(date +%s)"$'\n'"game=$(game_version)"$'\n'"wine=$(runtime_active)"$'\n'"engine=$(engine_current)"$'\n'"arch=$arch"$'\n'"ok=$ok"; then
    echo "$id"; return 0
  fi
  rm -rf "${SNAP_DIR:?}/.part-${id:?}"; return 1
}
snap_finish() { # <id> <meta에 적을 줄들>  .part-<id>를 채우고 제 이름을 줘요. 하다 만 것을 다시 불러도 돼요 (Swift 판이 도중에 죽었을 때)
  local tmp="$SNAP_DIR/.part-$1"
  if core_on; then
    CORE_FACTS=""; core_fact snapshot "$1"; core_fact about "$2"; core_fact saved "$(saved_dir)"
    if core_do make-snapshot; then return 0; fi
  fi
  if [ ! -d "$tmp" ] && [ -f "$SNAP_DIR/$1/meta" ]; then return 0; fi
  snap_fill "$tmp" && printf '%s\n' "$2" 2>/dev/null > "$tmp/meta" && mv "$tmp" "$SNAP_DIR/$1"
}
snap_fill() { # <만드는 폴더>
  local t="$1" f src
  rm -rf "${t:?}/windows" "${t:?}/reg" "${t:?}/state" "${t:?}/game" "${t:?}/meta"
  chmod 700 "$t" || return 1   # 레지스트리에 로그인 흔적이 있을 수 있어요
  mkdir -p "$t/reg" "$t/state" "$t/game" || return 1
  clone_dir "$DRIVE_C/windows" "$t/windows" 2>/dev/null || return 1
  for f in $SNAP_REGS; do [ ! -f "$PREFIX/$f" ] || cp -p "$PREFIX/$f" "$t/reg/$f" 2>/dev/null || return 1; done
  for f in $SNAP_STATE; do [ ! -f "$APP_HOME/$f" ] || cp -p "$APP_HOME/$f" "$t/state/$f" 2>/dev/null || return 1; done
  src="$(saved_dir)"
  for f in $CONFIG_FILES; do
    [ -f "$src/$f" ] || continue
    { mkdir -p "$t/game/$(dirname "$f")" && cp -p "$src/$f" "$t/game/$f"; } 2>/dev/null || return 1
  done
}
snap_drop() { # <id>  이름부터 바꿔서 반쯤 지워진 것이 목록에 남지 않게
  rm -rf "${SNAP_DIR:?}/.drop-${1:?}"
  mv "${SNAP_DIR:?}/${1:?}" "${SNAP_DIR:?}/.drop-${1:?}" 2>/dev/null || return 1
  rm -rf "${SNAP_DIR:?}/.drop-${1:?}"
}
snap_prune() { # [지우지 않을 id] [업데이트 전 것 가운데 남길 새것 수, 기본 3]
  local id k seen=$'\n' n=0 kinds=0 keep="${1:-}" top="${2:-3}"
  if core_on; then
    CORE_FACTS=""; core_fact keep "$keep"; core_fact top "$top"
    if core_do prune-snapshots; then return 0; fi
  fi
  # 업데이트 전 것: 새것 3개, 그리고 그보다 오래됐어도 게임·Wine 판이 다른 것은 판마다 가장 새것 하나씩 (판 네 가지까지)
  while IFS= read -r id; do
    { [ -n "$id" ] && snap_load "$id"; } || continue
    n=$((n + 1))
    case "$seen" in
      *$'\n'"$SM_key"$'\n'*) [ $n -le "$top" ] || [ "$id" = "$keep" ] || snap_drop "$id" || true ;;
      *) kinds=$((kinds + 1)); seen="$seen$SM_key"$'\n'; [ $n -le "$top" ] || [ $kinds -le $((top + 1)) ] || [ "$id" = "$keep" ] || snap_drop "$id" || true ;;
    esac
  done < <(snap_ids patch)
  for k in wine undo; do
    n=0
    while IFS= read -r id; do [ -n "$id" ] || continue; n=$((n + 1)); [ $n -le 2 ] || [ "$id" = "$keep" ] || snap_drop "$id" || true; done < <(snap_ids "$k")
  done
  # 만들다 끊긴 것과 지우다 끊긴 것
  for k in "$SNAP_DIR"/.part-* "$SNAP_DIR"/.drop-*; do
    [ -d "$k" ] || continue
    pid_file_alive "$k/pid" || rm -rf "${SNAP_DIR:?}/$(basename "${k:?}")"
  done
  return 0
}
# 공식 실행기를 켜기 직전에 불러요: 게임이나 Wine 판이 바뀌었거나 하루가 지났으면 하나 떠요. 실패해도 게임은 켜요.
snap_auto() {
  local last age
  { [ -d "$DRIVE_C/windows" ] && [ -n "$(game_version)" ]; } || return 0   # 게임을 받기 전에는 지킬 게 없어요
  if wine_running || game_up || launcher_up; then return 0; fi        # 레지스트리를 쓰는 중일 수 있어요
  last="$(snap_ids patch | head -1 || true)"
  if [ -n "$last" ] && snap_load "$last" && [ "$SM_key" = "$(snap_key)" ]; then
    age=$(( $(date +%s) - SM_when ))
    if [ "$age" -ge 0 ] && [ "$age" -lt $SNAP_DAY ]; then return 0; fi
    [ "$(fs_type "$APP_HOME")" = apfs ] || return 0   # 복제가 안 되는 디스크에서는 판이 바뀔 때만 떠요 (통째로 복사돼요)
  fi
  snap_make patch >/dev/null || return 0   # lint: ok dies-in-or everyone calls this in ( ), a start goes on without a snapshot
  snap_prune
}
snap_before_wine() { # Wine을 바꾸기 직전에
  { [ -d "$DRIVE_C/windows" ] && prefix_ok; } || return 0
  prefix_stop
  snap_make wine >/dev/null || return 0   # lint: ok dies-in-or everyone calls this in ( ), a start goes on without a snapshot
  snap_prune
}
snap_check_id() {
  case "$1" in ""|*[!0-9a-z-]*) die "그런 스냅샷이 없어요: %s" "$1" ;; esac
  [ -f "$SNAP_DIR/$1/meta" ] || die "그런 스냅샷이 없어요: %s" "$1"
}
snap_settings() { # <스냅샷의 settings.conf> <Wine 종류>  없으면(그때는 다 기본값) Wine 종류 한 줄만
  [ ! -f "$1" ] || LC_ALL=C grep -av '^runtime_flavor=' "$1" || [ $? = 1 ] || return 1
  printf 'runtime_flavor=%s\n' "$2"
}
snap_put() { # <id>  파일만 바꿔요 (Wine은 안 켜요). 중간에 끊겨도 다시 부르면 끝나요
  local s="$SNAP_DIR/$1" f dst fl
  if core_on; then
    CORE_FACTS=""; core_fact snapshot "$1"; core_fact saved "$(saved_dir)"
    if core_do put-snapshot; then return 0; fi
  fi
  { [ -d "$DRIVE_C" ] && [ -d "$s/windows" ]; } || return 1
  # 지난번에 두 이름 사이에서 끊겼으면 쓰던 것부터 제자리에: 이번에 자리가 모자라서 못 해도 환경이 없는 채로 남지 않아요
  if [ ! -d "$DRIVE_C/windows" ] && [ -d "$DRIVE_C/windows.snap-old" ]; then mv "$DRIVE_C/windows.snap-old" "$DRIVE_C/windows" || return 1; fi
  # 먼저 새 파일을 모두 옆에 만들어요: 자리가 모자라면 여기서 멈추고, 쓰던 것은 하나도 안 바뀌어요
  rm -rf "${DRIVE_C:?}/windows.snap-new"
  clone_dir "$s/windows" "${DRIVE_C:?}/windows.snap-new" 2>/dev/null || { rm -rf "${DRIVE_C:?}/windows.snap-new"; return 1; }
  for f in $SNAP_REGS; do
    rm -f "${PREFIX:?}/${f:?}.snap-new"
    if [ -f "$s/reg/$f" ] && ! cp -p "$s/reg/$f" "$PREFIX/$f.snap-new" 2>/dev/null; then rm -rf "${DRIVE_C:?}/windows.snap-new"; return 1; fi
  done
  if [ -d "$DRIVE_C/windows" ]; then
    rm -rf "${DRIVE_C:?}/windows.snap-old"; mv "$DRIVE_C/windows" "$DRIVE_C/windows.snap-old" || return 1
  fi
  mv "$DRIVE_C/windows.snap-new" "$DRIVE_C/windows" || { mv "$DRIVE_C/windows.snap-old" "$DRIVE_C/windows" 2>/dev/null; return 1; }
  for f in $SNAP_REGS; do
    if [ -f "$PREFIX/$f.snap-new" ]; then mv -f "$PREFIX/$f.snap-new" "$PREFIX/$f" || return 1; else rm -f "${PREFIX:?}/${f:?}"; fi
  done
  rm -f "${PREFIX:?}/.update-timestamp" "${PREFIX:?}/.silver-broken"   # wineboot이 환경을 지금 Wine에 다시 맞춰요
  rm -rf "${DRIVE_C:?}/windows.snap-old"
  # 런처 설정: Wine 종류는 지금 깔린 Wine과 짝이라 지금 값을 둬요
  fl="$(setting runtime_flavor)"
  for f in $SNAP_STATE; do
    if [ "$f" = settings.conf ]; then write_from "$APP_HOME/$f" snap_settings "$s/state/$f" "$fl" || return 1
    elif [ -f "$s/state/$f" ]; then
      { cp -p "$s/state/$f" "$APP_HOME/$f.snap-new" && mv -f "$APP_HOME/$f.snap-new" "$APP_HOME/$f"; } 2>/dev/null || return 1
    else rm -f "${APP_HOME:?}/${f:?}"; fi
  done
  dst="$(saved_dir)"
  [ -d "$dst" ] || return 0
  for f in $CONFIG_FILES; do
    [ -f "$s/game/$f" ] || continue
    { mkdir -p "$dst/$(dirname "$f")" && cp -p "$s/game/$f" "$dst/$f.snap-new" && mv -f "$dst/$f.snap-new" "$dst/$f"; } 2>/dev/null || return 1
  done
}
snap_guard() { # <명령>  main이 불러요: 되돌리는 중이면 게임을 켜지 않게 하고, 되돌리다 끊겼으면 끝내요
  local pid="" id="" lock="$SNAP_JOURNAL.lock" i
  [ -f "$SNAP_JOURNAL" ] || return 0
  read -r pid id < "$SNAP_JOURNAL" || true
  if [[ "$pid" =~ ^[0-9]+$ ]] && grep -q 'snapshot' < <(ps -p "$pid" -o command= 2>/dev/null); then
    case "$1" in play|launcher-warm|game-update|get-game|install-all|install-runtime|runtime-rollback|repair|setup|init-prefix|engine|set|snapshot|move-home)
      die "스냅샷으로 되돌리는 중이에요. 끝난 뒤에 다시 해 주세요." ;; esac
    return 0
  fi
  if ! mkdir "$lock" 2>/dev/null; then   # 앱이 여러 명령을 한꺼번에 불러요: 하나만 고치고 나머지는 기다려요
    for i in $(seq 100); do [ -d "$lock" ] || return 0; sleep 0.2; done
    rmdir "$lock" 2>/dev/null || true; return 0
  fi
  if [ -z "$id" ] || [ ! -f "$SNAP_DIR/$id/meta" ]; then rm -f "${SNAP_JOURNAL:?}"
  elif ! wine_running && ( snap_put "$id" ) >/dev/null 2>&1; then rm -f "${SNAP_JOURNAL:?}"; fi
  rmdir "$lock" 2>/dev/null || true
  return 0
}
cmd_snapshots() { CORE_FACTS=""; core_answer snapshots snapshots_lines; }
snapshots_lines() { # 목록: snapshot=<id>|<종류>|<때>|<게임 판>|<Wine>|<되돌릴 수 있으면 1>
  local id arch; arch="$(runtime_arch)"
  while IFS= read -r id; do
    { [ -n "$id" ] && snap_load "$id"; } || continue
    echo "snapshot=$id|$SM_kind|$SM_when|$SM_game|$SM_wine|$(snap_usable "$id" "$arch" && echo 1 || echo 0)"
  done < <(snap_ids)
}
snap_before_read() { # 지금과 게임이나 Wine 판이 다른 가장 새 스냅샷 "<id> <때>" (업데이트 전 상태). 없으면 빈칸
  local id now arch
  REPLY=""
  [ -d "$SNAP_DIR" ] || return 0
  snap_key_read; now="$REPLY"; runtime_arch_read; arch="$REPLY"; REPLY=""
  while IFS= read -r id; do
    { [ -n "$id" ] && [ "${id##*-}" != undo ] && snap_load "$id"; } || continue
    if [ "$SM_key" != "$now" ] && snap_usable "$id" "$arch"; then REPLY="$id $SM_when"; return 0; fi
  done < <(snap_ids)
}
cmd_snapshot() { # make | restore <id> | delete <id>
  local id rc=0 undo eng
  case "${1:-}" in
    make)
      need_prefix
      wine_idle || die "게임과 공식 실행기를 끈 뒤에 해 주세요."
      prefix_ok || die "Windows 환경이 망가져 있어서 스냅샷을 만들지 않았어요. ‘자동으로 고치기’를 눌러 주세요."
      id="$(snap_make manual)" || rc=$?
      [ $rc != 2 ] || die "공간이 모자라서 스냅샷을 만들지 못했어요 (2GB는 비어 있어야 해요)."
      [ $rc = 0 ] || die "스냅샷을 만들지 못했어요."
      snap_prune; echo "snapshot_made=$id" ;;
    delete) snap_check_id "${2:-}"; snap_drop "$2" || die "스냅샷을 지우지 못했어요."; echo "snapshot_deleted=$2" ;;
    restore)
      id="${2:-}"; snap_check_id "$id"; need_wine; prefix_free
      wine_idle || die "게임과 공식 실행기를 끈 뒤에 해 주세요."
      snap_load "$id"; snap_usable "$id" "$(runtime_arch)" || die "지금 깔린 Wine과 맞지 않거나 덜 만들어진 스냅샷이라 되돌릴 수 없어요."
      say "Windows 환경과 설정을 스냅샷으로 되돌리기"
      undo="$(snap_make undo)" || die "지금 상태를 먼저 떠 두지 못해서 되돌리지 않았어요. 저장 공간을 확인해 주세요."
      snap_prune "$id"
      echo "$$ $id" | write_file "$SNAP_JOURNAL" || die "스냅샷으로 되돌리지 못했어요. 원래 상태는 그대로예요."
      if ! snap_put "$id"; then
        echo "$$ $undo" | write_file "$SNAP_JOURNAL" || true   # lint: ok swallowed the old journal stays, and the next command finishes that restore
        if snap_put "$undo"; then rm -f "${SNAP_JOURNAL:?}"; die "스냅샷으로 되돌리지 못했어요. 원래 상태는 그대로예요."; fi
        die "스냅샷으로 되돌리지 못했어요. 저장 공간을 비우고 런처를 다시 열면 마저 정리해요."
      fi
      rm -f "${SNAP_JOURNAL:?}" "${LAUNCHER_STALE:?}"
      say "Windows 환경 다시 맞추기"
      prefix_wow || true
      eng="$(setting engine)"
      if [ "$eng" = d3dmetal ] && ! runtime_arm64 && [ ! -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then eng=dxmt; engine_auto_dxmt; fi
      engine_refit "$eng"
      apply_settings
      wine_settle 2>/dev/null
      prefix_ok || die "되돌린 Windows 환경이 켜지지 않아요. ‘자동으로 고치기’를 눌러 주세요."
      echo "snapshot_restored=$id"; echo "snapshot_undo=$undo" ;;
    *) die "모르는 명령이에요: %s (./silverctl.sh help)" "snapshot ${1:-}" ;;
  esac
}
