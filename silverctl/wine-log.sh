# shellcheck shell=bash
# wine-log: the diagnostic Wine log and its digest

# 진단 기록 (설정 wine_log): 게임이 창 없이 멈추거나 메모리만 느는 맥에서, Wine이 무엇을 하고 있었는지 적어 보내게 해요.
# 게임은 공식 실행기의 자식이라 실행기를 켤 때 준 값을 물려받고, 적는 곳도 실행기 로그예요.
#   오류와 빠진 기능 알림(err, fixme), 올린 DLL(loaddll), 예외(seh), 메모리 할당(virtual: 금방 커져서 아래처럼 크기를 묶어요).
#   0.3.16에서는 메모리 할당이 2단계에만 있었어요. 조용히 도는 스레드는 그것 없이는 안 보여서 이제 늘 같이 적어요 (2는 1과 같아요).
#   heap, relay, process 채널은 쓰지 않아요 (너무 크고, 타이밍을 바꾸고, 명령줄을 찍어요).
WINE_LOG_CHANNELS="err+all,fixme+all,+loaddll,+seh,+virtual,+pid,+tid,+timestamp"
WINE_LOG_HEAD=8388608    # 로그 앞부분 8MB는 <로그>에
WINE_LOG_PART=12582912   # 그 뒤는 <로그>.tail-a와 .tail-b에 12MB씩 번갈아 (늘 마지막 12MB 넘게 남아요)
WINE_LOG_VHEAD=4194304   # 메모리 할당 줄은 따로 <로그>.virt에: 앞부분 4MB,
WINE_LOG_VPART=8388608   # 그 뒤는 <로그>.virt.tail-a와 .tail-b에 8MB씩 번갈아
# 표준 입력을 받아 위 크기대로 나눠 적어요. 디스크를 채우지 않으면서 처음과 마지막(되풀이되는 부분)을 남겨요.
# 메모리 할당 줄(:trace:virtual:)은 다른 줄보다 훨씬 많아서 따로 담아요: 같이 두면 게임이 올린 DLL, 오류, 예외 줄이 앞부분에서
# 밀려나요. 할당 뒤마다 찍히는 영역 덤프는 머리 줄(View:)만 남기고 쪽 범위 줄은 버려요.
wine_log_writer() { # <로그>
  rm -f "$1.tail-a" "$1.tail-b" "$1.tail-cur" "$1.virt" "$1.virt.tail-a" "$1.virt.tail-b" "$1.virt.tail-cur"
  # 오류, 빠진 기능, 예외, DLL 줄은 줄마다 바로 디스크에 적어요 (멈추기 직전 줄이 중요해요). 메모리 할당 줄은 256줄씩 모아
  # 적어요. 꼬리로 넘어갈 때마다 지금 쓰는 꼬리가 어느 쪽인지 .tail-cur에 적어 둬요 (파일 시각은 초 단위라 못 믿어요).
  LC_ALL=C awk -v f="$1" -v head="$WINE_LOG_HEAD" -v part="$WINE_LOG_PART" -v vhead="$WINE_LOG_VHEAD" -v vpart="$WINE_LOG_VPART" '
    function put(i, line,   cur) {
      if (n[i] >= lim[i]) {
        close(out[i]); cur = ((++k[i] % 2) ? "a" : "b"); out[i] = base[i] ".tail-" cur; n[i] = 0; lim[i] = rot[i]
        print cur > (base[i] ".tail-cur"); close(base[i] ".tail-cur") }
      print line > out[i]; n[i] += length(line) + 1
    }
    BEGIN { base[1] = f; out[1] = f; lim[1] = head; rot[1] = part; base[2] = f ".virt"; out[2] = f ".virt"; lim[2] = vhead; rot[2] = vpart
      printf "" > out[1] }
    index($0, ":trace:virtual:") {
      if (index($0, ":dump_view ") && !index($0, ":dump_view View: ")) next
      put(2, $0); if (++c >= 256) { fflush(out[2]); c = 0 }
      next }
    { put(1, $0); fflush(out[1]) }' 2>/dev/null || true
}
# 진단 기록의 조각들을 적힌 순서대로: 앞부분, 더 오래된 꼬리, 새 꼬리
wine_log_parts() { # <로그>
  local a="$1.tail-a" b="$1.tail-b"
  echo "$1"
  if [ -f "$a" ] && [ -f "$b" ]; then
    if [ "$(cat "$1.tail-cur" 2>/dev/null || true)" = a ]; then echo "$b"; echo "$a"; else echo "$a"; echo "$b"; fi
  elif [ -f "$a" ]; then echo "$a"; fi
}
wine_log_tail_read() { # <로그>  지금 쓰이는 조각을 REPLY에 (wine_log_parts의 마지막 줄)
  local a="$1.tail-a" b="$1.tail-b"
  if [ ! -f "$a" ]; then REPLY="$1"; return 0; fi
  if [ -f "$b" ]; then first_line "$1.tail-cur"; [ "$REPLY" = a ] || a="$b"; fi
  REPLY="$a"
}
wine_log_files() { wine_log_parts "$1"; echo "$1.tail-cur"; wine_log_parts "$1.virt"; echo "$1.virt.tail-cur"; }   # <로그>  조각과 조각 순서 표시, 메모리 호출 쪽까지
# 진단 기록 전체(앞부분 + 꼬리 두 조각)를 한 번 훑어 보고서에 넣을 요약을 뽑는 awk. 줄마다 "<꼬리표>\t<줄 세울 값>\t<내용>"으로
# 찍고, 줄 세우기와 자르기는 digest_part가 해요. macOS awk(BSD)로 돌아가요: printf 인자 안의 비교는 꼭 괄호로 싸요.
#   S 전체 줄 수 · P 프로세스(pid: 프로그램) · K 줄의 종류(등급:채널:함수) · N 전체의 30%를 넘는 종류(꼬리에서 빼요)
#   E 오류 줄 전체 · F 빠진 기능 줄 · X 예외(코드, 주소, 모듈) · L 예외 줄과 그 뒤 세 줄 · G 게임 프로세스가 마지막에 올린 모듈
#   V 메모리 호출(스레드, 크기, 종류별 횟수) · W 스레드마다 달라고 한 메모리 합 · M 게임의 마지막 메모리 호출
#   D 게임에서 자주 찍힌 메모리 영역 · B 게임에서 큰 메모리 영역
WINE_DIGEST_AWK='
function hx(s) { s = toupper(s); sub(/^0X/, "", s); while (length(s) < 16) s = "0" s; return s }
function hnum(s,   i, n) { n = 0; for (i = 1; i <= length(s); i++) n = n * 16 + index("0123456789ABCDEF", substr(s, i, 1)) - 1; return n }
function tohex(n,   s, d) { if (n <= 0) return "0"; s = ""; while (n > 0) { d = n % 16; s = substr("0123456789abcdef", d + 1, 1) s; n = (n - d) / 16 } return s }
function clip(s, n) { return substr(s, 1, n) }
function modof(pid, addr,   i, best, bi, a, d) {
  a = hx(addr); best = ""; bi = 0
  for (i = 1; i <= mn[pid]; i++) if ((mb[pid, i] "") <= (a "") && (bi == 0 || (mb[pid, i] "") > (best ""))) { best = mb[pid, i]; bi = i }
  if (!bi) return "below every module"
  if (addr == "?") return "no address"
  if (substr(a, 1, 4) != "0000") return "high address, not in a module"
  d = hnum(substr(a, 5)) - hnum(substr(best, 5))
  if (d > 1073741824) return "not in a module"
  return mname[pid, bi] "+0x" tohex(d)
}
{ if (index($0, "\r")) sub(/\r$/, ""); if (index($0, "\t")) gsub(/\t/, " ") }   # 거의 모든 줄에 없어서, 있을 때만 바꿔요
!/^[0-9]+\.[0-9]+:[0-9a-f]+:[0-9a-f]+:[a-z]+:/ { other++; next }
{
  total++; r = $0
  c = index(r, ":"); t = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); pid = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); tid = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); cls = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); ch = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, " "); if (c) { fn = substr(r, 1, c - 1); txt = substr(r, c + 1) } else { fn = r; txt = "" }
  pt = pid ":" tid; kind = cls ":" ch ":" fn
  if (t0 == "" || t + 0 < t0 + 0) t0 = t
  if (t + 0 > t1 + 0) t1 = t
  if (!(pid in pl)) { pf[pid] = t; pe[pid] = t; po[++np] = pid }
  pl[pid]++; if (t + 0 > pe[pid] + 0) pe[pid] = t
  if (!(kind in kn)) { kf[kind] = t; kl[kind] = t }
  kn[kind]++; if (t + 0 > kl[kind] + 0) kl[kind] = t
  kc[kind SUBSEP pt]++
  isx = (fn == "dispatch_exception" && index(txt, "code=") == 1)
  if (pt in follow) { if (isx) delete follow[pt]; else { xl[++nl] = "    " clip($0, 200); if (--follow[pt] <= 0) delete follow[pt] } }
  if (ch == "loaddll") {
    q = index(txt, "\" at ")
    if (index(txt, "Loaded ") == 1 && q) {
      name = substr(txt, 1, q - 1); sub(/.*\\/, "", name); sub(/^Loaded L"/, "", name)
      base = substr(txt, q + 5); sub(/^0[xX]/, "", base); sub(/[^0-9A-Fa-f].*/, "", base)
      mn[pid]++; mb[pid, mn[pid]] = hx(base); mname[pid, mn[pid]] = name
      if (!(pid in exe) && name ~ /\.[Ee][Xx][Ee]$/) { exe[pid] = name; if (index(name, game)) gpid = pid }
      kd = substr(txt, q + 5); sub(/^[^:]*: */, "", kd)
      ring[pid, rn[pid] % 30] = t " " tid " " name " at " base " (" kd ")"
    } else ring[pid, rn[pid] % 30] = t " " tid " " fn " " clip(txt, 150)
    rn[pid]++
  } else if (cls == "err") {
    key = ch ":" fn " " txt
    if (key in en) en[key]++; else if (ne < 400) { en[key] = 1; ef[key] = t " " pt; es[key] = ++ne } else eo++
  } else if (cls == "fixme") {
    key = ch ":" fn " " txt
    if (key in fx) fx[key]++; else if (nf < 400) { fx[key] = 1; ff[key] = pt; nf++ } else fo++
  }
  if (ch == "virtual" && fn ~ /^Nt(Allocate|Free|Protect)VirtualMemory/) {
    split(txt, v, " ")
    key = pt " " fn " size " v[3] " " v[4] " " v[5]
    if (key in vn) vn[key]++; else if (nvk < 2000) { vn[key] = 1; nvk++ } else vo++
    if (fn ~ /^NtAllocate/) { vc[pt]++; if (v[3] ~ /^[0-9A-Fa-f]+$/ && length(v[3]) <= 12) vs[pt] += hnum(toupper(v[3])) }
    if (pid == gpid) { vr[vrn % 12] = clip($0, 200); vrn++ }
  } else if (ch == "virtual" && fn == "dump_view" && pid == gpid && index(txt, "View: ") == 1) {
    # +virtual은 할당 뒤마다 그 영역(view) 전체를 찍어요: 게임에서 가장 자주 찍힌 영역과 가장 큰 영역이 곧 자라는 곳이에요
    split(txt, v, " "); key = v[2]
    if (key in dvn) dvn[key]++; else if (ndv < 5000) { dvn[key] = 1; ndv++ }
    if (key in dvn) { dve[key] = v[4]; dvt[key] = t; dvk[key] = v[5] }
  }
  if (isx) {
    code = txt; sub(/^code=/, "", code); sub(/ .*/, "", code)
    addr = "?"; if (match(txt, /addr=[0-9A-Fa-fxX]+/)) { addr = substr(txt, RSTART + 5, RLENGTH - 5); sub(/^0[xX]/, "", addr) }
    key = code " " addr " " pid
    if (key in xn) xn[key]++; else if (nx < 400) { xn[key] = 1; xf[key] = t; nx++ } else xo++
    # 같은 예외(코드, 주소, 프로세스)는 처음 두 번만 줄째로 남겨요: 게임 것 24번, 다른 프로세스 것 8번까지
    if ((key in xn) && xn[key] <= 2 && ((pid == gpid && ngl < 24) || (pid != gpid && nol < 8))) {
      if (pid == gpid) ngl++; else nol++
      xl[++nl] = clip($0, 200); follow[pt] = 3
    }
  }
}
END {
  printf "S\t0\tLines: %d with a Wine prefix (pid:tid:class:channel), %d without; Wine clock %s - %s\n", total, other, t0, t1
  for (i = 1; i <= np; i++) { pid = po[i]
    printf "P\t%d\t%s: %s, %d lines, %s - %s%s\n", pl[pid], pid, ((pid in exe) ? exe[pid] : "?"), pl[pid], pf[pid], pe[pid], ((pid == gpid) ? "  <- the game" : "") }
  for (k in kc) { split(k, a, SUBSEP); if (kc[k] > kb[a[1]]) { kb[a[1]] = kc[k]; kw[a[1]] = a[2] } }
  for (k in kn) {
    printf "K\t%d\t%8d %s, mostly %s (%d), %s - %s\n", kn[k], kn[k], k, kw[k], kb[k], kf[k], kl[k]
    if (kn[k] * 10 > total * 3) printf "N\t0\t:%s \n", k }
  for (k in en) printf "E\t%d\t%s, %d x: %s\n", es[k], ef[k], en[k], clip(k, 300)
  if (eo) printf "E\t999999\t(%d more err lines with other texts)\n", eo
  for (k in fx) printf "F\t%d\t%8d %s (first by %s)\n", fx[k], fx[k], clip(k, 200), ff[k]
  if (fo) printf "F\t0\t(%d more fixme lines with other texts)\n", fo
  for (k in xn) { split(k, a, " ")
    printf "X\t%d\t%8d code=%s addr=%s pid %s (%s): %s, first at %s\n", xn[k], xn[k], a[1], a[2], a[3], ((a[3] in exe) ? exe[a[3]] : "?"), modof(a[3], a[2]), xf[k] }
  if (xo) printf "X\t0\t(%d more exceptions at other addresses)\n", xo
  for (i = 1; i <= nl; i++) printf "L\t%d\t%s\n", i, xl[i]
  for (k in vn) printf "V\t%d\t%8d %s\n", vn[k], vn[k], k
  if (vo) printf "V\t0\t(%d more calls with other sizes)\n", vo
  for (k in vc) { split(k, a, ":"); mbs = int(vs[k] / 1048576)
    printf "W\t%d\t%8d MB asked in %d calls by %s (%s)\n", mbs, mbs, vc[k], k, ((a[1] in exe) ? exe[a[1]] : "?") }
  for (i = ((vrn > 12) ? vrn - 12 : 0); i < vrn; i++) printf "M\t%d\t%s\n", i + 1, vr[i % 12]
  for (k in dvn) { a1 = toupper(k); sub(/^0X/, "", a1); a2 = toupper(dve[k]); sub(/^0X/, "", a2); mbs = 0
    if (length(a1) <= 12 && length(a2) <= 12) mbs = int((hnum(a2) - hnum(a1) + 1) / 1048576)
    line = sprintf("%s - %s %s, %d MB at its last dump (%s), dumped %d times", k, dve[k], dvk[k], mbs, dvt[k], dvn[k])
    printf "D\t%d\t%s\n", dvn[k], line; printf "B\t%d\t%s\n", mbs, line }
  if (gpid != "") {
    printf "G\t0\tGame process %s (%s): first line at %s, last line at %s, %d module lines; the last ones:\n", gpid, exe[gpid], pf[gpid], pe[gpid], rn[gpid]
    n = rn[gpid]; for (i = ((n > 30) ? n - 30 : 0); i < n; i++) printf "G\t%d\t  %s\n", i + 1, ring[gpid, i % 30]
  }
}'
wine_log_cat() { # <로그>  앞부분과 꼬리 조각을 적힌 순서대로 이어서 찍어요
  local p
  wine_log_parts "$1" | while IFS= read -r p; do cat "$p" 2>/dev/null || true; done
}
digest_part() { # <awk가 찍은 것> <꼬리표> <줄 수> [sort 방식: n 작은 것부터, nr 큰 것부터]
  printf '%s\n' "$1" | LC_ALL=C awk -F'\t' -v t="$2" '$1 == t' | LC_ALL=C sort -s -t "$(printf '\t')" -k2,2"${4:-n}" | head -n "$3" | cut -f3- || true
}
# 보고서가 볼 진단 기록 고르기: 게임이 켜졌던 가장 새 실행기 로그. 앱을 다시 열거나 패치 확인을 하면 실행기만 뜬 새 로그가
# 생겨서, 가장 새 로그에는 게임이 없을 수 있어요. 여덟 개까지만 거슬러 보고, 없으면 아무것도 찍지 않아요.
diag_log_has_game() { # <로그>  앞부분이나 꼬리 조각에 게임이 켜진 줄이 있으면 참
  local p
  while IFS= read -r p; do
    if grep -aF -m1 -- '-Win64-Shipping.exe" at ' "$p" >/dev/null 2>&1; then return 0; fi
  done <<< "$(wine_log_parts "$1")"
  return 1
}
diag_log_pick() { # 게임이 켜진 가장 새 로그. 그 줄이 꼬리에서 밀려났으면 꼬리 조각이 있는 가장 새 로그
  local f n=0 big=""
  ls -t "$LOG_DIR"/launcher-*.log 2>/dev/null | { while IFS= read -r f; do
    n=$((n + 1)); [ $n -le 8 ] || break
    if diag_log_has_game "$f"; then echo "$f"; exit 0; fi
    if [ -z "$big" ] && [ -f "$f.tail-a" ]; then big="$f"; fi
  done; if [ -n "$big" ]; then echo "$big"; fi; } || true
}
# 보고서용 요약: 어느 프로세스가 무엇인지, 줄의 종류, 오류 줄 전체, 예외(주소와 모듈), 게임이 마지막에 올린 모듈, 끝부분.
# 로그의 대부분을 차지하는 종류(전체의 30% 넘게 되풀이된 줄)는 세기만 하고 끝부분에서는 빼요. 진단 기록이 아니면 아무것도 찍지 않아요.
wine_log_digest() { # <로그> [꼬리 줄 수]
  local raw p noisy
  [ -f "$1" ] && grep -aE -m1 ':(trace|fixme|err|warn):' "$1" >/dev/null 2>&1 || return 0
  echo "Parts: $({ wine_log_parts "$1"; if [ -f "$1.virt" ]; then wine_log_parts "$1.virt"; fi; } | while IFS= read -r p; do printf '%s %s KB; ' "$(basename "$p")" "$(kb_of "$p")"; done)"
  raw="$({ wine_log_cat "$1"; if [ -f "$1.virt" ]; then wine_log_cat "$1.virt"; fi; } | LC_ALL=C awk -v game="-Win64-Shipping.exe" "$WINE_DIGEST_AWK" 2>/dev/null || true)"
  digest_part "$raw" S 1
  echo "== Processes (pid: program, lines, first - last time on Wine's clock)"
  digest_part "$raw" P 14 nr
  echo "== Errors in full, in order (first time, pid:tid, count, text)"
  digest_part "$raw" E 40
  echo "== Exceptions (count, code, address, process, nearest module below + offset)"
  digest_part "$raw" X 20 nr
  echo "== The game's modules"
  digest_part "$raw" G 31
  if [ -n "$(digest_part "$raw" V 1)" ]; then
    echo "== Memory asked for, by thread, in the kept part of the memory log (NtAllocateVirtualMemory: MB, calls, pid:tid)"
    digest_part "$raw" W 8 nr
    echo "== Memory calls (count, pid:tid, call, size in hex, type, protection)"
    digest_part "$raw" V 16 nr
    echo "== Memory calls of the game, the last ones"
    digest_part "$raw" M 12
    echo "== Regions of the game dumped most often (start - end, kind, size, times)"
    digest_part "$raw" D 5 nr
    echo "== Regions of the game, largest"
    digest_part "$raw" B 5 nr
  fi
  echo "== Kinds of lines (count, class:channel:function, the pid:tid with most of them, first - last time)"
  digest_part "$raw" K 22 nr
  echo "== Missing features (count, text, first pid:tid)"
  digest_part "$raw" F 25 nr
  echo "== Exception lines with the three after each (the first two of each kind)"
  digest_part "$raw" L 128
  # 메모리 할당 줄은 위에 따로 정리했으니 끝부분에서는 늘 빼요 (0.3.16의 2단계 로그에는 섞여 있어요). awk -v 값에는 줄바꿈을
  # 못 넣어서 |로 이어요
  noisy="$(digest_part "$raw" N 8 | tr '\n' '|'):trace:virtual:"
  echo "== Last lines, without memory calls and without the kinds that fill over 30% of the log"
  wine_log_cat "$1" | LC_ALL=C tr -d '\r' | LC_ALL=C awk -v pats="$noisy" 'BEGIN { n = split(pats, p, "|") }
    { for (i = 1; i <= n; i++) if (p[i] != "" && index($0, p[i])) next; print }' | tail -n "${2:-30}" | LC_ALL=C cut -c1-220 || true
}
