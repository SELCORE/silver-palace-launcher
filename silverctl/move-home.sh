# shellcheck shell=bash
# move-home: moving the data folder to another disk

home_missing() { [ -L "$APP_HOME" ] && [ ! -d "$APP_HOME" ]; }
vol_name() {
  local m; m="$(mount_of "$1")"
  case "$m" in
    /Volumes/*) basename "$m" ;;
    *) diskutil info "$m" 2>/dev/null | awk -F': +' '/Volume Name:/ {print $2; exit}' || true ;;
  esac
}
used_kb() { df -Pk "$1" 2>/dev/null | awk 'NR == 2 {print $3 + 0}'; }
cmd_home_info() {
  local real; real="$(home_real)"
  echo "home=$APP_HOME"
  echo "home_real=$real"
  echo "home_moved=$([ -L "$APP_HOME" ] && echo 1 || echo 0)"
  if home_missing; then echo "home_missing=1"; return 0; fi
  echo "home_missing=0"
  echo "home_bytes=$(( $(kb_of "$real") * 1024 ))"
  echo "home_free=$(free_bytes "$real")"
  echo "home_volume=$(vol_name "$real")"
  echo "home_fs=$(fs_type "$real")"
}
# <원본> <대상> <다른 파일 목록을 쓸 곳> [quick]  두 폴더가 같은지 봐요: 파일 내용(바이트까지), 링크가 가리키는 곳, 빠진 것과 남는 것.
# quick이면 내용 대신 크기와 고친 때만 봐요. 진행은 "p <0~100>" 줄로 찍어요. 다르면 1로 끝나고(못 읽으면 2) 목록은 NUL로 나눠 적어요.
# F_NOCACHE(48)로 읽어서 큰 폴더가 메모리 캐시를 밀어내지 않고, 되도록 디스크에 실제로 적힌 것을 읽어요.
tree_diff() {
  perl -e '
    use strict; use warnings; use Fcntl ":mode";
    $SIG{__DIE__} = sub { print STDERR @_; exit 2 };
    my ($src, $dst, $out, $quick) = @ARGV; $quick ||= "";
    my (@files, @bad); my ($total, $done, $last, $ns, $nd) = (0, 0, -1, 0, 0);
    $| = 1;
    sub walk { my ($top, $cb) = @_; my @q = ("");
      while (@q) { my $r = shift @q; my $d = $top . ($r eq "" ? "" : "/$r");
        opendir(my $h, $d) or die "opendir: $!\n"; my @n = grep { $_ ne "." && $_ ne ".." } readdir $h; closedir $h;
        for my $n (@n) { my $p = $r eq "" ? $n : "$r/$n"; my @s = lstat("$top/$p"); next if !@s;
          next if S_ISSOCK($s[2]) || S_ISFIFO($s[2]);
          $cb->($p, \@s); push @q, $p if S_ISDIR($s[2]); } } }
    walk($src, sub { my ($p, $s) = @_; my $m = $s->[2];
      $ns++; my @t = lstat("$dst/$p");
      if (!@t || S_IFMT($t[2]) != S_IFMT($m)) { push @bad, $p; }
      elsif (S_ISLNK($m)) { push @bad, $p if readlink("$src/$p") ne readlink("$dst/$p"); }
      elsif (S_ISREG($m)) {
        if ($t[7] != $s->[7] || ($m & 0111) != ($t[2] & 0111)) { push @bad, $p; }
        elsif ($quick) { push @bad, $p if int($t[9]) != int($s->[9]); }
        else { push @files, [$p, $s->[7]]; $total += $s->[7]; } } });
    my @extra;
    walk($dst, sub { my ($p, $s) = @_; $nd++; my @t = lstat("$src/$p"); push @extra, $p if !@t; });
    push @bad, @extra;
    push @bad, "." if !@bad && $nd != $ns;   # 이름이 대소문자만 다른 파일이 하나로 합쳐진 경우
    for my $f (@files) { my ($p, $sz) = @$f; my $ok = 0;
      if (open(my $a, "<:raw", "$src/$p") and open(my $b, "<:raw", "$dst/$p")) {
        if ($^O eq "darwin") { my $r = fcntl($a, 48, 1); $r = fcntl($b, 48, 1); }
        my ($x, $y); my $got = 0; $ok = 1;
        while (1) { my $n = sysread($a, $x, 4194304); my $k = sysread($b, $y, 4194304);
          if (!defined $n || !defined $k || $n != $k || $x ne $y) { $ok = 0; last; }
          last if !$n; $got += $n; $done += $n;
          my $pc = $total ? int($done * 100 / $total) : 100; if ($pc != $last) { print "p $pc\n"; $last = $pc; } }
        $ok = 0 if $got != $sz; }
      push @bad, $p if !$ok; }
    open(my $o, ">:raw", $out) or die "out: $!\n"; print $o map { "$_\0" } @bad; close $o or die "out: $!\n";
    exit(@bad ? 1 : 0);
  ' "$@"
}
COPY_PID=""
copy_left() { # <대상>  그 폴더로 복사하고 있는 ditto나 cp의 번호 (한 줄에 하나)
  ps -wwxo pid=,command= 2>/dev/null | TO=" $1" awk '{ n = length($0) - length(ENVIRON["TO"]) }
    n > 0 && substr($0, n + 1) == ENVIRON["TO"] && ($2 ~ /(^|\/)(ditto|cp)$/ || $3 ~ /(^|\/)ditto$/) { print $1 }'
}
copy_stop() { # <대상>  강제로 꺼진 명령이 남긴 복사를 꺼요. 살아 있으면 지운 폴더에 계속 써넣어요
  local i pids
  for ((i = 0; i < 50; i++)); do
    pids="$(copy_left "$1")"
    [ -n "$pids" ] || return 0
    # shellcheck disable=SC2086
    kill $pids 2>/dev/null || true
    sleep 0.2
  done
  return 1
}
copy_progress() { # <원본> <대상> <원본 KB>
  local u0 u pct last=-1 total="$3" vol rc=0
  vol="$(dirname "$2")"; u0="$(used_kb "$vol")"; u0="${u0:-0}"
  ditto "$1" "$2" & COPY_PID=$!
  # 이 스크립트가 강제로 꺼지면(KILL) 뒷정리를 못 해요: 복사만 혼자 남아 디스크를 채우지 않게 같이 꺼요
  ( while kill -0 $$ 2>/dev/null; do kill -0 "$COPY_PID" 2>/dev/null || exit 0; sleep 1; done; kill "$COPY_PID" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
  while kill -0 "$COPY_PID" 2>/dev/null; do
    sleep 2
    u="$(used_kb "$vol")"; u="${u:-$u0}"; pct=$(( (u - u0) * 100 / (total > 0 ? total : 1) ))
    [ $pct -gt 99 ] && pct=99; [ $pct -lt 0 ] && pct=0
    if [ "$pct" != "$last" ]; then
      progress "$pct" "데이터 옮기기 (%s/%s GB)" "$(( (u - u0) / 1048576 ))" "$(( total / 1048576 + 1 ))"; last=$pct
    fi
  done
  wait "$COPY_PID" || rc=$?
  COPY_PID=""; return $rc
}
# 데이터 폴더 옆의 <데이터 폴더>.move에 지금 어디까지 했는지 적어요. 전원이 나가거나 런처가 꺼져도 다음 명령이 이어서 마무리해요.
#   copy    복사와 대조 중: 원본은 그대로예요 → 만들다 만 복사본을 지워요
#   switch  대조가 끝나서 이름과 링크를 바꾸는 중: 원본(_bak)이 온전해요 → 새 자리가 있으면 잇고, 없으면 원본을 제자리로 돌려요
#   clean   새 자리로 읽고 쓰고 Wine이 켜지는 것까지 봤어요 → 원본만 지우면 끝이에요
MOVE_LOG="$APP_HOME.move"
MOVE_BAK="${APP_HOME}_bak"
move_kv() { awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print; exit}' "$MOVE_LOG" 2>/dev/null || true; }
move_put() { # <단계> <out|in|rename|rename-in> <새 자리> <원본> <복사본>
  local v i o="$4"
  v="$(move_kv vol)"; i="$(move_kv ino)"; [ -d "$o" ] || o="$APP_HOME/"   # _bak은 아직 없을 수 있어요
  [ -n "$v" ] || v="$(mount_of "$(dirname "$4")")"
  [ -n "$i" ] || i="$(ino_of "$o")"
  printf 'pid=%s\nstate=%s\nmode=%s\ntarget=%s\nold=%s\ntmp=%s\nvol=%s\nino=%s\n' "$$" "$1" "$2" "$3" "$4" "$5" "$v" "$i" | write_file "$MOVE_LOG"
}
ino_of() { perl -e 'my @s = lstat $ARGV[0]; print @s ? $s[1] : $!{ENOENT} ? "none" : "error"' "$1" 2>/dev/null || true; }   # 폴더의 번호: 이름을 바꿔도 그대로예요
move_live() { # 옮기는 프로세스가 살아 있나요 (맥을 다시 켜서 같은 번호를 다른 프로그램이 쓰는 경우는 빼요)
  local p; p="$(move_kv pid)"
  [[ "$p" =~ ^[0-9]+$ ]] && grep -q 'move-home' < <(ps -p "$p" -o command= 2>/dev/null)
}
ren() { perl -e 'rename($ARGV[0], $ARGV[1]) or exit 1' "$1" "$2" 2>/dev/null; }   # mv와 달리 대상이 폴더여도 그 안으로 들어가지 않아요
link_home() { # <대상>  링크를 옆에 만든 다음 이름을 바꿔 넣어요 (데이터 폴더 자리에 진짜 폴더가 있으면 실패해요)
  rm -f "${APP_HOME:?}.link"
  { ln -s "$1" "$APP_HOME.link" && ren "$APP_HOME.link" "$APP_HOME"; } || { rm -f "${APP_HOME:?}.link"; return 1; }
}
home_gone() { [ ! -e "$APP_HOME" ] && [ ! -L "$APP_HOME" ]; }
move_rm() { # <경로>  옮기기가 만든 복사본이나 다 옮긴 원본만 지워요: 지금 쓰는 데이터 폴더(와 그 윗 폴더)는 절대 지우지 않아요
  local r h
  { [ -n "${1:-}" ] && [ -d "$1" ] && [ ! -L "$1" ]; } || return 0
  case "$(basename "$1")" in
    "$APP_HOME_NAME"|"$APP_HOME_NAME.moving"|"$(basename "$APP_HOME")"|"$(basename "$APP_HOME").moving"|"$(basename "$MOVE_BAK")") ;;
    *) return 1 ;;
  esac
  r="$(cd "$1" && pwd -P)" || return 1
  h="$(home_real)"
  case "$h/" in "$r"/*) return 1 ;; esac
  rm -rf "${1:?}"
}
move_rm_later() { # <경로> [move_old_rm]  몇십 GB라 뒤에서 지우고, 다 지우면 기록을 없애요 (중간에 끊기면 다음 명령이 이어서 지워요)
  ( trap - EXIT ERR; set +e; "${2:-move_rm}" "$1" && rm -f "${MOVE_LOG:?}"; rm -f "${MOVE_LOG:?}.rm" ) >/dev/null 2>&1 &
  echo $! > "$MOVE_LOG.rm"
}
move_old_rm() { # <원본>  다 옮긴 원본을 지워요. 0 다 지웠어요, 1 못 지웠어요, 2 디스크가 빠졌어요 (기록을 남겨 두면 다시 꽂은 뒤 마저 지워요)
  local p n ino left=0; ino="$(move_kv ino)"
  [[ "$ino" =~ ^[0-9]+$ ]] || return 1
  # 지우다 끊긴 폴더가 멀쩡한 데이터 폴더처럼 보이지 않게 이름부터 바꿔요. 번호가 다르면 다른 폴더라 건드리지 않아요
  if [ "$1" != "$MOVE_BAK" ] && [ "$(ino_of "$1")" = "$ino" ] && [ ! -e "$1.moving" ]; then ren "$1" "$1.moving" || true; fi
  for p in "$1" "$1.moving"; do
    if [ "$(ino_of "$p")" = "$ino" ]; then move_rm "$p" 2>/dev/null || true; fi
    n="$(ino_of "$p")"; case "$n" in "$ino"|error|"") left=1 ;; esac
  done
  [ "$(mount_of "$(dirname "$1")")" = "$(move_kv vol)" ] || return 2
  return $left
}
move_recover() {
  local lock="$MOVE_LOG.lock" i
  pid_file_alive "$MOVE_LOG.rm" && return 0   # 이미 뒤에서 지우는 중이에요
  if ! mkdir "$lock" 2>/dev/null; then
    for i in $(seq 100); do [ -d "$lock" ] || return 0; sleep 0.2; done
    rmdir "$lock" 2>/dev/null || true; return 0   # 고치다 죽은 자물쇠: 다음 명령이 다시 해요
  fi
  move_recover_locked || true
  rmdir "$lock" 2>/dev/null || true
  return 0
}
move_recover_locked() {
  local st mode target old tmp
  st="$(move_kv state)"; mode="$(move_kv mode)"; target="$(move_kv target)"; old="$(move_kv old)"; tmp="$(move_kv tmp)"
  case "$st:$mode" in
    copy:*)   # 디스크가 빠져 있으면 복사본이 거기 남아요: 다음에 같은 곳으로 옮길 때 지워요
      move_rm_later "$tmp"; return 0 ;;
    switch:rename)
      if [ ! -d "$APP_HOME" ]; then
        if [ -d "$target" ]; then link_home "$target"; elif [ -d "$old" ]; then link_home "$old"; fi || return 1
      fi
      [ ! -d "$APP_HOME" ] || rm -f "${MOVE_LOG:?}"; return 0 ;;
    switch:rename-in)
      if home_gone; then ren "$old" "$APP_HOME" || return 1; fi
      [ ! -d "$APP_HOME" ] || rm -f "${MOVE_LOG:?}"; return 0 ;;
    switch:in)
      if home_gone; then ren "$tmp" "$APP_HOME" || { [ -d "$old" ] && link_home "$old"; } || return 1; fi
      if [ -L "$APP_HOME" ]; then move_put copy "$mode" "$target" "$old" "$tmp"; move_rm_later "$tmp"; return 0; fi   # 아직 안 바꿨어요: 복사본만 치워요
      if ! move_access "$old"; then rm -f "${MOVE_LOG:?}"; return 0; fi   # 확인이 안 되면 원본은 지우지 않고 남겨 둬요
      move_put clean "$mode" "$target" "$old" "$tmp" ;;
    switch:out)
      if [ -d "$APP_HOME" ] && [ ! -L "$APP_HOME" ]; then   # 쓰던 폴더가 아직 제자리예요: 새 자리에 만든 것만 치워요
        if [ -d "$target" ]; then tmp="$target"; fi
        move_put copy "$mode" "$target" "$old" "$tmp"; move_rm_later "$tmp"; return 0
      fi
      if [ -d "$target" ] && link_home "$target" && move_access "$old"; then move_put clean "$mode" "$target" "$old" "$tmp"
      else   # 새 자리를 쓸 수 없어요(디스크가 빠졌거나 못 읽어요): 원본으로 돌아가요
        [ -d "$old" ] || return 1
        if [ "$old" = "$MOVE_BAK" ]; then
          if [ -L "$APP_HOME" ]; then rm -f "${APP_HOME:?}"; fi
          ren "$old" "$APP_HOME" || return 1
        else link_home "$old" || return 1; fi
        if [ -d "$target" ]; then tmp="$target"; fi
        move_put copy "$mode" "$target" "$old" "$tmp"; move_rm_later "$tmp"; return 0
      fi ;;
    clean:*) ;;
    *) rm -f "${MOVE_LOG:?}"; return 0 ;;
  esac
  # 원본 지우기만 남았어요. 새 자리가 붙어 있을 때만 해요 (외장 디스크가 빠져 있으면 원본을 그대로 두고 다음에 봐요)
  if [ -d "$APP_HOME/prefix" ] && [ -d "$target" ] && [ "$(home_real)" = "$(cd "$target" && pwd -P)" ]; then move_rm_later "$old" move_old_rm; fi
}
move_guard() { # <명령>  main이 맨 먼저 불러요
  local i
  [ -f "$MOVE_LOG" ] || return 0
  if ! move_live; then move_recover; return 0; fi
  case "$1" in
    status|settings|get|home-info|playtime|check-update|update-result|download-status|diagnose|snapshots|-h|--help|help)
      # 이름과 링크를 바꾸는 짧은 순간에는 데이터 폴더가 없어 보여요: 끝날 때까지 기다려요
      for i in $(seq 300); do [ "$(move_kv state)" = switch ] || break; sleep 0.1; done ;;
    *) die "데이터 폴더를 옮기는 중이에요. 끝난 뒤에 다시 해 주세요." ;;
  esac
}
move_access() { # <원본>  새 자리로 읽기, 쓰기, Wine 실행이 되나요 (원본을 지우기 전 마지막 확인)
  local o="$1" t="$APP_HOME/.move-test.$$" f
  [ -d "$APP_HOME/" ] || return 1
  { echo ok > "$t" && [ "$(cat "$t")" = ok ]; } 2>/dev/null || return 1
  rm -f "${t:?}"
  for f in settings.conf exes.conf prefix/system.reg prefix/user.reg prefix/drive_c/windows/system32/kernel32.dll wine/.silver-runtime; do
    if [ -f "$o/$f" ]; then cmp -s "$o/$f" "$APP_HOME/$f" || return 1; fi
  done
  f="$(exe_of game 2>/dev/null || true)"; f="${f#"$APP_HOME"/}"
  if [ -n "$f" ] && [ -f "$o/$f" ]; then cmp -s "$o/$f" "$APP_HOME/$f" || return 1; fi
  if [ -x "$o/wine/bin/wine" ]; then w --version >/dev/null 2>&1 || return 1; fi
  return 0
}
MOVE_FS="" MOVE_FREE=0 MOVE_NEED=0 MOVE_BYTES=0 MOVE_STATE=""
move_target_check() { # <폴더 | --internal>  MOVE_STATE(ok fs write same_disk space)와 MOVE_* 값을 채워요
  local parent="$1" kb
  if [ "$1" = --internal ]; then parent="$(dirname "$APP_HOME")"; fi
  MOVE_FS="$(fs_type "$parent")"
  kb="$(kb_of "$(home_real)")"; MOVE_BYTES=$((kb * 1024))
  MOVE_NEED=$(( kb * 11 / 10 * 1024 ))   # 원본의 1.1배
  MOVE_FREE="$(free_bytes "$parent")"; MOVE_FREE="${MOVE_FREE:-0}"
  if [ "$MOVE_FS" != apfs ]; then MOVE_STATE=fs
  elif [ ! -w "$parent" ]; then MOVE_STATE="write"
  elif [ "$(mount_of "$(home_real)")" = "$(mount_of "$parent")" ]; then MOVE_STATE=same_disk
  elif [ "$MOVE_FREE" -lt "$MOVE_NEED" ]; then MOVE_STATE=space
  else MOVE_STATE=ok; fi
}
cmd_move_check() { # <폴더>  옮기기 전에 앱이 보여 줄 값 (읽기만 해요)
  local dest="${1:?옮길 곳(폴더)을 주세요}" info
  [ -d "$dest" ] || die "폴더가 없어요: %s" "$dest"
  dest="$(cd "$dest" && pwd -P)"
  move_target_check "$dest"
  case "$dest/" in "$(home_real)"/*) MOVE_STATE=inside ;; esac
  if [ -e "${dest%/}/$APP_HOME_NAME" ]; then MOVE_STATE=exists; fi
  echo "move_state=$MOVE_STATE"; echo "move_fs=$MOVE_FS"; echo "move_volume=$(vol_name "$dest")"
  echo "move_bytes=$MOVE_BYTES"; echo "move_need=$MOVE_NEED"; echo "move_free=$MOVE_FREE"
  info="$(diskutil info "$(mount_of "$dest")" 2>/dev/null || true)"
  echo "move_bus=$(printf '%s\n' "$info" | awk -F': +' '/^ *Protocol:/ {print $2; exit}')"
  echo "move_ssd=$(printf '%s\n' "$info" | awk -F': +' '/^ *Solid State:/ {print ($2 ~ /^Yes/) ? 1 : 0; exit}')"
}
move_fix() { # <원본> <복사본> <다른 파일 목록>  다른 것만 다시 복사해요
  local rel n=0
  while IFS= read -r -d '' rel; do
    n=$((n + 1))
    { [ "$rel" != . ] && [ $n -le 2000 ]; } || return 1   # 이만큼 다르면 디스크가 이상한 거예요
    rm -rf "${2:?}/${rel:?}" || return 1
    if [ -d "$1/$rel" ] && [ ! -L "$1/$rel" ]; then ditto "$1/$rel" "$2/$rel" || return 1
    elif [ -e "$1/$rel" ] || [ -L "$1/$rel" ]; then
      { mkdir -p "$(dirname "$2/$rel")" && cp -pP "$1/$rel" "$2/$rel"; } || [ ! -e "$1/$rel" ] || return 1
    fi
  done < "$3"
}
move_verify() { # <원본> <복사본> [quick]  대조하고, 그사이 바뀐 파일(런처 로그 같은)은 다시 복사해서 맞춘 뒤 처음부터 다시 봐요
  local list line rc=1 try
  list="$(mktemp "${TMPDIR:-/tmp}/silver-move.XXXXXX")" || return 1
  sync 2>/dev/null || true
  for try in 1 2 3; do
    rc=2
    while IFS= read -r line; do
      case "$line" in p\ *) progress "${line#p }" "옮긴 내용 확인 (%s%%)" "${line#p }" ;; rc=*) rc="${line#rc=}" ;; esac
    done < <(r=0; tree_diff "$1" "$2" "$list" "${3:-}" 2>/dev/null || r=$?; echo "rc=$r")
    { [ "$rc" = 1 ] && [ $try -lt 3 ] && move_fix "$1" "$2" "$list" 2>/dev/null; } || break
  done
  rm -f "${list:?}"
  [ "$rc" = 0 ]
}
move_cleanup() { # <끝 코드>  옮기다 끝나거나 멈췄을 때 (EXIT)
  trap '' HUP INT TERM PIPE
  if [ -n "$COPY_PID" ]; then kill "$COPY_PID" 2>/dev/null || true; wait "$COPY_PID" 2>/dev/null || true; fi
  keep_awake_off
  if [ -f "$MOVE_LOG" ] && [ "$(move_kv pid)" = $$ ]; then
    if [ -z "$(move_kv state)" ]; then rm -f "${MOVE_LOG:?}"; else move_recover >/dev/null 2>&1 || true; fi
  fi
  silver_report "$1"
}
cmd_move_home() { # <옮길 곳(폴더)> | --internal
  local dest="${1:?옮길 곳(폴더)을 주세요}" real target tmp parent mode=out old rc i
  # 빠진 디스크에 지울 원본이 남아 있다는 기록만 있으면 새로 옮기는 걸 막지 않아요
  if [ -f "$MOVE_LOG" ] && ! move_live; then
    for i in $(seq 100); do pid_file_alive "$MOVE_LOG.rm" || break; sleep 0.2; done
    if [ "$(move_kv state)" = clean ] && ! pid_file_alive "$MOVE_LOG.rm"; then rm -f "${MOVE_LOG:?}"; fi
  fi
  home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
  prefix_free
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 옮겨 주세요."
  [ -d "$APP_HOME" ] || die "옮길 데이터 폴더가 아직 없어요."
  real="$(home_real)"
  if [ "$dest" = --internal ]; then
    [ -L "$APP_HOME" ] || { note "이미 이 맥 안에 있어요."; echo "moved=$APP_HOME"; return 0; }
    target="$APP_HOME"; parent="$(dirname "$APP_HOME")"; tmp="$APP_HOME.moving"; mode=in
  else
    [ -d "$dest" ] || die "폴더가 없어요: %s" "$dest"
    dest="$(cd "$dest" && pwd -P)"
    target="${dest%/}/$APP_HOME_NAME"; parent="$dest"; tmp="$target.moving"
    [ "$target" != "$real" ] || { note "이미 그곳에 있어요."; echo "moved=$target"; return 0; }
    case "$dest/" in "$real"/*) die "데이터 폴더 안으로는 옮길 수 없어요." ;; esac
    { [ ! -e "$target" ] && [ ! -L "$target" ]; } || die "그곳에 이미 '%s' 폴더가 있어요. 치우거나 다른 곳을 골라 주세요." "$APP_HOME_NAME"
  fi
  { [ ! -e "$MOVE_BAK" ] && [ ! -L "$MOVE_BAK" ]; } || die "지난번에 남은 원본 폴더가 있어요. 확인하고 치운 뒤 다시 해 주세요: %s" "$MOVE_BAK"
  # 1. 사전 검증: APFS, 쓰기, 원본의 1.1배 공간, 잠자기 막기
  say "옮길 디스크 확인"
  move_target_check "$dest"
  case "$MOVE_STATE" in
    fs) die "이 디스크(%s)로는 옮길 수 없어요. 디스크 유틸리티에서 APFS로 포맷한 디스크를 골라 주세요 (포맷하면 그 디스크의 내용이 모두 지워져요)." "${MOVE_FS:-?}" ;;
    write) die "그곳에 쓸 수 없어요: %s" "$parent" ;;
    space) die "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$(( MOVE_NEED / 1073741824 + 1 ))" "$((MOVE_FREE / 1073741824))" ;;
  esac
  ( set -C; echo "pid=$$" > "$MOVE_LOG" ) 2>/dev/null || die "데이터 폴더를 옮기는 중이에요. 끝난 뒤에 다시 해 주세요."
  trap 'move_cleanup $?' EXIT
  keep_awake_on -i
  if [ "$MOVE_STATE" = same_disk ]; then   # 같은 디스크면 이름만 바꿔요
    say "데이터 폴더 옮기기"
    if [ $mode = in ]; then
      move_put switch rename-in "$target" "$real" "" || die "옮기기 기록을 쓰지 못했어요. 원래 자리는 그대로예요."
      rm -f "${APP_HOME:?}"; ren "$real" "$APP_HOME" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."
    else
      move_put switch rename "$target" "$real" "" || die "옮기기 기록을 쓰지 못했어요. 원래 자리는 그대로예요."
      ren "$real" "$target" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."
      link_home "$target" || { ren "$target" "$real" || true; die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."; }
    fi
    rm -f "${MOVE_LOG:?}"
  else
    # 2. 복사와 대조
    old="$real"; [ $mode = in ] || [ -L "$APP_HOME" ] || old="$MOVE_BAK"
    move_put copy $mode "$target" "$old" "$tmp" || die "옮기기 기록을 쓰지 못했어요. 원래 자리는 그대로예요."
    move_rm "$tmp" || true
    [ ! -e "$tmp" ] || die "예전에 옮기다 만 폴더를 지우지 못했어요: %s" "$tmp"
    ( snap_prune "" 1 ) >/dev/null 2>&1 || true   # 다른 디스크로 가면 스냅샷 복제가 풀려서 하나에 2GB쯤 돼요: 판마다 하나만 가져가요
    say "데이터 폴더 옮기기"
    copy_progress "$real" "$tmp" "$((MOVE_BYTES / 1024))" || die "복사하지 못했어요. 원래 자리는 그대로예요."
    say "옮긴 내용 확인"
    move_verify "$real" "$tmp" || die "복사한 내용이 원본과 달라서 그만뒀어요. 원래 자리는 그대로예요."
    # 3. 바꿔 끼우기: 그사이 크기나 고친 때가 달라진 파일을 한 번 더 맞추고, 원본은 _bak으로 두고 링크를 걸어요
    say "새 자리로 연결하기"
    if wine_running || game_up || launcher_up; then die "게임과 공식 실행기를 끈 뒤에 옮겨 주세요."; fi
    move_verify "$real" "$tmp" quick || die "복사한 내용이 원본과 달라서 그만뒀어요. 원래 자리는 그대로예요."
    move_put switch $mode "$target" "$old" "$tmp" || die "옮기기 기록을 쓰지 못했어요. 원래 자리는 그대로예요."
    if [ $mode = in ]; then
      rm -f "${APP_HOME:?}"; ren "$tmp" "$APP_HOME" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."
    else
      ren "$tmp" "$target" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."
      if [ "$old" = "$MOVE_BAK" ]; then ren "$APP_HOME" "$MOVE_BAK" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."; fi
      link_home "$target" || die "데이터 폴더를 옮기지 못했어요. 원래 자리로 되돌려요."
    fi
    # 4. 새 자리로 정말 되는지 본 다음에만 원본을 지워요
    say "새 자리에서 열어 보기"
    if ! move_access "$old"; then
      if [ $mode = in ]; then { ren "$APP_HOME" "$tmp" && link_home "$old"; } || true
      else
        rm -f "${APP_HOME:?}"
        if [ "$old" = "$MOVE_BAK" ]; then ren "$MOVE_BAK" "$APP_HOME" || true; else link_home "$old" || true; fi
        ren "$target" "$tmp" || true
      fi
      if [ -d "$APP_HOME" ]; then move_put copy $mode "$target" "$old" "$tmp" || true; fi   # 끝나면서 복사본을 지워요
      die "옮긴 자리에서 파일을 읽거나 Wine을 켜지 못해서 원래 자리로 되돌렸어요."
    fi
    sync 2>/dev/null || true
    # 기록을 clean으로 못 바꾸면 원본을 건드리지 않아요: 끝나면서(move_cleanup) 다시 확인하고 정리해요
    if move_put clean $mode "$target" "$old" "$tmp"; then
      say "예전 자리 비우기"
      rc=0; move_old_rm "$old" || rc=$?
      case $rc in
        2) warn "디스크가 빠져서 예전 자리를 다 비우지 못했어요. 그 디스크를 다시 연결하고 런처를 열면 마저 지워요." ;;
        1) if [ -d "$old.moving" ]; then old="$old.moving"; fi
           warn "예전 자리를 다 비우지 못했어요. Finder에서 지워 주세요: %s" "$old" ;;
      esac
      [ $rc = 2 ] || rm -f "${MOVE_LOG:?}"
    fi
  fi
  progress 100 "데이터 옮기기"
  echo "moved=$(home_real)"
}
