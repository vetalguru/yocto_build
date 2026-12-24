# Yocto build in Docker

Bash scripts that build a [Yocto](https://www.yoctoproject.org) image in a Docker container and boot it in QEMU.
The host needs neither the Yocto tools nor a supported distribution.

- Yocto 6.0 (wrynose) by default, 5.0 (scarthgap) with two settings; both are LTS releases
- Sources, downloads, shared state and build output are kept, so only what has changed is built again
- Files belong to you and not to root or to another user id
- QEMU is started with the CPU, kernel and drive that the image was built for

## Requirements

- Linux on x86-64, or WSL 2 with the repository on its own disk and not under `/mnt/c`
- Docker that you can use without `sudo`, Git, Bash 4.4
- For booting the image: QEMU (`qemu-system-x86` on Ubuntu and Debian) and `zstd`.
  Without KVM it has to be QEMU 7.2 or later, because Yocto 6.0 builds for x86-64-v3.
- 100 GB or more of free disk space for the default image, far less with `rm_work` (see below)

## Usage

```sh
scripts/yocto_build.sh                              # build core-image-sato for qemux86-64 and boot it
scripts/yocto_build.sh core-image-minimal           # any other arguments go to bitbake
scripts/yocto_build.sh -c menuconfig virtual/kernel
scripts/yocto_build.sh --update                     # first take the newest commits of the release
scripts/qemu_run.sh                                 # boot the last image again
scripts/docker_remove.sh                            # remove the Docker image and its containers
```

The first build takes hours. Ctrl-C is safe: the next run goes on from there.

To leave QEMU in headless mode, press Ctrl-A and then X.

## Settings

All settings are explained in [scripts/config.cfg](scripts/config.cfg). Put your own values into
`scripts/config.local.cfg`, which is read after it and ignored by Git. For example:

```sh
YOCTO_IMAGE="core-image-minimal"
YOCTO_MACHINE="qemuarm64"
YOCTO_EXTRA_CONF='INHERIT += "rm_work"'    # delete work files of finished recipes, saves most of the disk space
RUN_QEMU_AFTER_BUILD="false"
```

For Yocto 5.0:

```sh
YOCTO_RELEASE="scarthgap"
BITBAKE_BRANCH="2.8"
```

For a board with a layer of its own, such as the Raspberry Pi:

```sh
YOCTO_MACHINE="raspberrypi4-64"
GIT_REPOS+=("meta-raspberrypi https://git.yoctoproject.org/meta-raspberrypi")
YOCTO_LAYERS+=("meta-raspberrypi")
```

`YOCTO_USE_SSTATE_MIRROR="true"` takes what the Yocto Project has already built instead of building it here, which
turns hours into minutes for 6.0. In December 2026 the mirror had nothing for 5.0. It is off by default: the files come
over plain HTTP and are not signed.

## Where things are

```
WORKING_DIR/
├── downloads/                         source archives, shared by all releases
├── sstate-cache/                      results of build steps, shared by all releases
└── wrynose/
    ├── bitbake/  openembedded-core/  meta-yocto/
    └── build/
        ├── conf/local.conf            yours to edit
        ├── conf/auto.conf             written on every run from the settings
        ├── conf/bblayers.conf         written on every run from the settings
        └── tmp/deploy/images/         the result
```

Delete `WORKING_DIR/<release>/build/tmp` for a clean build that still uses the caches, or `WORKING_DIR` to start over.

## Development

```sh
tests/lint.sh    # needs shellcheck, shfmt, yamllint and Docker
bats tests       # needs bats and zstd
```

CI also builds `core-image-sato` for 6.0 with the shared state mirror and boots it. For 5.0 it reads all recipes and
plans `core-image-minimal`. Start the workflow by hand to build and boot that too, which takes two and a half hours.

## License

[MIT](LICENSE)
