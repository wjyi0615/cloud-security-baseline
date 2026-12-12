# 보안 관문 시연: 위험한 PR이 막히는 장면

포트폴리오용으로 "검사가 실제로 막는다"는 증거를 남기는 방법입니다.

## 1. 시연용 브랜치 만들기

```bash
git switch -c demo/insecure-bucket
```

## 2. 위험한 설정 추가

`terraform/envs/dev/insecure_demo.tf` 파일을 만들고 아래 내용을 넣습니다.

```hcl
# ⚠️ 시연용: 보안 관문이 막아야 하는 설정
resource "aws_s3_bucket" "insecure_demo" {
  bucket = "${local.bucket_prefix}insecure-demo"
}

# 퍼블릭 차단을 모두 해제
resource "aws_s3_bucket_public_access_block" "insecure_demo" {
  bucket                  = aws_s3_bucket.insecure_demo.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

# 누구나 읽을 수 있는 버킷 정책
resource "aws_s3_bucket_policy" "insecure_demo" {
  bucket = aws_s3_bucket.insecure_demo.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.insecure_demo.arn}/*"
    }]
  })
}
```

시크릿 탐지도 함께 보여주고 싶다면, 같은 파일 아래에 **가짜 액세스 키**를 주석으로 넣습니다.
`AKIA` 뒤에 대문자와 숫자 16자를 아무렇게나 붙인 값이면 됩니다. 실제 키는 절대 넣지 마세요.

> 이 문서에 키 모양 문자열을 직접 적지 않은 이유: 적어두면 gitleaks가 매 PR마다 이 문서를 시크릿으로 잡아 정상 PR까지 막힙니다.
> 반대로 AWS 공식 문서의 `...EXAMPLE` 키는 gitleaks가 허용 목록으로 처리해 통과할 수 있으니 시연에는 쓰지 마세요.

## 3. PR 올리기

```bash
git add terraform/envs/dev/insecure_demo.tf
git commit -m "demo: 퍼블릭 버킷 (보안 관문 시연용, 머지 금지)"
git push -u origin demo/insecure-bucket
```

## 4. 기대 결과

| 검사 | 결과 | 대표적으로 걸리는 항목 |
|---|---|---|
| Checkov | ❌ | 퍼블릭 액세스 차단 해제, 암호화·버저닝 누락, 와일드카드 Principal |
| Trivy | ❌ | 퍼블릭 액세스 차단 해제 (HIGH) |
| gitleaks | ❌ (예시 키를 넣은 경우) | AWS 액세스 키 패턴 |
| plan | 실행 안 됨 | 앞 단계 실패로 건너뜀 |

머지 버튼이 비활성화된 PR 화면과 실패한 검사 로그를 캡처해 README에 붙이면 됩니다.
시연이 끝나면 PR을 닫고 브랜치를 지웁니다. 머지하지 않습니다.
