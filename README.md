# 실버 팰리스 런처 (맥용, 비공식, 실험)

Wine과 D3DMetal(Apple GPTK)로 실버 팰리스 PC판을 Apple Silicon 맥에서 돌려 보려는 런처예요.
Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요. 계정 제재 등의 위험은 본인 책임이에요.

> 사전 다운로드 전에 만든 뼈대예요. 게임 파일로는 아직 확인하지 못했어요.

## 왜 D3DMetal인가
실버 팰리스는 Unreal Engine 5 게임이라 DX12(SM6)가 기본일 가능성이 높아요. DXMT는 D3D11만 지원해서
GPTK의 D3DMetal(D3D11 + D3D12)을 기본 엔진으로 써요. GPTK는 재배포할 수 없어서 developer.apple.com에서
`Evaluation environment for Windows games`를 직접 받아야 해요 (다운로드 폴더에 있으면 알아서 찾아요).

## 쓰는 법
```
./build-app.sh                       # build/Silver Palace Launcher.app
./silverctl.sh setup                 # Wine 런타임 + Windows 환경 + (있으면) D3DMetal
./silverctl.sh install-launcher <공식 실행기 설치파일.exe>
#   또는 윈도우 PC에서 받은 폴더를 가져오기
./silverctl.sh link-game <게임 폴더>
./silverctl.sh probe                 # 엔진, DX11/DX12, 안티치트 검사 → 판정
./silverctl.sh play                  # 실행기(없으면 게임) 켜기 / play --direct 게임 바로
```
설정: `./silverctl.sh set engine d3dmetal|dxmt`, `set dx auto|11|12`, `set metal_hud 1`, `set extra_args "-windowed"`

## 사전 다운로드가 열리면 가장 먼저
1. `probe`로 안티치트부터 봐요. ACE·XIGNCODE3 같은 커널 안티치트가 있으면 Wine으로는 어려워요.
2. DX11 렌더러도 들어 있으면 `engine dxmt` + `dx 11`도 시도해 볼 수 있어요.
3. 공식 실행기는 하드웨어 검사와 기기 인증을 해요. Wine에서 이 검사를 통과하는지가 두 번째 관문이에요.

Wine 런타임은 아주르 프로밀리아 런처의 릴리스(`runtime-cx26.3.0-dxmt0.80-p13`)를 체크섬으로 확인해서 받아요.
