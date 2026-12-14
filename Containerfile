# Build Glass effect: https://github.com/4v3ngR/kwin-effects-glass
FROM ghcr.io/ublue-os/bazzite:stable AS build-glass
RUN dnf5 -y install --allowerasing --setopt=disable_excludes='*' --disable-plugin=versionlock \
                    git cmake extra-cmake-modules gcc-g++ \
                    kf6-kwindowsystem-devel plasma-workspace-devel \
                    libplasma-devel qt6-qtbase-private-devel qt6-qtbase-devel \
                    cmake kwin-devel extra-cmake-modules kwin-devel \
                    kf6-knotifications-devel kf6-kio-devel kf6-kcrash-devel \
                    kf6-ki18n-devel kf6-kguiaddons-devel libepoxy-devel \
                    kf6-kglobalaccel-devel kf6-kcmutils-devel \
                    kf6-kconfigwidgets-devel kf6-kdeclarative-devel \
                    kdecoration-devel kf6-kglobalaccel kf6-kdeclarative \
                    libplasma kf6-kio qt6-qtbase kf6-kguiaddons kf6-ki18n \
                    wayland-devel libdrm-devel \
                    rpm-build

WORKDIR /glass

RUN git clone https://github.com/4v3ngR/kwin-effects-glass \
    && cd kwin-effects-glass \
    && mkdir build \
    && cd build \
    && cmake .. -DCMAKE_INSTALL_PREFIX=/usr \
    && make -j$(nproc) \
    && cpack -V -G RPM


# Prepare udev rules
FROM ghcr.io/ublue-os/bazzite:stable AS prepare-udev-rules
RUN dnf5 -y install git

WORKDIR /rules
RUN git clone https://github.com/4ndv/opendeck-akp153.git
RUN git clone https://github.com/ambiso/opendeck-akp05.git
RUN git clone https://codeberg.org/fabiscafe/game-devices-udev.git

WORKDIR /rules/game-devices-udev/src
RUN for each in *.rules; \
      do mv "$each" "71-$each"; \
    done


# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Copy Glass effect from build-glass stage
COPY --from=build-glass /glass/kwin-effects-glass/build/kwin-glass.rpm /kwin-glass.rpm

# Base Image
FROM ghcr.io/ublue-os/bazzite:stable
## Other possible base images include:
# FROM ghcr.io/ublue-os/bazzite:testing
# FROM ghcr.io/ublue-os/aurora:stable
# FROM ghcr.io/ublue-os/bluefin-nvidia-open:stable
# 
# ... and so on, here are more base images
# Universal Blue Images: https://github.com/orgs/ublue-os/packages
# Fedora base image: quay.io/fedora/fedora-bootc:44
# CentOS base images: quay.io/centos-bootc/centos-bootc:stream10

### [IM]MUTABLE /opt
## Some bootable images, like Fedora, have /opt symlinked to /var/opt, in order to
## make it mutable/writable for users. However, some packages write files to this directory,
## thus its contents might be wiped out when bootc deploys an image, making it troublesome for
## some packages. Eg, google-chrome, docker-desktop.
##
## Uncomment the following line if one desires to make /opt immutable and be able to be used
## by the package manager.

# RUN rm /opt && mkdir /opt

### MODIFICATIONS
## make modifications desired in your image and install packages by modifying the build.sh script
## the following RUN directive does all the things required to run "build.sh" as recommended.

COPY just_files/ /

# Copy udev rules from prepare-udev-rules stage
COPY --from=prepare-udev-rules /rules/opendeck-akp153/40-opendeck-akp153.rules /usr/lib/udev/rules.d/
COPY --from=prepare-udev-rules /rules/opendeck-akp05/40-opendeck-akp05.rules /usr/lib/udev/rules.d/
COPY --from=prepare-udev-rules /rules/game-devices-udev/src/*.rules /usr/lib/udev/rules.d/

# Add my own Justfile
RUN echo 'import "/usr/share/ublue-os/just/00-install-personal-defaults.just"' >> /usr/share/ublue-os/justfile

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh
    
### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
