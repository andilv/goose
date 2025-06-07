# Building Static `goose-cli` with Docker

This document describes how to use the provided `Dockerfile` to build a statically linked Linux binary for the `goose-cli` application. The resulting binary is compiled for the `x86_64-unknown-linux-musl` target, making it highly portable across different x86_64 Linux distributions without requiring specific shared library versions.

## Prerequisites

*   **Docker**: Ensure Docker is installed and running on your system. You can find installation instructions at [https://docs.docker.com/get-docker/](https://docs.docker.com/get-docker/).

## Build Instructions

1.  **Navigate to the Project Root**: Open your terminal and change the directory to the root of this project where the `Dockerfile` is located.

2.  **Build the Docker Image**: Execute the following command to build the Docker image. This process may take some time, especially on the first build, as it will download base images and compile the application and its dependencies.

    ```bash
    docker build -t goose-cli-static .
    ```

    This command:
    *   `docker build`: Invokes the Docker build process.
    *   `-t goose-cli-static`: Tags the resulting image with the name `goose-cli-static` for easy reference.
    *   `.`: Specifies that the build context (including the `Dockerfile`) is the current directory.

    The build process uses a multi-stage Dockerfile. The first stage compiles the `goose-cli` application, targeting `x86_64-unknown-linux-musl` to produce a static binary. The final stage creates a minimal Alpine Linux image containing only the compiled binary and necessary certificates.

## How to Use the Static Binary

Once the Docker image is built, you have a couple of options to use the static `goose` binary:

### Option 1: Running the Binary Within a Docker Container

You can run the `goose` binary directly within a new container based on the image you just built. This is useful for quick tests or if you prefer to run applications in isolated environments.

```bash
docker run --rm goose-cli-static --version
```

Replace `--version` with any other commands or arguments you want to pass to `goose`. The `--rm` flag ensures the container is automatically removed after it exits.

### Option 2: Extracting the Binary to the Host System

If you want to use the static binary directly on your Linux host system (or another x86_64 Linux system), you can extract it from the Docker image:

1.  **Create a temporary container (without starting it):**
    ```bash
    docker create --name temp-container goose-cli-static
    ```

2.  **Copy the binary from the container to your host:**
    The binary is located at `/usr/local/bin/goose` inside the image.
    ```bash
    docker cp temp-container:/usr/local/bin/goose ./goose-linux-amd64-static
    ```
    This command copies the `goose` binary to your current directory on the host and renames it to `goose-linux-amd64-static`.

3.  **Remove the temporary container:**
    ```bash
    docker rm temp-container
    ```

Now you should have a file named `goose-linux-amd64-static` in your current directory. You can make it executable and run it:

```bash
chmod +x ./goose-linux-amd64-static
./goose-linux-amd64-static --help
```

## Assumptions/Notes

*   **Dockerfile Location**: This guide assumes the `Dockerfile` is located at the root of the project directory.
*   **Architecture**: The Dockerfile is configured to build a static binary for the `x86_64` (also known as `amd64`) Linux architecture.
*   **Final Image**: The final Docker image (`goose-cli-static`) is based on Alpine Linux, providing a small footprint.
*   **Non-Root User**: For security, the application runs as a non-root user (`appuser`) inside the final Docker image when using Option 1.
*   **Static Linking**: The binary is statically linked against `musl` libc and other dependencies like OpenSSL, which means it should run on a wide range of Linux distributions without requiring specific versions of these libraries to be pre-installed on the target system.
