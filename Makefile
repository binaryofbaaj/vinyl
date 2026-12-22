SWIFTC ?= xcrun swiftc
PREFIX ?= $(HOME)/.local
export MACOSX_DEPLOYMENT_TARGET = 13.0
COMMON = -swift-version 5 -O -parse-as-library -module-cache-path .build/module-cache
SOURCES := $(wildcard Sources/*.swift)

.build/vinyl: $(SOURCES) Makefile
	@mkdir -p .build
	$(SWIFTC) -target $(shell uname -m)-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o $@

# One binary for Apple Silicon and Intel Macs, packaged as the installer expects.
.PHONY: dist install uninstall
dist: $(SOURCES) Makefile
	@mkdir -p .build/universal
	$(SWIFTC) -target arm64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/vinyl-arm64
	$(SWIFTC) -target x86_64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/vinyl-x86_64
	lipo -create .build/universal/vinyl-arm64 .build/universal/vinyl-x86_64 -output .build/universal/vinyl
	codesign --force --sign - .build/universal/vinyl
	@rm -rf dist && mkdir -p dist/vinyl/bin && cp .build/universal/vinyl dist/vinyl/bin/
	tar -czf dist/vinyl-macos.tar.gz -C dist vinyl
	@shasum -a 256 dist/vinyl-macos.tar.gz

install: .build/vinyl
	mkdir -p "$(PREFIX)/bin"
	cp .build/vinyl "$(PREFIX)/bin/vinyl"
	@echo "Installed: $(PREFIX)/bin/vinyl"

uninstall:
	rm -f "$(PREFIX)/bin/vinyl"
