#!/bin/bash
# silverctl: Wine + D3DMetal(또는 DXMT)로 실버 팰리스(PC판)를 Apple Silicon 맥에서 돌리는 런처의 핵심 스크립트.
# 비공식 실험 프로젝트예요. Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요.
#
#   ./silverctl.sh setup                 Wine 런타임 + Windows 환경을 준비해요 (처음 한 번)
#   ./silverctl.sh gptk-import [dmg]     Apple GPTK(Evaluation environment for Windows games)에서 D3DMetal을 가져와요
#   ./silverctl.sh d3dmetal-license [4|3]   이 저장소 릴리스에 올린 D3DMetal의 Apple 사용권을 글로 보여 줘요
#   ./silverctl.sh get-d3dmetal --accept [4|3]   사용권에 동의하고 그 판의 D3DMetal(GPTK redist)을 받아서 가져와요
#                                        (4는 macOS 27부터. 판을 안 주면 이 맥에서 받을 수 있는 가장 새 판)
#   ./silverctl.sh get-translator --accept   사용권에 동의하고 arm64 Wine에서 쓸 Apple 번역기를 GPTK에서 가져와요
#                                        (실험. 가져온 뒤 set arm64_apple 1로 켜요)
#   ./silverctl.sh engine [d3dmetal|dxmt]  그래픽 엔진 보기 / 바꾸기 (UE5 DX12 게임은 d3dmetal)
#   ./silverctl.sh install-runtime [--from <tar.xz>]   Wine을 실버 와인 최신판으로 그 자리에서 바꿔요 (Wine은 하나만 둬요,
#                                        --from: 직접 빌드한 꾸러미. 그런 Wine은 런처가 알아서 바꾸지 않아요)
#   ./silverctl.sh get-game [--force]    다운로드 단추: 공식 실행기가 없으면 공식 설치 파일을 받아 설치하고, 이어서 게임을 받아요
#                                        (게임을 처음 받기 전에 남은 공간을 봐요. --force: 모자라도 받아요)
#   ./silverctl.sh get-installer         공식 사이트의 PC 설치 파일만 받아요 (https, elementagames.com, 크기, .exe 머리 확인)
#   ./silverctl.sh install [설치파일.exe]  설치 프로그램을 Wine에서 돌려요 (없으면 다운로드 폴더에서 찾아요)
#   ./silverctl.sh set-exe <game|launcher> <파일>   실행할 .exe를 직접 정해요
#   ./silverctl.sh link-game <폴더>      다른 곳(윈도우 PC, 외장 SSD)에 받아 둔 게임 폴더를 가져와요 (APFS면 복제)
#   ./silverctl.sh find-games [--all]    다른 Wine 앱(CrossOver 등)에 받아 둔 게임을 찾아요 (--all: Whisky와 외장 디스크까지)
#   ./silverctl.sh probe [폴더]          게임 폴더를 검사해요: 엔진, DX11/DX12, 안티치트, 실행 파일
#   ./silverctl.sh play --safe           안전 모드: 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 다리, 직접 넣은 환경 변수 없이 켜요
#   ./silverctl.sh crash-fix <원인>      지난 판이 꺼진 원인(status의 crash_cause)을 한 번에 고쳐요 | safe-keep  안전 모드 값을 설정으로 굳혀요
#   ./silverctl.sh compare               Wine 판마다 FPS와 메모리 (판이 끝날 때 적어 둔 기록)
#   ./silverctl.sh play [--official|--launcher|--direct]   게임을 켜요 (기본: 숨긴 공식 실행기가 켜요. 게임 창이 뜰 때까지
#                                        단계를 보여 주고, 걸린 시간은 logs/play-times.log에 남겨요)
#   ./silverctl.sh launcher-warm [<앱 pid>]   게임시작을 빠르게: 공식 실행기를 숨긴 채 미리 켜 두고, 업데이트 확인이 끝나면
#                                        멈춰 둬요 (CPU를 쓰지 않아요). 그 앱이 꺼지면 실행기도 꺼요
#   ./silverctl.sh check-update --app <앱> | self-update --app <앱> [--wait-pid <pid>] [--prepare|--background|--on-quit]
#                                        런처 업데이트 (GitHub 릴리스, 미리 받아 두기, 창 없이 다시 열기, 앱을 끌 때 바꾸기)
#                                        이것과 self-rollback, install-runtime, runtime-rollback에 --stop-wine을 주면 바꾸기 직전에
#                                        남은 Wine과 공식 실행기를 끄고, --stop-game이면 게임까지 꺼요 (받는 중이면 안 꺼요)
#   ./silverctl.sh self-rollback --check | --app <앱> [--wait-pid <pid>]   업데이트 전 런처로 되돌려요
#   ./silverctl.sh playtime              플레이 시간 (모두, 오늘, 최근 7일)
#   ./silverctl.sh report [--app <앱>]   문제 보고서(영어, 개인 정보 가림)를 logs/report-*.txt로 만들어요
#   ./silverctl.sh redact < <글>        보고서처럼 개인 정보를 가려서 그대로 내보내요 (기록 화면의 복사 단추)
#   ./silverctl.sh cleanup [--apply logs,runtime,temp,crashes,update]   지워도 되는 파일 보기 / 지우기
#   ./silverctl.sh diagnose              한 번에 점검: Wine, 게임 파일, 남은 공간, 공식 실행기 상태 (check=항목|ok/warn/fail|값)
#   ./silverctl.sh logs-prune            로그와 보고서 자동 삭제 (log_keep_days일, log_max_gb GB 넘으면 오래된 것부터)
#   ./silverctl.sh uninstall --keep-game|--all   런처 데이터 지우기 (게임은 두거나 함께)
#   ./silverctl.sh home-info | move-check <폴더> | move-home <폴더>|--internal   데이터 폴더(게임 포함)를 외장 SSD(APFS)로 옮기거나 되돌려요
#                                        (검사, 복사, 내용 대조, 링크, 확인 뒤 원본 삭제. 끊기면 다음 명령이 마무리해요)
#   ./silverctl.sh snapshots | snapshot make | snapshot restore <id> | snapshot delete <id>
#                                        업데이트 전 Windows 폴더와 설정 (게임 파일은 빼요). 공식 실행기를 켜거나 Wine을 바꾸기 전에 저절로 떠요
#   ./silverctl.sh game-update [--show] [--force]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (끝나면 실행기를 꺼요)
#   ./silverctl.sh download-status | download-resume | launcher-window <show|hide|list> | launcher-quit [--warm]
#   ./silverctl.sh preset <quiet|balanced|performance>   게임 그래픽 프리셋 (프레임 제한과 품질 단계만, 게임이 꺼져 있을 때)
#   ./silverctl.sh config-backup [이름] | config-backups | config-restore <id>   게임 설정 파일 백업과 되돌리기
#   ./silverctl.sh repair                고치기: 남은 Wine 프로세스를 끄고, Wine·Windows 환경 설정·그래픽 파일을 다시 맞춰요
#                                        (게임 파일은 건드리지 않아요)
#   ./silverctl.sh game-check            게임 파일 겉보기 검사 (읽기만 해요. 고치기는 공식 실행기의 복구로)
#   ./silverctl.sh mac-check [--apply]   맥 사양 진단과 추천 설정 (--apply면 한 번에 넣어요)
#   ./silverctl.sh power-switch          전원이 바뀐 순간 배터리 프리셋을 바로 맞춰요 (앱이 불러요)
#   ./silverctl.sh memory | gfx-probe    메모리 지킴이가 보는 값 | 게임 없이 그래픽 엔진이 게임에 알려 주는 값 점검 (읽기만 해요)
#   ./silverctl.sh stop | status | logs | settings | set <이름> <값> | wine-terminal | winecfg | open-c | open-game
#
# 앱이 읽는 출력: 'key=value' 상태 줄, '==> 단계' 줄, 'progress=<0~100> <설명>' 진행률 줄
#
# 설정: engine(d3dmetal/dxmt) metalfx(0/1, D3DMetal의 MetalFX로 DLSS) dx(auto/11/12) metal_hud(0/1) retina(0/1) left_cmd_ctrl(0/1) extra_args(예전 게임 인자, 더 이상 쓰지 않아요)
#       game_hangul(0/1, 게임 안 한글 입력) game_mode_force(0/1, Xcode 필요) auto_quit(0/1, 멈춘 게임 자동 종료) tpshell(0/1, 실버 와인)
#       launcher_close(0/1, 게임 창이 뜨면 숨긴 공식 실행기를 꺼요) launcher_bg(0/1, 끄지 않을 때 백그라운드 우선순위로)
#       launcher_warm(0/1, 런처 앱을 열면 공식 실행기를 숨긴 채 미리 켜 둬요)
#       power_preset(0/1, 배터리로 게임을 켜면 그래픽을 ‘조용히’로, 전원을 꽂고 켜면 원래대로)
#       runtime_flavor(standard/lite/arm64, 기본 실버 와인, 저사양 판 또는 로제타 없는 arm64 시험판. 바꾸면 install-runtime으로 그 자리에서 바꿔요)
#       mem_guard(0/1, 게임 창이 뜨기 전에 Wine 메모리가 맥 메모리의 70%를 넘으면 게임을 꺼요. 지금 값은 ./silverctl.sh memory)
#       pad_icons(game/ps/xbox, 게임 안 컨트롤러 버튼 그림. game은 게임 기본으로 두고, ps와 xbox는 그 그림으로 고정해요)
#       web_gpu(0/1, 게임 안 웹 화면(User Center, 로그인 창)을 GPU로 그려요. 0이면 Engine.ini에 r.CEFGPUAcceleration=0을 적어요)
#       metal4(0/1, 기본 0. D3DMetal 4부터 있는 Metal 4 방식. 0이면 D3DM_MTL4=0을 넘겨 Metal 3 방식으로 그려요)
#       raytracing(0/1, 기본 0. 켜면 D3DMetal이 DX12 레이 트레이싱(DXR)을 켜고 게임에 이 맥을 NVIDIA RTX 5090으로 알려요.
#                  게임이 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘서예요. ACE가 어떻게 보는지 몰라요)
#       vram_cap(0/1, 기본 0. 켜면 메모리 16GB 이하 맥에서 D3DMetal이 게임에 알려 주는 그래픽 메모리를 맥 메모리의 절반으로 줄여요)
#       bg_fps(auto/0/15/20/30/45/60, 기본 30. 게임 창이 안 보일 때(가려짐, 최소화, 다른 데스크톱, 화면 잠금) 1초에 그리는 프레임 상한.
#              실버 와인의 WINE_SILVER_HIDDEN_FPS로 넘겨요. auto는 Wine 기본값(기본 60, 저사양 30), 0은 끔)
#       display_auto(0/1, 기본 1. 게임을 켤 때 주 화면이 바뀌었으면 게임 해상도를 그 화면에 맞추고, 화면마다 마지막 해상도를 기억해요)
#       notch_fit(0/1, 기본 0. 노치가 있는 맥북에서 게임하는 동안만 화면을 노치 아래 높이로 바꿔요. 다음 게임시작부터예요)
#       rec_mode(0/1, 녹화 모드: 켜 둔 동안 게임을 켤 때 Metal HUD를 보이게 하고(rec_hud 0/1, 기본 1) 프레임을 rec_fps(off/30/60/120, 기본 60)로 묶어요.
#                끄면 프레임 제한은 원래 값으로 돌아가요. 커서 숨기기와 알림 끄기는 앱이 해요)
#       wine_log(0/1/2, 진단 기록: 게임을 켤 때 Wine과 DXMT가 하는 일을 실행기 로그에 적어요. 2는 1과 같아요. 느려져요)
set -euo pipefail
# 다른 Wine(CrossOver, Whisky, Homebrew wine)이 남긴 환경 값이 이 런처의 Wine에 섞이지 않게 지워요. 쓰는 값은 wine_env가
# 직접 넣어요 (사용자가 고급 탭에 넣은 값도 거기서 들어가요). WINEDEBUG, WINEDLLOVERRIDES는 이 스크립트가 일부러 넘기는 값이라 둬요.
unset WINEPREFIX WINESERVER WINELOADER WINEDLLPATH WINEARCH WINEFSYNC CX_ROOT CX_BOTTLE \
      DYLD_LIBRARY_PATH DYLD_FRAMEWORK_PATH DYLD_INSERT_LIBRARIES DYLD_FALLBACK_LIBRARY_PATH DYLD_FALLBACK_FRAMEWORK_PATH 2>/dev/null || true

# 역할별 파일은 옆의 silverctl/ 폴더에 있어요. 처음에 모두 읽어 두니, 도는 동안 런처가 바뀌어도 이 명령은 처음 읽은 그대로 끝나요.
# 순서: config와 base가 먼저예요. 나머지는 함수라 순서를 가리지 않지만, 파일 맨 바깥에서 쓰는 값은 앞 파일에서 와요.
# 이 파일들과 여기는 앱이 몇 초마다 다시 돌려서, 맨 바깥에서는 파일을 read로 읽고 프로그램을 띄우지 않아요 (test/poll-cost.sh가 세요).
SELF="${BASH_SOURCE[0]}"
case "$SELF" in */*) SELF_DIR="${SELF%/*}" ;; *) SELF_DIR=. ;; esac
SILVER_PARTS="config base core settings mac wine process change prefix translator runtime snapshots engine install play-state official-launcher
  download play game-config display notch game-mode play-watch memory perf crash shaders wine-log status report
  storage accounts profile move-home find-game update beta recovery"
for part in $SILVER_PARTS; do
  if [ ! -r "$SELF_DIR/silverctl/$part.sh" ]; then
    type die >/dev/null 2>&1 || { printf '오류: @런처 파일 일부가 없어요. 런처를 다시 설치해 주세요.\n' >&2; exit 1; }   # lint: ok untranslated the @ makes the app translate it, die() is in the part that is gone
    die "런처 파일 일부가 없어요. 런처를 다시 설치해 주세요."
  fi
  # shellcheck source=/dev/null
  . "$SELF_DIR/silverctl/$part.sh"
done

main() {
  local c="${1:-status}"; shift || true
  if [ "$c" = redact ]; then LC_ALL=C redact; return; fi   # 글만 다뤄요: 데이터 폴더가 없거나 다른 명령이 도는 중이어도 돼요
  move_guard "$c"   # 맨 먼저: 옮기다 끊긴 데이터 폴더를 되살린 다음에 봐야, 베타 앱이 빈 줄 알고 새로 복제하지 않아요
  beta_home_seed
  runtime_select
  # 데이터 폴더를 외장 디스크로 옮겨 두고 그 디스크를 뺐으면, 고칠 수 있는 명령 말고는 멈춰요
  if home_missing; then
    case "$c" in
      status|diagnose|home-info|uninstall|check-update|update-result|update-cancel|self-rollback|-h|--help|help) ;;
      *) die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")" ;;
    esac
  fi
  if ! home_missing; then snap_guard "$c"; runtime_guard; fi
  change_guard "$c" "$@"
  runtime_migrate
  settings_migrate
  case "$c" in
    setup) cmd_setup "$@" ;; install-all) cmd_install_all "$@" ;; install-rosetta) cmd_install_rosetta ;; install-runtime) cmd_install_runtime "$@" ;; init-prefix) cmd_init_prefix ;;
    gptk-import) cmd_gptk_import "$@" ;; d3dmetal-license) cmd_d3dmetal_license "$@" ;; get-d3dmetal) cmd_get_d3dmetal "$@" ;; get-translator) cmd_get_translator "$@" ;; engine) cmd_engine "$@" ;;
    install|install-launcher) cmd_install_launcher "$@" ;; get-game) cmd_get_game "$@" ;; get-installer) cmd_get_installer ;; set-exe) cmd_set_exe "$@" ;;
    open-c) cmd_open_c ;; open-game) cmd_open_game ;;
    check-update) cmd_check_update "$@" ;; self-update) cmd_self_update "$@" ;; update-result) cmd_update_result ;; update-cancel) cmd_update_cancel ;;
    self-rollback) cmd_self_rollback "$@" ;; runtime-rollback) cmd_runtime_rollback "$@" ;; link-game) cmd_link_game "$@" ;; find-games) cmd_find_games "$@" ;; find-exes) need_prefix; EXES_WHY=find-exes find_exes ;;
    preset) cmd_preset "$@" ;; low-spec) cmd_low_spec "$@" ;; config-backup) cmd_config_backup "$@" ;; config-backups) cmd_config_backups ;; config-restore) cmd_config_restore "$@" ;;
    shader-cache) cmd_shader_cache "$@" ;; shader-warm) cmd_shader_warm "$@" ;; profile) cmd_profile "$@" ;; account) cmd_account "$@" ;; beta-code) cmd_beta_code "$@" ;;
    power-switch) cmd_power_switch ;; game-check) cmd_game_check ;; mac-check) cmd_mac_check "$@" ;;
    crash-fix) cmd_crash_fix "$@" ;; safe-keep) cmd_safe_keep ;; compare) cmd_compare ;;
    probe) cmd_probe "$@" ;; play) cmd_play "$@" ;; stop) cmd_stop ;; repair) cmd_repair ;; status) cmd_status ;; logs) cmd_logs ;;
    download-status) cmd_download_status ;; download-resume) cmd_download_resume ;; game-update) cmd_game_update "$@" ;; launcher-keeper) cmd_launcher_keeper ;; dl-govern) cmd_dl_govern ;; dl-now) cmd_dl_now ;;
    launcher-window) cmd_launcher_window "$@" ;; launcher-quit) cmd_launcher_quit "$@" ;;
    launcher-warm) cmd_launcher_warm "$@" ;; launcher-close-soon) cmd_launcher_close_soon ;;
    settings) cmd_settings ;; set) cmd_set "$@" ;; get) setting "${1:?}" ;;
    play-watch) cmd_play_watch ;; playtime) cmd_playtime ;; report) cmd_report "$@" ;; report-upload) cmd_report_upload "$@" ;; memory) cmd_memory ;; gfx-probe) cmd_gfx_probe ;;
    cleanup) cmd_cleanup "$@" ;; logs-prune) logs_prune ;; diagnose) cmd_diagnose ;; uninstall) cmd_uninstall "$@" ;; home-info) cmd_home_info ;; move-home) cmd_move_home "$@" ;; move-check) cmd_move_check "$@" ;;
    snapshots) cmd_snapshots ;; snapshot) cmd_snapshot "$@" ;;
    wine-terminal) cmd_wine_terminal ;; winecfg) need_prefix; w winecfg ;;
    -h|--help|help) awk 'NR > 1 && /^#/ {sub(/^# ?/, ""); print; next} NR > 1 {exit}' "$0" ;;
    *) die "모르는 명령이에요: %s (./silverctl.sh help)" "$c" ;;
  esac
}
main "$@"
