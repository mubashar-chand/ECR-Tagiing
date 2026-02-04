# ADR-006 ECR Tagging Strategy Test

Test project for validating ADR-006 semantic versioning tagging strategy before implementing in production.

## What This Tests

Per **ADR-006**, every Docker image gets **3 tags**:

| Tag | Example | Purpose | Mutability |
|-----|---------|---------|------------|
| `v{semver}` | `v0.0.1` | Human-readable version (PRIMARY) | **IMMUTABLE** |
| `{commit}` | `abc123...` | Audit trail, traceability | **IMMUTABLE** |
| `latest` | `latest` | Most recent build | MUTABLE |

## Project Files

```
adr006-test/
├── Makefile          # Local build/push commands
├── buildspec.yml     # CodeBuild configuration
├── Dockerfile        # Simple Python container
├── pyproject.toml    # Contains VERSION (0.0.1)
├── app.py            # Test application
├── .gitignore        # Git ignore file
└── README.md         # This file
```

---

## Step-by-Step Setup

### Step 1: Get Your AWS Account ID

```bash
aws sts get-caller-identity --query Account --output text
```

**Write down your Account ID:** `_______________`

### Step 2: Update Configuration Files

Replace `YOUR_AWS_ACCOUNT_ID` in these files:

**Makefile (line 12):**
```makefile
ECR_ACCOUNT := 123456789012
```

**buildspec.yml (line 13):**
```yaml
ECR_ACCOUNT: "123456789012"
```

### Step 3: Create ECR Repository

```bash
make ecr-create
```

Or manually:
```bash
aws ecr create-repository \
    --repository-name adr006-test \
    --region us-east-1 \
    --image-scanning-configuration scanOnPush=true
```

### Step 4: Initialize Git (Required for Commit Hash)

```bash
git init
git add .
git commit -m "Initial commit - ADR-006 test"
```

### Step 5: Test Locally

```bash
# Show version info
make version-info

# Build Docker image
make docker-build

# Test Docker image
make docker-test

# Push with ADR-006 tags (v{version}, {commit}, latest)
make docker-push-adr006

# Verify tags in ECR
make ecr-list-images
```

### Step 6: Test Version Bump

```bash
# Edit pyproject.toml - change version to 0.0.2
sed -i 's/version = "0.0.1"/version = "0.0.2"/' pyproject.toml

# Commit the change
git add pyproject.toml
git commit -m "Bump version to 0.0.2"

# Push with new version
make docker-push-adr006

# Verify - should now have v0.0.1, v0.0.2, and latest
make ecr-list-images
```

---

## Setup CodeBuild with GitHub

### Step 1: Push to GitHub

```bash
# Create repo on GitHub first, then:
git remote add origin https://github.com/YOUR_USERNAME/adr006-test.git
git branch -M main
git push -u origin main
```

### Step 2: Create CodeBuild Project

1. Go to: https://console.aws.amazon.com/codesuite/codebuild/projects
2. Click **Create build project**

| Setting | Value |
|---------|-------|
| Project name | `adr006-test` |
| Source provider | **GitHub** |
| Repository | Connect → Select `adr006-test` |
| Environment image | **Managed image** |
| Operating system | **Ubuntu** |
| Runtime | **Standard** |
| Image | **aws/codebuild/standard:7.0** |
| **Privileged** | ✅ **ENABLE** (required for Docker) |
| Buildspec | Use buildspec file: `buildspec.yml` |

### Step 3: Add ECR Permissions

Add this inline policy to the CodeBuild service role:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "ecr:GetAuthorizationToken",
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "ecr:BatchCheckLayerAvailability",
                "ecr:GetDownloadUrlForLayer",
                "ecr:BatchGetImage",
                "ecr:PutImage",
                "ecr:InitiateLayerUpload",
                "ecr:UploadLayerPart",
                "ecr:CompleteLayerUpload"
            ],
            "Resource": "arn:aws:ecr:us-east-1:YOUR_ACCOUNT_ID:repository/adr006-test"
        }
    ]
}
```

### Step 4: Run Build

1. Go to CodeBuild project
2. Click **Start build**
3. Watch logs for ADR-006 output

---

## Expected Results

After successful build, ECR should have:

```
$ make ecr-list-images

--------------------
|   ListImages     |
+------------------+
|  v0.0.1          |  ← Version tag (IMMUTABLE)
|  abc123def...    |  ← Commit hash (IMMUTABLE)
|  latest          |  ← Latest (MUTABLE)
+------------------+
```

After version bump to 0.0.2:

```
$ make ecr-list-images

--------------------
|   ListImages     |
+------------------+
|  v0.0.1          |  ← Old version (still there)
|  v0.0.2          |  ← New version
|  abc123def...    |  ← Old commit
|  def456ghi...    |  ← New commit
|  latest          |  ← Points to v0.0.2 now
+------------------+
```

---

## Makefile Commands

| Command | Description |
|---------|-------------|
| `make help` | Show all commands |
| `make version-info` | Show version and commit info |
| `make ecr-create` | Create ECR repository |
| `make ecr-login` | Login to ECR |
| `make docker-build` | Build Docker image |
| `make docker-test` | Test Docker image |
| `make docker-push-adr006` | **Push with ADR-006 tags** |
| `make ecr-list-images` | List images in ECR |
| `make clean` | Remove local images |

---

## Troubleshooting

### "No such file: pyproject.toml"
Run commands from the project root directory.

### "Access Denied" on ECR push
1. Run `make ecr-login` first
2. Check IAM permissions include ECR access
3. Verify ECR repository exists: `make ecr-create`

### "docker: command not found" in CodeBuild
Enable **Privileged** mode in CodeBuild environment settings.

### Commit hash shows "no-git-commit"
Initialize git: `git init && git add . && git commit -m "Initial"`

---

## ADR-006 Reference

This test implements the **Recommended Pattern** from ADR-006:

```bash
# Required Tags (per ADR-006):
v{semver}         # e.g., v0.0.1 (PRIMARY: human-readable version)
{full-commit}     # e.g., abc123def456... (audit trail)
latest            # Most recent build (Docker convention)
```

**Key Principles:**
- Version (`v0.0.1`) is the **primary identifier** for humans
- Commit hash provides **complete audit trail** for compliance
- `latest` is **optional but highly recommended**
- Version and commit tags are **IMMUTABLE**
- `latest` is **MUTABLE** (always points to newest)

**Environment Selection:**
```hcl
# Dev uses latest (fast iteration)
image = "adr006-test:latest"

# UAT pinned to specific version
image = "adr006-test:v0.0.1"

# Prod pinned to stable version
image = "adr006-test:v0.0.1"
```
