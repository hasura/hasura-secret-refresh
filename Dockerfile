FROM us-docker.pkg.dev/hasura-container-images/external-images/docker.io/library/golang:1.26-alpine-stable AS builder

# Build on the mirrored golang:1.26-alpine-stable builder, which provides Go
# 1.26.x (>= 1.26.9 for the stdlib fixes to CVE-2026-78667 / CVE-2026-97031)
# and pins GOTOOLCHAIN=local. A Go 1.26 builder is also required by the go.mod
# `go 1.26.0` directive introduced via golang.org/x/net v0.60.0 (CVE-2026-78669).

WORKDIR /app

# Copy go mod files first for better caching
COPY go.mod go.sum ./
RUN go mod download

# Copy source code
COPY . .

# Build the binary with security flags
RUN CGO_ENABLED=0 GOOS=linux go build -a -installsuffix cgo -ldflags '-extldflags "-static"' -o secrets-management-proxy

FROM us-docker.pkg.dev/hasura-container-images/external-images/docker.io/library/alpine:3.23-stable

# Install CA certificates and upgrade base packages to include the security
# fixes for busybox (CVE-2026-140044) and OpenSSL (CVE-2026-107494,
# CVE-2026-124709). Keep lower bounds so newer security revisions remain
# installable as the repository advances.
RUN apk --no-cache upgrade && \
    apk --no-cache add \
    ca-certificates \
    'busybox>=1.37.0-r31' \
    'busybox-binsh>=1.37.0-r31' \
    'ssl_client>=1.37.0-r31' \
    'libcrypto3>=3.5.10-r0' \
    'libssl3>=3.5.10-r0'

# Create non-root user for security
RUN addgroup -g 1001 -S appgroup && \
    adduser -u 1001 -S appuser -G appgroup

WORKDIR /app

# Copy binary from builder stage
COPY --from=builder /app/secrets-management-proxy /app/secrets-management-proxy

# Change ownership to non-root user
RUN chown -R appuser:appgroup /app

# Switch to non-root user
USER appuser

CMD ["/app/secrets-management-proxy", "--bind-addr=127.0.0.1:5353"]
