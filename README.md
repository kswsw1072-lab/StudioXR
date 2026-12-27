# StudioXR - Phase 1 (지미집 천장 XR 세트 익스텐션 프로토타입)

맥(Mac) 컴퓨터 없이 **GitHub Actions**를 이용해 아이폰용 `.ipa` 설치 파일을 자동 빌드하고, 윈도우 PC에서 **Sideloadly**로 아이폰에 설치하기 위한 1단계 프로토타입 프로젝트입니다.

## 포함된 기능 (Phase 1)
1. **실시간 6DoF AR 트래킹 (ARKit):** 천장 마커 없이 지미집 무빙에 따라 가상 천장이 공간에 고정됩니다.
2. **3가지 방송용 천장 테마:** 모던 아치 돔 / 글래스 스카이라이트 / 방송용 LED 리브 (하단 경계 몰딩 포함)
3. **실시간 위치·스케일 보정:** 높이(Y), 거리(Z), 좌우(X), 회전(Yaw), 크기(Scale) 실시간 조절
4. **톤/색감 매칭 기초 기능:** 가상 천장 밝기·색온도(3200K~6500K), 카메라 노출 보정, 화이트밸런스 잠금(WB Lock)
5. **클린 HDMI 송출 모드:** 버튼 한 번으로 모든 UI 숨김 (화면 두 번 탭하면 UI 복귀)

---

## 깃허브로 `.ipa` 파일 만들기 (윈도우 PC 기준)

1. **GitHub 새 저장소(Repository) 생성**
   - GitHub 로그인 → 우측 상단 `+` → `New repository`
   - 이름 예: `StudioXR` (Public 또는 Private 모두 가능) → `Create repository`
2. **파일 업로드**
   - 생성된 저장소 화면에서 `uploading an existing file` 클릭
   - 압축을 푼 폴더 안의 **모든 파일과 폴더**(`.github`, `StudioXR`, `project.yml`, `README.md`)를 그대로 드래그 앤 드롭 → `Commit changes`
   *(※ 주의: `.github` 폴더가 숨김 폴더로 안 보이면 윈도우 탐색기 보기 옵션에서 '숨긴 항목'을 체크하세요.)*
3. **자동 빌드 확인 및 다운로드 (약 5~8분 소요)**
   - 상단 `Actions` 탭 클릭 → `Build StudioXR iOS IPA` 실행 확인
   - 초록색 체크 표시(성공)가 뜨면 클릭 → 하단 **Artifacts** 영역의 `StudioXR-IPA` 클릭해 다운로드
   - 다운로드한 zip 파일 압축을 풀면 `StudioXR.ipa` 파일이 나옵니다.
4. **아이폰에 설치 (Sideloadly)**
   - 윈도우 PC에 **Sideloadly**(무료) 설치 후 아이폰을 케이블로 연결
   - `StudioXR.ipa` 파일을 Sideloadly에 끌어다 놓고 본인 애플 ID 입력 후 `Start` 클릭
   - 아이폰 `설정 → 일반 → VPN 및 기기 관리`에서 본인 애플 ID 신뢰 허용 후 앱 실행!
