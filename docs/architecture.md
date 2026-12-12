# 아키텍처

## 전체 구조

```mermaid
flowchart LR
  dev[개발자] -->|PR| gh[GitHub]

  subgraph gate[보안 관문 security-scan.yml]
    fmt[fmt / validate]
    leak[gitleaks<br/>시크릿 탐지]
    ckv[Checkov<br/>IaC 점검]
    trv[Trivy<br/>IaC 점검]
  end

  gh --> gate
  gate -->|모두 통과| plan[plan<br/>읽기 전용 역할]
  plan -->|머지 후 승인| apply[apply<br/>production 환경]

  subgraph aws[AWS 계정]
    sts[STS<br/>OIDC 검증]
    ct[CloudTrail<br/>전 리전, 무결성 검증]
    logs[(감사 로그 버킷<br/>삭제 금지)]
    s3[(애플리케이션 버킷)]
    pab[계정 퍼블릭 차단]
  end

  plan -.OIDC 토큰.-> sts
  apply -.OIDC 토큰.-> sts
  apply --> ct & s3 & pab
  ct --> logs
```

## 두 단계 배포 구조

| 단계 | 누가 배포 | 무엇을 | 이유 |
|---|---|---|---|
| `bootstrap` | 사람 (로컬 관리자, 1회) | state 버킷, OIDC 공급자, plan/apply 역할 | **권한을 주는 리소스**는 CI가 바꾸지 못하게 분리 |
| `envs/dev` | GitHub Actions | 계정 퍼블릭 차단, CloudTrail, 버킷 | 보안 관문과 승인을 거친 변경만 반영 |

apply 역할에는 IAM 권한이 전혀 없습니다. CI 파이프라인이 탈취되더라도 공격자가 이 역할로
자기 권한을 늘리거나 새 관리자 역할을 만들 수 없습니다 (권한 상승 경로 차단).

## 정보보호 서비스 매핑

| 보안 서비스 | 위협 | 이 프로젝트의 통제 | 위치 |
|---|---|---|---|
| **기밀성** | 버킷이 인터넷에 공개되어 데이터 유출 | 계정 단위 + 버킷 단위 퍼블릭 액세스 차단 (이중), ACL 비활성화 | `envs/dev/main.tf`, `modules/s3` |
| | 저장 데이터 탈취 | 기본 암호화 SSE-S3 (AES-256) | `modules/s3` |
| | 전송 구간 도청 | HTTPS(TLS) 외 요청 거부 버킷 정책 | `modules/s3` |
| **무결성** | 로그 파일 변조 | CloudTrail 로그 파일 무결성 검증 (SHA-256 해시 + 디지털 서명 다이제스트) | `modules/logging` |
| | 실수·악의적 덮어쓰기 | S3 버저닝 | `modules/s3` |
| | 검토되지 않은 인프라 변경 | 승인된 plan 파일 그대로만 apply | `deploy.yml` |
| **인증** | 장기 액세스 키 유출 | GitHub OIDC → STS 임시 자격 증명 (최대 1시간), 저장된 키 없음 | `modules/iam` |
| | 다른 레포·브랜치가 역할 사용 | 신뢰 정책의 `sub` 조건: 이 레포의 PR / main / production 환경만 | `modules/iam` |
| | 레포 이름 재사용으로 역할 가로채기 | `sub`에 사용자·레포의 변경 불가 숫자 ID 포함 (`repo:이름@ID/레포@ID:...`) | `modules/iam` |
| **부인방지** | 누가 무엇을 바꿨는지 부인 | CloudTrail 전 리전 기록 + Git 커밋 + PR 승인 기록 | `modules/logging`, GitHub |
| | 흔적 지우기 | CI 역할의 `StopLogging`, `DeleteTrail`, 로그 객체 삭제를 명시적 Deny | `modules/iam` |
| **가용성** | 로그 저장소 무한 증가, 비용 폭증 | 수명 주기 정책 (보관 기간 후 삭제, 미완료 업로드 정리) | `modules/s3` |

## 최소 권한 설계

| 역할 | 쓸 수 있는 곳 (신뢰 정책) | 할 수 있는 일 |
|---|---|---|
| `csb-github-plan` | 이 레포의 PR, main 브랜치 | state 읽기, 관리 대상 버킷·트레일 설정 읽기 |
| `csb-github-apply` | 이 레포의 `production` 환경만 (승인 필요) | plan 권한 + state 쓰기, `csb-<계정>-dev-*` 버킷과 dev 트레일 생성·변경 |

- 리소스 범위는 이름 접두사(`csb-<계정ID>-dev-`)와 트레일 ARN으로 제한합니다.
- `s3:GetAccountPublicAccessBlock`, `s3:PutAccountPublicAccessBlock`은 AWS가 리소스 지정을 지원하지 않아 `"*"`를 씁니다. 이 두 액션만 예외입니다.
- PR의 plan은 state 잠금 없이 읽기만 합니다. 쓰기 권한은 승인 이후 단계에만 있습니다.

## 예외 처리

보안 스캐너가 지적하지만 의도적으로 적용하지 않은 항목입니다. 코드의 `#checkov:skip`, `.trivyignore`와 이 표가 일치해야 합니다.

| 항목 | Checkov | Trivy | 이유 | 대안 / 확장 |
|---|---|---|---|---|
| KMS 고객 관리형 키 | CKV_AWS_145, CKV_AWS_35 | AVD-AWS-0132, AVD-AWS-0015 | 키당 월 과금. 학습용 dev 계정에서는 SSE-S3로 충분 | 운영 환경에서는 CMK + 키 정책으로 접근 분리 |
| S3 접근 로그 | CKV_AWS_18 | AVD-AWS-0089 | 로그 버킷에 다시 접근 로그를 걸면 순환 구조 | CloudTrail 데이터 이벤트 또는 별도 접근 로그 버킷 |
| 교차 리전 복제 | CKV_AWS_144 | - | 비용 대비 효과가 낮음 | 운영 환경의 재해 복구 요구에 따라 추가 |
| S3 이벤트 알림 | CKV2_AWS_62 | - | 이 기본선의 범위가 아님 | - |
| CloudTrail → CloudWatch Logs | CKV2_AWS_10 | AVD-AWS-0162 | 수집 비용 | 확장 단계에서 지표 필터 + 경보와 함께 추가 |
| CloudTrail SNS 알림 | CKV_AWS_252 | - | 확장 단계 | - |
| 계정 단위 API의 `"*"` 리소스 | - | AVD-AWS-0057 | AWS 제약 (위 최소 권한 설계 참고) | - |

## 남은 위험 (알고 있는 한계)

- **apply 역할의 버킷 정책 변경:** 로그 버킷을 처음 만들 때 정책을 써야 해서 `PutBucketPolicy`를 막지 않았습니다. 위험한 정책은 PR 보안 관문과 승인 단계에서 걸러야 합니다.
- **bootstrap state:** 로컬에 남습니다. 분실하면 IAM 리소스를 다시 import해야 합니다.
- **승인자가 한 명:** 개인 프로젝트라 본인이 작성하고 본인이 승인합니다. 팀에서는 작성자와 다른 승인자를 강제해야 직무 분리가 됩니다.
- **액션 버전:** 워크플로의 GitHub 액션을 태그로 지정했습니다. 공급망 공격에 대비하려면 커밋 SHA로 고정하는 것이 좋습니다.

## 확장 로드맵

1. GuardDuty로 위협 탐지, Security Hub로 결과 집계
2. CloudTrail → CloudWatch Logs + 지표 필터 (루트 로그인, 콘솔 MFA 미사용 로그인, IAM 정책 변경 경보)
3. AWS Config 규칙으로 배포 이후의 설정 드리프트 탐지
4. 운영(prod) 환경 추가, 환경별 역할 분리
5. KMS CMK 도입과 키 정책 기반 접근 분리
