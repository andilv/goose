# Stage 1: Builder
FROM rust:1.79-alpine3.20 AS builder

# Install build dependencies
# Alpine Linux uses 'musl' by default, so we're already in a musl environment.
# We need static versions of libraries if they are C dependencies.
RUN apk add --no-cache \
    openssl-dev \
    openssl-static \
    protobuf-dev \
    protoc \
    pkgconf \
    cmake \
    git \
    bash \
    build-base # General build tools like make, gcc (for C dependencies)

# Set environment variables for static linking
# These help -sys crates find and prefer static libraries.
ENV OPENSSL_STATIC=true
ENV PKG_CONFIG_ALL_STATIC=true
# Forcing musl-gcc as the C compiler for C deps, though on Alpine it's often the default.
ENV CC_x86_64_unknown_linux_musl=musl-gcc \
    CXX_x86_64_unknown_linux_musl=musl-g++ \
    AR_x86_64_unknown_linux_musl=musl-ar

# Install Rust target for musl (already the native target on Alpine, but good for explicitness with rustup)
# The rust:alpine image should already be configured for musl, but this ensures the specific toolchain is present.
RUN rustup target add x86_64-unknown-linux-musl

# Create app directory
WORKDIR /app

# Copy essential project files for dependency resolution first
# This helps Docker cache dependencies better.
# Assuming a workspace structure where root Cargo.toml defines workspace members.
COPY Cargo.toml Cargo.lock rust-toolchain.toml ./
# If it's not present, this command might fail. If so, remove the line or ensure the file exists.
# For safety, if rust-toolchain.toml is optional or not always present:
# COPY Cargo.toml Cargo.lock ./
# RUN if [ -f /app/rust-toolchain.toml ]; then echo "rust-toolchain.toml copied"; else touch /app/rust-toolchain.toml; fi


# Copy crates that are part of the workspace
# This needs to match the actual directory structure.
# If 'crates' and 'bindings' are top-level directories containing workspace members:
COPY crates ./crates
COPY bindings ./bindings
# If goose-cli is inside 'crates':
# COPY crates/goose-cli ./crates/goose-cli
# Add other workspace member directories if they exist.

# Copy files potentially used by build scripts or for environment setup
# COPY bin/hermit.hcl ./bin/hermit.hcl
# COPY Justfile .
# Activating hermit inside Docker during build is complex and usually avoided.
# Build scripts (build.rs) should ideally be self-contained or use tools available
# from the system PATH or installed via apk. If hermit is strictly necessary for
# build.rs to find tools like `protoc`, then those tools should be on the PATH.
# `protoc` is installed via apk, so that should be fine.

# Build dependencies first to leverage Docker cache
# This step can be tricky. One way is to create dummy main.rs files for libraries
# and a dummy main.rs for the binary to allow `cargo build --target ...` to resolve and build deps.
# However, a simpler approach for a single main binary like goose-cli, if caching layers is less critical
# than simplicity, is to copy all source and build directly.
# For better caching:
RUN mkdir -p /app/crates/goose-cli/src && echo "fn main() { panic!(\"Dummy main for dep caching only\"); }" > /app/crates/goose-cli/src/main.rs
# If other binaries or libraries exist, create dummy mains for them too.
# This builds dependencies for the entire workspace if `.` is a workspace root.
# If goose-cli is the only binary, this will build its dependencies.
# This command will compile goose-cli (with its dummy main.rs) and all its actual dependencies.
RUN cargo build --release --target x86_64-unknown-linux-musl -p goose-cli --locked || echo "Continuing after attempting to build deps with dummy main"
# The `|| echo` is to prevent failure if the dummy main trick isn't perfect for all cases,
# as the main build later will do the actual compilation. Clean up dummy.
RUN rm -f /app/crates/goose-cli/src/main.rs

# Copy the rest of the application code
# This includes src/ for all crates, etc.
COPY . .
# Ensure actual main.rs for goose-cli is present if it was overwritten by dummy
# This COPY should bring back the original src files.

# Build the static binary for goose-cli
# Using --locked to ensure Cargo.lock is respected.
# The target is x86_64-unknown-linux-musl, which is native for Alpine.
RUN cargo build --release --target x86_64-unknown-linux-musl -p goose-cli --locked

# Stage 2: Final image
FROM alpine:3.20

# Install runtime dependencies
# For a fully static binary, ca-certificates (for HTTPS) and tzdata (for timezone info) are common.
# dbus is only needed if the application specifically uses D-Bus at runtime.
RUN apk add --no-cache ca-certificates tzdata # dbus

# Create a non-root user and group for security
RUN addgroup -S -g 1001 appgroup && adduser -S -u 1001 appuser -G appgroup

# Copy the static binary from the builder stage
# The path comes from target/<target-triple>/release/<binary-name>
COPY --from=builder /app/target/x86_64-unknown-linux-musl/release/goose /usr/local/bin/goose

# Ensure the binary is executable
RUN chmod +x /usr/local/bin/goose

# Switch to the non-root user
USER appuser

# Set the entrypoint for the container
ENTRYPOINT ["/usr/local/bin/goose"]
# Optional: default command if no arguments are provided to `docker run`
# CMD ["--help"]
