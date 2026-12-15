# The quick route: make, then sudo make install. scripts/ has the long one.
#
#   make                  build QEMU with the ANGLE of an upstream release,
#                         bundled with every library it needs
#   sudo make install     put it in $(PREFIX)/lib/qemu-gl, and link its
#                         commands into $(PREFIX)/bin
#   sudo make uninstall   take it away again
#
# PREFIX is /usr/local, which Homebrew on Apple silicon leaves alone.

PREFIX ?= /usr/local
BUNDLE := build/bundle
TARBALL := dist/macos-qemu-gl-local-macos-arm64.tar.xz
COMMANDS := qemu-system-aarch64 qemu-system-x86_64 qemu-img qemu-io qemu-nbd \
	qemu-edid qemu-storage-daemon

.PHONY: all deps install uninstall clean

all: $(BUNDLE)/bin/qemu-system-aarch64

# What the build takes from Homebrew and Apple.
deps:
	@command -v brew > /dev/null || { echo "Homebrew is needed: https://brew.sh" >&2; exit 1; }
	@xcode-select -p > /dev/null 2>&1 || { echo "Run xcode-select --install first." >&2; exit 1; }
	brew install pkgconf glib pixman libslirp zstd libusb python

# The scripts build into their own PREFIX, prefix/, not this one.
$(BUNDLE)/bin/qemu-system-aarch64: | deps
	env -u PREFIX scripts/quick-build.sh
	env -u PREFIX PACKAGE_VERSION=local scripts/package.sh
	rm -rf build/bundle
	mkdir -p build/bundle
	tar -xf $(TARBALL) -C build/bundle --strip-components 1

install: $(BUNDLE)/bin/qemu-system-aarch64
	rm -rf "$(DESTDIR)$(PREFIX)/lib/qemu-gl"
	mkdir -p "$(DESTDIR)$(PREFIX)/lib/qemu-gl" "$(DESTDIR)$(PREFIX)/bin"
	cp -R $(BUNDLE)/. "$(DESTDIR)$(PREFIX)/lib/qemu-gl/"
	for c in $(COMMANDS); do \
		ln -sf "$(PREFIX)/lib/qemu-gl/bin/$$c" "$(DESTDIR)$(PREFIX)/bin/$$c"; \
	done
	@echo "QEMU is $(PREFIX)/bin/qemu-system-aarch64, its firmware in $(PREFIX)/lib/qemu-gl/share/qemu."

# Only the links that are ours: a qemu of another install is left alone.
uninstall:
	for c in $(COMMANDS); do \
		[ "$$(readlink "$(DESTDIR)$(PREFIX)/bin/$$c")" != "$(PREFIX)/lib/qemu-gl/bin/$$c" ] \
			|| rm -f "$(DESTDIR)$(PREFIX)/bin/$$c"; \
	done
	rm -rf "$(DESTDIR)$(PREFIX)/lib/qemu-gl"

clean:
	rm -rf build/bundle $(TARBALL) $(TARBALL).sha256
