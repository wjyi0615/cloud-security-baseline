# cloud-security-baseline

AWS 계정의 보안 기본 설정을 **코드(Terraform)로 배포**하고,
**CI/CD 파이프라인의 보안 검사를 통과한 변경만** 클라우드에 반영되게 만든 프로젝트입니다.

```
PR 생성 ──▶ fmt/validate · gitleaks · Checkov · Trivy ──▶ plan(읽기 전용) ──▶ 머지
                         │ 실패하면 머지 차단
머지 ──▶ 보안 검사 재실행 ──▶ plan ──▶ 승인 대기(production) ──▶ apply(승인된 plan 그대로)
```

## 무엇을 배포하나

| 구성 | 내용 | 지키는 보안 서비스 |
|---|---|---|
| GitHub OIDC + IAM 역할 | 액세스 키 없이 1시간짜리 임시 자격 증명. plan/apply 역할 분리 | 인증, 최소 권한 |
| CloudTrail | 전 리전 관리 이벤트 기록, 로그 파일 무결성 검증 | 무결성, 부인방지 |
| 감사 로그 버킷 | CI 역할도 로그를 지우거나 트레일을 끌 수 없음 (명시적 Deny) | 부인방지 |
| S3 기본선 | 계정·버킷 이중 퍼블릭 차단, SSE-S3 암호화, 버저닝, TLS 강제 | 기밀성, 무결성 |

자세한 설계와 이유는 [docs/architecture.md](docs/architecture.md)에 있습니다.

## 디렉터리

```
terraform/
├── bootstrap/        # 로컬 관리자가 한 번만 배포: state 버킷 + OIDC 역할
├── modules/
│   ├── iam/          # GitHub OIDC 연동, 최소 권한 plan/apply 역할
│   ├── logging/      # CloudTrail + 로그 전용 버킷
│   └── s3/           # 보안 기본값이 적용된 버킷
└── envs/dev/         # CI가 배포: 계정 퍼블릭 차단, 감사 로그, 예시 버킷
.github/workflows/
├── security-scan.yml # PR 보안 관문
└── deploy.yml        # main 머지 후 승인 기반 배포
docs/
├── architecture.md   # 설계, 보안 서비스 매핑, 예외 처리, 남은 위험
└── demo-insecure-pr.md # 보안 관문이 막는 장면 재현 방법
```

## 시작하기

### 0. 준비물
- AWS 계정 (루트 MFA 설정, AWS Budgets로 월 예산 알림 설정 권장)
- 리전: 기본값은 `ap-southeast-2`(시드니)입니다. AWS 무료 플랜 계정은 할당된 리전만 쓸 수 있어서 그 리전에 맞췄습니다. 다른 리전을 쓰려면 `terraform/*/variables.tf`, `envs/dev/main.tf`의 backend, 워크플로의 `aws-region`을 함께 바꾸세요.
- 로컬 관리자 자격 증명 (bootstrap 1회용)
- Terraform 1.10 이상

### 1. bootstrap (로컬에서 한 번)

```bash
cd terraform/bootstrap
terraform init
terraform apply
# 계정에 GitHub OIDC 공급자가 이미 있다면:
# terraform apply -var="create_oidc_provider=false"
```

출력값 세 개(`state_bucket`, `plan_role_arn`, `apply_role_arn`)를 메모합니다.
bootstrap의 `terraform.tfstate`는 Git에 올라가지 않으니 안전한 곳에 따로 보관하세요.

### 2. GitHub 레포 설정

| 위치 | 설정 |
|---|---|
| Settings > Secrets and variables > Actions > **Variables** | `TF_STATE_BUCKET`, `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` |
| Settings > Environments | `production` 생성 → Required reviewers: 본인, Deployment branches: `main`만 |
| Settings > Branches | `main` 보호 규칙 → PR 필수, `security-scan`의 모든 검사를 필수 통과로 지정 |

ARN은 비밀 값이 아니므로 Secrets가 아니라 Variables에 넣습니다. AWS 키는 어디에도 저장하지 않습니다.

### 3. 평소 사용

1. 브랜치를 만들고 `terraform/` 아래 코드를 수정합니다.
2. PR을 올리면 보안 검사가 돌고, 통과하면 plan 결과가 요약 화면에 나옵니다.
3. 머지하면 `deploy`가 다시 검사하고 plan을 만든 뒤 승인을 기다립니다.
4. plan을 확인하고 승인하면 그 plan 그대로 AWS에 반영됩니다.

로컬에서 미리 검사하려면:

```bash
terraform fmt -recursive terraform
checkov -d terraform --framework terraform
trivy config terraform --severity HIGH,CRITICAL --ignorefile .trivyignore
gitleaks detect
```

## 보안 관문 시연

[docs/demo-insecure-pr.md](docs/demo-insecure-pr.md)의 예시처럼 일부러 위험한 설정을 넣은 PR을 올리면
검사가 실패하고 머지가 막힙니다.

## 비용

기본 구성은 프리 티어 범위 안에서 동작하도록 설계했습니다.
CloudTrail 관리 이벤트의 첫 번째 트레일 사본, 소량의 S3 저장은 일반적으로 무료 또는 수십 원 수준입니다.
KMS 고객 관리형 키, GuardDuty, AWS Config, CloudWatch Logs 연동은 과금이 있어 [확장 단계](docs/architecture.md#확장-로드맵)로 분리했습니다.
정확한 요금은 AWS 요금 페이지에서 확인하세요.

## 정리 (삭제)

감사 로그는 CI가 지울 수 없도록 막혀 있으므로, 전체 삭제는 로컬 관리자 자격 증명으로 진행합니다.

```bash
cd terraform/envs/dev && terraform init -backend-config=backend.hcl && terraform destroy
cd ../../bootstrap && terraform destroy
```

로그 버킷과 state 버킷은 `force_destroy = false`라서, 객체를 먼저 비워야 삭제됩니다.
