# Use Python 3.11 slim image as base
FROM python:3.11-slim

# Set working directory
WORKDIR /app

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Install cron
RUN apt-get update && \
    apt-get install -y cron && \
    rm -rf /var/lib/apt/lists/*

# Copy entrypoint script
COPY docker-entrypoint.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh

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

# Set the entrypoint to our custom script
ENTRYPOINT ["/docker-entrypoint.sh"]

# Default command shows help
CMD ["--help"]
