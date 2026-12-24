# The host that Yocto is built on. scripts/docker_build.sh passes the arguments.
ARG UBUNTU_VERSION=24.04
FROM ubuntu:${UBUNTU_VERSION}

ARG EXTRA_PACKAGES=""

# What the Yocto Project lists for Ubuntu, plus
#   lz4                 5.0 still needs it
#   python3-websockets  for the shared state mirror
#   tmux                a terminal for devshell and menuconfig
# hadolint ignore=DL3008,SC2086
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        chrpath \
        cpio \
        debianutils \
        diffstat \
        file \
        gawk \
        gcc \
        git \
        iputils-ping \
        libacl1 \
        locales \
        lz4 \
        python3 \
        python3-git \
        python3-jinja2 \
        python3-pexpect \
        python3-pip \
        python3-subunit \
        python3-websockets \
        rpcsvc-proto \
        socat \
        texinfo \
        tmux \
        unzip \
        wget \
        xz-utils \
        zstd \
        ${EXTRA_PACKAGES} \
    && rm -rf /var/lib/apt/lists/* \
    && locale-gen en_US.UTF-8

ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8

# Same user and group ids as on the host, so that both can work with the files
# in the mounted directory. Ubuntu images since 24.04 come with a user 1000.
ARG BUILDER_UID=1000
ARG BUILDER_GID=1000
RUN if id ubuntu >/dev/null 2>&1; then userdel --remove ubuntu; fi \
    && groupadd --non-unique --gid "${BUILDER_GID}" builder \
    && useradd --no-log-init --create-home --shell /bin/bash --uid "${BUILDER_UID}" --gid "${BUILDER_GID}" builder

# hadolint ignore=DL3066
USER builder
