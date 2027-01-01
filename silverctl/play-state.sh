# shellcheck shell=bash
# play-state: the files and limits a running game is watched with

# play가 게임을 켜면 감시꾼(play-watch)이 뒤에서 따로 돌아요. 런처를 꺼도 계속 돌고, 게임이 꺼지면 같이 끝나요.
#   playtime/sessions.log  끝난 판마다 "<시작> <끝>" (epoch 초). 판 중간에 맥이 잠들면 그때까지를 "<시작> <끝> slept"로 따로 (판 수에는 안 세요)
#   playtime/open          지금 판 "<시작> <마지막으로 본 때> [맥이 깨어난 때]" (감시꾼이 죽으면 이 값으로 닫아요)
#   playtime/hung          게임이 멈춘 것 같을 때 "<때> <보고서 파일>"
#   playtime/picture-still 게임이 맨 앞인데 새 그림이 안 나와요 (freeze.sh)
#   playtime/auto-quit     멈춘 게임을 자동으로 끈 마지막 때
#   playtime/mem-quit      창 없이 메모리가 너무 커진 게임을 끈 마지막 때 "<때> <MB> <보고서 파일>"
#   playtime/gamewin       이번 판에서 게임 창을 봤어요 (게임시작이나 감시꾼이 남기고, 판이 끝나면 지워요)
#   playtime/memory-series 창이 뜨기 전에 잰 메모리 "<시각> <Wine 전체 MB> <게임 MB> <프로세스 수> <압박 단계>"
#   playtime/perf-series   이번 판의 1분마다 성능 기록 (perf_sample). 앞 판 것은 perf-series.prev로 남겨요
#   playtime/fps-history   끝난 판마다 FPS 요약 한 줄 (fps_history_add)
PLAY_DIR="$APP_HOME/playtime"
PLAY_LOG="$PLAY_DIR/sessions.log"
PLAY_OPEN="$PLAY_DIR/open"
HUNG_FLAG="$PLAY_DIR/hung"
AUTOQUIT_FLAG="$PLAY_DIR/auto-quit"
MEMQUIT_FLAG="$PLAY_DIR/mem-quit"
PLAY_RESTARTS="$LOG_DIR/play-restarts.log"   # 게임이 스스로 다시 켜졌거나 런처가 다시 켠 기록 (문제 보고에 실려요)
STOP_FLAG="$PLAY_DIR/stopped"   # "<때>": 사용자가 강제 종료를 눌렀어요
GPUCRASH_FLAG="$PLAY_DIR/gpu-crash"   # "<때> <그때 MetalFX 0/1> <그때 Metal 4 0/1> <보고서>": 게임이 GPU 멈춤으로 꺼졌어요
CRASH_FLAG="$PLAY_DIR/crash"          # "<때> <보고서>": 판이 끝날 때 새 크래시 기록(macOS 크래시 보고서나 UE 크래시 폴더)이 있었어요
GAMEWIN_FLAG="$PLAY_DIR/gamewin"
MEMLOW_FLAG="$PLAY_DIR/mem-low"      # "<때> <게임 MB>": 이번(마지막) 판에서 노는 동안 맥 메모리가 거의 찼어요 (mem_low_check)
MEMBIG_FLAG="$PLAY_DIR/mem-big"      # "<때> <게임 MB>": 이번(마지막) 판에서 게임이 멈칫거리기 쉬운 크기까지 커졌어요 (mem_big_check)
GPUSTALL_FLAG="$PLAY_DIR/gpu-stall"   # "<때>": 게임 중에 macOS가 게임의 그래픽 작업을 계속 버려서 화면이 멈췄어요 (gpu_live_check)
GPU_LIVE="$PLAY_DIR/gpu-live.log"    # 이번 판에서 macOS 로그에 찍힌 게임의 GPU 오류 줄 (gpu_live_start)
GPU_LIVE_PID="$PLAY_DIR/gpu-live.pid"
GPU_HANGS="$PLAY_DIR/gpu-hangs"      # GPU 멈춤마다 한 줄 "<때> <그 판의 MetalFX 0/1> <Metal 4 0/1> <stall|crash>" (판마다 한 번, 최근 20줄)
MEM_SERIES="$PLAY_DIR/memory-series"
MEM_HELD="$PLAY_DIR/mem-held"        # 메모리 지킴이가 창을 확인하느라 잠깐 멈춰 둔 게임의 pid들. 그 사이에 감시꾼이 죽으면 다음 감시꾼이 깨워요
PERF_SERIES="$PLAY_DIR/perf-series"
SENSOR_SERIES="$PLAY_DIR/sensors-series"   # spsensors가 10초마다 적는 CPU/GPU 전력(W)과 온도(°C): "<epoch> <cpu W> <gpu W> <cpu °C> <gpu °C>"
FPS_HISTORY="$PLAY_DIR/fps-history"
WATCH_PID="$PLAY_DIR/watch.pid"
GAME_PID_FILE="$PLAY_DIR/game.pid"   # 감시꾼이 보고 있는 게임의 pid. 앱이 이것과 watch.pid로 판이 그대로인지 봐요 (app/PlaySigns.swift)
GM_FORCED="$PLAY_DIR/game-mode-forced"
GM_LOG="$LOG_DIR/game-mode.log"   # 게임 모드를 켜고 되돌린 기록 (문제 보고에 실려요)
HANG_CPU=2          # 게임 프로세스 CPU가 이보다 낮고 (코어 하나 기준 %)
HANG_QUIET=30       # 게임 로그가 이만큼(초) 조용한 채로
HANG_CHECKS=10      # 3초마다 재서 이만큼 이어지면 멈춘 걸로 봐요 (게임 창이 맨 앞일 때만 세요)
HANG_QUIT_AFTER=60  # 자동 종료를 켜 두면 멈춘 뒤 이만큼(초) 더 기다렸다가 꺼요
MEM_GUARD_PCT=70    # 게임 창이 한 번도 안 뜬 채 Wine 프로세스 모두의 메모리가 맥 메모리의 이만큼(%)을 넘으면 꺼요
MEM_GUARD_CRIT=40   # macOS 메모리 압박이 '위험'(4)이면 이만큼(%)에서 꺼요
MEM_GUARD_EVERY=5   # 창이 뜨기 전에는 이만큼(초)마다 재요
MEM_GUARD_LONG=600  # 이만큼(초) 지나도 창을 못 봤으면 (창 확인이 안 되는 판) MEM_GUARD_SLOW초마다만 재요: 한 번에 lsof와 pgrep을 여럿 띄워요
MEM_GUARD_SLOW=30
GAME_RESPAWN_WAIT=25   # 게임 프로세스가 없어진 뒤 이만큼(초) 다시 뜨는지 봐요 (핫픽스를 받은 게임은 스스로 다시 켜져요: 맥에서 9~11초)
SLEEP_GAP=90        # 3초마다 보는 감시꾼이 이만큼(초) 넘게 못 봤으면 그동안 맥이 잠들었던 거예요 (뚜껑을 닫음)
PERF_EVERY=60       # 게임하는 동안 이만큼(초)마다 성능(게임 메모리, CPU, FPS)을 한 줄 적어요
PERF_EARLY=5        # 게임 창이 뜬 뒤 이만큼(분)은 '타이틀과 로그인'으로, 그 뒤는 '플레이 중'으로 묶어요 (어디에 있는지는 몰라요)
