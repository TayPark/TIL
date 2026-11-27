# macOS 한영 전환 100ms 이내 최적화 설정 (Karabiner + Caps Lock)

작성일: 2026-11-28

macOS에서 타자가 빠를 때 `Caps Lock`으로 한영 전환을 하면 전환이 한 박자 밀리거나 첫 1-2타가 이전 언어로 오입력되는 경우가 많다. Karabiner-Elements로 `caps_lock -> f19`만 매핑해 두더라도 OS 단축키 종류, 물리 키보드 HID 지연, 언어 인디케이터 설정이 맞지 않으면 꼬리 지연(p95)이 100ms를 쉽게 넘긴다.

이 문서는 새 맥에서도 1분 안에 동일한 저지연 한영 전환 환경을 재현하기 위한 원인과 자동 설정 스크립트를 정리한다.

## 빠른 설치 (원라인 실행)

새 맥에서 Karabiner-Elements를 설치한 뒤 아래 명령어를 실행하면 모든 설정이 한 번에 적용된다. 기존 `karabiner.json`과 `com.apple.symbolichotkeys`는 `$HOME/.config/fast-kr-en-switch/`에 자동 백업된다.

```bash
# 1. Karabiner-Elements가 없다면 먼저 설치
brew install --cask karabiner-elements

# 2. 한영 전환 최적화 스크립트 실행
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash
```

적용 전 변경 내역만 미리 보거나, 설정을 되돌리고 싶다면 옵션을 붙여 실행한다.

```bash
# 변경 없이 미리 보기
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash -s -- --dry-run

# LaunchAgent 및 언어 인디케이터 오버라이드 제거
curl -fsSL https://raw.githubusercontent.com/TayPark/TIL/master/etc/scripts/setup-fast-kr-en-switch.sh | bash -s -- --uninstall
```

## 왜 느렸는가: 3가지 병목과 실측 결과

`caps_lock -> f19` 매핑을 해 두고도 느린 핵심 원인은 아래 3가지다.

1. **macOS 단축키 60번("이전 입력 소스 선택")의 선택기 대기**: 60번은 입력 소스 목록 순환(HUD) 여부를 판별하는 대기 경로를 타기 때문에 간헐적으로 100ms 이상 스파이크가 발생한다. 활성 입력 소스가 `ABC`와 `두벌식` 2개뿐이라면 **61번("입력 메뉴에서 다음 소스 선택")**에 `F19`를 배정해야 동일한 1:1 토글이면서 선택기 대기 없이 즉시 전환된다.
2. **물리 `Caps Lock` HID 지연 (`CapsLockDelayOverride`)**: Apple 키보드 드라이버는 오입력 방지를 위해 `Caps Lock`에 기본 지연(약 75-100ms)을 둔다. `hidutil`로 `CapsLockDelayOverride`를 `0`으로 설정하고 `LaunchAgents`에 등록해야 재부팅 후에도 빠른 탭이 씹히지 않는다.
3. **플로팅 언어 인디케이터 (`TSMLanguageIndicatorEnabled`)**: macOS 14(Sonoma) 이후 기본 활성화된 커서 옆 `A`/`가` 팝업이 전환마다 UI 스레드 오버헤드를 추가한다.

동일한 macOS 환경에서 `F19` key-down부터 `TIS` 입력 소스 변경 완료까지 10회 연속 실측한 결과는 다음과 같다.

| 지표 (n=10) | 변경 전 (60번 + 기본값) | 변경 후 (61번 + 최적화) | 변화 |
| --- | --- | --- | --- |
| min | `29.60 ms` | `13.60 ms` | -54.1% |
| p50 (중앙값) | `50.15 ms` | `26.52 ms` | -47.1% |
| avg (평균) | `57.03 ms` | `26.07 ms` | -54.3% |
| p95 / max | `128.69 ms` (100ms 초과 2회) | `51.13 ms` (100ms 초과 0회) | -60.3% |

## 스크립트가 적용하는 설정 상세

### 1. Karabiner-Elements (`$HOME/.config/karabiner/karabiner.json`)

외장 키보드를 자주 연결하는 환경에서는 `hidutil` 단독 매핑보다 Karabiner-Elements를 유지하는 편이 핫플러그 재적용에 유리하다. `simple_modifications`는 키를 누르는 순간(key-down) 즉시 `f19`를 송신한다.

```json
{
    "from": { "key_code": "caps_lock" },
    "to": [{ "key_code": "f19" }]
}
```

### 2. macOS 입력 소스 단축키 (`com.apple.symbolichotkeys`)

- `60`번("이전 입력 소스 선택"): 비활성화 (`enabled = false`)
- `61`번("입력 메뉴에서 다음 소스 선택"): `F19`로 활성화 (`enabled = true`, `parameters = [65535, 80, 8388608]`)
- `activateSettings -u` 실행으로 즉시 반영

### 3. Caps Lock HID 지연 제거 (`$HOME/Library/LaunchAgents/com.user.capslockdelay.plist`)

```bash
hidutil property --set '{"CapsLockDelayOverride":0}'
```

`hidutil` 설정은 재부팅 시 초기화되므로 로그인 시 자동 실행되는 `LaunchAgent`를 등록한다.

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

### 4. 커서 옆 언어 인디케이터 비활성화

```bash
defaults write kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled -bool false
```

일부 실행 중인 앱까지 완전히 반영하려면 재로그인 또는 재부팅이 필요하다.

## 피해야 할 설정과 환경 주의사항

- **Karabiner `select_input_source` 사용 금지**: 공식 Karabiner 문서에서도 macOS `TISSelectInputSource` API의 CJKV 버그로 빠른 타자 시 메뉴바만 바뀌고 실제 입력 언어는 안 바뀌는 문제가 보고되어 있다.
- **Karabiner `to_if_alone` 사용 주의**: 키를 뗄 때(key-up) 발동해 키 눌림 시간(약 40-80ms)이 그대로 지연에 더해진다.
- **시스템 설정 확인**: `시스템 설정 > 키보드 > 텍스트 입력 > 입력 소스 > 편집`에서 **"Caps Lock 키를 사용하여 ABC 입력 소스 전환"**은 꺼 두고, 활성 입력 소스는 `ABC`와 `두벌식` 2개만 유지한다.
- **키보드 보안·후킹 앱 간섭**: 한국 금융 보안 데몬(`TouchEn nxKey` 등 `KeepAlive` 상주 데몬)이나 입력 소스 자동 전환 기능이 켜진 앱이 있으면 Karabiner와 충돌해 간헐적 지연·씹힘이 생길 수 있다.
