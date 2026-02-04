# ADR-006 Test Dockerfile
FROM python:3.10-slim

WORKDIR /app

# Copy project files
COPY pyproject.toml .
COPY app.py .

# Default command
CMD ["python", "app.py"]
