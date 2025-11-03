# Use Python 3.11 slim image as base
FROM python:3.11-slim

# Set working directory
WORKDIR /app

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Copy project files
COPY pyproject.toml setup.cfg ./
COPY pretix_banktool/ ./pretix_banktool/
COPY README.rst LICENSE ./

# Install the package
RUN pip install --no-cache-dir -e .

# Create directory for config files
RUN mkdir -p /config

# Set volume for persistent config storage
VOLUME ["/config"]

# Set the entrypoint to the CLI tool
ENTRYPOINT ["pretix-banktool"]

# Default command shows help
CMD ["--help"]
