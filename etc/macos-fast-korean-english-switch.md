# macOS 한영 전환 100ms 이내로 줄이기 (Karabiner + Caps Lock)

작성일: 2026-11-28

타자가 좀 빠른 편인데 macOS에서 `Caps Lock`으로 한영 전환하면 한 박자 밀리거나 첫 한두 글자가 이전 언어로 찍히는 일이 잦았음. 예전에 다른 맥에서 Karabiner-Elements로 `caps_lock -> f19` 매핑해 뒀을 땐 괜찮았던 것 같은데 지금 쓰는 맥에서는 유독 답답했음.

원인 확인해 보니 Karabiner 매핑만 걸어두고 OS 쪽 설정 몇 가지가 어긋나 있었음. 다른 맥으로 옮겨도 매번 똑같이 세팅하기 귀찮아서 고친 내용과 설치 스크립트를 같이 남겨둠.

## 새 맥에서 바로 적용하기

Karabiner-Elements 깔아두고 아래 스크립트 돌리면 필요한 설정이 한 번에 들어감. 기존 `karabiner.json`과 `com.apple.symbolichotkeys`는 `$HOME/.config/fast-kr-en-switch/`에 백업해 둠.

```bash
# Karabiner-Elements가 없다면 먼저 설치
brew install --cask karabiner-elements

# 한영 전환 설정 적용
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash
```

바로 건드리기 전에 뭐가 바뀌는지 먼저 보고 싶거나 원복하고 싶다면 옵션을 붙이면 됨.

```bash
# 변경 없이 미리 보기
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash -s -- --dry-run

# LaunchAgent와 언어 인디케이터 설정 제거
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash -s -- --uninstall
```

## 왜 느렸나

`caps_lock -> f19` 걸어놨는데도 느렸던 이유는 크게 세 가지였음.

제일 컸던 건 macOS 단축키임. 입력 소스 단축키에 이름이 비슷한 항목이 두 개 있는데, 이 맥에서는 **60번("이전 입력 소스 선택")**에 `F19`가 묶여 있었음. 60번은 입력 소스 목록을 띄울지 말지 잠깐 기다리는 경로를 타서 가끔 100ms 넘게 튐. 어차피 쓰는 입력 소스가 `ABC`랑 `두벌식` 둘뿐이라 **61번("입력 메뉴에서 다음 소스 선택")**으로 옮기면 똑같이 1:1 토글되면서 대기 없이 바로 바뀜.

두 번째는 물리 `Caps Lock` 키 자체 딜레이임. Apple 키보드 드라이버가 오입력 막으려고 `Caps Lock`에 기본으로 약 75-100ms 지연을 걸어둠. `hidutil`로 `CapsLockDelayOverride`를 `0`으로 내려두고 `LaunchAgents`에 등록해 두지 않으면 재부팅 뒤에 다시 씹히기 시작함.

마지막으로 macOS 14(Sonoma)부터 기본으로 켜진 커서 옆 `A`/`가` 플로팅 인디케이터(`TSMLanguageIndicatorEnabled`)도 전환할 때마다 살짝 걸리적거림.

실제로 같은 맥에서 `F19` 누른 시점부터 macOS `TIS` 입력 소스가 바뀔 때까지 10번 연속으로 재보니 차이가 꽤 분명했음.

| 지표 (n=10) | 변경 전 (60번 + 기본값) | 변경 후 (61번 + 최적화) | 변화 |
| --- | --- | --- | --- |
| min | `29.60 ms` | `13.60 ms` | -54.1% |
| p50 (중앙값) | `50.15 ms` | `26.52 ms` | -47.1% |
| avg (평균) | `57.03 ms` | `26.07 ms` | -54.3% |
| p95 / max | `128.69 ms` (100ms 초과 2회) | `51.13 ms` (100ms 초과 0회) | -60.3% |

## 스크립트가 건드리는 설정

### 1. Karabiner-Elements (`$HOME/.config/karabiner/karabiner.json`)

외장 키보드를 꽂았다 뺐다 하는 편이라 `hidutil` 단독 매핑 대신 Karabiner를 그대로 쓰기로 함. `simple_modifications`에 넣어두면 키를 누르는 순간(key-down) 바로 `f19`가 나감.

```json
{
    "from": { "key_code": "caps_lock" },
    "to": [{ "key_code": "f19" }]
}
```

### 2. macOS 입력 소스 단축키 (`com.apple.symbolichotkeys`)

`60`번("이전 입력 소스 선택")은 끄고(`enabled = false`) `61`번("입력 메뉴에서 다음 소스 선택")에 `F19`(`parameters = [65535, 80, 8388608]`)를 넣음. 바꾼 뒤에는 `activateSettings -u` 실행해서 바로 먹게 함.

### 3. Caps Lock HID 지연 제거 (`$HOME/Library/LaunchAgents/com.user.capslockdelay.plist`)

```bash
hidutil property --set '{"CapsLockDelayOverride":0}'
```

`hidutil`은 재부팅하면 풀리니까 로그인할 때 자동으로 돌아가도록 `LaunchAgent`를 같이 만듦.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.user.capslockdelay</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/hidutil</string>
        <string>property</string>
        <string>--set</string>
        <string>{"CapsLockDelayOverride":0}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

### 4. 커서 옆 언어 인디케이터 끄기

```bash
defaults write kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled -bool false
```

이미 떠 있는 앱까지 깔끔하게 없애려면 한 번 로그아웃했다가 다시 들어오거나 재부팅하는 편이 나음.

## 주의할 점

- Karabiner의 `select_input_source`는 안 쓰는 게 나음. 공식 문서에도 macOS `TISSelectInputSource` API의 CJKV 버그가 적혀 있는데, 빨리 치다 보면 메뉴바 아이콘만 바뀌고 실제 입력 언어는 그대로 남는 경우가 생김.
- `to_if_alone`도 피하는 게 좋음. 키를 떼는 시점(key-up)에 동작해서 키 누르고 있는 시간(약 40-80ms)이 고스란히 지연으로 붙음.
- `시스템 설정 > 키보드 > 텍스트 입력 > 입력 소스 > 편집`에서 "Caps Lock 키를 사용하여 ABC 입력 소스 전환"은 꺼 두고 활성 입력 소스는 `ABC`와 `두벌식` 두 개만 남겨둬야 61번 단축키가 깔끔하게 토글됨.
- 한국 금융 사이트용 키보드 보안 데몬(`TouchEn nxKey`처럼 `KeepAlive`로 상주하는 것들)이나 입력 소스를 자동으로 바꿔주는 앱이 깔려 있으면 Karabiner랑 부딪혀서 간헐적으로 씹힐 수 있음.
