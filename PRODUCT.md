# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos (native SwiftUI app, Apple Silicon, macOS 14+). Not in the web/ios/android/adaptive set: follow macOS Human Interface conventions.

## Users
Mac (Apple Silicon) owners who want to play 실버 팰리스, a Windows/PC game, on their Mac. Public release through GitHub, like the same author's 아주르 프로밀리아 런처, so first-time users must understand the state without reading docs. Korean-speaking.

## Product Purpose
Prepares a Wine environment (runtime, Windows prefix, D3DMetal from Apple GPTK), installs the official game launcher or imports a game folder, checks the game folder (engine, DX11/DX12, anti-cheat), and starts the game. Success: the user knows at a glance what is ready, what is missing, and presses one button to play.

## Positioning
Unofficial, experimental, honest about what works: it inspects the game and tells the user whether it can run (anti-cheat verdict) instead of promising.

## Capabilities and Constraints
- Core script `silverctl.sh`; the app shells out to it and reads `key=value` status.
- Steps: 준비 시작(setup), GPTK 가져오기, 실행기 설치 / 게임 폴더 가져오기, 게임 폴더 검사(probe), 게임 시작.
- Settings: 엔진 (D3DMetal / DXMT), DirectX (자동/-dx11/-dx12), Metal HUD, Retina, ACE 모듈 (실험, 기본 꺼짐).
- The game is not released yet (pre-download not open); the launcher must look right with no game installed.

## Brand Commitments
- Same author as 아주르 프로밀리아 런처: shared voice (polite 해요체 Korean, plain words), not the same layout.
- Layout follows the same author's 아주르 프로밀리아 런처 (owner's decision, 2026-12): official-site hero video on top, key-color bar below with status card, title, big start button and 설정; settings slide in from the right.
- The hero video is downloaded at runtime from the official site (silverpalace.elementagames.com/media/home_kv.mp4) and stored only on the user's Mac; it is never committed or shipped in releases. No official logo is drawn over it. Unofficial status stays visible.

## Evidence on Hand
No bundled game art, logos, screenshots or performance numbers. Do not fabricate FPS, compatibility claims, or news.

## Product Principles
1. State before action: what is ready and what is missing is always visible.
2. One primary action at a time; the next step is obvious.
3. Honest about risk: experimental features are labeled, anti-cheat verdicts are shown as found.
4. Unofficial and independent in look and words.
