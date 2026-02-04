# ===========================================
# ADR-006 ECR Tagging Strategy Test
# Makefile for local testing
# ===========================================

.DEFAULT_GOAL := help

# ===========================================
# CONFIGURATION - UPDATE THESE
# ===========================================
ECR_ACCOUNT := 655127605729
ECR_REGION := us-east-1
ECR_REPO := adr006-test

# ===========================================
# ADR-006: Version and Commit tracking
# ===========================================
VERSION := $(shell grep '^version = ' pyproject.toml | sed 's/version = "\(.*\)"/\1/')
COMMIT_SHA := $(shell git rev-parse HEAD 2>/dev/null || echo "no-git-commit")
ECR_URI := $(ECR_ACCOUNT).dkr.ecr.$(ECR_REGION).amazonaws.com

.PHONY: help version-info ecr-create ecr-login docker-build docker-test docker-push-adr006 ecr-list-images clean

# ===========================================
# Help
# ===========================================
help: ## Show this help message
	@echo "ADR-006 ECR Tagging Strategy Test"
	@echo "=================================="
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ===========================================
# Information
# ===========================================
version-info: ## Show version and commit info (ADR-006)
	@echo "=========================================="
	@echo "[ADR-006] Version Information"
	@echo "=========================================="
	@echo "Repository:  $(ECR_REPO)"
	@echo "Version:     v$(VERSION)"
	@echo "Commit:      $(COMMIT_SHA)"
	@echo "ECR URI:     $(ECR_URI)/$(ECR_REPO)"
	@echo "=========================================="
	@echo ""
	@echo "Tags that will be created:"
	@echo "  1. v$(VERSION)     (PRIMARY - human readable)"
	@echo "  2. $(COMMIT_SHA)   (AUDIT - traceability)"
	@echo "  3. latest          (LATEST - Docker convention)"
	@echo "=========================================="

# ===========================================
# ECR Setup
# ===========================================
ecr-create: ## Create ECR repository (run once)
	@echo "[ADR-006] Creating ECR repository: $(ECR_REPO)..."
	@aws ecr create-repository \
		--repository-name $(ECR_REPO) \
		--region $(ECR_REGION) \
		--image-scanning-configuration scanOnPush=true \
		2>/dev/null || echo "Repository already exists or error occurred"
	@echo "✅ ECR repository ready: $(ECR_URI)/$(ECR_REPO)"

ecr-login: ## Login to ECR
	@echo "[ADR-006] Logging into ECR..."
	@aws ecr get-login-password --region $(ECR_REGION) | \
		docker login --username AWS --password-stdin $(ECR_URI)
	@echo "✅ ECR login successful"

# ===========================================
# Docker Build & Test
# ===========================================
docker-build: ## Build Docker image locally
	@echo "[ADR-006] Building Docker image..."
	@docker build --platform linux/amd64 -t $(ECR_REPO):latest .
	@echo "✅ Image built: $(ECR_REPO):latest"

docker-test: docker-build ## Test Docker image
	@echo "[ADR-006] Testing Docker image..."
	@docker run --rm $(ECR_REPO):latest
	@echo "✅ Docker test passed"

# ===========================================
# ADR-006: Push with 3-Tag Strategy
# ===========================================
docker-push-adr006: docker-build ecr-login ## [ADR-006] Push with semver tags (v{version}, {commit}, latest)
	@echo "=========================================="
	@echo "[ADR-006] Pushing with 3-Tag Strategy"
	@echo "=========================================="
	@echo "Repository: $(ECR_URI)/$(ECR_REPO)"
	@echo "Version:    v$(VERSION)"
	@echo "Commit:     $(COMMIT_SHA)"
	@echo "=========================================="
	
	@echo ""
	@echo "[1/6] Tagging with v$(VERSION) (PRIMARY - IMMUTABLE)..."
	@docker tag $(ECR_REPO):latest $(ECR_URI)/$(ECR_REPO):v$(VERSION)
	
	@echo "[2/6] Tagging with $(COMMIT_SHA) (AUDIT - IMMUTABLE)..."
	@docker tag $(ECR_REPO):latest $(ECR_URI)/$(ECR_REPO):$(COMMIT_SHA)
	
	@echo "[3/6] Tagging as latest (MUTABLE)..."
	@docker tag $(ECR_REPO):latest $(ECR_URI)/$(ECR_REPO):latest
	
	@echo "[4/6] Pushing v$(VERSION)..."
	@docker push $(ECR_URI)/$(ECR_REPO):v$(VERSION)
	
	@echo "[5/6] Pushing $(COMMIT_SHA)..."
	@docker push $(ECR_URI)/$(ECR_REPO):$(COMMIT_SHA)
	
	@echo "[6/6] Pushing latest..."
	@docker push $(ECR_URI)/$(ECR_REPO):latest
	
	@echo ""
	@echo "=========================================="
	@echo "✅ [ADR-006] Push Complete!"
	@echo "=========================================="
	@echo ""
	@echo "Tags in ECR:"
	@echo "  1. $(ECR_URI)/$(ECR_REPO):v$(VERSION)"
	@echo "     └─ PRIMARY: Human-readable version (IMMUTABLE)"
	@echo ""
	@echo "  2. $(ECR_URI)/$(ECR_REPO):$(COMMIT_SHA)"
	@echo "     └─ AUDIT: Full commit hash for traceability (IMMUTABLE)"
	@echo ""
	@echo "  3. $(ECR_URI)/$(ECR_REPO):latest"
	@echo "     └─ LATEST: Most recent build (MUTABLE)"
	@echo ""
	@echo "=========================================="

# ===========================================
# Verification
# ===========================================
ecr-list-images: ## List images in ECR repository
	@echo "[ADR-006] Images in $(ECR_REPO):"
	@aws ecr list-images \
		--repository-name $(ECR_REPO) \
		--region $(ECR_REGION) \
		--query 'imageIds[*].imageTag' \
		--output table

ecr-describe-images: ## Describe images with details
	@echo "[ADR-006] Image details for $(ECR_REPO):"
	@aws ecr describe-images \
		--repository-name $(ECR_REPO) \
		--region $(ECR_REGION) \
		--query 'imageDetails[*].{Tag:imageTags[0],Pushed:imagePushedAt,Size:imageSizeInBytes}' \
		--output table

# ===========================================
# Cleanup
# ===========================================
clean: ## Remove local Docker images
	@echo "Cleaning up local images..."
	@docker rmi $(ECR_REPO):latest 2>/dev/null || true
	@docker rmi $(ECR_URI)/$(ECR_REPO):v$(VERSION) 2>/dev/null || true
	@docker rmi $(ECR_URI)/$(ECR_REPO):$(COMMIT_SHA) 2>/dev/null || true
	@docker rmi $(ECR_URI)/$(ECR_REPO):latest 2>/dev/null || true
	@echo "✅ Cleanup complete"
