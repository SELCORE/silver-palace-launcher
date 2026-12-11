# 실버 팰리스 맥 런처 (비공식, 실험)

[English](../README.md) · **한국어** · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

애플 실리콘 맥에서 실버 팰리스 PC판을 Wine과 D3DMetal(Apple GPTK)로 실행하는 런처예요.
Elementa Games, Apple, CodeWeavers와 관련 없는 비공식 프로젝트예요. 게임 계정에 생기는 문제는 본인 책임이에요.

## 필요한 것

| | |
|---|---|
| 칩 | 애플 실리콘 (M1 이상). 인텔 맥은 지원하지 않아요 |
| macOS | 14 Sonoma 이상 |
| Rosetta 2 | 필요해요. 터미널에서 `softwareupdate --install-rosetta --agree-to-license` |
| 저장 공간 | 게임에 115GB (공식 PC 요구 사양, macOS 기준으로는 약 124GB), Wine에 약 1GB. 게임을 받기 전에 런처가 남은 공간을 확인해요 |
| Apple GPTK | 권장해요 (아래 [D3DMetal](#d3dmetal-apple-gptk) 참고) |

## 설치

1. [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest)에서 `SilverPalaceLauncher.dmg`를 받아요.
2. 디스크 이미지를 열고 **Silver Palace Launcher**를 **응용 프로그램** 폴더로 끌어다 놓아요.
3. 응용 프로그램에서 열어요. 공증받지 않은 앱이라 처음 한 번은 macOS가 막아요. **시스템 설정 > 개인정보 보호 및 보안**에서 **그래도 열기**를 한 번 눌러 주세요.

## 시작하기

처음 열면 런처 언어를 물어요. 게임이 지원하는 12개 언어 중에서 고르고, 나중에 **설정 > 런처**에서 바꿀 수 있어요.

오른쪽 아래 큰 단추가 다음 할 일을 보여 줘요. 차례대로 누르면 돼요.

1. **준비 시작**: 실버 팰리스용으로 빌드한 Wine(실버 와인)을 받고 Windows 환경을 만들어요.
2. **다운로드**: [공식 사이트](https://silverpalace.elementagames.com)의 PC 설치 파일을 받아 Wine에서 실행해 공식 실행기를 설치하고, 바로 3단계로 이어져요. 다운로드 폴더에 설치 파일이 있으면 그걸 쓰고, 이때는 단추가 **게임 설치**로 보여요. 설치 창의 안내와 약관 동의는 직접 진행해 주세요.
3. **게임 받기**: 공식 실행기가 창을 숨긴 채 뒤에서 게임(약 42GB)을 받아요. 진행은 왼쪽 카드에 보여요.
4. **게임시작**: 숨겨 둔 공식 실행기가 게임을 켜요. 게임은 공식 실행기가 켜야만 실행돼서, 런처가 공식 실행기의 시작 단추를 대신 눌러요. 계정 로그인은 게임 안에서 해요.

게임 업데이트도 공식 실행기가 뒤에서 해요. 공식 실행기 화면을 직접 보려면 **실행기 보기**를 눌러요.

## D3DMetal (Apple GPTK)

실버 팰리스는 언리얼 엔진 5 게임이라 DirectX 12를 쓸 수 있는 D3DMetal이 기본 그래픽 엔진이에요. D3DMetal은 재배포할 수 없어서 직접 받아야 해요. [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games)에서 Apple 계정으로 "Evaluation environment for Windows games"를 받아 다운로드 폴더에 두면 런처가 찾아서 가져와요. 나중에 받았다면 **설정 > 그래픽**에서 가져올 수 있어요. 없으면 DXMT로 DirectX 11 모드로 켜요.

## 설정 (⌘,)

- **게임**: 설치된 게임과 공식 실행기, 게임 폴더 검사, DirectX(자동/DX11/DX12), 게임 인자
- **Wine**: 쓰고 있는 Wine, winecfg, Wine 터미널, C 드라이브
- **그래픽**: D3DMetal/DXMT, MetalFX, D3DMetal 가져오기, 레티나, Metal HUD, macOS 게임 모드
- **런처**: 언어, 게임이 끝난 뒤 동작, 메뉴 막대 아이콘과 단축키, 플레이 시간, 배경, 업데이트
- **고급**: 입력, 문제 해결, 안티치트, 데이터 폴더, 정리, 지우기

**고급 > 안티치트**의 **tpshell 호환 처리**는 기본으로 켜져 있어요. 텐센트 보호 셸이 찾는 ntdll 함수 두 개 대신 쓸 함수를 넘겨주는 기능이라, 안티치트가 이를 변조로 보면 계정이 정지될 수 있어요.

## 편의 기능

- **메뉴 막대 아이콘**: 상태와 오늘 플레이 시간, 게임시작, 스크린샷, 강제 종료, 문제 보고
- **단축키**: ⌘⇧9 게임 창 스크린샷(사진 > Silver Palace에 저장), ⌃⌥⌘G 게임·공식 실행기·Wine 강제 종료
- **게임하는 동안**: 런처 창은 Dock으로 내려가고, 게임이 끝나면 다시 나타나요(바꿀 수 있어요)
- **플레이 시간**: 오늘, 최근 7일, 모두. 이 맥에만 기록해요
- **멈춤 감지**: 게임 창이 30초 넘게 반응이 없으면 알려 주고, 원하면 1분 더 기다린 뒤 꺼요
- **문제 보고**: 개인 정보를 가린 영어 보고서를 만들어 GitHub 이슈로 보낼 수 있어요
- **글자 입력 보정**: 게임 안에서 한글·일본어·중국어가 자모로 풀리지 않게 해요
- **저장 공간**: 데이터 폴더(Wine, Windows 환경, 게임)를 외장 SSD로 옮기거나, 정리하거나, 지울 수 있어요

## 런처 업데이트

런처를 켤 때 새 버전을 확인하고, 있으면 변경 사항을 보여 준 뒤 업데이트해요. 받은 파일의 체크섬과 서명을 확인하고, 바꾸기 전 버전은 남겨 둬서 **설정 > 런처**에서 되돌릴 수 있어요.

## 문제가 생기면

- 게임 화면이 검거나 멈춘 것처럼 보이면 게임 창을 클릭해 맨 앞으로 가져와 주세요. 다른 창에 가려지면 게임이 그리기를 멈춰요.
- 그래도 안 되면 **설정 > 고급 > 문제 보고…**로 보고서를 보내 주세요.
- 명령줄, 빌드, Wine 런타임 같은 기술 내용은 [영어 README](../README.md)에 있어요.
